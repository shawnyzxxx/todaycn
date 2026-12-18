# DEF-06 逐像素扫描：y=745 与 y=760 两行，x 310..398 每像素色值
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile("C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png")
foreach($yy in @(740,745,755,760,765)){
    $line = ""
    for($x=310;$x -le 398;$x++){
        $c=$bmp.GetPixel($x,$yy)
        $tag='.'
        if($c.R -eq 0x00 -and $c.G -eq 0x7A -and $c.B -eq 0xFF){$tag='B'}
        elseif($c.R -eq 0xF2 -and $c.G -eq 0xF2 -and $c.B -eq 0xF4){$tag='r'}
        elseif($c.R -eq 0xF5 -and $c.G -eq 0xF5 -and $c.B -eq 0xF7){$tag='g'}
        elseif($c.R -ge 0xD8 -and $c.B -ge 0xE0 -and $c.R -lt 0xFF){$tag='a'} # 抗锯齿
        elseif($c.R -eq 255 -and $c.G -eq 255 -and $c.B -eq 255){$tag='#'}
        else {$tag='o'}
        $line += $tag
    }
    Write-Host ("y={0} [{1}]" -f $yy,$line)
}
Write-Host "positions: 310,320,330,340,350,360,370,380,390"
for($x=310;$x -le 398;$x+=5){ Write-Host -NoNewline ("{0,4}" -f $x) }; Write-Host ""
$bmp.Dispose()