# 裁剪截图底部 composer 区域放大保存（R08）
Add-Type -AssemblyName System.Drawing
$dir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
$src = [System.Drawing.Bitmap]::FromFile((Join-Path $dir "e2e_main_before.png"))
# 底部 100px 全宽 + 左栏 rail 全高，便于看清 composer
$h = $src.Height; $w = $src.Width
$cropY = $h - 110
$bmp = New-Object System.Drawing.Bitmap($w, 110)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.DrawImage($src, (New-Object System.Drawing.Rectangle(0,0,$w,110)), (New-Object System.Drawing.Rectangle(0,$cropY,$w,110)), [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()
$bmp.Save((Join-Path $dir "composer_crop.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
# 再裁 2x 放大输入框中段
$bmp2 = New-Object System.Drawing.Bitmap(420, 110)
$g2 = [System.Drawing.Graphics]::FromImage($bmp2)
$g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$g2.DrawImage($src, (New-Object System.Drawing.Rectangle(0,0,420,110)), (New-Object System.Drawing.Rectangle(0,$cropY,210,110)), [System.Drawing.GraphicsUnit]::Pixel)
$g2.Dispose()
$bmp2.Save((Join-Path $dir "composer_zoom.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp2.Dispose()
$src.Dispose()
Write-Output "CROPPED composer_crop.png + composer_zoom.png"