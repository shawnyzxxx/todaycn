$ErrorActionPreference = 'Stop'
$doc = 'C:\Users\28446\Documents\Craft Anything\xuezhimiao\app\MECHANICS.md'
$out = New-Object System.Collections.Generic.List[string]
$i = 0
foreach ($line in [System.IO.File]::ReadAllLines($doc)) {
    $i++
    if ($line -match 'api::') { $out.Add("$i | $line") }
}
$out.Add('--- total lines: ' + $i)
$out | Set-Content -LiteralPath 'C:\Users\28446\Documents\Craft Anything\xuezhimiao\app\shots\apicheck.txt' -Encoding UTF8
