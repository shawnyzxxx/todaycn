Add-Type -AssemblyName System.Drawing
$png = "C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\out.png"
$out = "C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\verify8.txt"
$lines = New-Object System.Collections.ArrayList

$bytes = [System.IO.File]::ReadAllBytes($png)
$sig = ($bytes[0..7] | ForEach-Object { $_.ToString("X2") }) -join " "
$w = ([int]$bytes[16] * 16777216) + ([int]$bytes[17] * 65536) + ([int]$bytes[18] * 256) + [int]$bytes[19]
$h = ([int]$bytes[20] * 16777216) + ([int]$bytes[21] * 65536) + ([int]$bytes[22] * 256) + [int]$bytes[23]
[void]$lines.Add("SIG $sig")
[void]$lines.Add("IHDR ${w}x${h}")
[void]$lines.Add("BYTES $($bytes.Length)")

$bmp = New-Object System.Drawing.Bitmap $png
[void]$lines.Add("BMP $($bmp.Width)x$($bmp.Height)")

$colors = @{}
$white = 0
$bean = 0
$total = 0
for ($y = 0; $y -lt $bmp.Height; $y += 2) {
  for ($x = 0; $x -lt $bmp.Width; $x += 2) {
    $c = $bmp.GetPixel($x, $y)
    $key = "$($c.R),$($c.G),$($c.B)"
    if ($colors.ContainsKey($key)) { $colors[$key]++ } else { $colors[$key] = 1 }
    if ($c.R -eq 255 -and $c.G -eq 255 -and $c.B -eq 255) { $white++ }
    if ($c.R -eq 251 -and $c.G -eq 251 -and $c.B -eq 250) { $bean++ }
    $total++
  }
}
$distinct = $colors.Count
[void]$lines.Add("SAMPLED $total DISTINCT $distinct")
[void]$lines.Add("PURE_WHITE $white PURE_BEAN $bean")
$top = $colors.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 10
foreach ($t in $top) { [void]$lines.Add("TOP $($t.Key) x$($t.Value)") }

for ($y = 10; $y -lt $bmp.Height; $y += 60) {
  $c = $bmp.GetPixel(200, $y)
  [void]$lines.Add("V x200 y$y = $($c.R),$($c.G),$($c.B)")
}
$probes = @(
  @(300, 200, "bubble-area"),
  @(300, 640, "composer-field-area"),
  @(300, 780, "composer-bottom-67px"),
  @(900, 400, "right-panel"),
  @(20, 400, "rail-left-edge"),
  @(900, 780, "right-bottom-67px"),
  @(1150, 780, "right-bottom-right"),
  @(900, 700, "right-lower"),
  @(20, 760, "sweep-rail-bottom-farleft"),
  @(300, 760, "sweep-rail-bottom-mid"),
  @(560, 760, "sweep-rail-bottom-rightedge"),
  @(600, 760, "sweep-right-of-divider"),
  @(20, 300, "sweep-rail-mid-farleft"),
  @(560, 300, "sweep-rail-mid-rightedge")
)
foreach ($p in $probes) {
  $c = $bmp.GetPixel($p[0], $p[1])
  [void]$lines.Add("P $($p[2]) ($($p[0]),$($p[1])) = $($c.R),$($c.G),$($c.B)")
}

# ---- color-mark search: are the rail's last two strokes (C_SEP, C_BEAN) and the composer top line (C_LINE) on the canvas? ----
$marks = @(
  @(231, 236, 239, "C_SEP"),
  @(237, 234, 228, "C_BEAN"),
  @(228, 228, 228, "C_LINE")
)
foreach ($m in $marks) {
  $hit = 0
  $firstX = -1; $firstY = -1
  $lastX = -1; $lastY = -1
  $minX = 99999; $maxX = -1
  for ($y = 0; $y -lt $bmp.Height; $y += 2) {
    for ($x = 0; $x -lt $bmp.Width; $x += 2) {
      $c = $bmp.GetPixel($x, $y)
      if ($c.R -eq $m[0] -and $c.G -eq $m[1] -and $c.B -eq $m[2]) {
        $hit++
        if ($firstX -lt 0) { $firstX = $x; $firstY = $y }
        $lastX = $x; $lastY = $y
        if ($x -lt $minX) { $minX = $x }
        if ($x -gt $maxX) { $maxX = $x }
      }
    }
  }
  if ($hit -eq 0) {
    [void]$lines.Add("MARK $($m[3]) NONE")
  } else {
    [void]$lines.Add("MARK $($m[3]) hits=$hit first=($firstX,$firstY) last=($lastX,$lastY) xrange=$minX..$maxX")
  }
}

# ---- C_LINE is 1px tall: step 2 can miss it, so scan the composer-top band at step 1 ----
$lineN = 0
$lineYs = @{}
for ($y = 730; $y -le 750; $y++) {
  for ($x = 0; $x -lt $bmp.Width; $x++) {
    $c = $bmp.GetPixel($x, $y)
    if ($c.R -eq 228 -and $c.G -eq 228 -and $c.B -eq 228) {
      $lineN++
      if ($lineYs.ContainsKey($y)) { $lineYs[$y]++ } else { $lineYs[$y] = 1 }
    }
  }
}
if ($lineN -eq 0) {
  [void]$lines.Add("LINE1 NONE in y730..750")
} else {
  foreach ($k in ($lineYs.Keys | Sort-Object)) { [void]$lines.Add("LINE1 y$k x$($lineYs[$k])") }
}

# ---- TABUNDER: the 2px accent underline lives in CentralPanel, not SidePanel ----
$tabhit = 0
$tabfirst = ""
for ($y = 90; $y -lt 140; $y++) {
  for ($x = 600; $x -lt 900; $x += 1) {
    $c = $bmp.GetPixel($x, $y)
    if ($c.R -eq 32 -and $c.G -eq 105 -and $c.B -eq 204) {
      $tabhit++
      if ($tabfirst -eq "") { $tabfirst = "$x,$y" }
    }
  }
}
[void]$lines.Add("TABUNDER hits=$tabhit first=$tabfirst")

$bmp.Dispose()
[System.IO.File]::WriteAllLines($out, $lines)
Write-Output "DONE"
