# TASK-05 交互驱动 v2：SendInput 原生注入驱动现有隔离实例（R08，2026-12-11）
# 不使用 SendKeys（依赖前台焦点，注入环境易失效）；改用 SendInput KEYEVENTF_UNICODE。
param([string]$Msg = "你好，请用一句话简单介绍一下自己。", [int]$WaitMaxS = 120)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct POINT { public int X, Y; }
[StructLayout(LayoutKind.Sequential)]
public struct RECT { public int L, T, R, B; }

[StructLayout(LayoutKind.Sequential)]
public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Sequential)]
public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Sequential)]
public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL, wParamH; }
[StructLayout(LayoutKind.Explicit)]
public struct INPUT {
    [FieldOffset(0)] public uint type;
    [FieldOffset(4)] public MOUSEINPUT mi;
    [FieldOffset(4)] public KEYBDINPUT ki;
    [FieldOffset(4)] public HARDWAREINPUT hi;
}
public class E2 {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    public static void MoveClick(int x, int y) {
        SetCursor(x, y); Click();
    }
    public static void SetCursor(int x, int y) {
        INPUT[] m = new INPUT[1];
        m[0].type = 0;
        m[0].mi.dx = x * 65535 / SW;
        m[0].mi.dy = y * 65535 / SH;
        m[0].mi.dwFlags = 0x8000; // MOUSEEVENTF_ABSOLUTE
        SendInput(1, m, Marshal.SizeOf(typeof(INPUT)));
    }
    public static void Click() {
        INPUT[] m = new INPUT[2];
        m[0].type = 0; m[0].mi.dwFlags = 0x0002; // LEFTDOWN
        m[1].type = 0; m[1].mi.dwFlags = 0x0004; // LEFTUP
        SendInput(2, m, Marshal.SizeOf(typeof(INPUT)));
    }
    public static int SW = 1920;
    public static int SH = 1080;
    public static void TypeUnicode(string s) {
        foreach (char c in s) {
            INPUT[] ins = new INPUT[2];
            ins[0].type = 1; ins[0].ki.wVk = 0; ins[0].ki.wScan = (ushort)c; ins[0].ki.dwFlags = 0x0004; // KEYEVENTF_UNICODE
            ins[1].type = 1; ins[1].ki.wVk = 0; ins[1].ki.wScan = (ushort)c; ins[1].ki.dwFlags = 0x0004 | 0x0002; // KEYEVENTF_UNICODE|KEYUP
            SendInput(2, ins, Marshal.SizeOf(typeof(INPUT)));
            System.Threading.Thread.Sleep(8);
        }
    }
    public static void PressEnter() {
        INPUT[] ins = new INPUT[2];
        ins[0].type = 1; ins[0].ki.wVk = 0x0D; ins[0].ki.dwFlags = 0;
        ins[1].type = 1; ins[1].ki.wVk = 0x0D; ins[1].ki.dwFlags = 2;
        SendInput(2, ins, Marshal.SizeOf(typeof(INPUT)));
    }
}
"@
Add-Type -AssemblyName System.Windows.Forms
[E2]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[E2]::SW = $sw; [E2]::SH = $sh
Write-Output "SCREEN=${sw}x${sh}"

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"

# 找现存隔离实例（单实例锁：不能重复启动）
$p = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -gt (Get-Date).AddDays(-1) } | Select-Object -First 1
if (-not $p) { throw "NO_RUNNING_INSTANCE" }
$p.Refresh()
$hwnd = $p.MainWindowHandle
Write-Output "PID=$($p.Id) HWND=$hwnd TITLE='$($p.MainWindowTitle)'"

$r = New-Object RECT
[E2]::GetWindowRect($hwnd, [ref]$r) | Out-Null
Write-Output "RECT=$($r.L),$($r.T),$($r.R),$($r.B)"

[E2]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 800
Write-Output ("FORE=" + [E2]::GetForegroundWindow() + " (want $hwnd)")

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $j.messages) { return 0 }
    @($j.messages).Count
}
$before = MsgCount
Write-Output "MSGS_BEFORE=$before"

# 输入框：rail 内 composer 行，client (150, 757)（发送按钮左 100+px，TextEdit 区域内）
$pt = New-Object POINT; $pt.X = 150; $pt.Y = 757
[E2]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_SCREEN=$($pt.X),$($pt.Y)"
[E2]::MoveClick($pt.X, $pt.Y)
Start-Sleep -Milliseconds 500
[E2]::TypeUnicode($Msg)
Start-Sleep -Milliseconds 400
[E2]::PressEnter()
Start-Sleep -Milliseconds 600
Write-Output "SENT_AT=$(Get-Date -Format HH:mm:ss.fff)"

# 轮询 sidecar；同时监控进程存活
$deadline = (Get-Date).AddSeconds($WaitMaxS)
$after = $before; $t0 = Get-Date
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $after = MsgCount
    if ($after -ge ($before + 2)) { break }
    if ($p.HasExited) { Write-Output "EXITED code=$($p.ExitCode)"; break }
}
$el = [math]::Round(((Get-Date) - $t0).TotalSeconds, 1)
Write-Output "MSGS_AFTER=$after DELTA=$($after - $before) ELAPSED=${el}s"

# 全窗口截图
Add-Type -AssemblyName System.Drawing
$shot = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify\e2e_main.png"
[E2]::GetWindowRect($hwnd, [ref]$r) | Out-Null
$w = $r.R - $r.L; $hh = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save($shot, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "SHOT=$shot"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]
        $t = [string]$m.text
        $pre = if ($t.Length -gt 90) { $t.Substring(0, 90) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
    $ok = $false
    if ($n -ge 2) {
        $u = $j.messages[$n-2]; $a = $j.messages[$n-1]
        $ok = ($u.from -eq "User" -and $a.from -eq "Agent" -and [string]$a.text -notlike "（没发出去*")
    }
    Write-Output "REPLY_OK=$ok"
}