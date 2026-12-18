# TASK-05 诊断 v14：客户区点击有效性验证 —— 点击「记忆」tab 后截图对比
# 若点击有效，右栏应从「任务」页切换为「记忆」页（内容明显不同）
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
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetActiveWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(300);
    }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId(); uint tgtT = GetWindowThreadId(h);
        AttachThreadInput(myT, tgtT, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h); SetActiveWindow(h);
        AttachThreadInput(myT, tgtT, false);
        return ok;
    }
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
$iso = Join-Path $env:TEMP "todaycn-task5-diag14"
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
[void][T5W32]::ForceForeground($hwnd)
Start-Sleep -Milliseconds 500

function Save-Win($path) {
    $bmp = New-Object System.Drawing.Bitmap(($rect.R-$rect.L), ($rect.B-$rect.T))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size(($rect.R-$rect.L), ($rect.B-$rect.T))))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
$stamp = Get-Date -Format "HHmmss"

# 任务页基线截图
$beforePng = Join-Path $OutDir "task5_diag14_before_$stamp.png"
Save-Win $beforePng

# UIA 定位「记忆」tab 按钮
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
$mb = $memBtn.Current.BoundingRectangle
$mx = [int]($mb.X + $mb.Width/2); $my = [int]($mb.Y + $mb.Height/2)
Write-Output "memory_tab_center=($mx,$my) rect=($($mb.X),$($mb.Y),$($mb.Width)x$($mb.Height))"

# 物理点击「记忆」tab
[T5W32]::Click($mx, $my)
Start-Sleep -Milliseconds 1200

# 点击后截图
$afterPng = Join-Path $OutDir "task5_diag14_after_$stamp.png"
Save-Win $afterPng

# 像素差异对比（右栏区域）
$b1 = New-Object System.Drawing.Bitmap($beforePng)
$b2 = New-Object System.Drawing.Bitmap($afterPng)
$diffPx = 0; $total = 0
$diffStartX = [int](380 * 1.0)  # rail 右侧 -> 内容区
for ($y = 0; $y -lt $b1.Height; $y += 4) {
    for ($x = $diffStartX; $x -lt $b1.Width; $x += 4) {
        $total++
        $c1 = $b1.GetPixel($x, $y); $c2 = $b2.GetPixel($x, $y)
        $d = [Math]::Abs($c1.R-$c2.R) + [Math]::Abs($c1.G-$c2.G) + [Math]::Abs($c1.B-$c2.B)
        if ($d -gt 30) { $diffPx++ }
    }
}
$b1.Dispose(); $b2.Dispose()
Write-Output "content_area_diff_px=$diffPx / $total (ratio=$([Math]::Round($diffPx * 100.0 / $total, 2))%)"
Write-Output "before=$beforePng after=$afterPng"

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0