# TASK-05 诊断 v15：UIA InvokePattern 切换 tab + 会话环境检查
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName System.Drawing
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

# ── 会话环境检查 ──
$sid = (Get-Process -Id $PID).SessionId
$explorerSid = (Get-Process explorer -ErrorAction SilentlyContinue | Select-Object -First 1).SessionId
$upLock = (Get-Process -Id $PID).SessionId
Write-Output "shell_session=$sid explorer_session=$explorerSid"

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
$iso = Join-Path $env:TEMP "todaycn-task5-diag15"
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
Start-Sleep -Milliseconds 2000

function Save-Win($path) {
    $bmp = New-Object System.Drawing.Bitmap(($rect.R-$rect.L), ($rect.B-$rect.T))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size(($rect.R-$rect.L), ($rect.B-$rect.T))))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
$stamp = Get-Date -Format "HHmmss"
$beforePng = Join-Path $OutDir "task5_diag15_before_$stamp.png"
Save-Win $beforePng

# UIA 找「记忆」tab
$root = [System.Windows.Automation.AutomationElement]::RootElement
$condWin = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty, $hwnd.ToInt32())
$win = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $condWin)
$condBtn = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Button)
$btns = $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condBtn)
$memBtn = $null
foreach ($b in $btns) { if ($b.Current.Name -eq '记忆') { $memBtn = $b; break } }
if (-not $memBtn) { throw "MEMORY_TAB_NOT_FOUND" }

# InvokePattern 尝试
$invokeOk = $false
try {
    $ip = $memBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
    $ip.Invoke()
    $invokeOk = $true
} catch { $invokeOk = $false }
Start-Sleep -Milliseconds 1500
$afterPng = Join-Path $OutDir "task5_diag15_after_$stamp.png"
Save-Win $afterPng

$b1 = New-Object System.Drawing.Bitmap($beforePng)
$b2 = New-Object System.Drawing.Bitmap($afterPng)
$diffPx = 0; $total = 0
for ($y = 0; $y -lt $b1.Height; $y += 4) {
    for ($x = [int](380 * 1.0); $x -lt $b1.Width; $x += 4) {
        $total++
        $c1 = $b1.GetPixel($x, $y); $c2 = $b2.GetPixel($x, $y)
        $d = [Math]::Abs($c1.R-$c2.R) + [Math]::Abs($c1.G-$c2.G) + [Math]::Abs($c1.B-$c2.B)
        if ($d -gt 30) { $diffPx++ }
    }
}
$b1.Dispose(); $b2.Dispose()
Write-Output "invoke_ok=$invokeOk content_diff=$diffPx/$total ($([Math]::Round($diffPx*100.0/$total,2))%)"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0