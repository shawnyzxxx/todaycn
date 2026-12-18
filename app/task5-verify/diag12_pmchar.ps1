# TASK-05 诊断 v12：物理点击 + PostMessage WM_CHAR 组合，截图真值验证字符进入输入框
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
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(250);
    }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId(); uint tgtT = GetWindowThreadId(h);
        AttachThreadInput(myT, tgtT, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h); SetActiveWindow(h);
        AttachThreadInput(myT, tgtT, false);
        return ok;
    }
    public static void PostChar(IntPtr h, char c, int extra) {
        PostMessage(h, 0x0102, (IntPtr)c, (IntPtr)extra); // WM_CHAR
    }
    public static void PostEnter(IntPtr h) {
        PostMessage(h, 0x0100, (IntPtr)0x0D, (IntPtr)1); // WM_KEYDOWN
        PostMessage(h, 0x0102, (IntPtr)0x0D, (IntPtr)1); // WM_CHAR
        PostMessage(h, 0x0101, (IntPtr)0x0D, (IntPtr)1); // WM_KEYUP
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
$iso = Join-Path $env:TEMP "todaycn-task5-diag12"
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

# UIA 定位 Edit 中心（屏幕坐标）
$root = [System.Windows.Automation.AutomationElement]::RootElement
$condWin = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty, $hwnd.ToInt32())
$win = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $condWin)
$condEdit = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Edit)
$edit = $win.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condEdit)
$b = $edit.Current.BoundingRectangle
$cx = [int]($b.X + $b.Width/2); $cy = [int]($b.Y + $b.Height/2)
Write-Output "edit_center=($cx,$cy)"

# 1) 物理点击输入框（真实鼠标）
[T5W32]::Click($cx, $cy)
Start-Sleep -Milliseconds 400

# 2) PostMessage WM_CHAR 逐个字符（ASCII 文本，绕过焦点）
$msg = "ping-pm"
foreach ($ch in $msg.ToCharArray()) { [T5W32]::PostChar($hwnd, $ch, 1) }
Start-Sleep -Milliseconds 400

# 3) 截图输入框看字符是否显示
$stamp = Get-Date -Format "HHmmss"
$shot = Join-Path $OutDir "task5_diag12_pmchars_$stamp.png"
$composerTop = $rect.B - 95
$bmp = New-Object System.Drawing.Bitmap(430, 140)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $composerTop, 0, 0, (New-Object System.Drawing.Size(430, 140)))
$g.Dispose(); $bmp.Save($shot, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# 4) PostMessage Enter
[T5W32]::PostEnter($hwnd)
Start-Sleep -Milliseconds 2000

# 5) sidecar 授权判定
$sidecar = Join-Path $iso "Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
$before0 = Get-MsgCount; Start-Sleep -Seconds 2; $before = Get-MsgCount
$deadline = [DateTime]::Now.AddSeconds(20)
$after = $before
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 800
    $after = Get-MsgCount
    if ($after -ne $before) { break }
}
Write-Output "delta=$($after - $before) before=$before after=$after shot=$shot"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0