# drive-bg.ps1 -Work <dir> [-Exe <dir holding ferbrowser.exe>] -Url <url> -Steps "click:x,y;char:ferra lang;key:13;wait:8000;dump:name"
# -Exe defaults to %LOCALAPPDATA%\FerBrowser. -Work (required, may contain spaces, may differ from -Exe) gets cur.bmp, <name>.png, run.log, run.err.
# Hidden: --bg window (no focus), PostMessage only, no real mouse/keyboard.
# -Lad <dir>: child gets LOCALAPPDATA=<dir> (isolated profile; create <dir>\FerBrowser first, Dot 0 does not).
# Steps: click:x,y | char:text | key:vk | sys:vk (Alt+vk, WM_SYSKEYDOWN) | wheel:delta | wait:ms | dump:name | procs | close (last).
# Prints: "sent <mark> at=<ms>", "dumped <name> title=[..] tabs=<n> active=<i> navs=<nav-start count>", "lat <mark> ms=<n>|none" (send -> next "mark input-frame" in run.log), "procs n=<count>", "closed exit=<bool> ms=<n>".
param([Parameter(Mandatory=$true)][string]$Work,[string]$Exe="$env:LOCALAPPDATA\FerBrowser",[string]$Url,[string]$Steps,[int]$Boot=20000,[string]$Lad="")
if(-not (Test-Path "$Exe\ferbrowser.exe")){throw "no ferbrowser.exe in $Exe"}
[void](New-Item -ItemType Directory -Force $Work)
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public class D8 {
  [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  public static IntPtr FindFor(uint pid) { IntPtr f = IntPtr.Zero;
    EnumWindows((h,l)=>{ uint p; GetWindowThreadProcessId(h,out p); if(p==pid){var sb=new StringBuilder(256);GetClassNameW(h,sb,256); if(sb.ToString()=="FerBrowserWindowClass"){f=h;return false;}} return true;}, IntPtr.Zero); return f; }
  public static string Title(IntPtr h){var sb=new StringBuilder(512);GetWindowTextW(h,sb,512);return sb.ToString();}
}
"@
Remove-Item "$Work\cur.bmp","$Work\run.log" -ErrorAction SilentlyContinue
# one string: Start-Process does not quote array items, and --dump=<path> may contain spaces
function Get-Ms { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
$sent = New-Object System.Collections.ArrayList
function Send-Mark([string]$v) { $t = Get-Ms; [void]$sent.Add([pscustomobject]@{ v = $v; t = $t }); "sent $v at=$t" }
if ($Lad) { [void](New-Item -ItemType Directory -Force $Lad); $oldLad = $env:LOCALAPPDATA; $env:LOCALAPPDATA = $Lad }
$p = Start-Process -FilePath "$Exe\ferbrowser.exe" -ArgumentList "--bg `"--dump=$Work\cur.bmp`" $Url" -WorkingDirectory $Exe -WindowStyle Hidden -RedirectStandardOutput "$Work\run.log" -RedirectStandardError "$Work\run.err" -PassThru
# child copied the environment; give the session its LOCALAPPDATA back
if ($Lad) { $env:LOCALAPPDATA = $oldLad }
try {
  $h=[IntPtr]::Zero; $sw=[Diagnostics.Stopwatch]::StartNew()
  while($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 10000){Start-Sleep -Milliseconds 50;$h=[D8]::FindFor([uint32]$p.Id)}
  if($h -eq [IntPtr]::Zero){"NO WINDOW";return}
  Start-Sleep -Milliseconds $Boot
  foreach($s in $Steps.Split(";")){
    $k,$v = $s.Split(":",2)
    if($k -eq "click"){ $x,$y=$v.Split(","); $l=[IntPtr](([int]$y -shl 16) -bor [int]$x)
      [void][D8]::PostMessageW($h,0x200,[IntPtr]::Zero,$l); Send-Mark "down:$v"; [void][D8]::PostMessageW($h,0x201,[IntPtr]1,$l); Start-Sleep -Milliseconds 80; Send-Mark "up:$v"; [void][D8]::PostMessageW($h,0x202,[IntPtr]::Zero,$l) }
    elseif($k -eq "char"){ Send-Mark "char:$v"; foreach($c in $v.ToCharArray()){ [void][D8]::PostMessageW($h,0x102,[IntPtr][int]$c,[IntPtr]1); Start-Sleep -Milliseconds 20 } }
    elseif($k -eq "key"){ Send-Mark "key:$v"; [void][D8]::PostMessageW($h,0x100,[IntPtr][int]$v,[IntPtr]1); [void][D8]::PostMessageW($h,0x101,[IntPtr][int]$v,[IntPtr]1) }
    elseif($k -eq "sys"){ Send-Mark "sys:$v"; [void][D8]::PostMessageW($h,0x104,[IntPtr][int]$v,[IntPtr]0x20000001); [void][D8]::PostMessageW($h,0x105,[IntPtr][int]$v,[IntPtr]0xE0000001) }
    elseif($k -eq "wheel"){ Send-Mark "wheel:$v"; [void][D8]::PostMessageW($h,0x20A,[IntPtr]([int64]((([int]$v) -band 0xFFFF) * 65536)),[IntPtr]0x00200020) }
    elseif($k -eq "close"){ $t = Get-Ms; [void][D8]::PostMessageW($h,0x10,[IntPtr]::Zero,[IntPtr]::Zero); "closed exit=$($p.WaitForExit(5000)) ms=$((Get-Ms) - $t)" }
    elseif($k -eq "procs"){ "procs n=$(@(Get-Process ferbrowser -ErrorAction SilentlyContinue).Count)" }
    elseif($k -eq "wait"){ Start-Sleep -Milliseconds ([int]$v) }
    elseif($k -eq "dump"){ Start-Sleep -Milliseconds 1500
      $b=[System.Drawing.Image]::FromFile("$Work\cur.bmp"); $b.Save("$Work\$v.png",[System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
      # tabs/active: last input-frame mark (needs a click/key first); navs: nav-start count so far (+1 after a step = that step reloaded)
      $log = @(Get-Content "$Work\run.log"); $tf = $log | Select-String 'mark input-frame .* tabs=(\d+) active=(\d+)' | Select-Object -Last 1
      $ta = if ($tf) { "tabs=$($tf.Matches[0].Groups[1].Value) active=$($tf.Matches[0].Groups[2].Value)" } else { "tabs=? active=?" }
      "dumped $v title=[$([D8]::Title($h))] $ta navs=$(@($log | Select-String 'mark nav-start').Count)" }
  }
  $fr = @(Get-Content "$Work\run.log" | Select-String '^ferbrowser: mark input-frame at=(\d+)' | ForEach-Object { [int64]$_.Matches[0].Groups[1].Value })
  foreach ($s in $sent) {
    $f = $fr | Where-Object { $_ -ge $s.t } | Select-Object -First 1
    if ($f) { "lat $($s.v) ms=$($f - $s.t)" } else { "lat $($s.v) none" }
  }
  Get-Content "$Work\run.log" | Select-String "navigate|nav " | ForEach-Object { $_.Line }
} finally { try{$p.Kill()}catch{} }
