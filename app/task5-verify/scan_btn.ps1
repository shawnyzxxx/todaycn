# 扫描截图找蓝色发送按钮与输入框（R08）
Add-Type -AssemblyName System.Drawing
$dir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
foreach ($f in @("e2e_main_before.png", "e2e_main_typed.png")) {
    $src = [System.Drawing.Bitmap]::FromFile((Join-Path $dir $f))
    $w = $src.Width; $h = $src.Height
    Write-Output "$f size=$w x $h"
    $bminX = 99999; $bmaxX = -1; $bminY = 99999; $bmaxY = -1; $cnt = 0
    for ($y = [Math]::Max(0, $h - 140); $y -lt $h; $y++) {
        for ($x = 0; $x -lt $w; $x++) {
            $px = $src.GetPixel($x, $y)
            if ([math]::Abs($px.R - 0) -lt 45 -and [math]::Abs($px.G - 122) -lt 45 -and [math]::Abs($px.B - 255) -lt 45) {
                $cnt++
                if ($x -lt $bminX) { $bminX = $x }
                if ($x -gt $bmaxX) { $bmaxX = $x }
                if ($y -lt $bminY) { $bminY = $y }
                if ($y -gt $bmaxY) { $bmaxY = $y }
            }
        }
    }
    Write-Output "  blue_px=$cnt bbox=($bminX,$bminY)-($bmaxX,$bmaxY)"
    # 输入框区域采样：rail 左栏（client 0..380，截图偏移边框 ~8px）
    $inX = 150 + 8; $inY = $h - 42   # client(150,757) ≈ 截图内 y = 799-757+? 简化：底部上 42px
    $sample = $src.GetPixel($inX, $inY)
    Write-Output "  input_sample(x=$inX,y=$inY)=R$($sample.R) G$($sample.G) B$($sample.B)"
    $src.Dispose()
}