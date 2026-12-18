# TASK-05 诊断 v2：输入链路（焦点 -> 剪贴板输入 -> 截图验证 draft -> Enter）
# 只负责把一条消息真正从 UI 发出去并验证 sidecar +2，不做网络断言。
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
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(120);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(60);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(150);
    }
    public static void KeyDown(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(30);
    }
    public static void KeyUp(uint vk) {
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk; u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(30);
    }
    public static void CtrlV() { KeyDown(0x11); KeyDown(0x56); KeyUp(0x56); KeyUp(0x11); }
    public static void Enter() { KeyDown(0x0D); KeyUp(0x0D); }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId();
        uint tgtT = GetWindowThreadId(h);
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
    $script:h = [IntPtr]::Zero
    $script:pid = $p.Id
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
$iso = Join-Path $env:TEMP "todaycn-task5-diag2"
if (Test-Path $iso) { Remove-Item $iso -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $iso "Today") -Force | Out-Null
$srcIni = Join-Path $env:LOCALAPPDATA "Today\Today CN.ini"
Copy-Item $srcIni (Join-Path $iso "Today\Today CN.ini")

$launch = "aaaaaaaa-1111-2222-3333-444444444444"
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = $launch
$p = [System.Diagnostics.Process]::Start($psi)

$rect = New-Object T5W32+RECT
$hwnd = [IntPtr]::Zero
$stable = $false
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
[T5W32]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
$fg = [T5W32]::ForceForeground($hwnd)
Start-Sleep -Milliseconds 700

$sidecar = Join-Path $iso "Today\launch-$launch.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }

# 基线（等「到点了」触发落盘稳定）
$before0 = Get-MsgCount; Start-Sleep -Seconds 3; $before = Get-MsgCount
if ($before -ne $before0) { Start-Sleep -Seconds 3; $before = Get-MsgCount }

# 布局坐标（inner 左上 = rect.L+8, rect.T+31；rail 宽 380；composer 高 67）
$innerL = $rect.L + 8; $innerT = $rect.T + 31
$innerH = ($rect.B - $rect.T) - 31 - 8
$composerTop = $innerT + $innerH - 67
$inputY = $composerTop + 33
Write-Output "layout: innerL=$innerL innerT=$innerT innerH=$innerH composerTop=$composerTop inputY=$inputY rect=$($rect.L),$($rect.T),$($rect.R),$($rect.B)"

# 1) 点击输入框（x 取 rail 内 150，落在输入框中部靠左）
$inputX = $innerL + 150
[T5W32]::Click($inputX, $inputY)
Start-Sleep -Milliseconds 400

# 2) 剪贴板粘贴输入
$msg = "在吗？请简单回一句。"
[System.Windows.Forms.Clipboard]::SetText($msg)
[T5W32]::CtrlV()
Start-Sleep -Milliseconds 500

# 3) 输入后截图验证 draft 已填入
$stamp = Get-Date -Format "HHmmss"
$shotDraft = Join-Path $OutDir "task5_diag2_draft_$stamp.png"
$bmp = New-Object System.Drawing.Bitmap(420, 130)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $composerTop - 5, 0, 0, (New-Object System.Drawing.Size(420, 130)))
$g.Dispose(); $bmp.Save($shotDraft, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# 4) Enter 发送
[T5W32]::Enter()
Start-Sleep -Milliseconds 300

# 5) 轮询等待
$deadline = [DateTime]::Now.AddSeconds(150)
$after = $before
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 1000
    $after = Get-MsgCount
    if ($after -ge $before + 2) { break }
    if ($p.HasExited) { break }
}
$after = Get-MsgCount
$j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
$lastAgent = ""
$userText = ""
foreach ($m in @($j.messages)) {
    if ($m.from -eq 'Agent') { $lastAgent = $m.text }
    if ($m.from -eq 'User') { $userText = $m.text }
}
$report = [ordered]@{
    foreground_ok = $fg
    messages_before = $before
    messages_after = $after
    delta = $after - $before
    last_user = $userText
    last_agent = $lastAgent
    app_alive = (-not $p.HasExited)
    shot_draft = $shotDraft
    sidecar = $sidecar
}
Write-Output ($report | ConvertTo-Json)
Set-Content -Path (Join-Path $OutDir "task5_diag2_report.json") -Value ($report | ConvertTo-Json) -Encoding UTF8
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0