# J0 bench runner. Usage: run.ps1 [-Exe <jsrun.exe>] [-Only name,name] [-Prof] [-Bc] [-TimeoutSec 180] [-Out results.txt]
# Runs every microbench.js test in its own jsrun process (isolated, killable), hidden window,
# no focus. Collects the `name N ns` rows into -Out (default tests/js-bench/results.txt).
# Run under the shared build lock (ferra-lang/.ferra-build.lock): one heavy process at a time.
param([string]$Exe = "$PSScriptRoot\runner\target\jsrun.exe", [string[]]$Only = @(), [switch]$Prof, [switch]$Bc,
      [int]$TimeoutSec = 180, [string]$Out = "$PSScriptRoot\results.txt")
$mb = Join-Path $PSScriptRoot "microbench.js"
$src = Get-Content $mb -Raw
$m = [regex]::Match($src, "var test_list = \[(.*?)\];", "Singleline")
$names = @($m.Groups[1].Value -split "[,\s]+" | Where-Object { $_ -ne "" }) + @("bigint32_arith", "bigint64_arith", "bigint256_arith", "sort_bench")
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if ($Only.Count -gt 0) { $names = $names | Where-Object { $Only -contains $_ } }
$rows = @()
foreach ($n in $names) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $Exe
  $psi.Arguments = "run `"$mb`" $n" + $(if ($Prof) { " --prof" } else { "" }) + $(if ($Bc) { " --bc" } else { "" })
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $p = [System.Diagnostics.Process]::Start($psi)
  $so = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
  $t0 = Get-Date
  if (-not $p.WaitForExit($TimeoutSec * 1000)) { try { $p.Kill() } catch {}; $rows += "$n TIMEOUT>${TimeoutSec}s"; Write-Output "$n TIMEOUT"; continue }
  $o = $so.Result
  $hit = $o -split "`r?`n" | Where-Object { $_ -match "^\s*$n\s+\d" } | Select-Object -First 1
  if ($hit) { $rows += ($hit.Trim() -replace "\s+", " "); Write-Output $rows[-1] }
  else { $rows += "$n FAIL " + (($o -split "`r?`n" | Where-Object { $_ -match "jsrun|rror" } | Select-Object -First 1)); Write-Output $rows[-1] }
  if ($Prof) { $o -split "`r?`n" | Where-Object { $_ -match "ferbrowser: jsprof" } | ForEach-Object { Write-Output $_ } }
}
$rows | Set-Content -Path $Out -Encoding utf8
