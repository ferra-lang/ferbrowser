# J6d: fixed-N core bench, ms wall, median of -Rounds runs, modes interleaved. Usage: corebench.ps1 -Modes "j6c=<exe>|--bc,bc=<exe>|--bc,tree=<exe>" -Bench name:N,name:N [-Rounds 3]
param([string]$Modes, [string[]]$Bench, [int]$Rounds = 3)
$core = Join-Path $PSScriptRoot "core.js"
$ml = @(); foreach ($m in ($Modes -split ",")) { $l, $r = $m -split "=", 2; $e, $f = $r -split "\|", 2; $ml += [pscustomobject]@{ L = $l; E = $e; F = $f } }
$Bench = @($Bench | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$res = @{}
foreach ($r in 1..$Rounds) { foreach ($b in $Bench) { $nm, $n = $b -split ":"; foreach ($m in $ml) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $m.E; $psi.Arguments = "run `"$core`" $nm $n" + $(if ($m.F) { " " + $m.F } else { "" })
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $t0 = Get-Date; $p = [System.Diagnostics.Process]::Start($psi)
  $so = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
  if (-not $p.WaitForExit(300000)) { try { $p.Kill() } catch {}; continue }
  $ms = ((Get-Date) - $t0).TotalMilliseconds
  $hit = ($so.Result -split "`r?`n" | Where-Object { $_ -match "ms=(\d+)" } | Select-Object -First 1)
  if ($hit -match "ms=(\d+)") { $ms = [double]$Matches[1] }
  $k = "$b|$($m.L)"; if (-not $res.ContainsKey($k)) { $res[$k] = @() }; $res[$k] += $ms
} } }
function Med($a) { $s = @($a | Sort-Object); if ($s.Count -eq 0) { return "NA" }; return $s[[int][math]::Floor($s.Count / 2)] }
Write-Output ("bench " + (($ml | ForEach-Object { $_.L }) -join " "))
foreach ($b in $Bench) { $row = $b; foreach ($m in $ml) { $row += " " + (Med $res["$b|$($m.L)"]) + "(" + (($res["$b|$($m.L)"] | ForEach-Object { [int]$_ }) -join "/") + ")" }; Write-Output $row }
