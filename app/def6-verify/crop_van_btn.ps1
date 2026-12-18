# DEF-06 原版 composer 按钮特写裁切（R11）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$srcImg = [System.Drawing.Bitmap]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-030-original-home.png')
$destPath = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\vanilla-composer-btn.png'
$rc = [System.Drawing.Rectangle]::new(380, 730, 215, 62)
$clip = $srcImg.Clone($rc, $srcImg.PixelFormat)
$scale = 4
$zoom = New-Object System.Drawing.Bitmap(($rc.Width * $scale), ($rc.Height * $scale))
$gr = [System.Drawing.Graphics]::FromImage($zoom)
$gr.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$gr.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
$gr.DrawImage($clip, 0, 0, $zoom.Width, $zoom.Height)
$gr.Dispose(); $clip.Dispose()
$zoom.Save($destPath, [System.Drawing.Imaging.ImageFormat]::Png)
$zoom.Dispose(); $srcImg.Dispose()
$f = Get-Item $destPath
Write-Host "SAVED $destPath $($f.Length)B rc=($($rc.X),$($rc.Y),$($rc.Width),$($rc.Height))"