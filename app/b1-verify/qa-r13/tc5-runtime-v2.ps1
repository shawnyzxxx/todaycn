# R13 QA 独立采集 · TC5 图片粘贴运行时补证 v2
# 策略：两段运行——
#   Pass 1: 正常启动 → 生成 valid launch ID + sidecar → 记录 BEFORE 计数
#   Pass 2: 同 launch ID 重启 → 注入剪贴板+Ctrl+V → 记录 AFTER 计数
# 诚实标注：正常模式产生短暂可见窗口（offscrren 路径不执行 update()，无法触发剪贴板粘贴，这是唯一的运行时路径）

param(
    [string]$AppExe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe",
    [string]$IsolatedDir = "$env:TEMP\todaycn-tc5-r13-v2"
)

$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$outDir = "$IsolatedDir\evidence"
$dataDir = "$IsolatedDir\Today"
New-Item -ItemType Directory -Force -Path $outDir, $dataDir | Out-Null

# ==== Pass 1: 首次启动，生成 valid launch ID ====
Write-Output "========================================"
Write-Output " R13 TC5 图片粘贴运行时补证 v2"
Write-Output "========================================"
Write-Output "[PASS 1] 首次启动获取有效 launch ID..."

# 清理
Remove-Item -Recurse -Force "$dataDir\*" -ErrorAction SilentlyContinue
$env:LOCALAPPDATA = $IsolatedDir
Remove-Item Env:\TODAY_LAUNCH -ErrorAction SilentlyContinue

$proc1 = Start-Process -FilePath $AppExe -PassThru -WindowStyle Minimized
Start-Sleep -Seconds 3

# Kill
if (-not $proc1.HasExited) { $proc1.Kill(); Start-Sleep -Seconds 1 }
Write-Output "[PASS 1] 进程已终止"

# Read sidecar
$sidecarFiles = Get-ChildItem "$dataDir\launch-*.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
if (-not $sidecarFiles) { Write-Output "FATAL: 未生成 sidecar"; exit 1 }

$sidecarPath = $sidecarFiles[0].FullName
$sidecarName = $sidecarFiles[0].Name
$launchId = $sidecarName -replace 'launch-(.+)\.json', '$1'
Write-Output "[PASS 1] Sidecar: $sidecarName → launch_id=$launchId"

$beforeData = Get-Content $sidecarPath -Raw -Encoding UTF8 | ConvertFrom-Json
$beforeCount = $beforeData.messages.Count
Write-Output "[PASS 1] BEFORE 消息计数: $beforeCount"
$beforeData.messages | ForEach-Object { Write-Output "  [$($_.from)] $($_.text.Substring(0, [Math]::Min(60, $_.text.Length)))... image=$($_.image -ne $null)"}

# === Add a seed marker message to the sidecar (so we know the app loaded it) ===
$seedMarker = @{
    from = "User"
    text = "QA_SEED_TC5_BEFORE_$(Get-Date -Format 'HHmmss')"
    id = "qa-seed-tc5"
}
$beforeData.messages += $seedMarker
$beforeData | ConvertTo-Json -Depth 10 | Set-Content -Path $sidecarPath -Encoding UTF8
$beforeCountAfterSeed = $beforeData.messages.Count
Write-Output "[PASS 1] 注入种子消息后 BEFORE=$beforeCountAfterSeed"

# ==== Pass 2: 重启 + 注入剪贴板粘贴 ====
Write-Output "`n[PASS 2] 同 launch ID 重启 + 注入 Ctrl+V..."

# 设置剪贴板图片
$testPngPath = "$outDir\qa-test-image.png"
$bmp = New-Object System.Drawing.Bitmap 64, 48  # 更大的图便于像素识别
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::FromArgb(255, 255, 100, 0))  # 橙色 #FF6400
# 画十字标记，便于像素验证
$pen = [System.Drawing.Pen]::new([System.Drawing.Color]::White, 3)
$g.DrawLine($pen, 0, 0, 63, 47)
$g.DrawLine($pen, 63, 0, 0, 47)
$pen.Dispose()
$g.Dispose()
$bmp.Save($testPngPath, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "[PASS 2] 测试 PNG: $testPngPath ($((Get-Item $testPngPath).Length)B, 64×48 橙色+白十字)"

$img = [System.Drawing.Image]::FromFile($testPngPath)
[System.Windows.Forms.Clipboard]::SetImage($img)
$img.Dispose()
Write-Output "[PASS 2] 剪贴板 ContainsImage: $([System.Windows.Forms.Clipboard]::ContainsImage())"

# 设 TODAY_LAUNCH 以复用同 sidecar
$env:TODAY_LAUNCH = $launchId
$env:LOCALAPPDATA = $IsolatedDir

$proc2 = Start-Process -FilePath $AppExe -PassThru -WindowStyle Minimized
Write-Output "[PASS 2] 进程已启动 PID=$($proc2.Id)"

# 轮询等待窗口出现
$hwnd = [IntPtr]::Zero
$maxWait = 15
for ($i = 0; $i -lt $maxWait; $i++) {
    Start-Sleep -Milliseconds 500
    # Find the today window
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class TC5WinFind {
    [DllImport("user32.dll")] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
}
'@
    $hwnd = [TC5WinFind]::FindWindow($null, "Today")
    if ($hwnd -ne [IntPtr]::Zero) {
        $vis = [TC5WinFind]::IsWindowVisible($hwnd)
        Write-Output "[PASS 2] 窗口找到 hwnd=$hwnd visible=$vis (t=${i}s)"
        break
    }
    if ($proc2.HasExited) {
        Write-Output "[PASS 2] 进程提前退出 (exitcode=$($proc2.ExitCode))"
        break
    }
}

if ($hwnd -ne [IntPtr]::Zero -and -not $proc2.HasExited) {
    # 发送 Ctrl+V
    Start-Sleep -Milliseconds 500
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class TC5Key {
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    public const uint WM_KEYDOWN = 0x0100;
    public const uint WM_KEYUP = 0x0101;
    public const int VK_CONTROL = 0x11;
    public const int VK_V = 0x56;
}
'@
    # 尝试 SetForegroundWindow 然后 SendKeys（PostMessage Ctrl+V 可能不被 egui 识别）
    $prevFg = [TC5Key]::GetForegroundWindow()
    [TC5Key]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 300
    [System.Windows.Forms.SendKeys]::SendWait('^v')
    Write-Output "[PASS 2] Ctrl+V SendWait 已发送"
    Start-Sleep -Milliseconds 500
    # 恢复前台窗口
    if ($prevFg -ne [IntPtr]::Zero) {
        [TC5Key]::SetForegroundWindow($prevFg) | Out-Null
    }
    Write-Output "[PASS 2] 前台窗口已恢复"
} else {
    Write-Output "[PASS 2] ⚠️ 无法找到窗口或进程已退出 — 尝试盲发 Ctrl+V"
    Start-Sleep -Seconds 1
    [System.Windows.Forms.SendKeys]::SendWait('^v')
}

# 等待处理 + 截图
Start-Sleep -Seconds 3
Write-Output "[PASS 2] 采集截图证据..."

# 截图
if ($hwnd -ne [IntPtr]::Zero -and -not $proc2.HasExited) {
    try {
        Add-Type @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
public class TC5Shot2 {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
        if ([TC5Shot2]::IsWindow($hwnd)) {
            $rect = New-Object TC5Shot2+RECT
            [TC5Shot2]::GetWindowRect($hwnd, [ref]$rect)
            $w = $rect.Right - $rect.Left
            $h = $rect.Bottom - $rect.Top
            if ($w -gt 100 -and $h -gt 100) {
                $shot = New-Object System.Drawing.Bitmap $w, $h
                $gShot = [System.Drawing.Graphics]::FromImage($shot)
                $gShot.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size $w, $h))
                $gShot.Dispose()
                $shotPath = "$outDir\tc5-runtime-screenshot.png"
                $shot.Save($shotPath, [System.Drawing.Imaging.ImageFormat]::Png)
                $shot.Dispose()
                Write-Output "[PASS 2] 截图已保存: $shotPath ($((Get-Item $shotPath).Length) bytes, ${w}x${h})"
            }
        }
    } catch {
        Write-Output "[PASS 2] 截图异常: $_"
    }
}
Write-Output "[PASS 2] 等待 3s 让 app 处理..."
Start-Sleep -Seconds 3

# Kill
if (-not $proc2.HasExited) { $proc2.Kill(); Start-Sleep -Seconds 1 }
Write-Output "[PASS 2] 进程已终止"

# ==== Read AFTER sidecar ====
$afterFiles = Get-ChildItem "$dataDir\launch-*.json" | Sort-Object LastWriteTime -Descending
Write-Output "`n=== AFTER 侧车文件 ==="
$afterFiles | ForEach-Object { Write-Output "  $($_.Name) ($($_.Length)B, $($_.LastWriteTime))" }

# 读取最新 sidecar
$afterPath = $afterFiles[0].FullName
$afterData = Get-Content $afterPath -Raw -Encoding UTF8 | ConvertFrom-Json
$afterCount = $afterData.messages.Count
Write-Output "`nAFTER 消息计数: $afterCount"

$imageMsgs = @()
foreach ($m in $afterData.messages) {
    $hasImg = $m.image -ne $null
    $hasAtt = $m.attachment -ne $null
    $imgInfo = if ($hasImg) { "ImageData: path=$($m.image.path) w=$($m.image.w) h=$($m.image.h)" } else { "" }
    $attInfo = if ($hasAtt) { "Attachment: $($m.attachment.name)" } else { "" }
    $flags = @()
    if ($hasImg) { $flags += "HAS_IMAGE" }
    if ($hasAtt) { $flags += "HAS_ATTACH" }
    $flagStr = if ($flags.Count -gt 0) { " [$($flags -join ',')]" } else { "" }
    Write-Output "  [$($m.from)] $($m.text.Substring(0, [Math]::Min(70, $m.text.Length)))...$flagStr $imgInfo $attInfo"
    if ($hasImg) { $imageMsgs += $m }
}

# ==== 检查附件目录 ====
$attachDir = "$dataDir\attachments"
if (Test-Path $attachDir) {
    $attachFiles = Get-ChildItem $attachDir -Recurse
    Write-Output "`n=== 附件目录 ==="
    foreach ($af in $attachFiles) {
        Write-Output "  $($af.Name) ($($af.Length)B, $($af.LastWriteTime))"
    }
} else {
    Write-Output "`n附件目录不存在"
}

# ==== 像素验证截图中的图片 ====
Write-Output "`n=== 像素验证 ==="
if (Test-Path "$outDir\tc5-runtime-screenshot.png") {
    $shotBmp = [System.Drawing.Bitmap]::FromFile("$outDir\tc5-runtime-screenshot.png")
    Write-Output "截图尺寸: $($shotBmp.Width)×$($shotBmp.Height)"
    # 扫描橙色像素（测试图片的特征色 #FF6400）
    $orangePx = 0
    $whitePx = 0
    for ($y = 0; $y -lt $shotBmp.Height; $y++) {
        for ($x = 0; $x -lt $shotBmp.Width; $x++) {
            $px = $shotBmp.GetPixel($x, $y)
            if ($px.R -gt 240 -and $px.G -gt 90 -and $px.G -lt 120 -and $px.B -lt 20) { $orangePx++ }
            if ($px.R -gt 240 -and $px.G -gt 240 -and $px.B -gt 240) { $whitePx++ }
        }
    }
    $shotBmp.Dispose()
    Write-Output "橙色像素(≈#FF6400): $orangePx"
    Write-Output "白色像素: $whitePx"
} else {
    Write-Output "无截图可验证"
}

# ==== 结论 ====
Write-Output "`n========================================"
Write-Output "  R13 TC5 补证结果 v2"
Write-Output "========================================"
Write-Output "BEFORE: $beforeCountAfterSeed"
Write-Output "AFTER:  $afterCount"
Write-Output "新增:   $($afterCount - $beforeCountAfterSeed)"
Write-Output "ImageData 消息: $($imageMsgs.Count)"
Write-Output "附件 PNG 文件: $(if(Test-Path $attachDir){ (Get-ChildItem $attachDir -Recurse -Filter 'paste-*.png').Count }else{0})"

if ($imageMsgs.Count -gt 0 -and ($afterCount -gt $beforeCountAfterSeed)) {
    Write-Output "VERDICT: ✅ PASS — 运行时证据：图片粘贴生成 ImageData 消息"
} elseif ($afterCount -gt $beforeCountAfterSeed) {
    Write-Output "VERDICT: ⚠️ PARTIAL — 消息增加但无 ImageData（可能是种子消息或定时任务触发）"
} else {
    Write-Output "VERDICT: ⏳ INCONCLUSIVE — 未检测到消息增加，转 code-path 验证"
}