Add-Type -AssemblyName System.Drawing

$imgPath = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\round-6-glass.png'
$outPath = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\measure6.txt'

$lines = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path $imgPath)) {
    $lines.Add("MISSING: $imgPath")
    [System.IO.File]::WriteAllLines($outPath, $lines)
    Write-Output "MISSING"
    exit 1
}

$bmp = New-Object System.Drawing.Bitmap($imgPath)
$w = $bmp.Width
$h = $bmp.Height
$rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$stride = $data.Stride
$buf = New-Object byte[] ($stride * $h)
[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $buf, 0, $buf.Length)
$bmp.UnlockBits($data)
$bmp.Dispose()

$lines.Add("IMAGE $imgPath")
$lines.Add("SIZE ${w}x${h}  stride=$stride")

# luma helper inline (integer, 0..255)
function Luma([int]$r, [int]$g, [int]$b) {
    return [int]([math]::Floor((299 * $r + 587 * $g + 114 * $b) / 1000.0))
}

# pass 1: global min, bright counts, histogram buckets
$minL = 999
$minX = -1
$minY = -1
$bright = 0          # luma > 235
$veryBright = 0      # luma >= 250
$total = $w * $h
$hist = New-Object int[] 8   # 0-31,32-63,...,224-255
for ($y = 0; $y -lt $h; $y++) {
    $row = $y * $stride
    for ($x = 0; $x -lt $w; $x++) {
        $i = $row + $x * 4
        $b = [int]$buf[$i]
        $g = [int]$buf[$i + 1]
        $r = [int]$buf[$i + 2]
        $l = [int]([math]::Floor((299 * $r + 587 * $g + 114 * $b) / 1000.0))
        if ($l -lt $minL) { $minL = $l; $minX = $x; $minY = $y }
        if ($l -gt 235) { $bright++ }
        if ($l -ge 250) { $veryBright++ }
        $bucket = [int]([math]::Floor($l / 32.0))
        if ($bucket -gt 7) { $bucket = 7 }
        $hist[$bucket]++
    }
}

$lines.Add("TOTAL_PIXELS $total")
$lines.Add("DARKEST $minL at ($minX,$minY)")
$lines.Add("BRIGHT_GT235 $bright  = $([math]::Round(100.0 * $bright / $total, 2)) pct")
$lines.Add("VERY_BRIGHT_GE250 $veryBright  = $([math]::Round(100.0 * $veryBright / $total, 2)) pct")
$lines.Add("HISTOGRAM 0-31=$($hist[0]) 32-63=$($hist[1]) 64-95=$($hist[2]) 96-127=$($hist[3]) 128-159=$($hist[4]) 160-191=$($hist[5]) 192-223=$($hist[6]) 224-255=$($hist[7])")

# pass 2: flat-area min (skip glyph strokes / antialias edges):
# a pixel counts only when its 4 neighbours within +-1 differ by <= 3 from it.
$flatMin = 999
$flatX = -1
$flatY = -1
for ($y = 1; $y -lt ($h - 1); $y++) {
    $row = $y * $stride
    for ($x = 1; $x -lt ($w - 1); $x++) {
        $i = $row + $x * 4
        $l = [int]([math]::Floor((299 * [int]$buf[$i + 2] + 587 * [int]$buf[$i + 1] + 114 * [int]$buf[$i]) / 1000.0))
        if ($l -ge $flatMin) { continue }
        $ok = $true
        foreach ($d in @(-4, 4, -$stride, $stride)) {
            $j = $i + $d
            $ln = [int]([math]::Floor((299 * [int]$buf[$j + 2] + 587 * [int]$buf[$j + 1] + 114 * [int]$buf[$j]) / 1000.0))
            if ([math]::Abs($ln - $l) -gt 3) { $ok = $false; break }
        }
        if ($ok) { $flatMin = $l; $flatX = $x; $flatY = $y }
    }
}
$lines.Add("DARKEST_FLAT_AREA $flatMin at ($flatX,$flatY)   (4-neighbour uniformity <=3; glyph strokes excluded)")

# pass 3: named samples
function Sample([string]$tag, [int]$x, [int]$y) {
    if ($x -lt 0 -or $y -lt 0 -or $x -ge $w -or $y -ge $h) { return "$tag ($x,$y) OUT_OF_RANGE" }
    $i = $y * $stride + $x * 4
    $b = [int]$buf[$i]
    $g = [int]$buf[$i + 1]
    $r = [int]$buf[$i + 2]
    $l = [int]([math]::Floor((299 * $r + 587 * $g + 114 * $b) / 1000.0))
    $hex = ('#{0:x2}{1:x2}{2:x2}' -f $r, $g, $b)
    return ("{0,-24} ({1,4},{2,3})  {3}  luma={4}" -f $tag, $x, $y, $hex, $l)
}

$lines.Add("--- RIGHT COLUMN (no wash; should be the sky layer itself) ---")
$lines.Add((Sample 'right y=0     ' 700 0))
$lines.Add((Sample 'right y=1     ' 700 1))
$lines.Add((Sample 'right y=20    ' 700 20))
$lines.Add((Sample 'right y=40    ' 700 40))
$lines.Add((Sample 'right y=41    ' 700 41))
$lines.Add((Sample 'right y=60    ' 700 60))
$lines.Add((Sample 'right y=120   ' 700 120))
$lines.Add((Sample 'right y=400   ' 700 400))
$lines.Add((Sample 'right y=780   ' 700 780))
$lines.Add((Sample 'right x=620 y40' 620 40))
$lines.Add((Sample 'right x=1210 y40' 1210 40))

$lines.Add("--- LEFT RAIL (translucent, sky shows through) ---")
$lines.Add((Sample 'left y=0      ' 100 0))
$lines.Add((Sample 'left y=40     ' 100 40))
$lines.Add((Sample 'left y=400    ' 100 400))
$lines.Add((Sample 'left y=760    ' 100 760))
$lines.Add((Sample 'left y=807    ' 100 807))
$lines.Add((Sample 'left x=590 y400' 590 400))

$lines.Add("--- SEPARATOR / CARD ---")
$lines.Add((Sample 'sep x=594 y400' 594 400))
$lines.Add((Sample 'sep x=595 y400' 595 400))
$lines.Add((Sample 'sep x=596 y400' 596 400))
$lines.Add((Sample 'card x=800 y200' 800 200))

$lines.Add("--- RIGHT COLUMN VERTICAL SCAN x=700, y=0..80 step 4 ---")
$scan = @()
for ($y = 0; $y -le 80; $y += 4) {
    $i = $y * $stride + 700 * 4
    $l = [int]([math]::Floor((299 * [int]$buf[$i + 2] + 587 * [int]$buf[$i + 1] + 114 * [int]$buf[$i]) / 1000.0))
    $scan += ("y=$y l=$l")
}
$lines.Add(($scan -join '  |  '))

[System.IO.File]::WriteAllLines($outPath, $lines)
Write-Output "DONE"
