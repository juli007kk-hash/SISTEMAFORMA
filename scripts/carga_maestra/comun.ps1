# SISTEMA FORMA | Funciones comunes de la carga maestra.
# Read-ForMaCatalog: lee los INSERT de un export del catalogo (categories, products, product_variants) sin conectarse a ninguna base.
function Parse-Values([string]$s) {
  $vals = New-Object System.Collections.Generic.List[object]; $i = 0; $n = $s.Length
  while ($i -lt $n) {
    while ($i -lt $n -and $s[$i] -match '[\s,]') { $i++ }
    if ($i -ge $n) { break }
    if ($s[$i] -eq "'") {
      $sb = New-Object Text.StringBuilder; $i++
      while ($i -lt $n) { if ($s[$i] -eq "'") { if ($i + 1 -lt $n -and $s[$i + 1] -eq "'") { [void]$sb.Append("'"); $i += 2; continue } else { $i++; break } }; [void]$sb.Append($s[$i]); $i++ }
      if ($i -lt $n -and $s.Substring($i) -match '^::jsonb') { $i += 7 }
      $vals.Add($sb.ToString())
    } else {
      $j = $i; while ($j -lt $n -and $s[$j] -ne ',') { $j++ }
      $tok = $s.Substring($i, $j - $i).Trim(); $i = $j
      if ($tok -eq 'null') { $vals.Add($null) } elseif ($tok -eq 'true') { $vals.Add($true) } elseif ($tok -eq 'false') { $vals.Add($false) } else { $vals.Add($tok) }
    }
  }
  , $vals
}
function Read-ForMaCatalog([string]$Sql) {
$res = @{ categories = @(); products = @(); variants = @() }
foreach ($line in Get-Content $Sql -Encoding UTF8) {
  if ($line -notmatch '^insert into public\.(categories|products|product_variants)\(([^)]*)\) values\((.*)\)( on conflict.*)?;\s*$') { continue }
  $t = $Matches[1]; $cols = $Matches[2] -split ','; $v = Parse-Values $Matches[3]
  if ($v.Count -ne $cols.Count) { throw "Columnas distintas en: $($line.Substring(0,80))" }
  $o = [ordered]@{}; for ($k = 0; $k -lt $cols.Count; $k++) { $o[$cols[$k].Trim()] = $v[$k] }
  switch ($t) { 'categories' { $res.categories += [pscustomobject]$o } 'products' { $res.products += [pscustomobject]$o } 'product_variants' { $res.variants += [pscustomobject]$o } }
}
$res
}
