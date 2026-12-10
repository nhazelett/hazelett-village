param(
    [Parameter(Mandatory)][ValidateSet('Play2','Play4','PlayAllHeadless','Join','Logs')][string]$Action,
    [switch]$Interactive, [switch]$Headless, [switch]$NoOpen,
    [ValidateRange(0, 1000000)][int]$QuitAfter = 0,
    [string]$VerificationScript
)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'Hazelett Village.exe'
$roots = @((Join-Path $PSScriptRoot 'logs'), (Join-Path $env:APPDATA 'Godot\app_userdata\Hazelett Village\logs'))
$children = @{}
$maxPlayers = (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'player_colors.json')))).Count
if ($Action -eq 'PlayAllHeadless') { $Headless = $true }

function Get-Sessions {
    foreach ($root in $roots) {
        if (Test-Path -LiteralPath $root -PathType Container) {
            Get-ChildItem -LiteralPath $root -Directory | Where-Object {
                $_.Name -match '^\d{4}-\d{2}-\d{2}T' -and
                    (Get-ChildItem -LiteralPath $_.FullName -Filter 'instance-*.log' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
            }
        }
    }
}

function Open-SharedRead($path) {
    return ,([IO.File]::Open($path, 'Open', 'Read', [IO.FileShare]::ReadWrite))
}

function Get-LastStartup($path) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $reader = [IO.StreamReader]::new((Open-SharedRead $path))
    try {
        $last = $null
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -match '^(\S+) \[INFO\] \[instance=\d+\] Startup pid=(\d+) ') {
                $last = @{ Time = [DateTimeOffset]::Parse($Matches[1]).UtcDateTime; Pid = [int]$Matches[2] }
            }
        }
        return $last
    } finally { $reader.Dispose() }
}

function Get-ActiveSession {
    $processes = @(Get-Process -Name 'Hazelett Village' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
    if (!$processes.Count) { return }
    foreach ($directory in (Get-Sessions | Sort-Object Name -Descending)) {
        $occupied = @()
        foreach ($slot in 1..$maxPlayers) {
            $record = Get-LastStartup (Join-Path $directory.FullName "instance-$slot.log")
            if ($record -and ($processes | Where-Object { $_.Id -eq $record.Pid -and $_.StartTime.ToUniversalTime() -le $record.Time })) {
                $occupied += $slot
            }
        }
        if ($occupied.Count) { return @{ Name = $directory.Name; Occupied = $occupied } }
    }
}

function Save-LatestLogs {
    $directory = Get-Sessions | Sort-Object Name -Descending | Select-Object -First 1
    if (!$directory) { throw 'No game session has written logs yet.' }
    $world = Join-Path $env:APPDATA 'Godot\app_userdata\Hazelett Village\worlds\hazelett'
    foreach ($name in 'world.json', 'events.jsonl') {
        $sourcePath = Join-Path $world $name
        if ([IO.File]::Exists($sourcePath)) {
            Copy-Item -LiteralPath $sourcePath -Destination (Join-Path $directory.FullName $name) -Force
        }
    }
    $root = $directory.Parent.FullName
    $zipPath = Join-Path $root 'latest-session.zip'
    $tempZip = Join-Path $root ([Guid]::NewGuid().ToString('N') + '.tmp')
    Add-Type -AssemblyName System.IO.Compression
    try {
        $stream = [IO.File]::Create($tempZip)
        try {
            $zip = [IO.Compression.ZipArchive]::new($stream, 'Create')
            try {
                $supportNames = @('events.jsonl', 'world.json') + @(1..$maxPlayers | ForEach-Object { "instance-$_.log" })
                foreach ($file in (Get-ChildItem -LiteralPath $directory.FullName -File | Where-Object { $_.Name -in $supportNames })) {
                    $name = $file.FullName.Substring($directory.FullName.Length + 1).Replace('\','/')
                    $source = Open-SharedRead $file.FullName
                    try {
                        $entry = $zip.CreateEntry($name).Open()
                        try { $source.CopyTo($entry) } finally { $entry.Dispose() }
                    } finally { $source.Dispose() }
                }
            } finally { $zip.Dispose() }
        } finally { $stream.Dispose() }
        if ([IO.File]::Exists($zipPath)) { [IO.File]::Replace($tempZip, $zipPath, [NullString]::Value) }
        else { [IO.File]::Move($tempZip, $zipPath) }
    } finally { if ([IO.File]::Exists($tempZip)) { [IO.File]::Delete($tempZip) } }
    $sessionZip = Join-Path $directory.FullName 'latest-session.zip'
    Copy-Item -LiteralPath $zipPath -Destination $sessionZip -Force
    return $sessionZip
}

function Show-SessionFolder($zipPath) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class VillageLogFolder {
    [DllImport("shell32.dll", CharSet=CharSet.Unicode)]
    static extern int SHParseDisplayName(string name, IntPtr context, out IntPtr item, uint flags, IntPtr attributes);
    [DllImport("shell32.dll")]
    static extern int SHOpenFolderAndSelectItems(IntPtr item, uint count, IntPtr children, uint flags);
    public static bool Show(string path) {
        IntPtr item;
        if (SHParseDisplayName(path, IntPtr.Zero, out item, 0, IntPtr.Zero) < 0) return false;
        try { return SHOpenFolderAndSelectItems(item, 0, IntPtr.Zero, 0) >= 0; }
        finally { Marshal.FreeCoTaskMem(item); }
    }
}
'@
    if ([VillageLogFolder]::Show($zipPath)) { return }

    # Windows can deny an Explorer window on managed desktops. Open the same folder in a file browser.
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object Windows.Forms.OpenFileDialog
    try {
        $dialog.Title = 'Hazelett Village - Session logs'
        $dialog.AutoUpgradeEnabled = $false
        $dialog.InitialDirectory = [IO.Path]::GetDirectoryName($zipPath)
        $dialog.FileName = [IO.Path]::GetFileName($zipPath)
        $dialog.Filter = 'All files (*.*)|*.*'
        if ($dialog.ShowDialog() -eq 'OK') {
            if ([IO.Path]::GetExtension($dialog.FileName) -in '.log','.jsonl','.json') {
                Start-Process notepad.exe -ArgumentList ('"' + $dialog.FileName + '"')
            } elseif ([IO.Path]::GetExtension($dialog.FileName) -eq '.zip') {
                Invoke-Item -LiteralPath $dialog.FileName
            }
        }
    } finally { $dialog.Dispose() }
}

function Wait-HostReady($process, $session) {
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    do {
        foreach ($root in $roots) {
            $path = Join-Path $root "$session\instance-1.log"
            if (![IO.File]::Exists($path)) { continue }
            $reader = [IO.StreamReader]::new((Open-SharedRead $path))
            try { $log = $reader.ReadToEnd() } finally { $reader.Dispose() }
            if ($log -match '\[INFO\] \[instance=1\] Hosted on ') { return }
            if ($log -match '\[WARN\] \[instance=1\] (Could not host[^\r\n]*|.*newer than supported[^\r\n]*)') { throw $Matches[1] }
        }
        if ($process.HasExited) { throw 'Player 1 closed before the world opened.' }
        Start-Sleep -Milliseconds 100
    } while ([DateTime]::UtcNow -lt $deadline)
    throw 'Player 1 could not open the world. Check its window or use Open Logs.'
}

function Start-Players {
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Extract the whole Windows build together. Missing $exe" }
    $session = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH-mm-ss-fffZ') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    if ($Action -eq 'Join') {
        $current = Get-ActiveSession
        $slots = @(1)
        if ($current) {
            $session = $current.Name
            $slots = @(1..$maxPlayers | Where-Object { $_ -notin $current.Occupied } | Select-Object -First 1)
            if (!$slots.Count) { throw "All $maxPlayers player slots are already in use." }
        }
    } elseif ($Action -eq 'PlayAllHeadless') { $slots = 1..$maxPlayers }
    elseif ($Action -eq 'Play2') { $slots = 1..2 } else { $slots = 1..4 }

    foreach ($slot in $slots) {
        $options = @()
        if ($Headless) { $options += '--headless' }
        if ($VerificationScript) {
            $options += @('--max-fps', '60', '--script', ('"' + $VerificationScript + '"'))
        } elseif ($QuitAfter) { $options += @('--max-fps', '60', '--quit-after', $QuitAfter) }
        $options += @('--', "--instance=$slot", '--autojoin', "--session=$session")
        if ($VerificationScript) { $options += "--roster-frames=$QuitAfter" }
        $env:HAZELETT_LAUNCH_ARGS = $options -join ' '
        $start = @{ FilePath = $exe; WorkingDirectory = $PSScriptRoot; ArgumentList = $options; PassThru = $true }
        if ($Headless) { $start.WindowStyle = 'Hidden' }
        $process = Start-Process @start
        $children[$slot] = @{ Process = $process; Session = $session }
        if ($slot -eq 1 -and $slots.Count -gt 1) { Wait-HostReady $process $session }
    }
    # Hold the launch mutex until another Join can identify every new process.
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    foreach ($slot in $slots) {
        $child = $children[$slot]
        do {
            foreach ($root in $roots) {
                $path = Join-Path $root "$session\instance-$slot.log"
                $record = Get-LastStartup $path
                if ($record -and $record.Pid -eq $child.Process.Id) { $child.Path = $path; break }
            }
            if ($child.Path) { break }
            if ($child.Process.HasExited -or [DateTime]::UtcNow -ge $deadline) {
                throw "Player $slot did not write a startup record."
            }
            Start-Sleep -Milliseconds 75
        } while ($true)
    }
}

function Write-AbnormalExit($child, $slot, $exitCode) {
    $stamp = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    $prefix = "[instance=$slot] "
    $message = "$stamp [ERROR] " + $prefix + "Process exited with code $exitCode."
    [Console]::Error.WriteLine($message)
    # Native faults can happen before the autoload opens its file.
    foreach ($root in $roots) {
        $directory = Join-Path $root $child.Session
        $path = Join-Path $directory "instance-$slot.log"
        if (Test-Path -LiteralPath $root -PathType Leaf) { continue }
        try {
            [void][IO.Directory]::CreateDirectory($directory)
            $text = $message + [Environment]::NewLine
            if ($root -eq $roots[1] -and ![IO.File]::Exists($path)) {
                $text = "$stamp [WARN] " + $prefix + "Using user://logs because the executable folder is not writable." + [Environment]::NewLine + $text
            }
            [IO.File]::AppendAllText($path, $text)
            return
        } catch [IO.IOException] { continue } catch [UnauthorizedAccessException] { continue }
    }
    [Console]::Error.WriteLine("Could not append crash status to either log folder.")
}

function Watch-Players {
    $failed = $false
    while ($children.Count) {
        foreach ($slot in @($children.Keys)) {
            $child = $children[$slot]
            if (!$child.Process.HasExited) { continue }
            $exitCode = $child.Process.ExitCode
            if ($exitCode -ne 0) {
                $failed = $true
                Write-AbnormalExit $child $slot $exitCode
            }
            $child.Process.Dispose()
            $children.Remove($slot)
        }
        if ($children.Count) { Start-Sleep -Milliseconds 200 }
    }
    if ($failed) { throw 'A game process ended unexpectedly. See the session logs.' }
}

try {
    # Simultaneous double-clicks must allocate distinct live slots.
    $mutex = [Threading.Mutex]::new($false, 'Local\HazelettVillageLocalLaunch')
    try {
        try { $locked = $mutex.WaitOne(60000) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'Another launcher is still starting a session.' }
        try {
            if ($Action -eq 'Logs') { $sessionZip = Save-LatestLogs } else { Start-Players }
        } finally { $mutex.ReleaseMutex() }
    } finally {
        $mutex.Dispose()
        Watch-Players
    }
    if ($Action -eq 'Logs') {
        Write-Output "Saved $sessionZip"
        if (!$NoOpen) { Show-SessionFolder $sessionZip }
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    if ($Interactive) {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show($_.Exception.Message, 'Hazelett Village')
    }
    exit 1
}
