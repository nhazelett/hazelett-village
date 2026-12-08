. "$PSScriptRoot\desktop.ps1"
$build = (Resolve-Path stage).Path
$out = (New-Item -ItemType Directory -Force evidence\walkthrough).FullName
$env:HV_EVIDENCE = $out
function Reports($label,$slots=1..4) {
    Wait-For {
        if (Get-ChildItem $out -Filter 'failure-*.json') { throw "Control failure: $((Get-Content $out\failure-*.json) -join ',')" }
        $missing = @($slots | Where-Object { !(Test-Path (Join-Path $out "$label-$_.json")) })
        !$missing.Count
    } "$label in $slots" | Out-Null
}
function Flag($name) { [IO.File]::WriteAllText((Join-Path $out $name),'go') }
try {
    Shell-Open (Join-Path $build 'Play 4 Local.bat')
    Reports ready
    foreach ($n in 1..4) { Check (Game-Window $n) "Missing visible Player $n window" }
    $rects = @(1..4 | ForEach-Object { ,(Get-Content -Raw "$out\ready-$_.json" | ConvertFrom-Json) })
    $xy = @($rects | ForEach-Object { $_[1] }); Check (@($xy | Select-Object -Unique).Count -eq 4) 'Overlapping tiles'
    $p = @($xy | ForEach-Object { ,([regex]::Matches($_,'-?\d+') | ForEach-Object { [int]$_.Value }) })
    Check ($p[0][0] -eq $p[2][0] -and $p[1][0] -eq $p[3][0] -and $p[0][1] -eq $p[1][1] -and $p[2][1] -eq $p[3][1] -and $p[1][0] -gt $p[0][0] -and $p[2][1] -gt $p[0][1]) 'Wrong 2x2 grid'
    Write-Output "1. Four native windows tiled: $xy"
    Flag go
    Reports controls
    Reports all-see-fire
    $goal = Get-Content -Raw "$out\goal-2.json" | ConvertFrom-Json
    Check ([Math]::Sqrt($goal[0]*$goal[0]+$goal[2]*$goal[2]) -lt 1.9) "Player 2 missed the fire"
    Write-Output '2-3. Four sets of controls, four labels/colors, 12 moving remote views and four matching views of the campfire passed.'
    Close-Player 3
    Reports left @(1,2,4)
    Flag join-again
    Shell-Open (Join-Path $build 'Join Local.bat')
    Reports returned
    Write-Output '4. Closed Player 3; all three remaining views showed the departure. Join Local restored their place in all four views.'
    foreach ($n in 4,3,2,1) { Close-Player $n }
    Flag second-session
    Shell-Open (Join-Path $build 'Play 4 Local.bat')
    Reports restored
    Write-Output '5. After full close/relaunch all sixteen displayed positions and headings matched.'
    Shell-Open (Join-Path $build 'Open Logs.bat')
    $session = Get-ChildItem "$build\logs" -Directory | Sort-Object Name -Descending | Select-Object -First 1
    $zip = Join-Path $session.FullName 'latest-session.zip'
    Wait-For {Test-Path -LiteralPath $zip} 'latest-session.zip' | Out-Null
    $browser = Wait-For {
        $h=[VillageDesktop]::Window('Hazelett Village - Session logs')
        if ($h -ne [IntPtr]::Zero) {return "Dialog:$h"}
        try {
            $shell = New-Object -ComObject Shell.Application
            foreach ($win in $shell.Windows()) {
                if ($win.Document.Folder.Self.Path -eq $session.FullName) {
                    if ($win.Document.SelectedItems().Item(0).Name -like 'latest-session*') {return "Explorer:$($win.HWND)"}
                }
            }
        } catch {}
    } 'opened session folder and selected ZIP' 30
    if ($browser -like 'Dialog:*') {
        $handle = [IntPtr]([long]($browser.Split(':')[1]))
        $element = [Windows.Automation.AutomationElement]::FromHandle($handle)
        $items = $element.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
        $names = @($items | ForEach-Object {$_.Current.Name})
        $native = [VillageDesktop]::Text($handle)
        ($names + $native) | Set-Content "$out\folder-ui.txt"
        Check (($names + $native -join '|') -match 'latest-session' -and (($names + $native -join '|') -match [regex]::Escape($session.Name) -or ($names -match 'instance-1' -and $names -match 'world'))) 'File dialog did not show the session files'
        [void][VillageDesktop]::PostMessage($handle,273,[IntPtr]2,[IntPtr]::Zero)
    }
    $files = @('events.jsonl','world.json') + @(1..4 | ForEach-Object {"instance-$_.log"})
    $unpacked = Join-Path $out 'support-bundle'
    Expand-Archive -LiteralPath $zip -DestinationPath $unpacked
    Check (@(Get-ChildItem $unpacked -File).Count -eq 6) 'Support ZIP should contain six files'
    $utf8 = New-Object Text.UTF8Encoding($false,$true)
    foreach ($file in $files) {
        $snapshot = Join-Path $unpacked $file
        $text = $utf8.GetString([IO.File]::ReadAllBytes($snapshot))
        Check ($text.Length -gt 10) "Unreadable $file"
        if ($file -in 'events.jsonl','world.json') {
            $source = Join-Path $env:APPDATA "Godot\app_userdata\Hazelett Village\worlds\hazelett\$file"
            Check ((Get-FileHash $snapshot).Hash -eq (Get-FileHash $source).Hash) "Wrong source $file"
        }
        if ($file -like 'instance*') {Check ($text -match 'game=v0\.1\.6') "Build version missing in $file"}
    }
    $pad = Start-Process notepad.exe -ArgumentList ('"'+(Join-Path $session.FullName 'events.jsonl')+'"') -PassThru
    Wait-For {$pad.Refresh(); if ($pad.MainWindowTitle -like '*events*') {$true}} 'Notepad event log' 20 | Out-Null
    $bodyText = [VillageDesktop]::Text($pad.MainWindowHandle)
    Check ($bodyText -match '"verb"' -and $bodyText -match 'world_created') 'Notepad did not display the world events'
    [void]$pad.CloseMainWindow()
    Write-Output "6. $browser opened the dated folder. Notepad displayed world events. Four UTF-8 logs, events.jsonl, world.json and the matching ZIP passed."
    Close-Player 1
    Reports menu @(2,3,4)
    Start-Sleep -Milliseconds 850
    foreach ($n in 2,3,4) {Close-Player $n}
    Write-Output 'Menu displayed v0.1.6 after host closed.'
} finally {
    Write-Output "Observed stages: $((Get-ChildItem $out -Filter '*.json').Name -join ', ')"
    if (Test-Path "$build\logs") {
        foreach ($path in (Get-ChildItem "$build\logs\*\instance-*.log")) {
            Write-Output "$($path.Directory.Name)/$($path.Name)"
            Get-Content -LiteralPath $path.FullName | Select-String 'Acceptance |ERROR|WARN|GPU=|FPS=' | Select-Object -Last 12 | ForEach-Object {Write-Output $_.Line}
        }
        Copy-Item -LiteralPath "$build\logs" -Destination "$out\sessions" -Recurse -Force }
}
