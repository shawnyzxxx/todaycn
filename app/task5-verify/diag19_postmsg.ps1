# TASK-05 诊断 v19：PostMessage 客户区鼠标点击验证（tab 切换）—— PostMessage 全链路可行性判定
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
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    public static void PostClickAbs(IntPtr h, int clientX, int clientY) {
        IntPtr lp = (IntPtr)(((clientY & 0xFFFF) << 16) | (clientX & 0xFFFF));
        PostMessage(h, 0x0200, IntPtr.Zero, lp);           // WM_MOUSEMOVE
        System.Threading.Thread.Sleep(60);
        PostMessage(h, 0x0201, (IntPtr)1, lp);             // WM_LBUTTONDOWN
        System.Threading.Thread.Sleep(80);
        PostMessage(h, 0x0202, IntPtr.Zero, lp);           // WM_LBUTTONUP
        System.Threading.Thread.Sleep(200);
    }
    public static void PostChar(IntPtr h, char c) {
        PostMessage(h, 0x0102, (IntPtr)c, (IntPtr)1);
        System.Threading.Thread.Sleep(30);
    }
    public static void PostEnter(IntPtr h) {
        PostMessage(h, 0x0100, (IntPtr)0x0D, (IntPtr)1);
        PostMessage(h, 0x0102, (IntPtr)0x0D, (IntPtr)1);
        PostMessage(h, 0x0101, (IntPtr)0x0D, (IntPtr)1);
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

function Save-Win($path, $rect) {
    $bmp = New-Object System.Drawing.Bitmap(($rect.R-$rect.L), ($rect.B-$rect.T))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size(($rect.R-$rect.L), ($rect.B-$rect.T))))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$iso = Join-Path $env:TEMP "todaycn-task5-diag19"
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
[T5W32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
$stamp = Get-Date -Format "HHmmss"

# 初始截图（任务页）
$beforePng = Join-Path $OutDir "task5_diag19_before_$stamp.png"
Save-Win $beforePng $rect

# UIA 获取客户区原点：用 GetClientRect 与 GetWindowRect 差值
$cr = New-Object T5W32+RECT
[void][T5W32]::GetClientRect($hwnd, [ref]$cr)
$originX = $rect.L  # 无边框部分（egui 窗口通常无 resize 边框装饰的边为 0）
$originY = $rect.T
# 更准确：找 UIA「记忆」tab 中心 -> 转客户区坐标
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
$absX = [int]($mb.X + $mb.Width/2); $absY = [int]($mb.Y + $mb.Height/2)
Write-Output "tab_abs=($absX,$absY) win_rect=($($rect.L),$($rect.T),$($rect.R),$($rect.B)) client=($($cr.R),$($cr.B))"

# 客户区坐标 = 绝对坐标 - 窗口原点（先假设边框 8px 标题 31px 已含在 abs-relative 差里）
# 用 ClientToScreen 反推更准：直接尝试 (absX - rect.L, absY - rect.T) 减边框：eframe 使用无边框风格吗？
$clientX = $absX - $rect.L
$clientY = $absY - $rect.T
Write-Output "tab_client=($clientX,$clientY)"

# PostMessage 点击「记忆」tab（客户区坐标，包含边框修正-8,-31）
$offsetX = 8; $offsetY = 31
[T5W32]::PostClickAbs($hwnd, ($clientX - $offsetX), ($clientY - $offsetY))
Start-Sleep -Milliseconds 1500

$afterPng = Join-Path $OutDir "task5_diag19_after_$stamp.png"
Save-Win $afterPng $rect
$b1 = New-Object System.Drawing.Bitmap($beforePng)
$b2 = New-Object System.Drawing.Bitmap($afterPng)
$diffPx = 0; $total = 0
for ($y = 0; $y -lt $b1.Height; $y += 4) {
    for ($x = 0; $x -lt $b1.Width; $x += 4) {
        $total++
        $c1 = $b1.GetPixel($x, $y); $c2 = $b2.GetPixel($x, $y)
        $d = [Math]::Abs($c1.R-$c2.R) + [Math]::Abs($c1.G-$c2.G) + [Math]::Abs($c1.B-$c2.B)
        if ($d -gt 30) { $diffPx++ }
    }
}
$b1.Dispose(); $b2.Dispose()
Write-Output "postmessage_click_diff=$diffPx/$total ($([Math]::Round($diffPx*100.0/$total,2))%)"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0