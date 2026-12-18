Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile("$env:TEMP\todaycn-t11-repro\after_enlarge.png")
$w=$bmp.Width; $h=$bmp.Height
Write-Output "size=${w}x${h}"
$pts = @(
  ,@(2,2), @([int]($w-3),2), @(2,[int]($h-3)), @([int]($w-3),[int]($h-3)),
  ,@([int]($w/2),[int]($h-3)), @([int]($w-3),[int]($h/2)), @([int]($w/2),2), @(2,[int]($h/2))
)
foreach($pt in $pts){ $c=$bmp.GetPixel($pt[0],$pt[1]); Write-Output "px($($pt[0]),$($pt[1]))=(R$($c.R),G$($c.G),B$($c.B))" }
# edge color histogram: top/bottom rows, left/right columns, every 2px, classify dark
$dark=0; $total=0
foreach($x in 0..([int]($w-1))) { if ($x % 2 -ne 0) { continue }; $c=$bmp.GetPixel($x,0); $total++; if($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 40){$dark++} }
foreach($x in 0..([int]($w-1))) { if ($x % 2 -ne 0) { continue }; $c=$bmp.GetPixel($x,[int]($h-1)); $total++; if($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 40){$dark++} }
foreach($y in 0..([int]($h-1))) { if ($y % 2 -ne 0) { continue }; $c=$bmp.GetPixel(0,$y); $total++; if($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 40){$dark++} }
foreach($y in 0..([int]($h-1))) { if ($y % 2 -ne 0) { continue }; $c=$bmp.GetPixel([int]($w-1),$y); $total++; if($c.R -lt 40 -and $c.G -lt 40 -and $c.B -lt 40){$dark++} }
Write-Output "edge dark=$dark total=$total"
# find any large non-background region: sample interior colors - count pixels not in (242,242,244)/(245,245,247)/(255,255,255) but dark
$bmp.Dispose()