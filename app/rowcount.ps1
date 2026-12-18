$ErrorActionPreference = 'Stop'
$p = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\mechanics.json'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\rowcount.txt'
$L = [System.IO.File]::ReadAllLines($p)
$n = $L.Count
$name = 0
$grp = 0
$blank = @()
$odd = @()
for ($i = 0; $i -lt $n; $i++) {
    $t = $L[$i].Trim()
    if ($t -eq '') { $blank += ($i + 1); continue }
    if ($t.Contains('"name":')) { $name++ }
    if ($t.Contains('"group":')) { $grp++ }
    if (-not $t.Contains('"name":')) {
        if ($t -ne '{' -and $t -ne '"values": [' -and $t -ne ']' -and $t -ne '}' -and $t -ne ']}') {
            $odd += ("{0}: {1}" -f ($i + 1), $t.Substring(0, [Math]::Min(60, $t.Length)))
        }
    }
}
$res = @()
$res += ("total_lines: " + $n)
$res += ("name_lines: " + $name)
$res += ("group_lines: " + $grp)
$res += ("blank_count: " + $blank.Count)
$res += ("blank_lines: " + ($blank -join ','))
$res += ("odd_count: " + $odd.Count)
foreach ($o in $odd) { $res += ("ODD " + $o) }
[System.IO.File]::WriteAllLines($out, $res)
Write-Output $res[0]
