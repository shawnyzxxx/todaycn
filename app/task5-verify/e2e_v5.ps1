# TASK-05 v5：前台已通 → 全 SendInput 真实输入路径（R08，2026-12-11）
# e2e_final 已验证：归一化几何 + Front() 前台解锁成功（MATCH=True）。
# PostMessage 注入的 WM_CHAR 被 egui 忽略（DELTA=0）→ 本版改用真实 SendInput 输入。
param([string]$Mode = "cn")
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public struct PTV { public int X, Y; }
public struct RCV { public int L, T, R, B; }
public struct KIB { public ushort wVk, wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
public struct MIB { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Explicit)]
public struct INB {
    [FieldOffset(0)] public uint type;
    [FieldOffset(4)] public KIB ki;
    [FieldOffset(4)] public MIB mi;
}
public class V5 {
    public delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EP cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RCV r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RCV r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref PTV p);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INB[] i, int s);
    public static int SW = 1920, SH = 1080;
    public static void Move(int x, int y) {
        INB[] m = new INB[1]; m[0].type = 0;
        m[0].mi.dx = x * 65535 / SW; m[0].mi.dy = y * 65535 / SH; m[0].mi.dwFlags = 0x8000;
        SendInput(1, m, Marshal.SizeOf(typeof(INB)));
    }
    public static void Click(int x, int y) {
        Move(x, y); System.Threading.Thread.Sleep(120);
        INB[] d = new INB[1]; d[0].type = 0; d[0].mi.dwFlags = 0x0002; SendInput(1, d, Marshal.SizeOf(typeof(INB)));
        System.Threading.Thread.Sleep(60);
        INB[] u = new INB[1]; u[0].type = 0; u[0].mi.dwFlags = 0x0004; SendInput(1, u, Marshal.SizeOf(typeof(INB)));
        System.Threading.Thread.Sleep(150);
    }
    public static void TypeUni(string s) {
        INB[] ins = new INB[2];
        foreach (char c in s) {
            ins[0].type = 1; ins[0].ki.wVk = 0; ins[0].ki.wScan = (ushort)c; ins[0].ki.dwFlags = 0x0004;
            ins[1].type = 1; ins[1].ki.wVk = 0; ins[1].ki.wScan = (ushort)c; ins[1].ki.dwFlags = 0x0004 | 0x0002;
            SendInput(2, ins, Marshal.SizeOf(typeof(INB)));
            System.Threading.Thread.Sleep(12);
        }
    }
    public static void Enter() {
        INB[] k = new INB[2];
        k[0].type = 1; k[0].ki.wVk = 0x0D; k[0].ki.dwFlags = 0;
        k[1].type = 1; k[1].ki.wVk = 0x0D; k[1].ki.dwFlags = 2;
        SendInput(2, k, Marshal.SizeOf(typeof(INB)));
    }
    public static bool Front(IntPtr h) {
        ShowWindow(h, 9); System.Threading.Thread.Sleep(250);
        keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);
        System.Threading.Thread.Sleep(120);
        IntPtr fgw = GetForegroundWindow();
        uint fg = (fgw != IntPtr.Zero) ? GetWindowThreadProcessId(fgw, out _) : 0;
        uint tg = GetWindowThreadProcessId(h, out _);
        uint my = GetCurrentThreadId();
        bool attached = false;
        if (fg != 0 && fg != my) { AttachThreadInput(my, fg, true); attached = true; }
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, true); }
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h);
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, false); }
        if (attached) { AttachThreadInput(my, fg, false); }
        return ok;
    }
    public static IntPtr FindToday(uint pid) {
        IntPtr hit = IntPtr.Zero;
        EP cb = delegate(IntPtr h, IntPtr l) {
            uint w; GetWindowThreadProcessId(h, out w);
            if (w == pid) { StringBuilder s = new StringBuilder(256); GetWindowText(h, s, 256); if (s.ToString() == "Today") { hit = h; return false; } }
            return true;
        };
        EnumWindows(cb, IntPtr.Zero);
        return hit;
    }
}
"@
[V5]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[V5]::SW = $sw; [V5]::SH = $sh

$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
$verifyDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"

# 复用现有实例（e2e_final 的 KEEP_ALIVE=20428），几何已归一化 1195×799
$p = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { throw "NO_INSTANCE" }
$p.Refresh()
$hwnd = [V5]::FindToday([uint32]$p.Id)
if ($hwnd -eq [IntPtr]::Zero) { throw "MAIN_NF" }
$r = New-Object RCV; [V5]::GetWindowRect($hwnd, [ref]$r) | Out-Null
$cr = New-Object RCV; [V5]::GetClientRect($hwnd, [ref]$cr) | Out-Null
Write-Output "PID=$($p.Id) HWND=$hwnd OUTER=$($r.L),$($r.T),$($r.R),$($r.B) CLIENT=$($cr.R)x$($cr.B)"

$ok = [V5]::Front($hwnd)
Start-Sleep -Milliseconds 700
$fg = [V5]::GetForegroundWindow()
Write-Output "FRONT_RET=$ok FORE=$fg MATCH=$($fg -eq $hwnd)"

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    @($j.messages).Count
}
function Save-Shot([string]$path) {
    $r2 = New-Object RCV; [V5]::GetWindowRect($hwnd, [ref]$r2) | Out-Null
    $w = $r2.R - $r2.L; $hh = $r2.B - $r2.T
    $bmp = New-Object System.Drawing.Bitmap($w, $hh)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r2.L, $r2.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

$txt = if ($Mode -eq "cn") { "你好，请用一句话简单介绍一下自己。" } else { "ping" }

# 点击输入框（真实鼠标），输入文本（真实键盘 Unicode），截图确认 draft 可见
$pt = New-Object PTV; $pt.X = 150; $pt.Y = 757
[V5]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_AT=$($pt.X),$($pt.Y)"
[V5]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 500
[V5]::TypeUni($txt)
Start-Sleep -Milliseconds 800
Save-Shot (Join-Path $verifyDir "e2e_v5_typed.png")
Write-Output "SHOT_TYPED"

# 点击发送按钮（client 338,757 中心）
$pt2 = New-Object PTV; $pt2.X = 338; $pt2.Y = 757
[V5]::ClientToScreen($hwnd, [ref]$pt2) | Out-Null
Write-Output "SEND_AT=$($pt2.X),$($pt2.Y)"
[V5]::Click($pt2.X, $pt2.Y)
Write-Output "SENT_AT=$(Get-Date -Format HH:mm:ss.fff)"

$before = MsgCount
Write-Output "MSGS_BEFORE=$before"
$deadline = (Get-Date).AddSeconds(150); $after = $before; $t0 = Get-Date
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $after = MsgCount
    if ($after -ge ($before + 2)) { break }
    if ($p.HasExited) { Write-Output "EXITED code=$($p.ExitCode)"; break }
}
$el = [math]::Round(((Get-Date)-$t0).TotalSeconds,1)
Write-Output "MSGS_AFTER=$after DELTA=$($after-$before) ELAPSED=${el}s"

Start-Sleep -Milliseconds 2500
Save-Shot (Join-Path $verifyDir "e2e_${Mode}_reply.png")
Write-Output "SHOT_REPLY=e2e_${Mode}_reply.png"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]; $t = [string]$m.text
        $pre = if ($t.Length -gt 100) { $t.Substring(0,100) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
    if ($Mode -eq "cn") {
        $ok2 = $false
        if ($n -ge 2) {
            $u = $j.messages[$n-2]; $a = $j.messages[$n-1]
            $ok2 = ($u.from -eq "User" -and $a.from -eq "Agent" -and [string]$a.text -notlike "（没发出去*")
        }
        Write-Output "REPLY_OK=$ok2"
    }
}
Write-Output "KEEP_ALIVE=$($p.Id)"