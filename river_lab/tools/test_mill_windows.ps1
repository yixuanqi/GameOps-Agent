param([switch]$MoonBridge)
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
$scene = if ($MoonBridge) { 'res://scenes/moon_bridge.tscn' } else { 'res://scenes/flour_morning.tscn' }
$launchArgs = @{}
if ($MoonBridge) { $launchArgs.ArgumentList = @($scene) }
$run = Start-Process @launchArgs -FilePath $exe -WorkingDirectory $build -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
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
 [StructLayout(LayoutKind.Sequential)] struct Rect { public int Left,Top,Right,Bottom; }
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr hwnd,out Rect rect);
 public static void ChooseRestart(IntPtr hwnd) {
   // The middle of the client is inside the middle button of the centered pause panel.
   Rect r;
   if (!GetClientRect(hwnd,out r)) throw new Exception("Cannot read game client bounds");
   var p=new Point { X=(r.Left+r.Right)/2, Y=(r.Top+r.Bottom)/2 };
   if (!ClientToScreen(hwnd,ref p) || !SetCursorPos(p.X,p.Y)) throw new Exception("Cannot select Restart");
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
function Capture-ProblemFrame {
  $root = Join-Path $profileDir 'problem-frames'
  $before = @(Get-ChildItem $root -Directory -ErrorAction SilentlyContinue | ForEach-Object Name)
  Press 118 65 110
  for ($i=0;$i -lt 100;$i++) {
    $dir = Get-ChildItem $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-f0-9]{24}$' -and $_.Name -notin $before } | Select-Object -First 1
    if ($dir) { break }
    Start-Sleep -Milliseconds 100
  }
  if (!$dir) { throw 'F7 did not publish a frame pair' }
  $id = $dir.Name
  $state = Get-Content (Join-Path $dir.FullName "$id.json") -Raw | ConvertFrom-Json
  if ($state.id -ne $id -or $state.build_sha -ne $env:GITHUB_SHA -or $state.scene -ne $scene -or $state.process_frame -lt 1) { throw 'Incorrect frame identity' }
  $im = [System.Drawing.Bitmap]::new((Join-Path $dir.FullName "$id.png"))
  try {
    if ($im.Width -ne $state.image_size[0] -or $im.Height -ne $state.image_size[1] -or $im.Width -lt 320) { throw 'PNG readback mismatch' }
    $sum=0.
    for ($j=0;$j -lt 3;$j++) { $sum += [math]::Pow(($state.camera.position[$j] - $state.actor.position[$j]),2) }
    if ([math]::Abs([math]::Sqrt($sum)-$state.camera.distance_to_actor_origin_m) -gt .001) { throw 'Camera and actor distance mismatch' }
  } finally { $im.Dispose() }
  return $state
}
function Walk-ForSample([double]$gx,[double]$gz,$state) {
  for ($step=0;$step -lt 48;$step++) {
    $dx=$gx-$state.actor.position[0]; $dz=$gz-$state.actor.position[2]
    if ([math]::Sqrt($dx*$dx+$dz*$dz) -lt .29) { return $state }
    if ([math]::Abs($dx) -gt [math]::Abs($dz)) {
      $gap=[math]::Abs($dx)
      if ($dx -gt 0) {$vk=87;$scan=17} else {$vk=83;$scan=31}
    } else {
      $gap=[math]::Abs($dz)
      if ($dz -gt 0) {$vk=68;$scan=32} else {$vk=65;$scan=30}
    }
    Press $vk $scan ([int][math]::Clamp($gap*170,65,650))
    Start-Sleep -Milliseconds 130
    $state=Capture-ProblemFrame
  }
  throw "Mill approach stalled at $($state.actor.position) heading to $gx,$gz"
}
# The deck cuts diagonally across the world axes. Use paired movement keys
# so a waypoint on the deck does not produce an L-shaped trip through water.
function Walk-BridgePoint([double]$gx,[double]$gz,$state) {
  for ($step=0;$step -lt 32;$step++) {
    $dx=$gx-$state.actor.position[0]; $dz=$gz-$state.actor.position[2]
    $length=[math]::Sqrt($dx*$dx+$dz*$dz)
    if ($length -lt .24) { return $state }
    $yaw=[double]$state.camera.input_yaw_rad
    $side=[math]::Cos($yaw)*$dx-[math]::Sin($yaw)*$dz
    $forward=-[math]::Sin($yaw)*$dx-[math]::Cos($yaw)*$dz
    $keys=@()
    if ([math]::Abs($forward) -gt .30*$length) {
      if ($forward -gt 0) { $keys+=,@(87,17) } else { $keys+=,@(83,31) }
    }
    if ([math]::Abs($side) -gt .30*$length) {
      if ($side -gt 0) { $keys+=,@(68,32) } else { $keys+=,@(65,30) }
    }
    $before=$state.actor.position
    foreach ($k in $keys) {
      [RiverInput]::keybd_event([byte]$k[0],[byte]$k[1],0,[UIntPtr]::Zero)
    }
    try { Start-Sleep -Milliseconds ([int][math]::Clamp($length*125,60,145)) }
    finally {
      foreach ($k in $keys) {
        [RiverInput]::keybd_event([byte]$k[0],[byte]$k[1],2,[UIntPtr]::Zero)
      }
    }
    Start-Sleep -Milliseconds 170
    $state=Capture-ProblemFrame
    Write-Host "Bridge sample from $before to $($state.actor.position), yaw=$yaw target=$gx,$gz native=$($keys -join ',')"
    if ($state.actor.state -ne 'land') { throw "Left the deck at $($state.actor.position), target $gx,$gz" }
  }
  throw "Bridge approach stalled at $($state.actor.position), target $gx,$gz"
}
function Restart-FromPanel {
  $opened=[regex]::Matches((Read-Log),'PAUSE_OPEN').Count
  $restarted=[regex]::Matches((Read-Log),'PAUSE_RESTART').Count
  Press 27 1 80
  Wait-Log 'PAUSE_OPEN' ($opened+1)
  [RiverInput]::ChooseRestart($gameWindow)
  Start-Sleep -Milliseconds 240
  [RiverInput]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
  Start-Sleep -Milliseconds 160
  [RiverInput]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
  Wait-Log 'PAUSE_RESTART' ($restarted+1)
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
  if ($MoonBridge) {
    Add-Type -AssemblyName System.Drawing
    $state=Capture-ProblemFrame
    foreach ($p in @(@(-9.3,12),@(8.2,12),@(11.65,13.6),@(11.65,21.8),@(10.8,25.8),@(8.58,26.34))) {
      $state=Walk-ForSample $p[0] $p[1] $state
    }
    $state=Walk-BridgePoint 7.62 25.45 $state
    Wait-Log 'MOON_PARTIAL' 1
    $state=Walk-BridgePoint 8.85 26.50 $state
    Wait-Log 'MOON_RESTORED' 1
    $state=Walk-BridgePoint 7.62 25.45 $state
    $state=Walk-BridgePoint 6.69 24.50 $state
    Wait-Log 'MOON_LOCKED' 1
    for ($i=2;$i -le 18;$i++) {
      $t=$i/18.
      $z=26.2-12.25*$t-1.45*[math]::Sin([math]::PI*$t)
      $state=Walk-BridgePoint (8.4-16.65*$t) $z $state
      if ($state.actor.state -ne 'land') { throw "Missing deck support at section $i" }
    }
    Write-Output 'WINDOWS_MOON_APPROACH_TRY_RETRACT_CROSS PASS'
    return
  }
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
  Add-Type -AssemblyName System.Drawing
  if (Test-Path (Join-Path $profileDir 'problem-frames')) { throw 'Unexpected automatic issue frame' }
  $state=Capture-ProblemFrame
  foreach ($point in @(@(8,5.3),@(6.65,4.7),@(6.1,4.25),@(6.15,3.25),@(6.12,1.3),@(6.35,.3),@(7.54,.25))) {
    $state=Walk-ForSample $point[0] $point[1] $state
  }
  # First motion admits the drag and captures the pointer. Keep the button
  # down so later relative device packets actually orbit the camera.
  [RiverInput]::PlaceCursor($gameWindow)
  Start-Sleep -Milliseconds 400
  [RiverInput]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
  try {
    $gain=.008
    for ($i=0;$i -lt 50;$i++) {
      $yaw=$state.camera.input_yaw_rad
      $err=[math]::IEEERemainder(.815-$yaw,2*[math]::PI)
      if ([math]::Abs($err) -lt .07) { break }
      $dx=[int][math]::Clamp([math]::Round(-.65*$err/$gain),-28,28)
      if ($dx -eq 0) { $dx=-[math]::Sign($err) }
      [RiverInput]::mouse_event(1,$dx,0,0,[UIntPtr]::Zero)
      Start-Sleep -Milliseconds 180
      $state=Capture-ProblemFrame
      $change=[math]::IEEERemainder($state.camera.input_yaw_rad-$yaw,2*[math]::PI)
      Write-Output "Mill orbit sample $i yaw=$($state.camera.input_yaw_rad) dx=$dx"
      if ([math]::Abs($change) -gt .001) { $gain=[math]::Clamp([math]::Abs($change/$dx),.002,.08) }
    }
  } finally {
    [RiverInput]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
  }
  Start-Sleep -Milliseconds 700
  $state=Capture-ProblemFrame
  if ([math]::Abs(.815-$state.camera.input_yaw_rad) -gt .12) { throw 'Native mill orbit missing' }
  if ($state.camera.aim_mode -or $state.mill_running -or $state.channel_repaired) { throw 'Unexpected gameplay state in issue frame' }
  $id=$state.id
  Copy-Item (Join-Path $profileDir "problem-frames/$id") issue-frame-example -Recurse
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
