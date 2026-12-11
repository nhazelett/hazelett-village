$ErrorActionPreference = 'Stop'

function Get-UserFolders {
    $shell = New-Object -ComObject Shell.Application
    $downloads = $shell.NameSpace('shell:Downloads')
    if (!$downloads) { throw 'Windows could not find your Downloads folder.' }
    return @{
        Downloads = $downloads.Self.Path
        Documents = [Environment]::GetFolderPath('MyDocuments')
        Desktop = [Environment]::GetFolderPath('DesktopDirectory')
    }
}

function Assert-ChildPath($parent, $path) {
    $prefix = [IO.Path]::GetFullPath($parent).TrimEnd('\') + '\'
    if (![IO.Path]::GetFullPath($path).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Unexpected path outside $parent."
    }
}

function Move-PackageEntry($from, $to) {
    # A launcher watching the last game can take a moment to release its working directory.
    for ($attempt = 0; ; $attempt++) {
        try {
            if ([IO.Directory]::Exists($from)) { [IO.Directory]::Move($from, $to) }
            else { [IO.File]::Move($from, $to) }
            return
        }
        catch [IO.IOException] {
            if ($attempt -ge 25) { throw }
            Start-Sleep -Milliseconds 200
        }
    }
}

function Confirm-GameClose($copies) {
    Add-Type -AssemblyName System.Windows.Forms
    $answer = [Windows.Forms.MessageBox]::Show(
        "Close $($copies.Count) running game window(s) and update? The host will save the world.",
        'Update Hazelett Village', 'YesNo', 'Question', 'Button2')
    return $answer -eq 'Yes'
}

function Write-GameShortcuts($desktop, $game) {
    $shell = New-Object -ComObject WScript.Shell
    foreach ($label in 'Play 4 Local','Play 2 Local','Open Logs','Update Game') {
        $name = if ($label -eq 'Play 4 Local') { 'Hazelett Village - Play 4 Local' } else { $label }
        $link = $shell.CreateShortcut((Join-Path $desktop "$name.lnk"))
        $link.TargetPath = Join-Path $game "$label.bat"
        $link.WorkingDirectory = $game
        $link.IconLocation = (Join-Path $game 'Hazelett Village.exe') + ',0'
        $link.Save()
    }
}

function Install-Game($folders) {
    foreach ($key in 'Downloads','Documents','Desktop') {
        if (![IO.Path]::IsPathRooted($folders[$key]) -or ![IO.Directory]::Exists($folders[$key])) {
            throw "Windows could not open your $key folder."
        }
    }
    $downloads = @(Get-ChildItem -LiteralPath $folders.Downloads -File -Filter 'Hazelett-Village*.zip' |
        Where-Object { $_.Name -match '^Hazelett-Village(?:[- (._].*)?\.zip$' -and !$_.LinkType } |
        Sort-Object LastWriteTimeUtc, CreationTimeUtc, Name -Descending)
    $zip = $downloads | Where-Object Name -like 'Hazelett-Village-Windows-x64*.zip' | Select-Object -First 1
    if (!$zip) { throw 'Download the Hazelett-Village-Windows-x64 ZIP from GitHub into Downloads, then run Update Game again.' }
    $family = Join-Path $folders.Documents 'Hazelett Village'
    $game = Join-Path $family 'Game'
    Assert-ChildPath $folders.Documents $game
    foreach ($path in $family, $game) {
        if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path -Force).LinkType) {
            throw "The installation folder is a link: $path"
        }
    }
    [void][IO.Directory]::CreateDirectory($family)
    $work = Join-Path $family ('.update-' + [Guid]::NewGuid().ToString('N'))
    $new = Join-Path $work 'new'
    $old = Join-Path $work 'previous'
    Assert-ChildPath $family $work
    [void][IO.Directory]::CreateDirectory($new)
    $previousEntries = @()
    $installedEntries = @()
    $published = $false
    $restored = $false
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip.FullName, $new)
        foreach ($file in 'Hazelett Village.exe','Play 4 Local.bat','Play 2 Local.bat','Join Local.bat','Open Logs.bat','Update Game.bat','LocalSession.ps1','UpdateGame.ps1','How to play.txt','version.txt','player_colors.json') {
            $item = Get-Item -LiteralPath (Join-Path $new $file) -ErrorAction SilentlyContinue
            if (!$item -or $item.PSIsContainer -or !$item.Length) { throw "This ZIP is missing $file. Download a fresh Windows build." }
        }
        $version = [IO.File]::ReadAllText((Join-Path $new 'version.txt')).Trim()
        if ($version -notmatch '^v\d+\.\d+\.\d+$') { throw 'This build has an unreadable version number.' }
        $receipt = '.village-package.json'
        if ((Test-Path -LiteralPath (Join-Path $new 'logs')) -or (Test-Path -LiteralPath (Join-Path $new $receipt))) {
            throw 'This ZIP contains reserved installation files. Download a fresh Windows build.'
        }
        $package = @(Get-ChildItem -LiteralPath $new -Force | ForEach-Object Name)
        [IO.File]::WriteAllText((Join-Path $new $receipt), (ConvertTo-Json -InputObject $package -Compress))
        $running = @(Get-Process -Name 'Hazelett Village' -ErrorAction SilentlyContinue)
        if ($running.Count) {
            if (!(Confirm-GameClose $running)) { return }
            foreach ($p in $running) { if (!$p.HasExited) { [void]$p.CloseMainWindow() } }
            # One shared deadline: a busy PC (or eight windows on a slow one) can
            # take a while to save and close every copy.
            $deadline = [DateTime]::UtcNow.AddSeconds(90)
            foreach ($p in $running) {
                $left = [int][Math]::Max(0, ($deadline - [DateTime]::UtcNow).TotalMilliseconds)
                if (!$p.WaitForExit($left)) { throw 'A game window is still open. Close it, then run Update Game again.' }
            }
        }
        if ([IO.Directory]::Exists($game)) {
            $managed = @('Hazelett Village.exe','Hazelett Village.pck','Play 4 Local.bat','Play 2 Local.bat','Join Local.bat','Open Logs.bat','LocalSession.ps1','Update Game.bat','UpdateGame.ps1','How to play.txt','version.txt','player_colors.json')
            $prior = Join-Path $game $receipt
            if ([IO.File]::Exists($prior)) { $managed = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($prior)) }
            # Windows can keep the installation directory open after the last window
            # closes. Keep its identity and replace only the shipped package entries.
            $owned = @(Get-ChildItem -LiteralPath $game -Force | Where-Object {
                $_.Name -ne 'logs' -and ($_.Name -in $managed -or $_.Name -eq $receipt)
            })
            foreach ($entry in (Get-ChildItem -LiteralPath $new -Force)) {
                $dest = Join-Path $game $entry.Name
                Assert-ChildPath $game $dest
                if ((Test-Path -LiteralPath $dest) -and $entry.Name -notin $owned.Name) {
                    throw "The new build conflicts with your file $($entry.Name)."
                }
            }
            Assert-ChildPath $work $old
            [void][IO.Directory]::CreateDirectory($old)
            foreach ($entry in $owned) {
                $dest = Join-Path $old $entry.Name
                Assert-ChildPath $game $entry.FullName
                Assert-ChildPath $old $dest
                Move-PackageEntry $entry.FullName $dest
                $previousEntries += $entry.Name
            }
            foreach ($entry in (Get-ChildItem -LiteralPath $new -Force)) {
                $dest = Join-Path $game $entry.Name
                Assert-ChildPath $new $entry.FullName
                Assert-ChildPath $game $dest
                Move-PackageEntry $entry.FullName $dest
                $installedEntries += $entry.Name
            }
        } else {
            # The family may have already played from their first extracted copy.
            $looseLogs = Join-Path $PSScriptRoot 'logs'
            if (Test-Path -LiteralPath $looseLogs -PathType Container) {
                Copy-Item -LiteralPath $looseLogs -Destination (Join-Path $new 'logs') -Recurse
            }
            Move-PackageEntry $new $game
            $published = $true
        }
        Write-GameShortcuts $folders.Desktop $game
        $restored = $true
    } catch {
        if ($published) { Move-PackageEntry $game $new }
        foreach ($name in $installedEntries) {
            $source = Join-Path $game $name
            $dest = Join-Path $new $name
            Assert-ChildPath $game $source
            Assert-ChildPath $new $dest
            Move-PackageEntry $source $dest
        }
        foreach ($name in $previousEntries) {
            $source = Join-Path $old $name
            $dest = Join-Path $game $name
            Assert-ChildPath $old $source
            Assert-ChildPath $game $dest
            Move-PackageEntry $source $dest
        }
        $restored = $true
        throw
    } finally {
        # Keep the recovery copy if Windows itself prevented a rollback.
        if ($restored -or ![IO.Directory]::Exists($old)) {
            Assert-ChildPath $family $work
            Remove-Item -LiteralPath $work -Recurse -Force
        }
    }
    foreach ($file in $downloads) {
        if ($file.FullName -ne $zip.FullName -and $file.LastWriteTimeUtc -ge $zip.LastWriteTimeUtc) { continue }
        Assert-ChildPath $folders.Downloads $file.FullName
        $current = Get-Item -LiteralPath $file.FullName -ErrorAction SilentlyContinue
        if ($current -and !$current.PSIsContainer -and !$current.LinkType -and $file.Length -eq $current.Length -and $file.LastWriteTimeUtc -eq $current.LastWriteTimeUtc) {
            Remove-Item -LiteralPath $file.FullName
        }
    }
    return "Updated to $version"
}

if ($MyInvocation.InvocationName -ne '.') {
    Add-Type -AssemblyName System.Windows.Forms
    $mutex = [Threading.Mutex]::new($false, 'Local\HazelettVillageLocalLaunch')
    try {
        try { $locked = $mutex.WaitOne(30000) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'Another launcher is busy. Try Update Game again in a moment.' }
        try { $result = Install-Game (Get-UserFolders) } finally { $mutex.ReleaseMutex() }
        if ($result) { [void][Windows.Forms.MessageBox]::Show($result, 'Hazelett Village', 'OK', 'Information') }
    } catch {
        [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Update Hazelett Village', 'OK', 'Error')
        exit 1
    } finally { $mutex.Dispose() }
}
