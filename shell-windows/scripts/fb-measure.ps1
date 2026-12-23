# fb-measure.ps1 -Dir <dir holding ferbrowser.exe + cacert.pem> -Url <url> [-Runs 5] [-Seconds 25] [-NavDelay 2000] [-Extra "--bg --scale=100"] [-Work <dir>]
# Baseline measurement (PLAN Đợt 0, task 0.4). Per run it starts ferbrowser hidden (--bg: off-screen, no focus, state.txt untouched),
# probes the UI thread with WM_NULL, posts 12 mouse wheels after first-paint, then reads the `mark` lines from stdout (R4):
#   ferbrowser: mark <name> at=<unix ms> nav=<n> <extra>
# T0 = first nav-start whose url= starts with -Url; NV = its nav number.
#   fp / fcp / load = mark(nav N) - T0
#   stall_sum / stall_max = sum / max of `mark stall ms=` of the app thread (no [r..] tag) with at in [T0-100, load+2000]
#   probe_max = longest WM_NULL round trip on the window thread
# Prints one `RUN` line per run and one `SUMMARY` line. A run missing a mark prints NA and is counted in `missing=`.
param(
  [string]$Dir, [string]$Url, [int]$Seconds = 25, [int]$Runs = 5, [int]$NavDelay = 2000,
  [string]$Extra = "--bg --scale=100", [string]$Work = (Join-Path $env:TEMP "fb-measure")
)
if (-not $Dir -or -not $Url) { throw "usage: fb-measure.ps1 -Dir <dir with ferbrowser.exe> -Url <url> [-Runs 5]" }
$exe = Join-Path $Dir "ferbrowser.exe"
if (-not (Test-Path $exe)) { throw "no ferbrowser.exe in $Dir" }
[void](New-Item -ItemType Directory -Force $Work)
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public class FBM {
  [DllImport("user32.dll")] public static extern bool IsHungAppWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint t, out IntPtr r);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  public static IntPtr FindFor(uint pid) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid) { var sb = new StringBuilder(256); GetClassName(h, sb, 256); if (sb.ToString() == "FerBrowserWindowClass") { found = h; return false; } } return true; }, IntPtr.Zero);
    return found;
  }
}
"@

function Get-Median($a) {
  $v = @($a | Where-Object { $_ -ne $null } | Sort-Object)
  if ($v.Count -eq 0) { return "NA" }
  if ($v.Count % 2 -eq 1) { return $v[[int](($v.Count - 1) / 2)] }
  return [int](($v[$v.Count / 2 - 1] + $v[$v.Count / 2]) / 2)
}
function Get-Marks($log) {
  $m = @()
  if (-not (Test-Path $log)) { return $m }
  foreach ($line in (Get-Content $log -ErrorAction SilentlyContinue)) {
    if ($line -match '^ferbrowser(\[r\d+\])?: mark (\S+) at=(\d+) nav=(\d+)(.*)$') {
      $m += [pscustomobject]@{ r = $Matches[1]; name = $Matches[2]; at = [int64]$Matches[3]; nav = [int]$Matches[4]; rest = $Matches[5] }
    }
  }
  return $m
}

$res = @()
for ($run = 1; $run -le $Runs; $run++) {
  $log = Join-Path $Work "run$run.log"; $err = Join-Path $Work "run$run.err"
  Remove-Item $log, $err -ErrorAction SilentlyContinue
  $argStr = "$Extra --nav-delay=$NavDelay $Url"
  $p = Start-Process -FilePath $exe -ArgumentList $argStr -WorkingDirectory $Dir -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError $err -PassThru
  try {
    $h = [IntPtr]::Zero; $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 10000) { Start-Sleep -Milliseconds 20; $h = [FBM]::FindFor([uint32]$p.Id) }
    if ($h -eq [IntPtr]::Zero) { Write-Output "RUN $run NO WINDOW"; $res += [pscustomobject]@{ fp = $null; fcp = $null; load = $null; ss = $null; sm = $null; pm = $null }; continue }
    $winAt = $sw.ElapsedMilliseconds
    $maxLat = 0; $resized = $false; $scrolled = 0; $fpSeen = $false; $loadSeen = $false; $scrollStart = 0; $loadAt = 0
    while ($sw.ElapsedMilliseconds -lt ($Seconds * 1000)) {
      $r = [IntPtr]::Zero; $t0 = $sw.ElapsedMilliseconds
      [void][FBM]::SendMessageTimeout($h, 0, [IntPtr]::Zero, [IntPtr]::Zero, 2, 3000, [ref]$r)
      $lat = $sw.ElapsedMilliseconds - $t0
      if ($lat -gt $maxLat) { $maxLat = $lat }
      if (-not $resized -and $sw.ElapsedMilliseconds -gt ($winAt + 300)) { $resized = $true; [void][FBM]::SetWindowPos($h, [IntPtr]::Zero, 20, 20, 1000, 700, 0x14) }
      $txt = if (Test-Path $log) { Get-Content $log -Raw -ErrorAction SilentlyContinue } else { "" }
      if ($txt) {
        if (-not $fpSeen -and $txt -match "mark first-paint") { $fpSeen = $true; $scrollStart = $sw.ElapsedMilliseconds + 1500 }
        if (-not $loadSeen -and $txt -match "mark load ") { $loadSeen = $true; $loadAt = $sw.ElapsedMilliseconds }
      }
      if ($fpSeen -and $scrolled -lt 12 -and $sw.ElapsedMilliseconds -gt ($scrollStart + $scrolled * 350)) {
        [void][FBM]::PostMessage($h, 0x20A, [IntPtr]::new([int64]0xFF880000), [IntPtr]::new(0x00200020)); $scrolled++
      }
      # wait >2.5 s after load so the stall mark (emitted when the app loop resumes) and the +2 s window are in the log
      if ($loadSeen -and $scrolled -ge 12 -and $sw.ElapsedMilliseconds -gt ($scrollStart + 12 * 350 + 1500) -and $sw.ElapsedMilliseconds -gt ($loadAt + 2500)) { break }
      Start-Sleep -Milliseconds 30
    }
  } finally { try { $p.Kill() } catch {} }
  Start-Sleep -Milliseconds 200
  $marks = Get-Marks $log
  $start = $marks | Where-Object { $_.name -eq "nav-start" -and $_.rest -match ("url=" + [regex]::Escape($Url)) } | Select-Object -First 1
  if (-not $start) { $start = $marks | Where-Object { $_.name -eq "nav-start" } | Select-Object -First 1 }
  $row = [pscustomobject]@{ fp = $null; fcp = $null; load = $null; ss = $null; sm = $null; pm = $maxLat }
  if ($start) {
    $T0 = $start.at; $NV = $start.nav
    $mk = { param($mname) $x = $marks | Where-Object { $_.name -eq $mname -and $_.nav -eq $NV -and -not $_.r } | Select-Object -First 1; if ($x) { [int]($x.at - $T0) } else { $null } }
    $row.fp = & $mk "first-paint"; $row.fcp = & $mk "first-contentful-paint"; $row.load = & $mk "load"
    $hi = $T0 + 2000; if ($row.load -ne $null) { $hi = $T0 + $row.load + 2000 }
    $ms = @($marks | Where-Object { $_.name -eq "stall" -and -not $_.r -and $_.at -ge ($T0 - 100) -and $_.at -le $hi } | ForEach-Object { if ($_.rest -match 'ms=(\d+)') { [int]$Matches[1] } })
    $row.ss = ($ms | Measure-Object -Sum).Sum; if ($row.ss -eq $null) { $row.ss = 0 }
    $row.sm = ($ms | Measure-Object -Maximum).Maximum; if ($row.sm -eq $null) { $row.sm = 0 }
  }
  $res += $row
  $f = { param($v) if ($v -eq $null) { "NA" } else { "$v" } }
  Write-Output ("RUN $run fp=$(& $f $row.fp) fcp=$(& $f $row.fcp) load=$(& $f $row.load) stall_sum=$(& $f $row.ss) stall_max=$(& $f $row.sm) probe_max=$(& $f $row.pm)")
}
$missing = @($res | Where-Object { $_.fp -eq $null -or $_.fcp -eq $null -or $_.load -eq $null }).Count
$fps = @($res | ForEach-Object { $_.fp } | Where-Object { $_ -ne $null } | Sort-Object)
$fpMin = if ($fps.Count) { $fps[0] } else { "NA" }; $fpMax = if ($fps.Count) { $fps[-1] } else { "NA" }
$lds = @($res | ForEach-Object { $_.load } | Where-Object { $_ -ne $null } | Sort-Object)
$ldMin = if ($lds.Count) { $lds[0] } else { "NA" }; $ldMax = if ($lds.Count) { $lds[-1] } else { "NA" }
$smax = ($res | ForEach-Object { $_.sm } | Measure-Object -Maximum).Maximum
$pmax = ($res | ForEach-Object { $_.pm } | Measure-Object -Maximum).Maximum
Write-Output ("SUMMARY url=$Url n=$Runs missing=$missing fp_med=$(Get-Median ($res | % { $_.fp })) fp_min=$fpMin fp_max=$fpMax fcp_med=$(Get-Median ($res | % { $_.fcp })) load_med=$(Get-Median ($res | % { $_.load })) load_min=$ldMin load_max=$ldMax stall_sum_med=$(Get-Median ($res | % { $_.ss })) stall_max=$smax probe_max=$pmax")
