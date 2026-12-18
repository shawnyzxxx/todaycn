# TASK-05 最终驱动：归一化窗口几何 + 前台解锁 + WM_CHAR 注入（R08，2026-12-11）
# 变更点：v3/ascii 失败根因 = 窗口被最大化（client 高度 1047≠799），硬编码 client 坐标
# (150,757) 落空。本版先在 sidecar 写入 window.inner_size=[1195,799] outer_pos=[50,50]，
# 应用启动自恢复到该几何；再用修复后的 Front()（正确 PInvoke + Alt 欺骗）+ PostMessage。
param([string]$Mode = "cn")   # cn=中文真实链路 | ascii=ASCII 预检
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
$src = @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public struct PTC { public int X, Y; }
public struct RCC { public int L, T, R, B; }
public class H2 {
    public delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EP cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RCC r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RCC r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref PTC p);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    public static bool Front(IntPtr h) {
        ShowWindow(h, 9);             // SW_RESTORE
        System.Threading.Thread.Sleep(250);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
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
        // 显式归一化位置与尺寸（不改变 client 内容，仅几何）——内尺寸由应用自己 clamps
        SetWindowPos(h, IntPtr.Zero, 50, 50, 0, 0, 0x0001 | 0x0004 | 0x0010); // NOSIZE|NOMOVE|SHOWWINDOW
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, false); }
        if (attached) { AttachThreadInput(my, fg, false); }
        return ok;
    }
    public static int MakeLParam(int x, int y) { return (y << 16) | (x & 0xFFFF); }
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
'@
Add-Type -TypeDefinition $src
[H2]::SetProcessDPIAware() | Out-Null

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
$verifyDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"

# ---- 0) 归一化窗口几何：改写 sidecar window 字段（应用启动时 restore） ----
if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $j.window = @{ inner_size = @(1195.0, 799.0); outer_pos = @(50, 50) }
    $j | ConvertTo-Json -Depth 8 | Set-Content $sidecar -Encoding UTF8
    Write-Output "SIDECAR_WINDOW_NORMALIZED"
} else { Write-Output "SIDECAR_MISSING" }

# ---- 1) 全清 + 重启（让几何恢复）。注意：保留 sidecar 消息，仅改几何 ----
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 1000
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "e2e05aaa-1111-2222-3333-444455558888"
$p = [System.Diagnostics.Process]::Start($psi)

$hwnd = [IntPtr]::Zero; $r = New-Object RCC
for ($i = 0; $i -lt 100; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h2 = [H2]::FindToday([uint32]$p.Id)
    if ($h2 -ne [IntPtr]::Zero) {
        [H2]::GetWindowRect($h2, [ref]$r) | Out-Null
        $w = $r.R - $r.L; $hh = $r.B - $r.T
        if ($w -gt 1000 -and $hh -gt 600) { $hwnd = $h2; break }
    }
}
if ($hwnd -eq [IntPtr]::Zero) { Write-Output "NO_WINDOW"; if (-not $p.HasExited) { $p.Kill() }; exit 2 }
Write-Output "PID=$($p.Id) HWND=$hwnd OUTER=$($r.L),$($r.T),$($r.R),$($r.B) SIZE=$($r.R-$r.L)x$($r.B-$r.T)"

# client 尺寸确认
$cr = New-Object RCC; [H2]::GetClientRect($hwnd, [ref]$cr) | Out-Null
Write-Output "CLIENT=$($cr.R)x$($cr.B)"

# ---- 2) 强制前台 ----
$ok = [H2]::Front($hwnd)
Start-Sleep -Milliseconds 700
$fg = [H2]::GetForegroundWindow()
Write-Output "FRONT_RET=$ok FORE=$fg MATCH=$($fg -eq $hwnd)"

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    @($j.messages).Count
}

# ---- 3) 输入并发送：WM 消息直投（不依赖前台）；前台匹配时追加 SendInput ----
$txt = if ($Mode -eq "cn") { "你好，请用一句话简单介绍一下自己。" } else { "ping" }
# a) 点击输入框（WM_LBUTTONDOWN/UP，lParam=client 坐标）
$lp = [H2]::MakeLParam(150, 757)
# 先发 WM_MOUSEMOVE(0x200) 使 winit 光标位置同步
[H2]::PostMessage($hwnd, 0x0200, [IntPtr]0, [IntPtr]$lp) | Out-Null
Start-Sleep -Milliseconds 80
[H2]::PostMessage($hwnd, 0x0201, [IntPtr]1, [IntPtr]$lp) | Out-Null
Start-Sleep -Milliseconds 60
[H2]::PostMessage($hwnd, 0x0202, [IntPtr]0, [IntPtr]$lp) | Out-Null
Start-Sleep -Milliseconds 350
# b) 逐字 WM_CHAR 输入
foreach ($c in $txt.ToCharArray()) {
    [H2]::PostMessage($hwnd, 0x0102, [IntPtr]([int][char]$c), [IntPtr]1) | Out-Null
    Start-Sleep -Milliseconds 30
}
Start-Sleep -Milliseconds 300
# c) Enter 发送（KEYDOWN/KEYUP VK_RETURN）
[H2]::PostMessage($hwnd, 0x0100, [IntPtr]0x0D, [IntPtr]0x001C0001) | Out-Null
Start-Sleep -Milliseconds 60
[H2]::PostMessage($hwnd, 0x0101, [IntPtr]0x0D, [IntPtr]0xC01C0001) | Out-Null
Write-Output "INJECTED mode=$Mode line_count=$($txt.Length)"

# 前台匹配时用 SendInput 再发一次 Enter（实键盘路径兜底）
if ($fg -eq $hwnd) {
    # 用真实按键再确认
    $k = New-Object System.Collections.Generic.List[object]
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public struct KI2 { public ushort wVk, wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
public struct MI2 { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Explicit)]
public struct IN2 { [FieldOffset(0)] public uint type; [FieldOffset(4)] public KI2 ki; [FieldOffset(4)] public MI2 mi; }
public class S2 {
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, IN2[] i, int s);
    public static void Enter() {
        IN2[] k = new IN2[2];
        k[0].type = 1; k[0].ki.wVk = 0x0D; k[0].ki.dwFlags = 0;
        k[1].type = 1; k[1].ki.wVk = 0x0D; k[1].ki.dwFlags = 2;
        SendInput(2, k, Marshal.SizeOf(typeof(IN2)));
    }
}
'@
    [S2]::Enter()
    Write-Output "SENDINPUT_ENTER_OK"
}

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

# 截图
[H2]::GetWindowRect($hwnd, [ref]$r) | Out-Null
$w = $r.R - $r.L; $hh = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save((Join-Path $verifyDir "e2e_${Mode}_shot.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "SHOT=e2e_${Mode}_shot.png"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]; $t = [string]$m.text
        $pre = if ($t.Length -gt 100) { $t.Substring(0,100) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
}
Write-Output "KEEP_ALIVE=$($p.Id)"