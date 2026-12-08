param([Parameter(Mandatory)][string]$Playtest)
$ErrorActionPreference='Stop'
$base=(Resolve-Path "$PSScriptRoot/..").Path
$engine=(Resolve-Path "$base/../village-m14/local-engine/Godot_v4.6.1-stable_mono_win64_console.exe").Path
$original=Get-Content "$Playtest/first/world.json" -Raw
$out=(New-Item -ItemType Directory "$PSScriptRoot/recovery-$([Guid]::NewGuid().ToString('N').Substring(0,8))").FullName
foreach($case in 'locked','corrupt','both','newer','offmap','under'){
 $env:APPDATA=(New-Item -ItemType Directory "$out/$case/data" -Force).FullName
 $world=(New-Item -ItemType Directory "$env:APPDATA/Godot/app_userdata/Hazelett Village/worlds/hazelett" -Force).FullName
 $file=Join-Path $world 'world.json'
 $bak="$file.bak"
 [IO.File]::WriteAllText($bak,$original)
 [IO.File]::WriteAllText($file,$original)
 $lock=$null
 switch($case){
 'locked' {$lock=[IO.File]::Open($file,'Open','ReadWrite','None')}
 'corrupt' {[IO.File]::WriteAllText($file,'broken primary')}
 'both' {[IO.File]::WriteAllText($file,'broken primary');[IO.File]::WriteAllText($bak,'broken backup')}
 'newer' {[IO.File]::WriteAllText($file,'{"schema_version":17}')}
 'offmap' {$doc=$original | ConvertFrom-Json;$doc.players.'local-1'.position=@(1000,5,1000);[IO.File]::WriteAllText($file,($doc | ConvertTo-Json -Depth 8))}
 'under' {$doc=$original | ConvertFrom-Json;$doc.players.'local-1'.position=@(0,-5,0);[IO.File]::WriteAllText($file,($doc | ConvertTo-Json -Depth 8))}
 }
 $tag="2026-qa-$case-"+[Guid]::NewGuid().ToString('N').Substring(0,8)
 $path=Join-Path (Split-Path $engine) "logs/$tag/instance-1.log"
 $argsList=@('--headless','--path',('"'+"$base/game"+'"'),'--max-fps','60','--quit-after','150','--','--instance=1','--autojoin',"--session=$tag")
 try{
  $p=Start-Process -FilePath $engine -ArgumentList $argsList -PassThru -WindowStyle Hidden
  if($lock){
   $deadline=[DateTime]::UtcNow.AddSeconds(8)
   while([DateTime]::UtcNow -lt $deadline -and !($p.HasExited)){
    if((Test-Path $path) -and ((Get-Content $path -Raw) -match 'World load loaded world.json.bak')){break}
    Start-Sleep -Milliseconds 70
   }
   $lock.Dispose();$lock=$null
  }
  if(!$p.WaitForExit(12000) -or $p.ExitCode -ne 0){throw "$case did not shut down cleanly"}
 }finally{if($lock){$lock.Dispose()}}
 $log=Get-Content $path -Raw
 Copy-Item $path "$out/$case/instance-1.log"
 if($case -eq 'newer'){
  if($log -notmatch 'newer than supported' -or $log -match 'Hosted on|World save saved' -or [IO.File]::ReadAllText($file) -ne '{"schema_version":17}' -or [IO.File]::ReadAllText($bak) -ne $original -or (Test-Path "$world/events.jsonl")){throw 'Newer schema was modified or hosted'}
 }else{
  if($log -notmatch 'World save saved shutdown'){throw "$case failed to save on shutdown"}
  $rows=Get-Content "$world/events.jsonl" | ForEach-Object {$_|ConvertFrom-Json}
  if($case -in 'corrupt','locked'){
   if($log -notmatch '\[ERROR\].*world.json failed' -or $log -notmatch 'loaded world.json.bak' -or [IO.File]::ReadAllText($bak) -ne $original){throw "$case did not preserve the good backup"}
  }
  if($case -eq 'both'){
   $bad=@(Get-ChildItem "$world/*.bad-*" | ForEach-Object {[IO.File]::ReadAllText($_.FullName)})
   if($bad.Count -ne 2 -or 'broken primary' -notin $bad -or 'broken backup' -notin $bad -or 'world_created' -notin $rows.verb){throw 'Both bad originals were not preserved'}
  }
  if($case -in 'offmap','under'){
   $j=$rows | Where-Object verb -eq player_joined
   if($log -notmatch '\[WARN\].*campfire spawn' -or [Math]::Abs([Math]::Sqrt($j.pos[0]*$j.pos[0]+$j.pos[2]*$j.pos[2])-4.25) -gt 0.01){throw 'No campfire fallback'}
  }
 }
 "$case passed"
}
"Recovery evidence: $out"
