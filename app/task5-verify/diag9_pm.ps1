# TASK-05 诊断 v9：键盘注入对照实验
# A. 记事本：SendInput 键盘注入是否有效（环境层面）
# B. Today 窗口：PostMessage WM_KEYDOWN/WM_CHAR 直接投递（绕过焦点状态）
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName System.Windows.Forms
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
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(250);
    }
    public static void AltTap() {
        keybd_event(0x12, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60);
        keybd_event(0x12, 0, 2, UIntPtr.Zero); System.Threading.Thread.Sleep(200);
    }
    public static void KeyDown(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(40);
    }
    public static void KeyUp(uint vk) {
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk; u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(40);
    }
    public static void CharAscii(char c) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = 0; d[0].ki.wScan = (ushort)c; d[0].ki.dwFlags = 4;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = 0; u[0].ki.wScan = (ushort)c; u[0].ki.dwFlags = 6;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(25);
    }
    public static void TypeAscii(string s) { foreach (char c in s) CharAscii(c); }
    public static void Enter() { KeyDown(0x0D); KeyUp(0x0D); }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId(); uint tgtT = GetWindowThreadId(h);
        AttachThreadInput(myT, tgtT, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h); SetActiveWindow(h);
        AttachThreadInput(myT, tgtT, false);
        return ok;
    }
    // PostMessage 键盘投递：WM_KEYDOWN(0x100)/WM_CHAR(0x102)/WM_KEYUP(0x101)
    public static void PostChar(IntPtr h, char c) {
        PostMessage(h, 0x0102, (IntPtr)c, (IntPtr)1); // WM_CHAR
    }
    public static void PostEnter(IntPtr h) {
        PostMessage(h, 0x0100, (IntPtr)0x0D, (IntPtr)1); // WM_KEYDOWN
        PostMessage(h, 0x0102, (IntPtr)0x0D, (IntPtr)1); // WM_CHAR
        PostMessage(h, 0x0101, (IntPtr)0x0D, (IntPtr)1); // WM_KEYUP
    }
    public static void PostClick(IntPtr h, int x, int y) {
        IntPtr lp = (IntPtr)((y << 16) | (x & 0xFFFF));
        PostMessage(h, 0x0201, (IntPtr)1, lp); // WM_LBUTTONDOWN
        PostMessage(h, 0x0202, (IntPtr)0, lp); // WM_LBUTTONUP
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

# ── 实验 A：记事本 + SendInput 键盘注入 ──
$np = Start-Process notepad.exe -PassThru
Start-Sleep -Seconds 3
$np.Refresh()
$npr = New-Object T5W32+RECT
$nprOk = [T5W32]::GetWindowRect($np.MainWindowHandle, [ref]$npr)
[T5W32]::ForceForeground($np.MainWindowHandle)
Start-Sleep -Milliseconds 500
[T5W32]::TypeAscii("notepad-sendinput-ok")
Start-Sleep -Milliseconds 600
# UIA 读记事本 Edit 的值
$notext = ""
try {
    $rootN = [System.Windows.Automation.AutomationElement]::RootElement
    $condN = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty, $np.Id)
    $nwin = $rootN.FindFirst([System.Windows.Automation.TreeScope]::Children, $condN)
    if ($nwin) {
        $condDoc = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Document)
        $doc = $nwin.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condDoc)
        if ($doc) {
            $tp = $doc.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)
            $notext = $tp.DocumentRange.GetText(200)
        }
    }
} catch { $notext = "UIA_FAIL" }
Write-Output "A_notePad_rect_ok=$nprOk text='$notext'"
Stop-Process -Id $np.Id -Force -ErrorAction SilentlyContinue

# ── 实验 B：Today + PostMessage 键盘投递 ──
$iso = Join-Path $env:TEMP "todaycn-task5-diag9"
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

# PostMessage 投递 'hello-pm' 到 Today 窗口（无需焦点，直接进消息队列）
[void][T5W32]::ForceForeground($hwnd)
Start-Sleep -Milliseconds 300
foreach ($ch in "hello-pm".ToCharArray()) { [T5W32]::PostChar($hwnd, $ch) }
Start-Sleep -Milliseconds 300
# 再 UIA 读 Edit 的 Value
$rootB = [System.Windows.Automation.AutomationElement]::RootElement
$condB = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty, $hwnd.ToInt32())
$bwin = $rootB.FindFirst([System.Windows.Automation.TreeScope]::Children, $condB)
$bval = "NO_EDIT"
if ($bwin) {
    $condE = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Edit)
    $bedit = $bwin.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condE)
    if ($bedit) {
        try { $bval = $bedit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value } catch { $bval = "NO_VP" }
    }
}
Write-Output "B_postmessage_edit_value='$bval'"

# PostMessage 点击 Edit 中心，让 egui 拿到点击（PostMessage 路径不依赖物理鼠标）
$bEdit2 = $null
if ($bwin) {
    $condE2 = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Edit)
    $bEdit2 = $bwin.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condE2)
}
if ($bEdit2) {
    $br2 = $bEdit2.Current.BoundingRectangle
    $lx = [int]($br2.X + $br2.Width/2); $ly = [int]($br2.Y + $br2.Height/2)
    [T5W32]::PostClick($hwnd, $lx - $rect.L, $ly - $rect.T)
    Start-Sleep -Milliseconds 400
}
# 点击后重新 PostMessage 字符
foreach ($ch in "pm2".ToCharArray()) { [T5W32]::PostChar($hwnd, $ch) }
Start-Sleep -Milliseconds 300

# PostMessage Enter 触发 send
[T5W32]::PostEnter($hwnd)
Start-Sleep -Milliseconds 2500
$sidecar = Join-Path $iso "Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
$before0 = Get-MsgCount; Start-Sleep -Seconds 2; $before = Get-MsgCount
$deadline = [DateTime]::Now.AddSeconds(30)
$after = $before
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 800
    $after = Get-MsgCount
    if ($after -ne $before) { break }
}
Write-Output "B_delta_after_pm_enter=$($after - $before) before=$before after=$after"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0