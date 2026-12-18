Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile((Resolve-Path "b1-verify\tasks.png"))
$bmp = New-Object System.Drawing.Bitmap $src
foreach ($y0 in @(116, 132)) {
    $y1 = $y0 + 16
    $cnt = 0
    $xs = @()
    for ($y = $y0; $y -lt $y1; $y++) {
        for ($x = 14; $x -lt 350; $x++) {
            $px = $bmp.GetPixel($x, $y)
            if ([math]::Abs($px.R - 134) -lt 12 -and [math]::Abs($px.G - 134) -lt 12 -and [math]::Abs($px.B - 139) -lt 12) {
                $cnt++
                if ($xs.Count -lt 40 -and -not ($xs -contains $x)) { $xs += $x }
            }
        }
    }
    Write-Output ("y=$y0 gray_px=$cnt xs=[" + ($xs -join ',') + "]")
}
$bmp.Dispose()
$src.Dispose()