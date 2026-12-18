# DEF-06 ASCII 色块图（R11）：rail 底部 region -> 字符矩阵，客观查看遮挡
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Img = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png"
$bmp = [System.Drawing.Bitmap]::FromFile($Img)
$W=$bmp.Width; $H=$bmp.Height
Write-Host "== $Img $($W)x$($H) =="
# region：x 0..395, y 0.72H..H  -> grid 66 cols x 22 rows
$gx0=0; $gx1=395; $gy0=[int]($H*0.72); $gy1=$H-1
$cols=66; $rows=22
$cellW=($gx1-$gx0+1)/$cols; $cellH=($gy1-$gy0+1)/$rows
for($r=0;$r -lt $rows;$r++){
    $line=""
    for($c=0;$c -lt $cols;$c++){
        $px=[int]($gx0+$c*$cellW+$cellW/2); $py=[int]($gy0+$r*$cellH+$cellH/2)
        $col=$bmp.GetPixel($px,$py)
        $ch='.'
        if($col.R -eq 0x00 -and $col.G -eq 0x7A -and $col.B -eq 0xFF -and $col.A -eq 255){$ch='B'}
        elseif($col.R -eq 255 -and $col.G -eq 255 -and $col.B -eq 255){$ch='#'}
        elseif($col.R -eq 0xF2 -and $col.G -eq 0xF2 -and $col.B -eq 0xF4){$ch='r'}
        elseif($col.R -eq 0xF5 -and $col.G -eq 0xF5 -and $col.B -eq 0xF7){$ch='g'}
        elseif($col.R -eq 0xE3 -and $col.G -eq 0xF0 -and $col.B -eq 0xFF){$ch='u'}
        elseif($col.R -lt 100){$ch='x'}
        else {$ch='o'}
        $line += $ch
    }
    $yy=[int]($gy0+$r*$cellH)
    Write-Host ("y={0,4} |{1}|" -f $yy,$line)
}
Write-Host "legend: B=accent-btn #=white r=rail g=bg u=user-bubble x=dark o=other"
Write-Host ("x-axis: 0..395, cell~{0}px" -f [Math]::Round($cellW,1))
$bmp.Dispose()