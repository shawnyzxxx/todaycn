# TASK-05 诊断 v4：最小输入实验（隔离 剪贴板 vs ASCII 键 vs 焦点）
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
    public static void CharKey(ushort vk, bool shift) {
        if (shift) KeyDown(0x10);
        KeyDown(vk); KeyUp(vk);
        if (shift) KeyUp(0x10);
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
$iso = Join-Path $env:TEMP "todaycn-task5-diag4"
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

$fgOk = $false
for ($i = 0; $i -lt 20; $i++) {
    [void][T5W32]::ForceForeground($hwnd)
    Start-Sleep -Milliseconds 250
    if ([T5W32]::GetForegroundWindow() -eq $hwnd) { $fgOk = $true; break }
}
Write-Output "foreground_confirmed=$fgOk rect=$($rect.L),$($rect.T),$($rect.R),$($rect.B)"

$innerL = $rect.L + 8; $innerT = $rect.T + 31
$innerH = ($rect.B - $rect.T) - 31 - 8
$composerTop = $innerT + $innerH - 67
$inputY = $composerTop + 33

# ---- 实验 A：剪贴板回读一致性 ----
[System.Windows.Forms.Clipboard]::SetText("PING-ASCII-TEST")
$cbBack = [System.Windows.Forms.Clipboard]::GetText()
Write-Output "clipboard_roundtrip=$($cbBack -eq 'PING-ASCII-TEST') value=$cbBack"

# ---- 实验 B：点击后发 ASCII 单键 'A'（VK 0x41，无 Shift）----
[T5W32]::Click($innerL + 150, $inputY)
Start-Sleep -Milliseconds 300
[T5W32]::CharKey(0x41, $false)  # 'a'
Start-Sleep -Milliseconds 600

$stamp = Get-Date -Format "HHmmss"
$shotA = Join-Path $OutDir "task5_diag4_a_$stamp.png"
$bmp = New-Object System.Drawing.Bitmap(420, 130)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $composerTop - 5, 0, 0, (New-Object System.Drawing.Size(420, 130)))
$g.Dispose(); $bmp.Save($shotA, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---- 实验 C：不动鼠标，直接 Ctrl+V ----
[T5W32]::CtrlV()
Start-Sleep -Milliseconds 600
$shotB = Join-Path $OutDir "task5_diag4_paste_$stamp.png"
$bmp = New-Object System.Drawing.Bitmap(420, 130)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $composerTop - 5, 0, 0, (New-Object System.Drawing.Size(420, 130)))
$g.Dispose(); $bmp.Save($shotB, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

# ---- 实验 D：Enter 发送，看 sidecar ----
$sidecar = Join-Path $iso "Today\launch-$launch.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
$before0 = Get-MsgCount; Start-Sleep -Seconds 2; $before = Get-MsgCount
[T5W32]::Enter()
$deadline = [DateTime]::Now.AddSeconds(20)
$after = $before
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 800
    $after = Get-MsgCount
    if ($after -ne $before) { break }
}
Write-Output "after_enter_delta=$($after - $before)"

Write-Output "shot_a=$shotA"
Write-Output "shot_b=$shotB"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0