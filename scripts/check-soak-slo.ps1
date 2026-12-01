# PHPX soak-SLO checker (RC-track, NOT SLA).
# Validates a soak-long archive dir (phpx-soaklong-rss.csv +
# phpx-soaklong.out.metrics, as written by soak-long.sh/.ps1) against the
# formal soak SLOs in docs/operations/resilience.md.
# Usage: powershell -File scripts/check-soak-slo.ps1 -Dir data/bench/<archive>
#   [-MaxSlopeKBMin 10] [-MaxBandKB 2048]
# Exit 0 = all SLOs PASS, 1 = any FAIL, 2 = bad archive/usage.
param([string]$Dir="", [double]$MaxSlopeKBMin=10, [int]$MaxBandKB=2048)
$ErrorActionPreference = "Stop"
if ($Dir -eq "" -or -not (Test-Path $Dir -PathType Container)) { Write-Output "usage: check-soak-slo.ps1 -Dir <archive-dir>"; exit 2 }
$Csv = Join-Path $Dir "phpx-soaklong-rss.csv"
$Met = Join-Path $Dir "phpx-soaklong.out.metrics"
foreach ($f in @($Csv, $Met)) { if (-not (Test-Path $f)) { Write-Output "FAIL: missing $f"; exit 2 } }

function Get-Metric([string]$name) {
    $line = Get-Content $Met | Where-Object { $_ -match "^$([regex]::Escape($name))(\{| )" } | Select-Object -First 1
    if ($null -eq $line) { return $null }
    return [double](($line -split '\s+')[-1])
}
function Get-MetricAll([string]$name) {
    return @(Get-Content $Met | Where-Object { $_ -match "^$([regex]::Escape($name))(\{| )" } | ForEach-Object { [double](($_ -split '\s+')[-1]) })
}

# --- RSS series (tolerates locale thousands separators: "17,744") ---
$rows = Get-Content $Csv | Select-Object -Skip 1 | Where-Object { $_ -match '\S' } | ForEach-Object {
    $i = $_.IndexOf(',')
    if ($i -lt 0) { return $null }
    $ts = $_.Substring(0, $i); $num = ($_.Substring($i + 1) -replace '[,\s"]', '')
    try { [pscustomobject]@{ t = [datetime]$ts; rss = [int]$num } } catch { $null }
} | Where-Object { $_ -ne $null }
if ($rows.Count -lt 2) { Write-Output "FAIL: need >=2 RSS samples, got $($rows.Count)"; exit 2 }
$first = $rows[0]; $last = $rows[-1]
$vals = $rows | ForEach-Object { $_.rss }
$mins = ($last.t - $first.t).TotalMinutes
if ($mins -le 0) { $mins = ($rows.Count - 1) }  # fallback: ~1 sample/min
$slope = ($last.rss - $first.rss) / $mins
$band = ($vals | Measure-Object -Maximum -Minimum)
$bandKB = $band.Maximum - $band.Minimum

$fail = 0
function Check([string]$id, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output "PASS  $id : $detail" } else { Write-Output "FAIL  $id : $detail"; $script:fail++ }
}

# SLO-1 conservation
$c = Get-Metric "phpx_pool_completed_total"; $f = Get-Metric "phpx_pool_failed_total"
$t = Get-Metric "phpx_pool_timeouts_total"; $r = Get-Metric "phpx_pool_rejected_overload_total"
$cb = Get-Metric "phpx_pool_circuit_breaks_total"
Check "SLO-1a completed>0" ($c -ne $null -and $c -gt 0) "completed=$c"
Check "SLO-1b no failed/timeout/rejected/circuit" ($f -eq 0 -and $t -eq 0 -and $r -eq 0 -and $cb -eq 0) "failed=$f timeouts=$t rejected=$r circuit=$cb"

# SLO-2 clean restarts + drained end-state
$rc = Get-Metric "phpx_pool_recycled_total"; $rs = Get-Metric "phpx_pool_restarts_total"
$ac = Get-Metric "phpx_pool_active"; $wq = Get-Metric "phpx_pool_waiting"
Check "SLO-2a restarts all recycle-budget" ($rc -ne $null -and $rs -ne $null -and ($rs - $rc) -eq 0) "restarts=$rs recycled=$rc"
Check "SLO-2b drained at end" ($ac -eq 0 -and $wq -eq 0) "active=$ac waiting=$wq"
$healthy = Get-MetricAll "phpx_worker_healthy"
if ($healthy.Count -eq 0) { Write-Output "SKIP  SLO-2c worker_healthy series absent" }
else { $bad = @($healthy | Where-Object { $_ -ne 1 }).Count; Check "SLO-2c all workers healthy" ($bad -eq 0) "workers=$($healthy.Count) unhealthy=$bad" }

# SLO-3 RSS slope cap + SLO-4 RSS band cap
Check "SLO-3 slope<=+${MaxSlopeKBMin}KB/min" ($slope -le $MaxSlopeKBMin) ("slope={0:N2}KB/min over {1:N1}min ({2}->{3}KB)" -f $slope, $mins, $first.rss, $last.rss)
Check "SLO-4 band<=${MaxBandKB}KB" ($bandKB -le $MaxBandKB) ("band=${bandKB}KB over $($rows.Count) samples")

if ($fail -gt 0) { Write-Output "RESULT: FAIL ($fail)"; exit 1 }
Write-Output "RESULT: PASS (dir=$Dir)"
exit 0
