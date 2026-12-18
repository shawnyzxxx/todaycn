# DEF-06 按钮局部逐像素字符图：x330..394, y728..792（每 1px 一格）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile("C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png")
for($y=728;$y -le 792;$y++){
    $line=""
    for($x=330;$x -le 394;$x++){
        $c=$bmp.GetPixel($x,$y)
        $tag='.'
        if($c.R -eq 0x00 -and $c.G -eq 0x7A -and $c.B -eq 0xFF){$tag='B'}
        elseif($c.R -eq 0xF2 -and $c.G -eq 0xF2 -and $c.B -eq 0xF4){$tag=' '}
        elseif($c.R -eq 0xF5 -and $c.G -eq 0xF5 -and $c.B -eq 0xF7){$tag=','}
        elseif($c.R -ge 0xD0 -and $c.B -ge 0xD0 -and ($c.R -ne 0xF2 -or $c.G -ne 0xF2 -or $c.B -ne 0xF4)){$tag='a'}
        elseif($c.R -eq 255 -and $c.G -eq 255 -and $c.B -eq 255){$tag='#'}
        else {$tag='o'}
        $line += $tag
    }
    Write-Host ("y={0} |{1}|" -f $y,$line)
}
Write-Host "x: 330                    355                    380" 
Write-Host "   |----+----|----+----|----+----| ----+"
$bmp.Dispose()