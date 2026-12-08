param([Parameter(Mandatory)][string]$Playtest)
$ErrorActionPreference='Stop'
$base=(Resolve-Path "$PSScriptRoot/..").Path
$engine=(Resolve-Path "$base/../village-m14/local-engine/Godot_v4.6.1-stable_mono_win64_console.exe").Path
$out=(New-Item -ItemType Directory "$PSScriptRoot/crash-$([Guid]::NewGuid().ToString('N').Substring(0,8))").FullName
$env:APPDATA=(New-Item -ItemType Directory "$out/data").FullName
$world=(New-Item -ItemType Directory "$env:APPDATA/Godot/app_userdata/Hazelett Village/worlds/hazelett" -Force).FullName
$source=(New-Item -ItemType Directory "$out/project").FullName
foreach($name in 'world','network','logging','persistence','project.godot','main.tscn'){Copy-Item -LiteralPath "$base/game/$name" -Destination $source -Recurse}
foreach($name in 'world.json','world.json.bak'){Copy-Item -LiteralPath "$Playtest/first/$name" -Destination $world}
$original=(Get-FileHash "$world/world.json").Hash
$backup=(Get-FileHash "$world/world.json.bak").Hash
$scriptPath="$source/persistence/world_save.gd"
$src=[IO.File]::ReadAllText($scriptPath)
$needle="var err := _stage(path + `".tmp`", content)"
if(!$src.Contains($needle)){throw 'Could not locate publication boundary'}
$src=$src.Replace($needle,($needle + [char]10 + [char]9 + 'if err == OK:' + [char]10 + [char]9 + [char]9 + 'OS.delay_msec(30000)'))
[IO.File]::WriteAllText($scriptPath,$src)
$argsList=@('--headless','--path',('"'+$source+'"'),'--max-fps','60','--quit-after','60','--','--instance=1','--autojoin','--session=2026-m15-crash-writer')
$p=Start-Process -FilePath $engine -ArgumentList $argsList -PassThru -WindowStyle Hidden
# The Godot console wrapper can launch a separate game process. Use its recorded PID.
$log=Join-Path (Split-Path $engine) 'logs/2026-m15-crash-writer/instance-1.log'
$deadline=[DateTime]::UtcNow.AddSeconds(12)
while(!(Test-Path "$world/world.json.tmp") -and [DateTime]::UtcNow -lt $deadline){Start-Sleep -Milliseconds 55}
if(!(Test-Path "$world/world.json.tmp")){throw 'Host never reached the staged write'}
$latest=Get-Content $log | Where-Object {$_ -match 'Startup pid='} | Select-Object -Last 1
if($latest -notmatch 'Startup pid=(\d+) '){throw 'Missing host PID'}
$writer=Get-Process -Id ([int]$Matches[1])
if($writer.StartTime -lt $p.StartTime.AddSeconds(-1) -or (Split-Path $writer.Path) -ne (Split-Path $engine)){throw 'Unexpected host process'}
$writer.Kill()
if(!$writer.WaitForExit(8000)){throw 'Test writer did not stop'}
if((Get-FileHash "$world/world.json").Hash -ne $original -or (Get-FileHash "$world/world.json.bak").Hash -ne $backup){throw 'Published data changed during the interrupted save'}
& $engine --headless --path "$base/game" --quit-after 60 -- --instance=1 --autojoin --session=2026-m15-crash-restart > "$out/engine.log" 2>&1
if($LASTEXITCODE -ne 0){throw 'Restart failed'}
$hostLog=Join-Path (Split-Path $engine) 'logs/2026-m15-crash-restart/instance-1.log'
if((Get-Content $hostLog -Raw) -notmatch 'World load loaded world.json bytes=' -or (Get-FileHash "$world/world.json.bak").Hash -ne $original){throw 'Restart did not recover the published original'}
Copy-Item $hostLog "$out/restart.log"
"Interrupted at the flushed temp file; primary and backup hashes unchanged. Stock host loaded the primary and backed up the same bytes."
"Crash evidence: $out"
