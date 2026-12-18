$ErrorActionPreference = 'Stop'
$base = 'C:\Users\28446\Documents\Craft Anything\todaycn\app'
$json = Join-Path $base 'mechanics.json'
$md   = Join-Path $base 'MECHANICS.md'
$outf = Join-Path $base 'shots\checkjson.txt'
$o = New-Object System.Collections.Generic.List[string]
$bad = 0

try {
    $raw = [System.IO.File]::ReadAllText($json)
    $lines = [System.IO.File]::ReadAllLines($json)
    $bytes = (New-Object System.IO.FileInfo($json)).Length
    $o.Add("json_bytes: $bytes")
    $o.Add("json_lines: " + $lines.Count)
    $doc = $raw | ConvertFrom-Json
    $o.Add("parsed: ok")
    if ($null -eq $doc.version) { $o.Add('version: MISSING'); $bad++ }
    elseif ($doc.version -ne 1) { $o.Add('version: WRONG -> ' + $doc.version); $bad++ }
    else { $o.Add('version: 1') }
    if ($null -eq $doc.values) { $o.Add('values: MISSING'); $bad++ ; $vals = @() }
    else { $vals = @($doc.values) }
    $o.Add('values_count: ' + $vals.Count)
    $est = 0; $src = 0; $idx = 0
    foreach ($e in $vals) {
        $idx++
        $props = $e.PSObject.Properties.Name
        if (-not ($props -contains 'name'))  { $o.Add("entry $idx : name MISSING");  $bad++ }
        if (-not ($props -contains 'group')) { $o.Add("entry $idx : group MISSING"); $bad++ }
        if (-not ($props -contains 'value')) { $o.Add("entry $idx : value MISSING"); $bad++ }
        if ($props -contains 'estimated') { $est++ }
        if ($props -contains 'source')    { $src++ }
    }
    $o.Add("entries_with_estimated: $est")
    $o.Add("entries_with_source: $src")
    $o.Add("entries_without_source_or_estimated: " + ($vals.Count - $est - $src))
} catch {
    $o.Add('parsed: FAILED -> ' + $_.Exception.Message)
    $bad++
}

foreach ($pair in @(@('MECHANICS.md', $md), @('mechanics.json', $json))) {
    $tag = $pair[0]; $p = $pair[1]
    $n = 0; $hits = 0
    foreach ($line in [System.IO.File]::ReadAllLines($p)) {
        $n++
        if ($line -match 'api::') {
            $hits++
            $o.Add("$tag line $n : api:: -> " + $line.Trim())
        }
    }
    $o.Add("$tag checked_lines: $n  api::_hits: $hits")
}

if ($bad -eq 0) { $o.Add('RESULT: PASS') } else { $o.Add("RESULT: FAIL ($bad problems)") }
$o | Set-Content -LiteralPath $outf -Encoding UTF8
if ($bad -eq 0) { Write-Output 'RESULT: PASS'; exit 0 } else { Write-Output "RESULT: FAIL ($bad)"; exit 1 }
