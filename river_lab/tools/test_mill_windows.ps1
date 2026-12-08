$ErrorActionPreference = 'Stop'
$build = (Resolve-Path Riverbend).Path
$profileDir = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Godot/app_userdata/River Playable Lab'
if (Test-Path $profileDir) {
  Move-Item $profileDir (Join-Path $env:RUNNER_TEMP ('prior-mill-profile-' + [guid]::NewGuid()))
}
if (Test-Path $profileDir) { throw 'Fresh profile setup failed' }
$env:RIVER_WINDOW_EVIDENCE = '1'
$exe = Join-Path $build 'Riverbend.exe'
$stdout = Join-Path $env:RUNNER_TEMP 'mill-game-stdout.txt'
$stderr = Join-Path $env:RUNNER_TEMP 'mill-game-stderr.txt'
$run = Start-Process -FilePath $exe -WorkingDirectory $build -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class RiverInput {
 [StructLayout(LayoutKind.Sequential)] public struct Point { public int X,Y; }
 [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h,ref Point point);
 [DllImport("user32.dll")] static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint flags,int dx,int dy,uint buttons,UIntPtr extra);
 public static void PlaceCursor(IntPtr h) {
   var point=new Point { X=310,Y=220 };
   if(!ClientToScreen(h,ref point) || !SetCursorPos(point.X,point.Y))
     throw new Exception("Could not position the desktop pointer inside the game");
 }
 public delegate bool EachWindow(IntPtr hwnd,IntPtr data);
 [DllImport("user32.dll")] static extern bool EnumWindows(EachWindow cb,IntPtr data);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,System.Text.StringBuilder text,int max);
 public static IntPtr GameWindow(int pid) {
   IntPtr found=IntPtr.Zero;
   EnumWindows((h,d)=>{uint owner;GetWindowThreadProcessId(h,out owner);
     if(owner==pid){var c=new System.Text.StringBuilder(256);GetClassName(h,c,256);
       Console.WriteLine("Game HWND "+h+" class="+c);
       if(c.ToString()=="Engine" || c.ToString().Contains("Godot")) found=h;}
     return true;},IntPtr.Zero);
   return found;
 }
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, UIntPtr w, IntPtr l);
 [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
}
'@
function Read-Log {
  $events = Join-Path $profileDir 'mill-window-events.txt'
  if (Test-Path $events) { return [string](Get-Content $events -Raw) }
  $log = Join-Path $profileDir 'logs/godot.log' 
  if (Test-Path $log) { return [string](Get-Content $log -Raw) }
  if (Test-Path $stdout) { return [string](Get-Content $stdout -Raw) }
  return ''

}
function Wait-Log([string]$pattern,[int]$count) {
  for ($i=0;$i -lt 720;$i++) {
    if ($run.HasExited) { throw 'Window exited' }
    if ([regex]::Matches((Read-Log),$pattern).Count -ge $count) { return }
    Start-Sleep -Milliseconds 250
  }
  throw "Missing window evidence $pattern x$count"
}
function Press([byte]$vk,[byte]$scan,[int]$ms) {
  [RiverInput]::PostMessage($gameWindow,0x100,[UIntPtr]$vk,[IntPtr](1 + ([int]$scan -shl 16))) | Out-Null
  Start-Sleep -Milliseconds $ms
  [RiverInput]::PostMessage($gameWindow,0x101,[UIntPtr]$vk,[IntPtr](-1073741823 + ([int]$scan -shl 16))) | Out-Null
}
function Restart-FromPanel {
  Press 27 1 80
  Start-Sleep -Milliseconds 400
  Press 9 15 80
  Press 13 28 80
}
try {
  $spawn='MILL_WALK_READY manual=true spawn=\(-9\.1, [0-9.]+, 5\.3\)'
  Wait-Log $spawn 1
  Wait-Log 'MILL_WINDOW_SETTLED' 1
  $run.Refresh()
  $gameWindow = [RiverInput]::GameWindow($run.Id)
  if ($gameWindow -eq [IntPtr]::Zero) { $gameWindow = $run.MainWindowHandle }
  if ($gameWindow -eq [IntPtr]::Zero) { throw 'No native game window' }
  [RiverInput]::SetForegroundWindow($gameWindow) | Out-Null
  Press 82 19 80
  Press 82 19 1100
  if ([regex]::Matches((Read-Log),$spawn).Count -ne 1) { throw 'R restarted the game' }
  Press 27 1 80
  Wait-Log 'PAUSE_OPEN' 1
  Start-Sleep -Milliseconds 1050
  Press 13 28 80
  Wait-Log 'PAUSE_CONTINUE' 1
  Restart-FromPanel
  Wait-Log $spawn 2
  Wait-Log 'MILL_WINDOW_SETTLED' 2
  [RiverInput]::keybd_event(87,17,0,[UIntPtr]::Zero)
  try {
    [RiverInput]::PostMessage($gameWindow,0x100,[UIntPtr]87,[IntPtr]0x110001) | Out-Null
    Wait-Log 'MILL_MANUAL_DEPART' 1
  } finally {
    [RiverInput]::keybd_event(87,17,2,[UIntPtr]::Zero)
    [RiverInput]::PostMessage($gameWindow,0x101,[UIntPtr]87,[IntPtr](-1072627711)) | Out-Null
  }
  # Captured Godot motion reads relative device input after the initial drag.
  [RiverInput]::PlaceCursor($gameWindow)
  Start-Sleep -Milliseconds 500
  [RiverInput]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
  try {
    for ($i=0; $i -lt 12; $i++) {
      [RiverInput]::mouse_event(1,18,0,0,[UIntPtr]::Zero)
      Start-Sleep -Milliseconds 160
    }
    Wait-Log 'PEAR_NATIVE_MOUSE_ORBIT' 1
  } finally {
    [RiverInput]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
  }
  Restart-FromPanel
  Wait-Log $spawn 3
  Wait-Log 'MILL_WINDOW_SETTLED' 3
  Press 27 1 80
  Wait-Log 'PAUSE_OPEN' 4
  Press 9 15 80
  Press 9 15 80
  Press 13 28 80
  if (!$run.WaitForExit(20000) -or $run.ExitCode -ne 0) { throw 'Quit game did not exit cleanly' }
  Write-Output 'WINDOWS_FRESH_LAUNCH_RESET_MOVE_RESET PASS'
  Write-Output 'WINDOWS_NATIVE_MOUSE_ORBIT PASS'
} finally {
  (Read-Log) | Set-Content mill-windows-input.log
  Get-Content $stdout -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content $stderr -ErrorAction SilentlyContinue | Add-Content mill-windows-input.log
  Get-Content mill-windows-input.log | Select-Object -Last 35
  if (!$run.HasExited) { Stop-Process -Id $run.Id }
}
