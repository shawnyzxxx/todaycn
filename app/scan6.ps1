$ErrorActionPreference = 'Stop'
$root = 'C:\Users\28446\Documents\Craft Anything\todaycn\app'
$out  = Join-Path $root 'shots\scan6.txt'
$lines = [System.IO.File]::ReadAllLines((Join-Path $root 'src\main.rs'))
$res = New-Object System.Collections.Generic.List[string]

$res.Add("=== main.rs tokens ===")
$pat = '111112|0x11, 0x11, 0x12|d7dde4|c9ced6|595\.0|615\.0|617\.0|594\.0|RAIL_W'
for ($i = 0; $i -lt $lines.Length; $i++) {
    if ($lines[$i] -match $pat) {
        $res.Add(('{0}: {1}' -f ($i + 1), $lines[$i].Trim()))
    }
}

$res.Add("")
$res.Add("=== ps1 files ===")
Get-ChildItem -Path $root -Filter '*.ps1' | ForEach-Object {
    $res.Add(('{0}  {1} B' -f $_.Name, $_.Length))
}

$res.Add("")
$res.Add("=== cmd / bat ===")
Get-ChildItem -Path $root -Filter '*.cmd' | ForEach-Object { $res.Add(('{0}  {1} B' -f $_.Name, $_.Length)) }
Get-ChildItem -Path $root -Filter '*.bat' | ForEach-Object { $res.Add(('{0}  {1} B' -f $_.Name, $_.Length)) }

$res.Add("")
$res.Add("=== shots dir ===")
$shots = Join-Path $root 'shots'
if (Test-Path $shots) {
    Get-ChildItem -Path $shots | Sort-Object Name | ForEach-Object {
        $res.Add(('{0}  {1} B' -f $_.Name, $_.Length))
    }
} else {
    $res.Add("(no shots dir)")
}

$res.Add("")
$res.Add(('main.rs lines: {0}' -f $lines.Length))
[System.IO.File]::WriteAllLines($out, $res, (New-Object System.Text.UTF8Encoding($false)))
Write-Output "DONE"
