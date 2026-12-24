# fb-load.ps1 -Work <dir with run1.log..runN.log from fb-measure.ps1> [-Url <prefix>]
# Reads the raw shell logs (fb-measure.ps1 prints load=NA: the renderer's `mark load` line carries a
# `ferbrowser[rN]:` prefix, README tests/pages line 72). Per run: load = `mark load` (same nav as the first
# nav-start of -Url) minus that nav-start, plus the number of lines holding "Script step limit exceeded"
# and "script time limit exceeded" (PLAN J10 gate item 3). Prints RUN lines and one SUMMARY (median, min-max).
param([string]$Work = (Join-Path $env:TEMP "fb-measure"), [string]$Url = "")
function Get-Median($a) { $v = @($a | Sort-Object); if ($v.Count -eq 0) { return "NA" }; if ($v.Count % 2) { return $v[($v.Count - 1) / 2] }; return [int](($v[$v.Count / 2 - 1] + $v[$v.Count / 2]) / 2) }
$loads = @(); $steps = @(); $times = @(); $i = 0
foreach ($f in (Get-ChildItem $Work -Filter "run*.log" | Sort-Object Name)) {
  $i++; $t0 = $null; $nv = $null; $ld = $null; $st = 0; $tl = 0
  foreach ($line in (Get-Content $f.FullName)) {
    if ($null -eq $t0 -and $line -match '^ferbrowser: mark nav-start at=(\d+) nav=(\d+) url=(.*)$' -and $Matches[3].StartsWith($Url)) { $t0 = [int64]$Matches[1]; $nv = [int]$Matches[2]; continue }
    if ($null -ne $nv -and $null -eq $ld -and $line -match '^ferbrowser(\[r\d+\])?: mark load at=(\d+) nav=(\d+)' -and [int]$Matches[3] -eq $nv) { $ld = [int64]$Matches[2] - $t0 }
    if ($line -match 'Script step limit exceeded') { $st++ }
    if ($line -match '(?i)script time limit exceeded') { $tl++ }
  }
  $loads += $ld; $steps += $st; $times += $tl
  Write-Output ("RUN $i load_ms=" + $(if ($null -eq $ld) { "NA" } else { $ld }) + " step_limit_lines=$st time_limit_lines=$tl")
}
$l = @($loads | Where-Object { $null -ne $_ } | Sort-Object)
Write-Output ("SUMMARY n=$i load_med=$(Get-Median $l) load_min=$(if ($l.Count) { $l[0] } else { 'NA' }) load_max=$(if ($l.Count) { $l[-1] } else { 'NA' }) step_limit_lines_med=$(Get-Median $steps) time_limit_lines_med=$(Get-Median $times)")
