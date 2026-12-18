# TASK-05 诊断 v3：前台焦点精确验证 + 输入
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
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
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
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(200);
    }
    public static void KeyDown(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(40);
    }
    public static void KeyUp(uint vk) {
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk; u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT))); System.Threading.Thread.Sleep(40);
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
$iso = Join-Path $env:TEMP "todaycn-task5-diag3"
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

# 前台确认循环
$fgOk = $false
for ($i = 0; $i -lt 20; $i++) {
    [void][T5W32]::ForceForeground($hwnd)
    Start-Sleep -Milliseconds 250
    if ([T5W32]::GetForegroundWindow() -eq $hwnd) { $fgOk = $true; break }
}
# AppActivate 兜底
if (-not $fgOk) {
    $w = New-Object -ComObject WScript.Shell
    $r = $w.AppActivate("Today")
    Start-Sleep -Milliseconds 500
    if ([T5W32]::GetForegroundWindow() -eq $hwnd) { $fgOk = $true }
}
Write-Output "foreground_confirmed=$fgOk fg_hwnd=$([T5W32]::GetForegroundWindow()) target_hwnd=$hwnd"

$sidecar = Join-Path $iso "Today\launch-$launch.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
$before0 = Get-MsgCount; Start-Sleep -Seconds 3; $before = Get-MsgCount
if ($before -ne $before0) { Start-Sleep -Seconds 3; $before = Get-MsgCount }

$innerL = $rect.L + 8; $innerT = $rect.T + 31
$innerH = ($rect.B - $rect.T) - 31 - 8
$composerTop = $innerT + $innerH - 67
$inputY = $composerTop + 33
$inputX = $innerL + 150
Write-Output "click=($inputX,$inputY) composerTop=$composerTop"

# 点击 input 区域两次（egui 首次可能是失焦命中外层）
[T5W32]::Click($inputX, $inputY)
Start-Sleep -Milliseconds 300
[T5W32]::Click($inputX, $inputY)
Start-Sleep -Milliseconds 300
# 再确认点击后焦点还在目标窗口（无窗口切换）
Write-Output "after_click_fg=$([T5W32]::GetForegroundWindow())"

# 剪贴板输入
$msg = "在吗？请简单回一句。"
[System.Windows.Forms.Clipboard]::SetText($msg)
[T5W32]::CtrlV()
Start-Sleep -Milliseconds 600

# draft 截图
$stamp = Get-Date -Format "HHmmss"
$shotDraft = Join-Path $OutDir "task5_diag3_draft_$stamp.png"
$bmp = New-Object System.Drawing.Bitmap(420, 130)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $composerTop - 5, 0, 0, (New-Object System.Drawing.Size(420, 130)))
$g.Dispose(); $bmp.Save($shotDraft, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

[T5W32]::Enter()
Start-Sleep -Milliseconds 300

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
$lastAgent = ""; $userText = ""
foreach ($m in @($j.messages)) {
    if ($m.from -eq 'Agent') { $lastAgent = $m.text }
    if ($m.from -eq 'User') { $userText = $m.text }
}
Write-Output (([ordered]@{
    foreground_confirmed = $fgOk
    messages_before = $before; messages_after = $after; delta = $after - $before
    last_user = $userText; last_agent = $lastAgent; app_alive = (-not $p.HasExited)
    shot_draft = $shotDraft
} | ConvertTo-Json))
Set-Content -Path (Join-Path $OutDir "task5_diag3_report.json") -Value ((Get-Content $sidecar -Raw -Encoding UTF8)) -Encoding UTF8
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0