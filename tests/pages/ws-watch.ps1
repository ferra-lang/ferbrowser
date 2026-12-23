# ws-watch.ps1 -Exe <dir holding ferbrowser.exe> -Seconds <n> [-CapMB 2048]: sample total Working Set of that exe's processes every 1 s, kill them all above CapMB.
# Prints "t=<s> procs=<n> wsMB=<sum>" per second; "KILLED at t=<s>" on cap. Only touches processes whose Path = <Exe>\ferbrowser.exe.
param([Parameter(Mandatory=$true)][string]$Exe,[int]$Seconds=60,[int]$CapMB=2048)
$path=(Resolve-Path "$Exe\ferbrowser.exe").Path; $sw=[Diagnostics.Stopwatch]::StartNew()
for($i=0;$i -lt $Seconds;$i++){
  $ps=@(Get-Process ferbrowser -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $path })
  $mb=[int](($ps | Measure-Object WorkingSet64 -Sum).Sum/1MB)
  "t=$([int]$sw.Elapsed.TotalSeconds) procs=$($ps.Count) wsMB=$mb"
  if($mb -gt $CapMB){ $ps | Stop-Process -Force; "KILLED at t=$([int]$sw.Elapsed.TotalSeconds) wsMB=$mb"; break }
  Start-Sleep -Milliseconds ([Math]::Max(0, 1000*($i+1) - $sw.ElapsedMilliseconds))
}
