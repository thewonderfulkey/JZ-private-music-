#!/usr/bin/env python3
"""Workflow metrics (CI health one-pager).

Computes, for a time window:
  - CI success / failure / cancelled counts and success rate
  - per-workflow median & max duration
  - commit -> IPA time (successful ipa / fast-ipa jobs)
  - IPAs produced per day (Asia/Shanghai)
  - regression rate proxy = completed run that follows a success and fails,
    divided by the number of success -> next-completed transitions

Debug / selftest:
  - `--selftest` runs pure-math unit checks (no network).
  - `--from-json FILE` computes from a saved API snapshot (no network).
  - `--save-json FILE` writes the raw snapshot (runs + jobs) for offline reruns.

Token: read from `git credential fill` for github.com, or $GITHUB_TOKEN.
The token is never printed.
"""
import argparse
import concurrent.futures
import datetime as dt
import json
import os
import statistics
import subprocess
import sys
import urllib.parse
import urllib.request
from collections import Counter, defaultdict

DEFAULT_REPO = "thewonderfulkey/JZ-private-music-"
TZ_CN = dt.timezone(dt.timedelta(hours=8))


# ---------------------------------------------------------------- pure math
def _median(values):
    return statistics.median(values) if values else None


def _pct(n, d):
    return (100.0 * n / d) if d else None


def _parse_ts(s):
    if not s:
        return None
    s = s.replace("Z", "+00:00")
    return dt.datetime.fromisoformat(s)


def _duration_min(run):
    a = _parse_ts(run.get("run_started_at") or run.get("created_at"))
    b = _parse_ts(run.get("updated_at"))
    if not a or not b:
        return None
    return (b - a).total_seconds() / 60.0


def summarize(runs, jobs_by_run=None, commits=None, now=None, days=14):
    """Pure summary. runs: list of API run dicts; jobs_by_run: {run_id: [job,...]}."""
    jobs_by_run = jobs_by_run or {}
    commits = commits or {}
    now = now or dt.datetime.now(dt.timezone.utc)
    since = now - dt.timedelta(days=days)
    rs = []
    for r in runs:
        c = _parse_ts(r.get("created_at"))
        if c and c >= since:
            rs.append(r)

    out = {"window_days": days, "until": now.isoformat(), "total_runs": len(rs)}

    # --- overall counts
    conc = Counter(r.get("conclusion") or r.get("status") for r in rs)
    overall = {
        "success": conc.get("success", 0),
        "failure": conc.get("failure", 0),
        "cancelled": conc.get("cancelled", 0),
        "other": sum(v for k, v in conc.items() if k not in ("success", "failure", "cancelled")),
    }
    overall["success_rate"] = _pct(overall["success"], len(rs))
    out["overall"] = overall

    # --- per workflow
    by_wf = defaultdict(list)
    for r in rs:
        by_wf[r.get("name") or "?"].append(r)
    wf_tbl = []
    for name, lst in sorted(by_wf.items(), key=lambda kv: -len(kv[1])):
        c = Counter(x.get("conclusion") or x.get("status") for x in lst)
        durs = [d for d in (_duration_min(x) for x in lst) if d is not None]
        wf_tbl.append({
            "workflow": name,
            "runs": len(lst),
            "success": c.get("success", 0),
            "failure": c.get("failure", 0),
            "cancelled": c.get("cancelled", 0),
            "success_rate": _pct(c.get("success", 0), len(lst)),
            "median_min": _median(durs),
            "max_min": max(durs) if durs else None,
        })
    out["workflows"] = wf_tbl

    # --- ipa jobs, per day, commit->ipa, regression proxy
    ipa_events = []
    success_transitions = 0
    regression_hits = 0
    for wf, lst in by_wf.items():
        completed = [x for x in lst if x.get("status") == "completed" and x.get("conclusion") != "cancelled"]
        completed.sort(key=lambda x: x.get("created_at") or "")
        prev_success = None
        for x in completed:
            if prev_success is not None:
                success_transitions += 1
                if x.get("conclusion") == "failure":
                    regression_hits += 1
            prev_success = (x.get("conclusion") == "success")
    out["regression_proxy"] = {
        "definition": "success->next completed run is failure / success->next transitions (per workflow)",
        "transitions": success_transitions,
        "hits": regression_hits,
        "rate": _pct(regression_hits, success_transitions),
    }

    for run in rs:
        jobs = jobs_by_run.get(str(run.get("id"))) or jobs_by_run.get(run.get("id")) or []
        for job in jobs:
            jn = (job.get("name") or "").lower()
            is_ipa = "ipa" in jn and "skip" not in jn
            if is_ipa and job.get("conclusion") == "success":
                done = _parse_ts(job.get("completed_at"))
                if not done:
                    continue
                day = done.astimezone(TZ_CN).strftime("%Y-%m-%d")
                sha = run.get("head_sha") or ""
                ct = commits.get(sha) or commits.get(sha[:7])
                lead = None
                if ct:
                    cdt = _parse_ts(ct)
                    if cdt:
                        lead = (done - cdt).total_seconds() / 60.0
                ipa_events.append({"day": day, "workflow": run.get("name"), "job": job.get("name"),
                                   "sha": sha[:7], "completed": job.get("completed_at"), "lead_min": lead})

    per_day = Counter(e["day"] for e in ipa_events)
    out["ipa_per_day"] = dict(sorted(per_day.items()))
    out["ipa_total"] = len(ipa_events)
    leads = [e["lead_min"] for e in ipa_events if e["lead_min"] is not None]
    out["commit_to_ipa"] = {
        "count": len(leads),
        "median_min": _median(leads),
        "max_min": max(leads) if leads else None,
        "avg_min": (sum(leads) / len(leads)) if leads else None,
    }
    return out


# ---------------------------------------------------------------- network
def _token():
    tok = os.environ.get("GITHUB_TOKEN") or ""
    if tok:
        return tok
    try:
        p = subprocess.run(["git", "credential", "fill"],
                           input="protocol=https\nhost=github.com\n\n",
                           capture_output=True, text=True, timeout=30)
        for line in p.stdout.splitlines():
            if line.startswith("password="):
                return line.split("=", 1)[1].strip()
    except Exception:
        pass
    return ""


def _get(url, tok):
    return _get_with_headers(url, tok)[0]


def _get_with_headers(url, tok, retries=3):
    last = None
    for attempt in range(retries):
        try:
            try:
                import requests
                resp = requests.get(url, headers={
                    "Authorization": f"Bearer {tok}",
                    "Accept": "application/vnd.github+json",
                    "User-Agent": "jz-workflow-metrics",
                    "X-GitHub-Api-Version": "2022-11-28",
                }, timeout=120)
                if resp.status_code != 200:
                    raise RuntimeError(f"HTTP {resp.status_code}: {resp.text[:200]}")
                return resp.json(), resp.headers
            except ImportError:
                req = urllib.request.Request(url, headers={
                    "Authorization": f"Bearer {tok}",
                    "Accept": "application/vnd.github+json",
                    "User-Agent": "jz-workflow-metrics",
                    "X-GitHub-Api-Version": "2022-11-28",
                })
                with urllib.request.urlopen(req, timeout=120) as r:
                    raw = r.read()
                    return json.loads(raw), r.headers
        except Exception as e:  # short read / transient TLS reset
            last = e
            import time
            time.sleep(2 * (attempt + 1))
    raise last


def fetch_runs(repo, tok, since_iso):
    runs = []
    q = urllib.parse.urlencode({"per_page": 100, "created": f">={since_iso}"})
    url = f"https://api.github.com/repos/{repo}/actions/runs?{q}"
    page = 0
    while url and page < 40:
        data, headers = _get_with_headers(url, tok)
        runs.extend(data.get("workflow_runs", []))
        link = headers.get("Link") or headers.get("link") or ""
        nxt = None
        for part in link.split(","):
            if 'rel="next"' in part:
                nxt = part.split(";")[0].strip().strip("<>")
        url = nxt
        page += 1
    return runs


def fetch_jobs(repo, tok, run_id):
    jobs = []
    page = 1
    while page <= 5:
        data = _get(f"https://api.github.com/repos/{repo}/actions/runs/{run_id}/jobs?per_page=100&page={page}", tok)
        lst = data.get("jobs", [])
        jobs.extend(lst)
        if len(lst) < 100:
            break
        page += 1
    return jobs


def fetch_commit(repo, tok, sha):
    try:
        d = _get(f"https://api.github.com/repos/{repo}/commits/{sha}", tok)
        return ((d.get("commit") or {}).get("committer") or {}).get("date") or \
               ((d.get("commit") or {}).get("author") or {}).get("date")
    except Exception:
        return None


# ---------------------------------------------------------------- output
def render_md(m):
    lines = []
    lines.append("# CI 流程周报（近 %d 天，截至 %s）" % (m["window_days"], m["until"]))
    lines.append("")
    o = m["overall"]
    rate = "n/a" if o["success_rate"] is None else "%.1f%%" % o["success_rate"]
    lines.append("- 总运行 **%d**：成功 %d / 失败 %d / 取消 %d / 其他 %d ｜ 成功率 **%s**" % (
        m["total_runs"], o["success"], o["failure"], o["cancelled"], o["other"], rate))
    lines.append("- 每天 IPA：**%d** 个（%d 天，均 %.1f/天）" % (
        m["ipa_total"], m["window_days"], m["ipa_total"] / m["window_days"] if m["window_days"] else 0))
    c2i = m["commit_to_ipa"]
    if c2i["count"]:
        lines.append("- commit→IPA：中位 **%.1f min**，平均 %.1f min，最长 %.1f min（n=%d）" % (
            c2i["median_min"], c2i["avg_min"], c2i["max_min"], c2i["count"]))
    r = m["regression_proxy"]
    if r["rate"] is not None:
        lines.append("- 回归率（代理：绿后下一次 completed 失败 / 绿后转换）：**%.1f%%**（%d/%d）" % (
            r["rate"], r["hits"], r["transitions"]))
    else:
        lines.append("- 回归率（代理）：n/a")
    lines.append("")
    lines.append("| workflow | runs | 成功 | 失败 | 取消 | 成功率 | 中位时长 | 最长 |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|")
    for w in m["workflows"]:
        lines.append("| %s | %d | %d | %d | %d | %s | %s | %s |" % (
            w["workflow"], w["runs"], w["success"], w["failure"], w["cancelled"],
            "n/a" if w["success_rate"] is None else "%.1f%%" % w["success_rate"],
            "n/a" if w["median_min"] is None else "%.1f min" % w["median_min"],
            "n/a" if w["max_min"] is None else "%.1f min" % w["max_min"],
        ))
    lines.append("")
    if m["ipa_per_day"]:
        lines.append("每天 IPA：" + "，".join(f"{k} {v}" for k, v in m["ipa_per_day"].items()))
        lines.append("")
    lines.append("> 口径：成功率 = 成功 / 全部运行（含取消）；时长为 run_started_at→updated_at；回归率为"
                 "同 workflow 内 success 之后紧接着的 completed run 为 failure 的比例（代理指标，非真实缺陷回归数）。")
    return "\n".join(lines)


# ---------------------------------------------------------------- selftest
def selftest():
    now = dt.datetime(2026, 12, 23, 12, 0, tzinfo=dt.timezone.utc)
    def mk(i, name, concl, started, updated, sha="abc"):
        return {"id": i, "name": name, "conclusion": concl, "status": "completed",
                "created_at": started, "run_started_at": started, "updated_at": updated,
                "head_sha": sha + str(i)}
    runs = [
        mk(1, "iOS v3", "success", "2026-12-22T00:00:00Z", "2026-12-22T00:10:00Z"),
        mk(2, "iOS v3", "failure", "2026-12-22T01:00:00Z", "2026-12-22T01:20:00Z"),
        mk(3, "iOS v3", "cancelled", "2026-12-22T02:00:00Z", "2026-12-22T02:30:00Z"),
        mk(4, "iOS v3", "success", "2026-12-22T03:00:00Z", "2026-12-22T03:30:00Z"),
        mk(5, "iOS v3 fast IPA", "success", "2026-12-22T04:00:00Z", "2026-12-22T04:05:00Z"),
    ]
    jobs = {
        1: [{"name": "ipa（未签名壳包 + 版本/嵌入闸）", "conclusion": "success", "completed_at": "2026-12-22T00:09:00Z"}],
        5: [{"name": "fast-ipa（device Release + 版本/嵌入闸）", "conclusion": "success", "completed_at": "2026-12-22T04:04:00Z"}],
    }
    commits = {"abc1": "2026-12-21T23:00:00Z", "abc5": "2026-12-22T03:50:00Z"}
    s = summarize(runs, jobs, commits, now=now, days=2)
    assert s["total_runs"] == 5, s
    assert s["overall"]["success"] == 3 and s["overall"]["failure"] == 1 and s["overall"]["cancelled"] == 1
    assert abs(s["overall"]["success_rate"] - 60.0) < 1e-9
    assert s["ipa_total"] == 2, s["ipa_total"]
    assert s["commit_to_ipa"]["count"] == 2
    # iOS v3: success -> failure (hit) -> failure -> success (no hit): 2 transitions, 1 hit
    assert s["regression_proxy"]["transitions"] == 2, s["regression_proxy"]
    assert s["regression_proxy"]["hits"] == 1, s["regression_proxy"]
    assert "CI 流程周报" in render_md(s)
    print("workflow_metrics selftest: PASS")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=DEFAULT_REPO)
    ap.add_argument("--days", type=int, default=14)
    ap.add_argument("--format", choices=["md", "json"], default="md")
    ap.add_argument("--out", default="")
    ap.add_argument("--from-json", default="")
    ap.add_argument("--save-json", default="")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--now", default="")
    args = ap.parse_args()

    if args.selftest:
        selftest()
        return 0

    if args.from_json:
        snap = json.load(open(args.from_json, encoding="utf-8"))
        runs = snap["runs"]
        jobs_by_run = snap.get("jobs_by_run") or {}
        commits = snap.get("commits") or {}
    else:
        tok = _token()
        if not tok:
            print("✘ 拿不到 GitHub token（git credential fill / GITHUB_TOKEN）", file=sys.stderr)
            return 2
        now = _parse_ts(args.now) if args.now else dt.datetime.now(dt.timezone.utc)
        since = (now - dt.timedelta(days=args.days)).strftime("%Y-%m-%dT%H:%M:%SZ")
        runs = fetch_runs(args.repo, tok, since)
        ids = [r["id"] for r in runs]
        jobs_by_run = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
            futs = {ex.submit(fetch_jobs, args.repo, tok, rid): rid for rid in ids}
            for f in concurrent.futures.as_completed(futs):
                rid = futs[f]
                try:
                    jobs_by_run[rid] = f.result()
                except Exception as e:
                    print(f"warn jobs {rid}: {e}", file=sys.stderr)
        need = set()
        for rid, js in jobs_by_run.items():
            if any("ipa" in (j.get("name") or "").lower() and j.get("conclusion") == "success" for j in js):
                run = next((x for x in runs if x["id"] == rid), None)
                if run:
                    need.add(run["head_sha"])
        commits = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
            futs = {ex.submit(fetch_commit, args.repo, tok, sha): sha for sha in need}
            for f in concurrent.futures.as_completed(futs):
                sha = futs[f]
                try:
                    commits[sha] = f.result()
                except Exception:
                    commits[sha] = None
        if args.save_json:
            json.dump({"runs": runs, "jobs_by_run": jobs_by_run, "commits": commits},
                      open(args.save_json, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    summary = summarize(runs, jobs_by_run, commits, days=args.days)
    if args.format == "json":
        text = json.dumps(summary, ensure_ascii=False, indent=2)
    else:
        text = render_md(summary)
    print(text)
    if args.out:
        os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
        open(args.out, "w", encoding="utf-8").write(text + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
