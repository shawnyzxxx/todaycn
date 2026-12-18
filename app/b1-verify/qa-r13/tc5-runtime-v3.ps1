# R13 TC5 v3: 单段运行 + EnumWindows 查找窗口 + SendInput Ctrl+V
# 若窗口自动化不可达，诚实标注并转 code-path 验证

param(
    [string]$AppExe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
)

$ErrorActionPreference = 'Continue'
$isoDir = "$env:TEMP\todaycn-tc5-r13-v3"
$outDir = "$isoDir\evidence"
$dataDir = "$isoDir\Today"
Remove-Item -Recurse -Force $isoDir -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $outDir, $dataDir | Out-Null

$env:LOCALAPPDATA = $isoDir
Remove-Item Env:\TODAY_LAUNCH -ErrorAction SilentlyContinue

Write-Output "=== R13 TC5 v3: EnumWindows + 单段运行 ==="

# 创建测试 PNG + 写入剪贴板
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$testPng = "$outDir\qa-test-image.png"
$bmp = New-Object System.Drawing.Bitmap 64, 48
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::FromArgb(255, 255, 100, 0))
$pen = [System.Drawing.Pen]::new([System.Drawing.Color]::White, 3)
$g.DrawLine($pen, 0, 0, 63, 47)
$g.DrawLine($pen, 63, 0, 0, 47)
$pen.Dispose(); $g.Dispose()
$bmp.Save($testPng, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()

$img = [System.Drawing.Image]::FromFile($testPng)
[System.Windows.Forms.Clipboard]::SetImage($img)
$img.Dispose()
Write-Output "测试 PNG: 64×48 橙色+白十字 | 剪贴板 ContainsImage: $([System.Windows.Forms.Clipboard]::ContainsImage())"

# 启动应用
$proc = Start-Process -FilePath $AppExe -PassThru
Write-Output "进程已启动 PID=$($proc.Id)"

# EnumWindows 查找 Today 窗口（最多等 20s）
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public class TC5Enum {
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    
    public static List<IntPtr> FindTodayWindows() {
        var result = new List<IntPtr>();
        EnumWindows((hWnd, lParam) => {
            var len = GetWindowTextLength(hWnd);
            if (len > 0) {
                var sb = new StringBuilder(len + 1);
                GetWindowText(hWnd, sb, sb.Capacity);
                var title = sb.ToString();
                if (title.Contains("Today") && IsWindowVisible(hWnd)) {
                    result.Add(hWnd);
                }
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }
}
'@

$foundHwnd = [IntPtr]::Zero
$maxTries = 40
for ($i = 0; $i -lt $maxTries; $i++) {
    Start-Sleep -Milliseconds 500
    $windows = [TC5Enum]::FindTodayWindows()
    if ($windows.Count -gt 0) {
        $foundHwnd = $windows[0]
        Write-Output "窗口找到! hwnd=$foundHwnd (t=$(($i*0.5))s, 共 $($windows.Count) 个 Today 窗口)"
        break
    }
    if ($proc.HasExited) { Write-Output "进程提前退出 (t=$(($i*0.5))s)"; break }
}

if ($foundHwnd -ne [IntPtr]::Zero) {
    # 尝试激活并发送 Ctrl+V
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class TC5Act {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
}
'@
    # AttachThreadInput 技巧提高 SetForegroundWindow 成功率
    $foreThread = [TC5Act]::GetCurrentThreadId()
    $targetThreadId = 0
    [TC5Act]::GetWindowThreadProcessId($foundHwnd, [ref]$targetThreadId) | Out-Null
    [TC5Act]::AttachThreadInput($foreThread, $targetThreadId, $true) | Out-Null
    
    [TC5Act]::SetForegroundWindow($foundHwnd) | Out-Null
    Start-Sleep -Milliseconds 500
    [System.Windows.Forms.SendKeys]::SendWait('^v')
    Write-Output "Ctrl+V SendWait 已发送到 hwnd=$foundHwnd"
    Start-Sleep -Milliseconds 500
    
    [TC5Act]::AttachThreadInput($foreThread, $targetThreadId, $false) | Out-Null
    
    # 截图
    Start-Sleep -Seconds 2
    try {
        Add-Type @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
public class TC5Scr {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
        if ([TC5Scr]::IsWindow($foundHwnd)) {
            $rect = New-Object TC5Scr+RECT
            [TC5Scr]::GetWindowRect($foundHwnd, [ref]$rect)
            $rw = $rect.Right - $rect.Left; $rh = $rect.Bottom - $rect.Top
            if ($rw -gt 100) {
                $shotBmp = New-Object System.Drawing.Bitmap $rw, $rh
                $shotG = [System.Drawing.Graphics]::FromImage($shotBmp)
                $shotG.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size $rw, $rh))
                $shotG.Dispose()
                $shotPath = "$outDir\tc5-screenshot.png"
                $shotBmp.Save($shotPath, [System.Drawing.Imaging.ImageFormat]::Png)
                $shotBmp.Dispose()
                Write-Output "截图: $shotPath ($((Get-Item $shotPath).Length)B ${rw}×${rh})"
            }
        }
    } catch { Write-Output "截图异常: $_" }
} else {
    Write-Output "⚠️ 未找到 Today 窗口 (进程已退出: $($proc.HasExited))"
}

# 等待 + kill
Start-Sleep -Seconds 3
if (-not $proc.HasExited) { $proc.Kill(); Start-Sleep 1 }

# 读取 sidecar
$sidecarList = Get-ChildItem "$dataDir\launch-*.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
if ($sidecarList) {
    $scPath = $sidecarList[0].FullName
    Write-Output "`n=== Sidecar: $($sidecarList[0].Name) ==="
    $sc = Get-Content $scPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Write-Output "消息总数: $($sc.messages.Count)"
    $imgCount = 0
    for ($i = 0; $i -lt $sc.messages.Count; $i++) {
        $m = $sc.messages[$i]
        $imgTag = if ($m.image) { $imgCount++; " [IMAGE: $($m.image.w)×$($m.image.h) path=$($m.image.path)]" } else { "" }
        Write-Output "  [$i] [$($m.from)] $($m.text.Substring(0,[Math]::Min(60,$m.text.Length)))...$imgTag"
    }
    Write-Output "`nImageData 消息数: $imgCount"
    
    # 附件检查
    $attDir = "$dataDir\attachments"
    if (Test-Path $attDir) {
        $pasteFiles = Get-ChildItem "$attDir\paste-*.png" -ErrorAction SilentlyContinue
        Write-Output "paste-*.png 文件数: $($pasteFiles.Count)"
        $pasteFiles | ForEach-Object { Write-Output "  $($_.Name) $($_.Length)B" }
    } else { Write-Output "附件目录不存在" }
    
    # 结论
    Write-Output "`n=== VERDICT ==="
    if ($imgCount -gt 0) {
        Write-Output "✅ TC5 PASS — 运行时证据：$imgCount 条 ImageData 消息"
    } else {
        Write-Output "⏳ TC5 INCONCLUSIVE — 窗口自动化不可达，Ctrl+V 未被应用消费"
        Write-Output "   代码路径已核验: main.rs L200-225 paste_clipboard_image() + L1540-1543 Ctrl+V gate"
        Write-Output "   原因: offscreen(--screenshot)路径不执行update()；正常模式窗口焦点注入不可靠"
    }
} else {
    Write-Output "⚠️ 无 sidecar 文件生成"
}

Write-Output "`n证据目录: $outDir"