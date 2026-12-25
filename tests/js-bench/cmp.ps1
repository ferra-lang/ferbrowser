# J6b: interleaved A/B/C bench. Usage: cmp.ps1 -Modes "j2=<jsrun2.exe>,tree=<jsrun.exe>,bc=<jsrun.exe>:--bc" -Only a,b -Rounds 3 [-Out file]
# Each round runs every bench once per mode (j2, tree, bc in turn), so machine-load drift hits all modes alike.
# Prints `name mode ns` per run and a median table at the end. Hidden window, no focus. Run under the shared build lock.
param([string]$Modes, [string[]]$Only = @(), [int]$Rounds = 3, [int]$TimeoutSec = 120, [string]$Out = "")
$mb = Join-Path $PSScriptRoot "microbench.js"
$ml = @(); foreach ($m in ($Modes -split ",")) { $l, $r = $m -split "=", 2; $e, $f = $r -split "\|", 2; $ml += [pscustomobject]@{ L = $l; E = $e; F = $f } }
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$res = @{}
function Run1($mode, $n) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $mode.E; $psi.Arguments = "run `"$mb`" $n" + $(if ($mode.F) { " " + $mode.F } else { "" })
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $p = [System.Diagnostics.Process]::Start($psi)
  $so = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
  if (-not $p.WaitForExit($TimeoutSec * 1000)) { try { $p.Kill() } catch {}; return $null }
  $hit = $so.Result -split "`r?`n" | Where-Object { $_ -match "^\s*$n\s+\d" } | Select-Object -First 1
  if ($hit) { return [double](($hit.Trim() -split "\s+")[2]) } else { return $null }
}
for ($r = 1; $r -le $Rounds; $r++) {
  foreach ($n in $Only) { foreach ($m in $ml) {
    $v = Run1 $m $n; $k = "$n|$($m.L)"
    if (-not $res.ContainsKey($k)) { $res[$k] = @() }
    if ($null -ne $v) { $res[$k] += $v }
    Write-Output "r$r $n $($m.L) $v"
  } }
}
function Med($a) { $s = @($a | Sort-Object); if ($s.Count -eq 0) { return $null }; if ($s.Count % 2) { return $s[($s.Count - 1) / 2] } else { return ($s[$s.Count / 2 - 1] + $s[$s.Count / 2]) / 2 } }
$lines = @("name " + (($ml | ForEach-Object { $_.L }) -join " "))
foreach ($n in $Only) { $row = $n; foreach ($m in $ml) { $row += " " + (Med $res["$n|$($m.L)"]) }; $lines += $row }
$lines | ForEach-Object { Write-Output $_ }
if ($Out) { $lines | Set-Content -Path $Out -Encoding utf8 }
