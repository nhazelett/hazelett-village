$ErrorActionPreference='Stop'
$dir=(Resolve-Path "$PSScriptRoot/playable").Path
$out=(New-Item -ItemType Directory -Path "$PSScriptRoot/windows-$([Guid]::NewGuid().ToString('N').Substring(0,8))").FullName
$env:APPDATA=(New-Item -ItemType Directory -Path "$out/data").FullName
$world=Join-Path $env:APPDATA 'Godot/app_userdata/Hazelett Village/worlds/hazelett'
$events=Join-Path $world 'events.jsonl'
$exe=Join-Path $dir 'Hazelett Village.exe'
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class PlayTestKey {
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c,string title);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,uint msg,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code,uint type);
}
'@
function Key($h,$key,$down) {
 $flags=([PlayTestKey]::MapVirtualKey($key,0) -shl 16) -bor 1
 $msg=0x100
 if (!$down) {$msg=0x101; $flags=$flags -bor 0xC0000000}
 if(![PlayTestKey]::PostMessage($h,$msg,[IntPtr]$key,[IntPtr]([long]$flags))){throw "Key event failed"}
}
function Windows {
 $wins=@{}
 $session=Get-ChildItem "$dir/logs" -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
 foreach($n in 1..4){
  if(!$session){continue}
  $file=Join-Path $session.FullName "instance-$n.log"
  if(!(Test-Path $file) -or (Get-Content $file -TotalCount 1) -notmatch 'Startup pid=(\d+) '){continue}
  $game=Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
  if($game -and $game.Path -eq $exe -and $game.MainWindowHandle -ne 0 -and $game.MainWindowTitle -like "Hazelett Village - Player $n*"){$wins[$n]=$game.MainWindowHandle}
 }
 return $wins
}
function Rows {if(Test-Path $events){Get-Content $events | ForEach-Object {$_ | ConvertFrom-Json}}}
function Wait-For($condition,$seconds,$label){
 $deadline=[DateTime]::UtcNow.AddSeconds($seconds)
 do{if(& $condition){return}; Start-Sleep -Milliseconds 125}while([DateTime]::UtcNow -lt $deadline)
 throw "Timed out waiting for $label"
}
function Launch {Start-Process -FilePath "$dir/Play 4 Local.bat" -ArgumentList '-QuitAfter','7000' -PassThru -WindowStyle Hidden}
function Close-Game($h){if($h -and ![PlayTestKey]::PostMessage($h,0x10,[IntPtr]::Zero,[IntPtr]::Zero)){throw 'WM_CLOSE failed'}}
function Distance($a,$b){return [Math]::Sqrt([Math]::Pow($a[0]-$b[0],2)+[Math]::Pow($a[1]-$b[1],2)+[Math]::Pow($a[2]-$b[2],2))}
function Finish($launcher,$round) {
 $windows=Windows
 Close-Game $windows[1]
 Wait-For { !(Windows).ContainsKey(1) } 12 'host closing'
 foreach($n in 2..4){Close-Game $windows[$n]}
 if(!$launcher.WaitForExit(15000) -or $launcher.ExitCode -ne 0){throw "Launcher failed on $round"}
 $dest=(New-Item -ItemType Directory "$out/$round").FullName
 $session=Get-ChildItem "$dir/logs" -Directory | Sort-Object Name -Descending | Select-Object -First 1
 Copy-Item "$($session.FullName)/instance-*.log" -Destination $dest
 Copy-Item "$world/world.json","$world/world.json.bak",$events -Destination $dest
}
try {
 $launcher=Launch
 Wait-For {((Windows).Count -eq 4) -and (@(Rows | Where-Object verb -eq player_joined).Count -eq 4)} 35 'four joins'
 $wins=Windows
 Write-Output "Four native windows joined. Sending WASD."
 $keys=@(65,68,87,83)
 foreach($n in 1..4){Key $wins[$n] $keys[$n-1] $true; Start-Sleep -Milliseconds 620; Key $wins[$n] $keys[$n-1] $false}
 Wait-For {@(Rows | Where-Object { $_.verb -eq 'world_saved' -and $_.details.reason -eq 'autosave' }).Count -gt 0} 70 'one-minute autosave'
 $auto=Get-Content "$world/world.json" -Raw | ConvertFrom-Json
 Copy-Item "$world/world.json" "$out/autosave.json"
 $travel=@{}
 foreach($n in 1..4){
  $joined=Rows | Where-Object {$_.actor -eq "local-$n" -and $_.verb -eq 'player_joined'} | Select-Object -First 1
  $travel["local-$n"]=Distance $joined.pos $auto.players."local-$n".position
  if($travel["local-$n"] -lt 1){throw "Player $n didn't move ($($travel["local-$n"]))"}
 }
 Finish $launcher 'first'
 $first=Get-Content "$out/first/world.json" -Raw | ConvertFrom-Json
 $launcher=Launch
 Wait-For {((Windows).Count -eq 4) -and (@(Rows | Where-Object verb -eq player_joined).Count -eq 8)} 35 'four rejoined'
 Start-Sleep -Milliseconds 650
 Finish $launcher 'second'
 $second=Get-Content "$out/second/world.json" -Raw | ConvertFrom-Json
 $errors=@{}
 foreach($n in 1..4){
  $a=$first.players."local-$n"; $b=$second.players."local-$n"
  $join=Rows | Where-Object {$_.actor -eq "local-$n" -and $_.verb -eq 'player_joined'} | Select-Object -Last 1
  $delta=Distance $a.position $b.position
  $yaw=[Math]::Abs([Math]::Atan2([Math]::Sin($a.yaw-$b.yaw),[Math]::Cos($a.yaw-$b.yaw)))
  $errors["local-$n"]=@{metres=$delta;join_metres=(Distance $a.position $join.pos);yaw_radians=$yaw}
  if($delta -gt 0.08 -or $errors["local-$n"].join_metres -gt 0.0001 -or $yaw -gt 0.05){throw "Wrong restored pose for Player $n"}
 }
 $history=@(Rows)
 if(@($history | Where-Object verb -eq 'player_left').Count -ne 8 -or @($history | Where-Object verb -eq 'world_loaded').Count -ne 1){throw 'Missing host events'}
 & "$dir/Open Logs.bat" -NoOpen
 if($LASTEXITCODE -ne 0){throw 'Open Logs failed'}
 Expand-Archive -LiteralPath "$dir/logs/latest-session.zip" -DestinationPath "$out/open-logs"
 if((Get-FileHash "$out/open-logs/events.jsonl").Hash -ne (Get-FileHash $events).Hash){throw 'Archived events differ'}
 $result=@{walked_metres=$travel; restore_error=$errors;event_count=$history.Count;world_loaded=1;joins=8;leaves=8;autosave=$true;archive_matches=$true}
 $result | ConvertTo-Json -Depth 6 | Set-Content "$out/results.json"
 Get-Content "$out/results.json"
 Write-Output "Windows results: $out"
} finally {
 foreach($p in (Windows).Values){Close-Game $p}
}
