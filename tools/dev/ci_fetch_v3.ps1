param(
    [Parameter(Mandatory = $true)][string]$Sha,
    [Parameter(Mandatory = $true)][string]$Round,
    [switch]$Wait,
    [int]$TimeoutMinutes = 60
)
$ErrorActionPreference = "Stop"
$repo = "thewonderfulkey/JZ-private-music-"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$evidence = Join-Path $root "evidence\$Round"
$ciDir = Join-Path $evidence "ci"
New-Item -ItemType Directory -Force -Path $ciDir | Out-Null

$payload = "protocol=https`nhost=github.com`n`n"
$token = ($payload | git credential fill 2>$null | Where-Object { $_ -like "password=*" }) -replace "^password=", ""
if (-not $token) { throw "拿不到 GitHub token（git credential fill 为空）" }

function Get-Json([string]$path) {
    $raw = curl.exe -s -H "Authorization: Bearer $token" -H "Accept: application/vnd.github+json" "https://api.github.com$path"
    if (-not $raw) { throw "空响应：$path" }
    return ($raw | ConvertFrom-Json)
}

function Find-Run {
    $runs = (Get-Json "/repos/$repo/actions/runs?per_page=40").workflow_runs
    $match = $runs | Where-Object { $_.head_sha -like "$Sha*" } | Sort-Object created_at -Descending
    if (-not $match) { return $null }
    return @($match)[0]
}

$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$run = Find-Run
while (-not $run) {
    if ((Get-Date) -gt $deadline) { throw "找不到 sha=$Sha 的 workflow run" }
    Start-Sleep -Seconds 15
    $run = Find-Run
}

Write-Output "run id=$($run.id) status=$($run.status) conclusion=$($run.conclusion) sha=$($run.head_sha.Substring(0,7))"
if ($Wait) {
    while ($run.status -ne "completed") {
        if ((Get-Date) -gt $deadline) { throw "CI 超时未完成：status=$($run.status)" }
        Start-Sleep -Seconds 20
        $run = (Get-Json "/repos/$repo/actions/runs/$($run.id)")
        Write-Output ("  … " + $run.status)
    }
}

$run | ConvertTo-Json -Depth 6 | Set-Content -Encoding utf8 (Join-Path $ciDir "run.json")
$jobs = Get-Json "/repos/$repo/actions/runs/$($run.id)/jobs?per_page=50"
$jobs | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 (Join-Path $ciDir "jobs.json")
foreach ($job in $jobs.jobs) {
    Write-Output ("  · {0}: {1}/{2}" -f $job.name, $job.status, $job.conclusion)
}

$ok = ($run.conclusion -eq "success") -and (@($jobs.jobs | Where-Object { $_.conclusion -ne "success" }).Count -eq 0)
Write-Output "four-jobs-success=$ok"

if ($run.status -eq "completed") {
    $artifacts = (Get-Json "/repos/$repo/actions/runs/$($run.id)/artifacts?per_page=100").artifacts
    foreach ($artifact in $artifacts) {
        $name = $artifact.name
        if ($name -match "simulator") {
            $target = Join-Path $evidence "simulator"
        } elseif ($name -match "ios-ipa") {
            $target = Join-Path $evidence "ipa"
        } elseif ($name -in @("v3-ipa-build-log", "v3-logic-log")) {
            $target = Join-Path $evidence ("logs/" + $name)
        } else {
            continue
        }
        $zip = Join-Path $ciDir ($name + ".zip")
        Write-Output "下载 artifact：$name"
        curl.exe -s -L -H "Authorization: Bearer $token" -H "Accept: application/vnd.github+json" -o "$zip" "https://api.github.com/repos/$repo/actions/artifacts/$($artifact.id)/zip"
        if (-not (Test-Path $zip) -or (Get-Item $zip).Length -lt 100) {
            Write-Output "  （下载失败或为空：$name）"
            continue
        }
        if ($target -like "*logs*") {
            New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
            Expand-Archive -Path $zip -DestinationPath $target -Force
        } else {
            New-Item -ItemType Directory -Force -Path $target | Out-Null
            Expand-Archive -Path $zip -DestinationPath $target -Force
        }
    }
}

if ($ok) { exit 0 } else { exit 1 }
