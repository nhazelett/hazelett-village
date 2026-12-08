. "$PSScriptRoot\desktop.ps1"
Check ($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted') 'Only use a disposable Windows runner profile'
. ((Resolve-Path 'release\UpdateGame.ps1').Path)
$folders = Get-UserFolders
$game = Join-Path $folders.Documents 'Hazelett Village\Game'
Check (!(Test-Path $game)) 'Expected fresh Documents folder'
Check (!(Get-ChildItem -LiteralPath $folders.Downloads -Filter 'Hazelett-Village*.zip')) 'Expected empty download set'
$out = (New-Item -ItemType Directory -Force evidence\upgrade).FullName
Add-Type -AssemblyName System.IO.Compression.FileSystem
$old = (Resolve-Path old).Path
# v0.1.5 shipped before the updater. Backport only the bootstrap and required guide/manifest.
foreach ($name in 'Update Game.bat','UpdateGame.ps1','How to play.txt') { Copy-Item -LiteralPath "release\$name" -Destination $old }
[IO.File]::WriteAllText((Join-Path $old version.txt),'v0.1.5')
[IO.File]::WriteAllText((Join-Path $old 'obsolete-file.txt'),'previous package member')
$prior = Join-Path $folders.Downloads 'Hazelett-Village-Windows-x64.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($old,$prior)
$extracted = Join-Path $out 'extracted'
[IO.Compression.ZipFile]::ExtractToDirectory($prior,$extracted)
Shell-Open (Join-Path $extracted 'Update Game.bat')
Click-Dialog 'Hazelett Village' '^Updated to v0\.1\.5(?:\r?\n|$)|(?:^|\n)Updated to v0\.1\.5(?:\r?\n|$)' 1
Check (!(Test-Path $prior) -and (Test-Path "$game\obsolete-file.txt")) 'First install did not complete'
function Check-Links {
    $shell = New-Object -ComObject WScript.Shell
    foreach ($label in 'Play 4 Local','Play 2 Local','Open Logs','Update Game') {
        $name = if ($label -eq 'Play 4 Local') {'Hazelett Village - Play 4 Local'} else {$label}
        $path = Join-Path $folders.Desktop "$name.lnk"
        Check ((Test-Path $path) -and $shell.CreateShortcut($path).TargetPath -eq "$game\$label.bat") "Incorrect $name shortcut"
    }
}
Check-Links
Shell-Open (Join-Path $folders.Desktop 'Play 2 Local.lnk')
Wait-For {
    $ls = @(Get-ChildItem "$game\logs\*\instance-2.log" -ErrorAction SilentlyContinue)
    if ($ls.Count -gt 0 -and (Select-String -LiteralPath $ls[-1].FullName -Pattern 'Joined world' -Quiet)) {$true}
} 'two older players joined' | Out-Null
Close-Player 2
Close-Player 1
$save = Join-Path $env:APPDATA 'Godot\app_userdata\Hazelett Village\worlds\hazelett\world.json'
$saveHash = (Get-FileHash $save).Hash
$oldLog = Get-ChildItem "$game\logs\*\instance-1.log" | Select-Object -First 1
Check (Select-String -LiteralPath $oldLog.FullName -Pattern 'game=0\.1\.5 ' -Quiet) 'Wrong older game executable'
$logHash = (Get-FileHash $oldLog.FullName).Hash
foreach ($n in 1,2) {
    Start-Process -FilePath "$game\Hazelett Village.exe" -WorkingDirectory $game -ArgumentList '--',"--instance=$n" | Out-Null
    Wait-For {Game-Window $n} "older menu $n" | Out-Null
}
$zip = Join-Path $folders.Downloads 'Hazelett-Village-Windows-x64 (2).zip'
[IO.Compression.ZipFile]::CreateFromDirectory((Resolve-Path release).Path,$zip)
Copy-Item -LiteralPath $zip -Destination $prior
$unrelated = Join-Path $folders.Downloads 'photos.zip'
$oldZip = Join-Path $folders.Downloads 'Hazelett-Village-old.zip'
$newArt = Join-Path $folders.Downloads 'Hazelett-Village-art.zip'
foreach ($path in $unrelated,$oldZip,$newArt) {[IO.File]::WriteAllText($path,'fixture')}
$stamp = [DateTime]::UtcNow.AddMinutes(-2)
foreach ($path in $prior,$oldZip) {[IO.File]::SetLastWriteTimeUtc($path,$stamp.AddMinutes(-1))}
[IO.File]::SetLastWriteTimeUtc($zip,$stamp)
$shortcut = Join-Path $folders.Desktop 'Update Game.lnk'
Shell-Open $shortcut
Click-Dialog 'Update Hazelett Village' 'Close 2 running game window' 7
Check ((Game-Window 1) -and (Game-Window 2) -and (Test-Path $zip)) 'Declining changed running games or download'
Shell-Open $shortcut
Click-Dialog 'Update Hazelett Village' 'Close 2 running game window' 6
Click-Dialog 'Hazelett Village' '(?:^|\n)Updated to v0\.1\.6(?:\r?\n|$)' 1
Check (!(Game-Window 1) -and !(Game-Window 2)) 'Game copies stayed open'
Check ((Get-FileHash $save).Hash -eq $saveHash -and (Get-FileHash $oldLog.FullName).Hash -eq $logHash) 'Changed world save or old logs'
Check (!(Test-Path "$game\obsolete-file.txt")) 'Did not remove old game file'
foreach ($path in $prior,$oldZip,$zip) { Check (!(Test-Path $path)) "Did not remove $path" }
foreach ($path in $unrelated,$newArt) { Check (Test-Path $path) "Lost $path" }
Check-Links
Start-Process -FilePath "$game\Hazelett Village.exe" -WorkingDirectory $game -ArgumentList '--','--instance=1','--session=verified-upgrade' | Out-Null
Wait-For {Game-Window 1} 'updated game window' | Out-Null
$newLog = Join-Path $game 'logs\verified-upgrade\instance-1.log'
Check (Select-String -LiteralPath $newLog -Pattern 'game=v0\.1\.6 ' -Quiet) 'Wrong new game executable'
Close-Player 1
Copy-Item -LiteralPath $oldLog.FullName -Destination "$out\v015.log"
Copy-Item -LiteralPath $newLog -Destination "$out\v016.log"
Write-Output "First install via extracted BAT, both real confirmation choices via desktop shortcut, four shortcuts, new game launch, selective cleanup, original log and save SHA256 $saveHash passed."
