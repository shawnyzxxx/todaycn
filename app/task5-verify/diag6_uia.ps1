# TASK-05 诊断 v6：UIA 可访问性树探查（确认 TextEdit 控件存在与聚焦能力）
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe = (Resolve-Path $Exe).Path
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class T5W32 {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
'@
[T5W32]::SetProcessDPIAware() | Out-Null

function Get-TodayWindow([System.Diagnostics.Process]$p) {
    $script:h = [IntPtr]::Zero; $script:pid = $p.Id
    $cb = [T5W32+EnumProc]{ param($hw, $l)
        $wid = 0
        [void][T5W32]::GetWindowThreadProcessId($hw, [ref]$wid)
        if ($wid -eq $script:pid) {
            $sb = New-Object System.Text.StringBuilder 256
            [void][T5W32]::GetWindowText($hw, $sb, 256)
            if ($sb.ToString() -eq 'Today') { $script:h = $hw; return $false }
        }
        return $true
    }
    [void][T5W32]::EnumWindows($cb, [IntPtr]::Zero)
    return $script:h
}

Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$iso = Join-Path $env:TEMP "todaycn-task5-diag6"
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $iso "Today") -Force | Out-Null
Copy-Item (Join-Path $env:LOCALAPPDATA "Today\Today CN.ini") (Join-Path $iso "Today\Today CN.ini")
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "aaaaaaaa-1111-2222-3333-444444444444"
$p = [System.Diagnostics.Process]::Start($psi)

$rect = New-Object T5W32+RECT
$hwnd = [IntPtr]::Zero; $stable = $false
for ($i = 0; $i -lt 80 -and -not $stable; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h = $p.MainWindowHandle
    if ($h -ne [IntPtr]::Zero) {
        [T5W32]::GetWindowRect($h, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h; $stable = $true }
    }
}
if (-not $stable) { throw "WINDOW_NOT_FOUND pid=$($p.Id)" }
Start-Sleep -Milliseconds 2500

# UIA 根元素：按 hwnd 定位窗口节点，转储子树
$root = [System.Windows.Automation.AutomationElement]::RootElement
$cond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty,
    $hwnd.ToInt32())
$win = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $cond)
if (-not $win) {
    $condPid = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)
    $win = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $condPid)
}
if (-not $win) { throw "UIA_WINDOW_NOT_FOUND hwnd=$hwnd" }
Write-Output "UIA_WINDOW name='$($win.Current.Name)' type=$($win.Current.ControlType.ProgrammaticName)"

# 递归转储：ControlType + Name + IsKeyboardFocusable + AutomationId
function Dump-Node($el, $depth) {
    $pad = '  ' * $depth
    $ct = $el.Current.ControlType.ProgrammaticName
    $nm = $el.Current.Name
    $kf = $el.Current.IsKeyboardFocusable
    $focused = $el.Current.HasKeyboardFocus
    $old = $el.Current.IsOffscreen
    $aid = $el.Current.AutomationId
    Write-Output "$pad$ct | name='$nm' | focusable=$kf focused=$focused offscreen=$old id='$aid'"
    if ($depth -ge 6) { return }
    $children = $el.FindAll([System.Windows.Automation.TreeScope]::Children,
        [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($c in $children) { Dump-Node $c ($depth + 1) }
}
Dump-Node $win 0

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0