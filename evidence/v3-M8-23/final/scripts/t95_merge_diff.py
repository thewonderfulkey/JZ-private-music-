#!/usr/bin/env python3
"""T95 行数据对比：用仓库里录制的四平台真实搜索夹具（查询「晴天」，2026-12-13）

对比旧规则（组内保留排名最高的一条）与新规则（组内保留信息最完整的一条）选出的代表行。
只读本地夹具，不联网。

用法：python evidence/v3-M8-23/final/scripts/t95_merge_diff.py
输出：evidence/v3-M8-23/final/t95-row-data.md 与 t95-row-data.json
"""
from __future__ import annotations

import json
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
FIX = ROOT / "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search"
EV = ROOT / "evidence/v3-M8-23/final"
SRC = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else FIX
OUT_PREFIX = "t95-row-data" if SRC == FIX else "t95-live-row-data"

REMIX = ["翻唱", "钢琴", "吉他", "伴奏", "纯音乐", "纯乐", "dj", "live", "串烧", "深情", "史诗",
         "女声", "男声", "版本", "改编", "现场", "演唱会", "交响", "大提琴", "萨克斯", "片段",
         "降调", "升调", "remix", "cover", "独奏", "变奏", "翻录"]


def fold(s: str) -> str:
    s = unicodedata.normalize("NFKC", s or "")
    return "".join(ch for ch in s.lower() if not ch.isspace())


def classify(title: str) -> str:
    t = title.lower()
    if "现场" in t or "演唱会" in t or "live" in t:
        return "live"
    if "伴奏" in t or "纯音乐" in t or "钢琴" in t or "吉他" in t:
        return "instrumental"
    if "翻唱" in t or "cover" in t:
        return "cover"
    if "片段" in t:
        return "clip"
    if "remix" in t or "dj" in t:
        return "remix"
    return "studio"


def split_artists(raw: str):
    parts = re.split(r"[/、,&;]", raw or "")
    return [p.strip() for p in parts if p.strip()]


def load_candidates():
    cands = []
    qq = json.loads((SRC / "qq_search.json").read_text(encoding="utf-8"))
    for i, it in enumerate(qq["data"]["song"]["list"]):
        artists = [(s.get("name") or "").strip() for s in it.get("singer", [])]
        albummid = it.get("albummid") or ""
        cover = None if not albummid else (
            "https://y.gtimg.cn/music/photo_new/T002R300x300M000" + albummid + ".jpg")
        cands.append(dict(platform="qq", rank=i, title=it.get("songname", ""),
                          artists=[a for a in artists if a], album=(it.get("albumname") or "").strip(),
                          duration=it.get("interval") or 0, cover=cover))

    ne = json.loads((SRC / "netease_search.json").read_text(encoding="utf-8"))
    for i, it in enumerate(ne["result"]["songs"]):
        artists = [(s.get("name") or "").strip() for s in it.get("artists", [])]
        album = ((it.get("album") or {}).get("name") or "").strip()
        cands.append(dict(platform="netease", rank=i, title=it.get("name", ""),
                          artists=[a for a in artists if a], album=album,
                          duration=(it.get("duration") or 0) / 1000, cover=None))

    kg = json.loads((SRC / "kugou_search.json").read_text(encoding="utf-8"))
    for i, it in enumerate(kg["data"]["info"]):
        trans = it.get("trans_param") or {}
        union = trans.get("union_cover") or ""
        cover = union.replace("{size}", "500") if union else None
        cands.append(dict(platform="kugou", rank=i, title=it.get("songname", ""),
                          artists=split_artists(it.get("singername", "")),
                          album=it.get("album_name", ""), duration=it.get("duration") or 0,
                          cover=cover))

    kw = (SRC / "kuwo_search.json").read_text(encoding="utf-8")
    body = kw.split("'abslist'", 1)[1]
    body = body[body.index("["):]
    depth = 0
    in_q = False
    esc = False
    end = None
    for i, ch in enumerate(body):
        if in_q:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == "'":
                in_q = False
        else:
            if ch == "'":
                in_q = True
            elif ch == "[":
                depth += 1
            elif ch == "]":
                depth -= 1
                if depth == 0:
                    end = i
                    break
    # split top-level dicts by brace depth
    chunks = []
    cur = ""
    d = 0
    iq = False
    es = False
    for ch in body[1:end]:
        if iq:
            cur += ch
            if es:
                es = False
            elif ch == "\\":
                es = True
            elif ch == "'":
                iq = False
            continue
        if ch == "'":
            iq = True
            cur += ch
        elif ch == "{":
            if d == 0:
                cur = ""
            d += 1
            cur += ch
        elif ch == "}":
            d -= 1
            cur += ch
            if d == 0:
                chunks.append(cur)
        elif d > 0:
            cur += ch

    def parse_kv(chunk: str):
        out = {}
        pos = 0
        while pos < len(chunk):
            ko = chunk.find("'", pos)
            if ko < 0:
                break
            kc = chunk.find("'", ko + 1)
            if kc < 0:
                break
            key = chunk[ko + 1:kc]
            colon = chunk.find(":", kc)
            if colon < 0:
                break
            vo = chunk.find("'", colon)
            if vo < 0:
                break
            j = vo + 1
            val = ""
            while j < len(chunk):
                c = chunk[j]
                if c == "\\":
                    val += chunk[j + 1]
                    j += 2
                    continue
                if c == "'":
                    break
                val += c
                j += 1
            out[key] = val
            pos = j + 1
        return out

    kw_items = [x for x in (parse_kv(c) for c in chunks) if x]
    for i, it in enumerate(kw_items):
        title = it.get("SONGNAME") or it.get("NAME") or ""
        raw_dur = it.get("DURATION") or ""
        dur = 0.0
        if raw_dur:
            try:
                dur = float(raw_dur)
            except ValueError:
                parts = raw_dur.split(":")
                if len(parts) == 2:
                    dur = int(parts[0]) * 60 + int(parts[1])
        path = (it.get("web_albumpic_short") or "").strip("/")
        cover = ("https://img2.kuwo.cn/star/albumcover/" + path) if path else None
        cands.append(dict(platform="kuwo", rank=i, title=title,
                          artists=split_artists(it.get("ARTIST", "")),
                          album=(it.get("ALBUM") or "").strip(), duration=dur, cover=cover))
    return cands


def match(word: str, field: str) -> float:
    if not field:
        return 0.0
    if field == word:
        return 100.0
    if field.startswith(word):
        return 60.0
    if word in field:
        return 40.0
    return 0.0


def score(c: dict, keyword: str) -> float:
    words = keyword.split()
    title = c["title"].upper()
    artist = "/".join(c["artists"]).upper()
    album = c["album"].upper()
    album_active = len(words) > 1 and album and album != title
    bt = ba = bal = 0.0
    for w in words:
        up = w.upper()
        bt = max(bt, match(up, title))
        ba = max(ba, match(up, artist))
        if album_active:
            bal = max(bal, 100.0 if album == up else (40.0 if up in album else 0.0))
    if any(m.upper() in title for m in REMIX):
        bt *= 0.8
    s = bt * 0.5 + ba * 0.3 + bal * 0.2
    bonus = [10.0, 6.0, 3.0, 1.0]
    if c["rank"] < 4:
        s += bonus[c["rank"]]
    return s


REJECTED_COVER_MARKERS = ["singerimg", "softhead", "imgessl", "/starheads/", "starheads"]


def accepted_cover(raw) -> bool:
    """与产品同一封面闸：CoverMatch.acceptableRemoteURL（http/https + host + 拒收歌手头像/旧图床）。"""
    if not raw:
        return False
    text = raw.strip()
    if not text or any(ch.isspace() for ch in text):
        return False
    low = text.lower()
    if not (low.startswith("http://") or low.startswith("https://")):
        return False
    rest = low.split("://", 1)[1]
    host = rest.split("/", 1)[0]
    if not host:
        return False
    return not any(marker in low for marker in REJECTED_COVER_MARKERS)


def completeness(c: dict) -> int:
    sc = 0
    if accepted_cover(c["cover"]):
        sc += 4
    if c["album"].strip():
        sc += 2
    if c["duration"] and c["duration"] > 0:
        sc += 1
    if any(a.strip() for a in c["artists"]):
        sc += 1
    return sc


def main() -> int:
    cands = load_candidates()
    keyword = "晴天"
    order_platform = {"qq": 0, "netease": 1, "kuwo": 2, "kugou": 3}
    for c in cands:
        c["score"] = score(c, keyword)
        c["key"] = (fold(c["title"]), "&".join(sorted(fold(a) for a in c["artists"])),
                    classify(c["title"]))
    order = sorted(range(len(cands)),
                   key=lambda i: (-cands[i]["score"], order_platform[cands[i]["platform"]],
                                  cands[i]["rank"]))
    groups = []
    index = {}
    for i in order:
        c = cands[i]
        if c["key"] in index:
            groups[index[c["key"]]].append(c)
        else:
            index[c["key"]] = len(groups)
            groups.append([c])

    diffs = []
    for g in groups:
        old = g[0]
        best = max(range(len(g)), key=lambda k: (completeness(g[k]), -k))
        new = g[best]
        if (old["platform"], old["rank"]) != (new["platform"], new["rank"]):
            diffs.append({
                "title": old["title"], "artists": old["artists"],
                "old": {"platform": old["platform"], "rank": old["rank"],
                        "completeness": completeness(old), "album": old["album"],
                        "duration": old["duration"],
                        "cover": accepted_cover(old["cover"]),
                        "raw_cover": bool(old["cover"])},
                "new": {"platform": new["platform"], "rank": new["rank"],
                        "completeness": completeness(new), "album": new["album"],
                        "duration": new["duration"],
                        "cover": accepted_cover(new["cover"]),
                        "raw_cover": bool(new["cover"])},
                "members": [{"platform": m["platform"], "rank": m["rank"],
                             "score": round(m["score"], 2), "completeness": completeness(m),
                             "album": m["album"], "duration": m["duration"],
                             "cover": accepted_cover(m["cover"]),
                             "raw_cover": bool(m["cover"])} for m in g],
            })
    out = {"query": keyword, "source": str(SRC),
           "candidates": len(cands), "groups": len(groups), "diffs": diffs}
    (EV / f"{OUT_PREFIX}.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")

    label = "仓库录制夹具 2026-12-13" if SRC == FIX else "实时录制（四平台各 1 次顺序请求）"
    lines = [
        f"# T95 代表行对比（{label}，查询「晴天」）",
        "",
        f"数据：四平台真实搜索响应（QQ/网易/酷我/酷狗 各 20 行，共 80 行）：{SRC.relative_to(ROOT).as_posix()}",
        "规则：旧=组内保留排序最高（同分 QQ 优先）；新=组内保留信息最完整（可用封面 4/专辑 2/时长 1/歌手 1，同分保持排序在前）。",
        "封面闸与产品同一规则（CoverMatch.acceptableRemoteURL）：http/https + host，拒收 singerimg/softhead 等歌手头像地址。",
        "",
        f"候选 {out['candidates']} 行 → 去重后 {out['groups']} 组；新旧代表不同 {len(diffs)} 组：",
        "",
    ]
    for d in diffs:
        lines.append(f"- **{d['title']} / {'、'.join(d['artists'])}**")
        lines.append(f"  - 旧代表：{d['old']['platform']} 排名 {d['old']['rank']}，完整度 {d['old']['completeness']}"
                     f"（可用封面={d['old']['cover']} 原始URL={d['old']['raw_cover']} 专辑='{d['old']['album']}' 时长={d['old']['duration']}）")
        lines.append(f"  - 新代表：{d['new']['platform']} 排名 {d['new']['rank']}，完整度 {d['new']['completeness']}"
                     f"（可用封面={d['new']['cover']} 原始URL={d['new']['raw_cover']} 专辑='{d['new']['album']}' 时长={d['new']['duration']}）")
        for m in d["members"]:
            lines.append(f"    - 成员 {m['platform']} 排名 {m['rank']} 得分 {m['score']} 完整度 {m['completeness']}"
                         f" 可用封面={m['cover']} 原始URL={m['raw_cover']} 专辑='{m['album']}' 时长={m['duration']}")
    lines.append("")
    (EV / f"{OUT_PREFIX}.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("diffs", len(diffs), "->", EV / f"{OUT_PREFIX}.md")
    for d in diffs:
        print(" ", d["title"], d["artists"], d["old"], "->", d["new"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

