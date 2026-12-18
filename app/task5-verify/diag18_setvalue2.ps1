# TASK-05 诊断 v18：UIA SetValue -> TextPattern 读回验证 -> InvokePattern 发送按钮
param(
    [string]$Exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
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
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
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

function Save-Rect($l, $t, $r, $b, $path, $scale) {
    $w = $r - $l; $h = $b - $t
    if ($w -le 0 -or $h -le 0) { return }
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($l, $t, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $g.Dispose()
    $out = [System.Drawing.Bitmap]::new([int]($w * $scale), [int]($h * $scale))
    $g2 = [System.Drawing.Graphics]::FromImage($out)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g2.DrawImage($bmp, 0, 0, $out.Width, $out.Height)
    $g2.Dispose(); $bmp.Dispose()
    $out.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
}

Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600
$iso = Join-Path $env:TEMP "todaycn-task5-diag18"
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
Start-Sleep -Milliseconds 2500

# UIA 树
$root = [System.Windows.Automation.AutomationElement]::RootElement
$edit = $null
for ($i = 0; $i -lt 20 -and -not $edit; $i++) {
    $condWin = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty, $hwnd.ToInt32())
    $win = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $condWin)
    if ($win) {
        $condEdit = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Edit)
        $edit = $win.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condEdit)
    }
    if (-not $edit) { Start-Sleep -Milliseconds 500 }
}
if (-not $edit) { throw "UIA_EDIT_NOT_FOUND" }

# A. SetValue 设置文本
$msg = "你好，帮我证明端到端链路通了。"
$vp = $edit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
$vp.SetValue($msg)
Start-Sleep -Milliseconds 600

# B. TextPattern 读回验证（这才是 egui 真实值通道）
$tpOk = $false; $tpText = ""
try {
    $tp = $edit.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)
    $tpText = $tp.DocumentRange.GetText(200)
    $tpOk = $true
} catch { $tpOk = $false }
Write-Output "textpattern_ok=$tpOk readback='$tpText'"

# 截图输入框区域
$b = $edit.Current.BoundingRectangle
$stamp = Get-Date -Format "HHmmss"
$shotSet = Join-Path $OutDir "task5_diag18_setvalue_$stamp.png"
Save-Rect ([int]$b.X - 10) ([int]$b.Y - 15) ([int]($b.X + $b.Width + 10)) ([int]($b.Y + $b.Height + 15)) $shotSet 2

# C. 查找发送按钮 ↑ -> InvokePattern
$condWin2 = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NativeWindowHandleProperty, $hwnd.ToInt32())
$win2 = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $condWin2)
$condBtn = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Button)
$btns = $win2.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condBtn)
$sendBtn = $null
foreach ($bb in $btns) { if ($bb.Current.Name -eq '↑') { $sendBtn = $bb; break } }
if (-not $sendBtn) { throw "SEND_BUTTON_NOT_FOUND" }
Write-Output "send_btn_patterns:"
foreach ($pidp in $sendBtn.GetSupportedPatterns()) { Write-Output "  $($pidp.ProgrammaticName)" }

$invokeOk = $false
try {
    $ip = $sendBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
    $ip.Invoke()
    $invokeOk = $true
} catch { $invokeOk = $false }
Write-Output "invoke_send=$invokeOk"
Start-Sleep -Milliseconds 2500

$sidecar = Join-Path $iso "Today\launch-aaaaaaaa-1111-2222-3333-444444444444.json"
function Get-MsgCount { (Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json).messages.Count }
$before0 = Get-MsgCount; Start-Sleep -Seconds 2; $before = Get-MsgCount
$deadline = [DateTime]::Now.AddSeconds(40)
$after = $before
while ([DateTime]::Now -lt $deadline) {
    Start-Sleep -Milliseconds 1000
    $after = Get-MsgCount
    if ($after -ne $before) { break }
}
$after = Get-MsgCount
$j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
$lastAgent = ""; $userText = ""
foreach ($m in @($j.messages)) {
    if ($m.from -eq 'Agent') { $lastAgent = $m.text }
    if ($m.from -eq 'User') { $userText = $m.text }
}
Write-Output "delta=$($after - $before) before=$before after=$after"
Write-Output "last_user='$userText'"
Write-Output "last_agent='$lastAgent'"
Write-Output "shot_set=$shotSet"
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
exit 0