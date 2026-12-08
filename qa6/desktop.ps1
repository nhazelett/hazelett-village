$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Text;
using System.Runtime.InteropServices;
public class VillageDesktop {
    delegate bool Visit(IntPtr h,IntPtr d);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visit v,IntPtr d);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr host,Visit v,IntPtr d);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr w,StringBuilder s,int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr w,int msg,IntPtr n,StringBuilder s,int flags,int time,out IntPtr result);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w,int msg,IntPtr wParam,IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w,out uint p);
    [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h,int id);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr w);
    [DllImport("user32.dll",EntryPoint="SendMessageTimeoutW")] static extern IntPtr SendClick(IntPtr w,int msg,IntPtr wp,IntPtr lp,int flags,int ms,out IntPtr result);
    [StructLayout(LayoutKind.Sequential)] struct Rect {public int Left,Top,Right,Bottom;}
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w,out Rect r);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")] static extern void mouse_event(uint flags,uint dx,uint dy,uint data,UIntPtr extra);
    public static void Click(IntPtr dialog,int id) {
        IntPtr result, child=GetDlgItem(dialog,id);
        if(child==IntPtr.Zero) {
            string label=id==6?"Yes":id==7?"No":"OK";
            EnumChildWindows(dialog,delegate(IntPtr item,IntPtr data) {
                var s=new StringBuilder(256);IntPtr ignored;
                SendMessageTimeout(item,13,(IntPtr)256,s,2,500,out ignored);
                if(String.Equals(s.ToString().Replace("&","").Trim(),label,StringComparison.OrdinalIgnoreCase)) {child=item;return false;}
                return true;
            },IntPtr.Zero);
        }
        if(child==IntPtr.Zero) throw new InvalidOperationException("No matching button control; descendants: "+Text(dialog));
        SetForegroundWindow(dialog);
        // Click the actual push-button so its control handle and notification reach the dialog.
        Rect box;
        if(GetWindowRect(child,out box) && box.Right>box.Left && box.Bottom>box.Top) {
            SetCursorPos((box.Left+box.Right)/2,(box.Top+box.Bottom)/2);
            mouse_event(2,0,0,0,UIntPtr.Zero);
            mouse_event(4,0,0,0,UIntPtr.Zero);
        } else {
            SendClick(child,0x00f5,IntPtr.Zero,IntPtr.Zero,2,1200,out result);
        }
    }
    public static IntPtr Window(string title) {
        IntPtr found=IntPtr.Zero;
        EnumWindows(delegate(IntPtr h,IntPtr d) {
            var s=new StringBuilder(512); GetWindowText(h,s,512);
            if(IsWindowVisible(h) && s.ToString()==title){found=h; return false;} return true;
        },IntPtr.Zero);
        return found;
    }
    public static string Text(IntPtr w) {
        var items=new List<string>();
        EnumChildWindows(w,delegate(IntPtr h,IntPtr d) {
            var s=new StringBuilder(2048);IntPtr result;
            SendMessageTimeout(h,13,(IntPtr)2048,s,2,1000,out result);
            if(s.Length>0)items.Add(s.ToString());return true;
        },IntPtr.Zero);
        return String.Join("\n",items);
    }
}
'@
function Check($ok, $message) { if (!$ok) { throw $message } }
function Wait-For([scriptblock]$test, $label, [int]$seconds=65) {
    $deadline = [DateTime]::UtcNow.AddSeconds($seconds)
    do { $v = & $test; if ($v) {return $v}; Start-Sleep -Milliseconds 150 } while ([DateTime]::UtcNow -lt $deadline)
    throw "Timed out waiting for $label"
}
function Shell-Open($path) { Invoke-Item -LiteralPath $path }
function Game-Window($slot) {
    $title = "Hazelett Village - Player $slot"
    Get-Process -Name 'Hazelett Village' -ErrorAction SilentlyContinue | Where-Object MainWindowTitle -eq $title | Select-Object -First 1
}
function Close-Player($slot) {
    $process = Game-Window $slot
    Check ($process -and $process.CloseMainWindow()) "Could not close Player $slot"
    Check ($process.WaitForExit(12000)) "Player $slot stayed open"
}
function Click-Dialog($title,$match,[int]$button) {
    $handle = Wait-For { $h=[VillageDesktop]::Window($title); if ($h -ne [IntPtr]::Zero) {$h} } $title 35
    $caption = [VillageDesktop]::Text($handle)
    Check ($caption -match $match) "Unexpected dialog text [$caption] wanted [$match]"
    Write-Output "Windows dialog [$title] $caption"
    [VillageDesktop]::Click($handle,$button)
    Start-Sleep -Milliseconds 300
    if ([VillageDesktop]::Window($title) -eq $handle -and [VillageDesktop]::Text($handle) -match $match) {
        $action = if ($button -eq 6) {'%y'} elseif ($button -eq 7) {'%n'} else {'{ENTER}'}
        $wsh = New-Object -ComObject WScript.Shell
        if ($wsh.AppActivate($title)) { $wsh.SendKeys($action) }
    }
    Wait-For {
        $current = [VillageDesktop]::Window($title)
        $current -eq [IntPtr]::Zero -or $current -ne $handle -or [VillageDesktop]::Text($current) -notmatch $match
    } 'dialog dismissal' 8 | Out-Null
}
