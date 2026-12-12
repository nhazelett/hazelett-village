param([Parameter(Mandatory)][string]$Build, [string]$PreviousBuild, [string]$Output, [string]$Session)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (!$Output) { $Output = Join-Path ([IO.Path]::GetTempPath()) ('village-update-test-' + [Guid]::NewGuid().ToString('N')) }
$folders = @{}
foreach ($name in 'Documents','Desktop','Downloads') {
    $folders[$name] = (New-Item -ItemType Directory -Force (Join-Path $Output $name)).FullName
}
$env:APPDATA = (New-Item -ItemType Directory -Force (Join-Path $Output 'AppData')).FullName
$game = Join-Path $folders.Documents 'Hazelett Village\Game'
$unpacked = (New-Item -ItemType Directory (Join-Path $Output 'extracted')).FullName
$oldBuild = (New-Item -ItemType Directory (Join-Path $Output 'old-build')).FullName
$cleanBuild = (New-Item -ItemType Directory (Join-Path $Output 'new-build')).FullName
$files = Get-ChildItem -LiteralPath $Build -Force | Where-Object Name -ne 'logs'
$files | Copy-Item -Destination $cleanBuild -Recurse
$files | Copy-Item -Destination $oldBuild -Recurse
if ($PreviousBuild) {
    # Exercise the old GDScript pack when a previous local build is supplied.
    Copy-Item -LiteralPath (Join-Path $PreviousBuild 'Hazelett Village.pck') -Destination $oldBuild -Force
}
[IO.File]::WriteAllText((Join-Path $oldBuild 'version.txt'), 'v0.1.7')
[IO.File]::WriteAllText((Join-Path $oldBuild 'obsolete-build-file.txt'), 'old package')
$zip = Join-Path $folders.Downloads 'Hazelett-Village-Windows-x64.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($oldBuild,$zip)
[IO.Compression.ZipFile]::ExtractToDirectory($zip,$unpacked)
$looseSession = (New-Item -ItemType Directory -Force (Join-Path $unpacked 'logs\first-evening')).FullName
[IO.File]::WriteAllText((Join-Path $looseSession 'instance-1.log'),'first evening')
. (Join-Path $unpacked 'UpdateGame.ps1')

function Check($ok,$message) { if (!$ok) { throw $message } }
function Verify-Links {
    $shell = New-Object -ComObject WScript.Shell
    foreach ($label in 'Play 4 Local','Play 2 Local','Open Logs','Update Game') {
        $name = if ($label -eq 'Play 4 Local') { 'Hazelett Village - Play 4 Local' } else { $label }
        $path = Join-Path $folders.Desktop "$name.lnk"
        Check (Test-Path -LiteralPath $path) "Missing $name shortcut"
        $shortcut = $shell.CreateShortcut($path)
        Check ($shortcut.TargetPath -eq (Join-Path $game "$label.bat") -and $shortcut.WorkingDirectory -eq $game) "Wrong shortcut $name"
    }
}
Check (!(Get-Process -Name 'Hazelett Village' -ErrorAction SilentlyContinue)) 'This test needs its own Windows game session.'
Check ((Install-Game $folders) -eq 'Updated to v0.1.7') 'First install failed'
Verify-Links
Check ([IO.File]::ReadAllText((Join-Path $game 'logs\first-evening\instance-1.log')) -eq 'first evening') 'First-install logs missing'
Check (!(Test-Path $zip)) 'Used ZIP survived first install'
Write-Output 'First install from an extracted copy and all four shortcut targets passed.'

. (Join-Path $game 'UpdateGame.ps1')
$script:answer = $false
$script:asked = 0
function Confirm-GameClose($copies) {
    if (@($copies | Where-Object Path -ne (Join-Path $game 'Hazelett Village.exe')).Count) { throw 'Unexpected game process' }
    Check (@($copies).Count -eq $playerCount) "Prompt saw $(@($copies).Count) of $playerCount game copies"
    foreach ($process in $processes) {
        Check ($copies.Id -contains $process.Id) "Missing installed PID $($process.Id) in the update prompt"
    }
    $script:asked++
    return $script:answer
}
$unrelated = Join-Path $folders.Downloads 'family-photos.zip'
$newerOther = Join-Path $folders.Downloads 'Hazelett-Village-art.zip'
$olderOther = Join-Path $folders.Downloads 'Hazelett-Village-old.zip'
$otherGame = Join-Path $folders.Downloads 'Hazelett-Villagehouse.zip'
foreach ($path in $unrelated,$newerOther,$olderOther,$otherGame) { [IO.File]::WriteAllText($path, 'keep or remove by the exact filename and date') }
$installZip = Join-Path $folders.Downloads 'Hazelett-Village-Windows-x64 (2).zip'
[IO.Compression.ZipFile]::CreateFromDirectory($cleanBuild,$installZip)
Copy-Item -LiteralPath $installZip -Destination $zip
$stamp = [DateTime]::UtcNow.AddMinutes(-2)
foreach ($path in $zip,$olderOther) { [IO.File]::SetLastWriteTimeUtc($path,$stamp.AddMinutes(-1)) }
[IO.File]::SetLastWriteTimeUtc($installZip,$stamp)
[IO.File]::SetLastWriteTimeUtc($newerOther,$stamp.AddMinutes(1))
$note = Join-Path $game 'family-note.txt'
[IO.File]::WriteAllText($note,'keep this note')
$logs = (New-Item -ItemType Directory -Force (Join-Path $game 'logs\old-session')).FullName
$playerCount = (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $Build 'player_colors.json')))).Count
$oldHashes = @{}
foreach ($n in 1..$playerCount) {
    $name = "instance-$n.log"
    $path = Join-Path $logs $name
    if ($Session) { Copy-Item -LiteralPath (Join-Path $Session $name) -Destination $path }
    else { [IO.File]::WriteAllText($path, "Previous session for Player $n") }
    $oldHashes[$name] = (Get-FileHash $path).Hash
}
$save = Join-Path $env:APPDATA 'Godot\app_userdata\Hazelett Village\worlds\hazelett'
[void][IO.Directory]::CreateDirectory($save)
$sentinel = Join-Path $save 'world.json'
$events = Join-Path $save 'events.jsonl'
if ($Session) {
    foreach ($name in 'world.json','events.jsonl') { Copy-Item -LiteralPath (Join-Path $Session $name) -Destination $save }
    $world = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($sentinel))
    foreach ($n in 1..$playerCount) { Check ($world.players."local-$n".slot -eq $n) "Missing saved Player $n" }
} else {
    [IO.File]::WriteAllText($sentinel,'{"unchanged":"existing save"}')
    [IO.File]::WriteAllText($events,'{"unchanged":"existing event"}')
}
$saveHash = (Get-FileHash $sentinel).Hash
$eventHash = (Get-FileHash $events).Hash
$processes = @()
try {
    # Keep the eight windows at the main menu so only the updater could change the saved bytes.
    # Avoid eight simultaneous renderer and resource imports on a hosted runner.
    # Keep real Win32 windows and the normal message loop for CloseMainWindow.
    # The updater only needs those windows, not eight software-rendered valleys.
    # The separate front-door test renders the menu and clicks through it.
    foreach ($n in 1..$playerCount) {
        $deadline = [DateTime]::UtcNow.AddSeconds(90)
        Write-Output "Opening installed copy $n"
        $process = Start-Process -FilePath (Join-Path $game 'Hazelett Village.exe') -WorkingDirectory $game -PassThru -ArgumentList '--disable-render-loop','--max-fps','3','--audio-driver','Dummy','--resolution','320x240','--',"--instance=$n",'--session=2026-updater-test'
        $processes += $process
        do { Start-Sleep -Milliseconds 120; $process.Refresh() } while ($process.MainWindowHandle -eq 0 -and !$process.HasExited -and [DateTime]::UtcNow -lt $deadline)
        if ($process.HasExited) { throw "Copy $n exited during startup with code $($process.ExitCode)" }
        Check ($process.MainWindowHandle -ne 0) "Installed game window $n did not open within 90 seconds"
        Write-Output "Window $n ready, PID $($process.Id)"
        Start-Sleep -Milliseconds 700
    }
    foreach ($process in $processes) {
        $process.Refresh()
        if ($process.HasExited) { throw "Installed game PID $($process.Id) closed before the upgrade. Exit $($process.ExitCode)" }
        Check ($process.MainWindowHandle -ne 0) "Missing window for PID $($process.Id)"
    }
    $result = Install-Game $folders
    Check (!$result -and $script:asked -eq 1 -and (Test-Path $installZip) -and (Test-Path $zip)) 'Declining changed the installation'
    foreach ($process in $processes) { Check (!$process.HasExited) 'A game closed without consent' }
    $script:answer = $true
    # A launcher or Explorer can retain the root after every game window closes.
    # Hold it as the process working directory throughout the actual upgrade.
    $previousDirectory = [Environment]::CurrentDirectory
    try {
        [Environment]::CurrentDirectory = $game
        $result = Install-Game $folders
    } finally {
        [Environment]::CurrentDirectory = $previousDirectory
    }
    Check ($result -eq (('Updated to ') + [IO.File]::ReadAllText((Join-Path $Build 'version.txt')).Trim())) "Unexpected result $result"
    Check ($script:asked -eq 2) 'Missing confirmation'
    foreach ($process in $processes) { Check $process.HasExited 'A game stayed open after consent' }
} finally {
    foreach ($process in $processes) {
        if (!$process.HasExited) { [void]$process.CloseMainWindow(); [void]$process.WaitForExit(8000) }
        $process.Dispose()
    }
}
Check ((Get-FileHash $sentinel).Hash -eq $saveHash -and (Get-FileHash $events).Hash -eq $eventHash) 'The updater changed the AppData world or event log'
foreach ($name in $oldHashes.Keys) {
    Check ((Get-FileHash (Join-Path $logs $name)).Hash -eq $oldHashes[$name]) "Lost or changed $name"
}
Check ((Get-FileHash (Join-Path $game 'player_colors.json')).Hash -eq (Get-FileHash (Join-Path $Build 'player_colors.json')).Hash) 'Installed palette differs'
Check ((Test-Path $note) -and !(Test-Path (Join-Path $game 'obsolete-build-file.txt'))) 'Incorrect file replacement'
foreach ($path in $zip,$olderOther,$installZip) { Check (!(Test-Path $path)) "Left old ZIP $path" }
foreach ($path in $unrelated,$newerOther,$otherGame) { Check (Test-Path $path) "Removed other download $path" }
Verify-Links
Write-Output "$result. Decline kept $playerCount windows open. Approval closed all $playerCount. Player logs, world and events matched byte-for-byte. Palette, shortcuts and download cleanup passed."

# An incomplete download must leave the installed copy and downloads available to retry.
[IO.File]::WriteAllText($installZip,'unfinished download')
$refused = $false
try { Install-Game $folders } catch { $refused = $true }
Check ($refused -and (Test-Path $installZip) -and (Test-Path $note) -and (Get-FileHash $sentinel).Hash -eq $saveHash) 'Invalid ZIP changed the installation'
Write-Output 'Incomplete ZIP retained. Installed game and user files survived.'
