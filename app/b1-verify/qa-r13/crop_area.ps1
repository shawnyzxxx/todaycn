# 用户气泡完整区 y 40..200, x 0..380 放大 6x（不画网格，保留原色，另存为上色版本供目视）
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$bmp = New-Object System.Drawing.Bitmap $src
$w = 380; $h = 160; $scale = 6
$zoomed = New-Object System.Drawing.Bitmap -ArgumentList ([int]($w*$scale)), ([int]($h*$scale))
$g = [System.Drawing.Graphics]::FromImage($zoomed)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
$crop = New-Object System.Drawing.Rectangle(0, 40, $w, $h)
$g.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$zoomed.Width,$zoomed.Height)), $crop, [System.Drawing.GraphicsUnit]::Pixel)
$zoomed.Save('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_bubble_area_6x.png', [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $zoomed.Dispose(); $bmp.Dispose(); $src.Dispose()
Write-Output OK