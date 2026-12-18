# TASK-05 交互驱动 v3：EnumWindows 精确定位 Today 主窗口 + SendInput 注入（R08，2026-12-11）
# 修复 v2 缺陷：MainWindowHandle 会拿到 285x253 的无标题辅助窗口，导致坐标全部落空。
# 本版用 EnumWindows 按标题 "Today" 定位真正的主窗口，再做输入/点击/轮询/截图。
param([string]$Msg = "你好，请用一句话简单介绍一下自己。", [int]$WaitMaxS = 150)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;

public struct POINT { public int X, Y; }
public struct RECT { public int L, T, R, B; }
public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL, wParamH; }
[StructLayout(LayoutKind.Explicit)]
public struct INPUT {
    [FieldOffset(0)] public uint type;
    [FieldOffset(4)] public MOUSEINPUT mi;
    [FieldOffset(4)] public KEYBDINPUT ki;
    [FieldOffset(4)] public HARDWAREINPUT hi;
}
public class E3 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    public static int SW = 1920;
    public static int SH = 1080;
    public static void MoveClick(int sx, int sy) {
        INPUT[] m = new INPUT[1];
        m[0].type = 0;
        m[0].mi.dx = sx * 65535 / SW;
        m[0].mi.dy = sy * 65535 / SH;
        m[0].mi.dwFlags = 0x8000;
        SendInput(1, m, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(120);
        m[0].mi.dwFlags = 0x0002; SendInput(1, m, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(60);
        m[0].mi.dwFlags = 0x0004; SendInput(1, m, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(150);
    }
    public static void TypeUnicode(string s) {
        INPUT[] ins = new INPUT[2];
        foreach (char c in s) {
            ins[0].type = 1; ins[0].ki.wVk = 0; ins[0].ki.wScan = (ushort)c; ins[0].ki.dwFlags = 0x0004;
            ins[1].type = 1; ins[1].ki.wVk = 0; ins[1].ki.wScan = (ushort)c; ins[1].ki.dwFlags = 0x0004 | 0x0002;
            SendInput(2, ins, Marshal.SizeOf(typeof(INPUT)));
            System.Threading.Thread.Sleep(10);
        }
    }
    public static void PressEnter() {
        INPUT[] ins = new INPUT[2];
        ins[0].type = 1; ins[0].ki.wVk = 0x0D; ins[0].ki.dwFlags = 0;
        ins[1].type = 1; ins[1].ki.wVk = 0x0D; ins[1].ki.dwFlags = 2;
        SendInput(2, ins, Marshal.SizeOf(typeof(INPUT)));
    }
    public static IntPtr FindMainWindow(uint pid) {
        IntPtr hit = IntPtr.Zero;
        EnumProc cb = delegate(IntPtr h, IntPtr l) {
            uint w = 0;
            GetWindowThreadProcessId(h, out w);
            if (w == pid) {
                StringBuilder s = new StringBuilder(256);
                GetWindowText(h, s, 256);
                if (s.ToString() == "Today") { hit = h; return false; }
            }
            return true;
        };
        EnumWindows(cb, IntPtr.Zero);
        return hit;
    }
}
"@
[E3]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[E3]::SW = $sw; [E3]::SH = $sh
Write-Output "SCREEN=${sw}x${sh}"

$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
$verifyDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"

# 找现存隔离实例（PID 23192，diag_shot 遗留但现在正好复用）
$p = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { throw "NO_RUNNING_INSTANCE" }
$p.Refresh()
$hwnd = [E3]::FindMainWindow([uint32]$p.Id)
if ($hwnd -eq [IntPtr]::Zero) { throw "MAIN_WINDOW_NOT_FOUND pid=$($p.Id)" }
Write-Output "PID=$($p.Id) MAIN_HWND=$hwnd"

$r = New-Object RECT
[E3]::GetWindowRect($hwnd, [ref]$r) | Out-Null
Write-Output "RECT=$($r.L),$($r.T),$($r.R),$($r.B) SIZE=$($r.R-$r.L)x$($r.B-$r.T)"

[E3]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 800

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $j.messages) { return 0 }
    @($j.messages).Count
}
function Save-Shot([string]$path) {
    $rr = New-Object RECT
    [E3]::GetWindowRect($hwnd, [ref]$rr) | Out-Null
    $w = $rr.R - $rr.L; $hh = $rr.B - $rr.T
    $bmp = New-Object System.Drawing.Bitmap($w, $hh)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rr.L, $rr.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

$before = MsgCount
Write-Output "MSGS_BEFORE=$before"
Save-Shot (Join-Path $verifyDir "e2e_main_before.png")

# 输入框：composer 行内 TextEdit 区域。DEF-06 实测发送按钮 client x[319..358] y[738..777]，
# 输入框位于其左侧（rail 宽 380，#附件#52 + 灵感#48 之后），取 client (150,757)
$pt = New-Object POINT; $pt.X = 150; $pt.Y = 757
[E3]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_SCREEN=$($pt.X),$($pt.Y)"
[E3]::MoveClick($pt.X, $pt.Y)
Start-Sleep -Milliseconds 500
[E3]::TypeUnicode($Msg)
Start-Sleep -Milliseconds 600
Save-Shot (Join-Path $verifyDir "e2e_main_typed.png")

# 点击发送按钮 client (338,757)
$pt2 = New-Object POINT; $pt2.X = 338; $pt2.Y = 757
[E3]::ClientToScreen($hwnd, [ref]$pt2) | Out-Null
Write-Output "SEND_SCREEN=$($pt2.X),$($pt2.Y)"
[E3]::MoveClick($pt2.X, $pt2.Y)
Write-Output "SENT_AT=$(Get-Date -Format HH:mm:ss.fff)"

# 轮询 sidecar + 进程存活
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

Start-Sleep -Milliseconds 2500   # 等回复气泡渲染
Save-Shot (Join-Path $verifyDir "e2e_main_reply.png")
Write-Output "SHOT_REPLY=$verifyDir\e2e_main_reply.png"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]
        $t = [string]$m.text
        $pre = if ($t.Length -gt 100) { $t.Substring(0, 100) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
    $ok = $false
    if ($n -ge 2) {
        $u = $j.messages[$n-2]; $a = $j.messages[$n-1]
        $ok = ($u.from -eq "User" -and $a.from -eq "Agent" -and [string]$a.text -notlike "（没发出去*")
    }
    Write-Output "REPLY_OK=$ok"
}

# 干净退出（WM_CLOSE）
if (-not $p.HasExited) {
    [E3]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    if ($p.WaitForExit(10000)) { Write-Output ("CLOSE=WM_CLOSE exit=" + $p.ExitCode) }
    else { $p.Kill(); $p.WaitForExit(); Write-Output "CLOSE=force-killed" }
}
Write-Output "DONE"