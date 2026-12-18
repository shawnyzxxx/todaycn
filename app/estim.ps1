$p = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\mechanics.json'
$lines = [System.IO.File]::ReadAllLines($p)
$out = New-Object System.Collections.ArrayList
$n = 0
foreach ($l in $lines) {
    $n++
    if ($l -match '"estimated"\s*:\s*true') {
        $name = '?'
        if ($l -match '"name"\s*:\s*"([^"]*)"') { $name = $matches[1] }
        $grp = '?'
        if ($l -match '"group"\s*:\s*"([^"]*)"') { $grp = $matches[1] }
        [void]$out.Add("$n`t$grp`t$name")
    }
}
[void]$out.Add("--- total estimated: $($out.Count)")
Set-Content -Path 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\estim.json.txt' -Value $out -Encoding UTF8
"done"
