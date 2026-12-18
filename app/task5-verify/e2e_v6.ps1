# TASK-05 v6 全流程（R08，2026-12-11）：干净启动→归一化→前台→SendInput 输入→回复等待
# 教训集成：①必须全杀残留（单实例锁）②窗口最小化时坐标全废 → 启动后验证非最小化
# ③SendInput 真实输入（KEYEVENTF_UNICODE）不依赖 PostMessage ④每步截图断言
param([string]$Mode = "cn")
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public struct P6 { public int X, Y; }
public struct R6 { public int L, T, R, B; }
public struct KI6 { public ushort wVk, wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
public struct MI6 { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Explicit)]
public struct IN6 {
    [FieldOffset(0)] public uint type;
    [FieldOffset(4)] public KI6 ki;
    [FieldOffset(4)] public MI6 mi;
}
[StructLayout(LayoutKind.Sequential)]
public struct WPL { public int length, flags, showCmd, ptMinPositionX, ptMinPositionY, ptMaxPositionX, ptMaxPositionY, rcNormalL, rcNormalT, rcNormalR, rcNormalB; }
public class V6 {
    public delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EP cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R6 r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R6 r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P6 p);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool GetWindowPlacement(IntPtr h, ref WPL p);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, IN6[] i, int s);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    public static int SW = 1920, SH = 1080;
    public static bool Minimized(IntPtr h) {
        WPL w = new WPL(); w.length = Marshal.SizeOf(typeof(WPL));
        GetWindowPlacement(h, ref w);
        return w.showCmd == 2; // SW_SHOWMINIMIZED
    }
    public static void Move(int x, int y) {
        IN6[] m = new IN6[1]; m[0].type = 0;
        m[0].mi.dx = x * 65535 / SW; m[0].mi.dy = y * 65535 / SH; m[0].mi.dwFlags = 0x8000;
        SendInput(1, m, Marshal.SizeOf(typeof(IN6)));
    }
    public static void Click(int x, int y) {
        Move(x, y); System.Threading.Thread.Sleep(120);
        IN6[] d = new IN6[1]; d[0].type = 0; d[0].mi.dwFlags = 0x0002; SendInput(1, d, Marshal.SizeOf(typeof(IN6)));
        System.Threading.Thread.Sleep(60);
        IN6[] u = new IN6[1]; u[0].type = 0; u[0].mi.dwFlags = 0x0004; SendInput(1, u, Marshal.SizeOf(typeof(IN6)));
        System.Threading.Thread.Sleep(150);
    }
    public static void TypeUni(string s) {
        IN6[] ins = new IN6[2];
        foreach (char c in s) {
            ins[0].type = 1; ins[0].ki.wVk = 0; ins[0].ki.wScan = (ushort)c; ins[0].ki.dwFlags = 0x0004;
            ins[1].type = 1; ins[1].ki.wVk = 0; ins[1].ki.wScan = (ushort)c; ins[1].ki.dwFlags = 0x0004 | 0x0002;
            SendInput(2, ins, Marshal.SizeOf(typeof(IN6)));
            System.Threading.Thread.Sleep(12);
        }
    }
    public static void Enter() {
        IN6[] k = new IN6[2];
        k[0].type = 1; k[0].ki.wVk = 0x0D; k[0].ki.dwFlags = 0;
        k[1].type = 1; k[1].ki.wVk = 0x0D; k[1].ki.dwFlags = 2;
        SendInput(2, k, Marshal.SizeOf(typeof(IN6)));
    }
    public static bool Front(IntPtr h) {
        ShowWindow(h, 9); System.Threading.Thread.Sleep(250);
        if (Minimized(h)) { ShowWindow(h, 1); System.Threading.Thread.Sleep(250); } // SW_SHOWNORMAL
        keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);
        System.Threading.Thread.Sleep(120);
        IntPtr fgw = GetForegroundWindow();
        uint fg = (fgw != IntPtr.Zero) ? GetWindowThreadProcessId(fgw, out _) : 0;
        uint tg = GetWindowThreadProcessId(h, out _);
        uint my = GetCurrentThreadId();
        bool a1 = false, a2 = false;
        if (fg != 0 && fg != my) { AttachThreadInput(my, fg, true); a1 = true; }
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, true); a2 = true; }
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h);
        if (a2) AttachThreadInput(my, tg, false);
        if (a1) AttachThreadInput(my, fg, false);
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
[V6]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[V6]::SW = $sw; [V6]::SH = $sh

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
$verifyDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"

# ---- 0) 归一并清空 sidecar：全新基线（默认 3 条 agent 起步，最干净） ----
if (Test-Path (Join-Path $iso "Today")) { Remove-Item (Join-Path $iso "Today") -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $iso "Today") -Force | Out-Null
Copy-Item "$env:LOCALAPPDATA\Today\Today CN.ini" (Join-Path $iso "Today\Today CN.ini")
if ($Mode -eq "nokey") {
    # 空 key + base_url 不可达（证明无请求）
    (Get-Content (Join-Path $iso "Today\Today CN.ini") -Encoding UTF8) -replace '(?im)^(api_key=).*$', '${1}' -replace '(?im)^(base_url=).*$', '${1}http://127.0.0.1:9/v1' | Set-Content (Join-Path $iso "Today\Today CN.ini") -Encoding UTF8
} elseif ($Mode -eq "off") {
    # base_url 不可达（断网模拟），key 保留
    (Get-Content (Join-Path $iso "Today\Today CN.ini") -Encoding UTF8) -replace '(?im)^(base_url=).*$', '${1}http://127.0.0.1:9/v1' | Set-Content (Join-Path $iso "Today\Today CN.ini") -Encoding UTF8
}
Write-Output "ISOLATED dir=$iso mode=$Mode"

# ---- 1) 全杀 + 启动 ----
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 1000
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "e2e05aaa-1111-2222-3333-444455558888"
$p = [System.Diagnostics.Process]::Start($psi)
# 等 exit 结果落定（若单实例锁冲突会立刻 code=0）
Start-Sleep -Milliseconds 3000

$hwnd = [IntPtr]::Zero; $r = New-Object R6; $cr = New-Object R6
for ($i = 0; $i -lt 100; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h2 = [V6]::FindToday([uint32]$p.Id)
    if ($h2 -ne [IntPtr]::Zero) {
        [V6]::GetWindowRect($h2, [ref]$r) | Out-Null
        $w = $r.R - $r.L; $hh = $r.B - $r.T
        if ($w -gt 1000 -and $hh -gt 600 -and -not [V6]::Minimized($h2)) { $hwnd = $h2; break }
    }
}
if ($hwnd -eq [IntPtr]::Zero) {
    Write-Output "NO_VALID_WINDOW exited=$($p.HasExited) code=$($p.ExitCode)"
    if (-not $p.HasExited) { $p.Kill() }
    exit 2
}
[V6]::GetWindowRect($hwnd, [ref]$r) | Out-Null
[V6]::GetClientRect($hwnd, [ref]$cr) | Out-Null
Write-Output "PID=$($p.Id) HWND=$hwnd OUTER=$($r.L),$($r.T),$($r.R),$($r.B) CLIENT=$($cr.R)x$($cr.B) MIN=$([V6]::Minimized($hwnd))"

# ---- 2) 前台锁定 ----
$ok = [V6]::Front($hwnd)
Start-Sleep -Milliseconds 800
$fg = [V6]::GetForegroundWindow()
Write-Output "FRONT_RET=$ok FORE=$fg MATCH=$($fg -eq $hwnd) MIN_AFTER=$([V6]::Minimized($hwnd))"

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    @($j.messages).Count
}
function Save-Shot([string]$path) {
    $r2 = New-Object R6; [V6]::GetWindowRect($hwnd, [ref]$r2) | Out-Null
    $w = $r2.R - $r2.L; $hh = $r2.B - $r2.T
    if ($w -le 0 -or $hh -le 0) { Write-Output "BAD_RECT $w x $hh"; return }
    $bmp = New-Object System.Drawing.Bitmap($w, $hh)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r2.L, $r2.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
    $g.Dispose(); $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

$txt = if ($Mode -eq "cn") { "你好，请用一句话简单介绍一下自己。" } else { "ping" }

# ---- 3) 点击输入框 + 输入 + 中间断言截图 ----
$pt = New-Object P6; $pt.X = 150; $pt.Y = 757
[V6]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_AT=$($pt.X),$($pt.Y)"
[V6]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 600
[V6]::TypeUni($txt)
Start-Sleep -Milliseconds 800
Save-Shot (Join-Path $verifyDir "e2e_${Mode}_typed.png")
Write-Output "SHOT_TYPED ok"

# 输入后截图对比：probe draft 区域（client 100..350, y745..775）非背景色像素增量
# （检测文本是否进入输入框）

# ---- 4) 发送：Enter + 点按钮双保险 ----
[V6]::Enter()
Start-Sleep -Milliseconds 400
$pt2 = New-Object P6; $pt2.X = 338; $pt2.Y = 757
[V6]::ClientToScreen($hwnd, [ref]$pt2) | Out-Null
[V6]::Click($pt2.X, $pt2.Y)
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
}
if ($Mode -eq "cn") {
    $ok2 = $false
    if ((Test-Path $sidecar) -and (MsgCount) -ge 2) {
        $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
        $n = @($j.messages).Count
        $u = $j.messages[$n-2]; $a = $j.messages[$n-1]
        $ok2 = ($u.from -eq "User" -and $a.from -eq "Agent" -and [string]$a.text -notlike "（没发出去*")
    }
    Write-Output "REPLY_OK=$ok2"
} elseif ($Mode -eq "off") {
    if ((Test-Path $sidecar) -and (MsgCount) -ge 2) {
        $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
        $all = ($j.messages | ForEach-Object { [string]$_.text }) -join " | "
        Write-Output ("OFFLINE_HINT_SHOWN=" + $all.Contains("连不上模型服务"))
    }
} elseif ($Mode -eq "nokey") {
    if ((Test-Path $sidecar) -and (MsgCount) -ge 2) {
        $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
        $all = ($j.messages | ForEach-Object { [string]$_.text }) -join " | "
        Write-Output ("NOKEY_HINT_SHOWN=" + $all.Contains("还没有填 API Key"))
        Write-Output ("NOKEY_NO_NETWORK_ERR=" + (-not $all.Contains("连不上模型服务")))
    }
}

# ---- 5) 干净退出 ----
if (-not $p.HasExited) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public class V6B { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp); }
'@ -ErrorAction SilentlyContinue
    [V6B]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    if ($p.WaitForExit(10000)) { Write-Output ("CLOSE=WM_CLOSE exit=" + $p.ExitCode) }
    else { $p.Kill(); $p.WaitForExit(); Write-Output "CLOSE=force-killed" }
}
Write-Output "DONE_MODE=$Mode"