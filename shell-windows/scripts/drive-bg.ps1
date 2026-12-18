# drive-bg.ps1 -Work <dir> [-Exe <dir holding ferbrowser.exe>] -Url <url> -Steps "click:x,y;char:ferra lang;key:13;wait:8000;dump:name"
# -Exe defaults to %LOCALAPPDATA%\FerBrowser. -Work (required, may contain spaces, may differ from -Exe) gets cur.bmp, <name>.png, run.log, run.err.
# Hidden: --bg window (no focus), PostMessage only, no real mouse/keyboard.
param([Parameter(Mandatory=$true)][string]$Work,[string]$Exe="$env:LOCALAPPDATA\FerBrowser",[string]$Url,[string]$Steps,[int]$Boot=20000)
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
$p = Start-Process -FilePath "$Exe\ferbrowser.exe" -ArgumentList "--bg `"--dump=$Work\cur.bmp`" $Url" -WorkingDirectory $Exe -WindowStyle Hidden -RedirectStandardOutput "$Work\run.log" -RedirectStandardError "$Work\run.err" -PassThru
try {
  $h=[IntPtr]::Zero; $sw=[Diagnostics.Stopwatch]::StartNew()
  while($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 10000){Start-Sleep -Milliseconds 50;$h=[D8]::FindFor([uint32]$p.Id)}
  if($h -eq [IntPtr]::Zero){"NO WINDOW";return}
  Start-Sleep -Milliseconds $Boot
  foreach($s in $Steps.Split(";")){
    $k,$v = $s.Split(":",2)
    if($k -eq "click"){ $x,$y=$v.Split(","); $l=[IntPtr](([int]$y -shl 16) -bor [int]$x)
      [void][D8]::PostMessageW($h,0x200,[IntPtr]::Zero,$l); [void][D8]::PostMessageW($h,0x201,[IntPtr]1,$l); Start-Sleep -Milliseconds 80; [void][D8]::PostMessageW($h,0x202,[IntPtr]::Zero,$l) }
    elseif($k -eq "char"){ foreach($c in $v.ToCharArray()){ [void][D8]::PostMessageW($h,0x102,[IntPtr][int]$c,[IntPtr]1); Start-Sleep -Milliseconds 20 } }
    elseif($k -eq "key"){ [void][D8]::PostMessageW($h,0x100,[IntPtr][int]$v,[IntPtr]1); [void][D8]::PostMessageW($h,0x101,[IntPtr][int]$v,[IntPtr]1) }
    elseif($k -eq "wait"){ Start-Sleep -Milliseconds ([int]$v) }
    elseif($k -eq "dump"){ Start-Sleep -Milliseconds 1500
      $b=[System.Drawing.Image]::FromFile("$Work\cur.bmp"); $b.Save("$Work\$v.png",[System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); "dumped $v title=[$([D8]::Title($h))]" }
  }
  Get-Content "$Work\run.log" | Select-String "navigate|nav " | ForEach-Object { $_.Line }
} finally { try{$p.Kill()}catch{} }
