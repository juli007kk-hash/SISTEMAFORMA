# SISTEMA FORMA | Genera la PLANILLA MAESTRA (Excel) para la carga inicial unica.
# Pre-carga el catalogo REAL de referencia (export de FORMA PRUEBAS) con la columna «accion» VACIA: nada se carga hasta que
# administracion decide fila por fila. No inventa precios, costos, codigos ni cantidades: lo desconocido queda vacio.
# Uso: powershell -File generar_plantilla.ps1 -Catalogo C:\FORMA\operacion\catalogo_vivo_prueba.sql -Salida C:\FORMA\carga_maestra\PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx [-Vacia]
param([string]$Catalogo = 'C:\FORMA\operacion\catalogo_vivo_prueba.sql', [Parameter(Mandatory)][string]$Salida, [switch]$Vacia)
$ErrorActionPreference = 'Stop'
if (Test-Path $Salida) { throw "Ya existe $Salida : no se sobrescribe." }
. (Join-Path $PSScriptRoot 'comun.ps1')

$cat = if ($Vacia) { @{ categories = @(); products = @(); variants = @() } } else { Read-ForMaCatalog $Catalogo }
$catName = @{}; foreach ($c in $cat.categories) { $catName[$c.id] = $c.name }
# Reglas de precio que la migracion 20261118130000 carga como datos de producto (aprobadas). En una base limpia
# los productos se cargan despues de las migraciones: la planilla las lleva para no perderlas.
$reglasMig = @{
  'stickers-etiquetas'   = @{ addon = @{ attr = 'tipo'; value = 'adicional agua'; base = 'base'; match = @('tamano') }; unit_label = 'plancha' }
  'encuadernado-espiral' = @{ qty_mode = 'measure'; unit_label = 'hoja a encuadernar' }
  'wire-o'               = @{ qty_mode = 'measure'; unit_label = 'hoja a encuadernar' }
  'envios'               = @{ delivery_fee = $true }
  'fotos'                = @{ unit_label = 'fotografía' }
}
$precioTxt = @{ fixed = 'fijo'; tiered = 'tramos'; configured = 'configurado'; quote = 'a_cotizar' }

$rowsB = @(); $nombreProd = @{}
foreach ($p in ($cat.products | Sort-Object { $catName[$_.category_id] }, sort_order)) {
  $m = @{}; ($p.metadata | ConvertFrom-Json).psobject.Properties | ForEach-Object { $m[$_.Name] = $_.Value }
  if ($reglasMig.ContainsKey($p.slug)) { foreach ($k in $reglasMig[$p.slug].Keys) { if (-not $m.ContainsKey($k)) { $m[$k] = $reglasMig[$p.slug][$k] } } }
  $reg = [ordered]@{}; foreach ($k in 'qty_mode', 'addon', 'delivery_fee', 'finish', 'min_qty') { if ($m.ContainsKey($k)) { $reg[$k] = $m[$k] } }
  $nombreProd[$p.id] = $p.name
  $rowsB += , @('', [string]$p.master_code, $p.name, $catName[$p.category_id], $precioTxt[$p.pricing_type], $(if ($p.pricing_type -eq 'fixed') { $p.base_price } else { '' }),
    [string]$m['unit_label'], [string]$m['print_unit'], $(if ($reg.Count) { ($reg | ConvertTo-Json -Compress -Depth 5) } else { '' }),
    $(if ($m['tags']) { ($m['tags'] -join ', ') } else { '' }), [string]$p.description, [string]$p.image_url, $(if ($m['featured']) { 'SI' } else { '' }),
    'Catálogo de referencia FORMA PRUEBAS (17/11/2026).' + $(if (-not $p.master_code) { ' FALTA CÓDIGO INTERNO.' } else { '' }))
}
$rowsD = @()
foreach ($v in ($cat.variants | Sort-Object { $nombreProd[$_.product_id] }, sort_order)) {
  $a = ($v.attributes | ConvertFrom-Json).psobject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }
  $rowsD += , @('', $nombreProd[$v.product_id], '', $v.code, $v.name, ($a -join '; '), $v.price, $v.min_qty, $v.max_qty, 'Catálogo de referencia FORMA PRUEBAS (17/11/2026).')
}

$xl = New-Object -ComObject Excel.Application; $xl.Visible = $false; $xl.DisplayAlerts = $false
try {
  $wb = $xl.Workbooks.Add()
  while ($wb.Worksheets.Count -lt 10) { [void]$wb.Worksheets.Add([Type]::Missing, $wb.Worksheets.Item($wb.Worksheets.Count)) }
  $acciones = 'CARGAR,DESACTIVAR,PENDIENTE'
  function Hoja($i, $nombre, $titulos, $ayuda, $datos, $textCols, $listas) {
    $ws = $wb.Worksheets.Item($i); $ws.Name = $nombre
    for ($c = 0; $c -lt $titulos.Count; $c++) { $ws.Cells.Item(1, $c + 1).Value2 = $titulos[$c]; $ws.Cells.Item(2, $c + 1).Value2 = $ayuda[$c] }
    $h = $ws.Range($ws.Cells.Item(1, 1), $ws.Cells.Item(1, $titulos.Count)); $h.Font.Bold = $true; $h.Interior.Color = 0xD9C3F2; $h.WrapText = $true
    $g = $ws.Range($ws.Cells.Item(2, 1), $ws.Cells.Item(2, $titulos.Count)); $g.Font.Italic = $true; $g.Font.Color = 0x7F7F7F; $g.WrapText = $true; $g.Font.Size = 9
    foreach ($tc in $textCols) { $ws.Range($ws.Cells.Item(3, $tc), $ws.Cells.Item(2000, $tc)).NumberFormat = '@' }
    if ($datos.Count) {
      $arr = New-Object 'object[,]' $datos.Count, $titulos.Count
      # Todo como texto por Formula (en inglés): Excel convierte los números de las columnas generales y respeta las de texto.
      # (Asignar números y textos mezclados por Value2 falla en el puente COM de PowerShell.)
      for ($r = 0; $r -lt $datos.Count; $r++) { for ($c = 0; $c -lt $titulos.Count; $c++) {
        $val = $datos[$r][$c]; $arr[$r, $c] = $(if ($null -eq $val) { '' } else { ([string]$val) -replace '^=', "'=" }) } }
      $rg = $ws.Range($ws.Cells.Item(3, 1), $ws.Cells.Item(2 + $datos.Count, $titulos.Count)); $rg.Formula = $arr
    }
    foreach ($col in $listas.Keys) {
      $dv = $ws.Range($ws.Cells.Item(3, $col), $ws.Cells.Item(2000, $col)).Validation; $dv.Delete()
      $dv.Add(3, 1, 1, $ref[$listas[$col]]); $dv.IgnoreBlank = $true; $dv.ErrorMessage = 'Elegí un valor de la lista.'
    }
    $ws.Columns.ColumnWidth = 16; $ws.Rows.Item(2).RowHeight = 54
    $ws.Activate(); $xl.ActiveWindow.SplitRow = 2; $xl.ActiveWindow.SplitColumn = 0; $xl.ActiveWindow.FreezePanes = $true
    $ws
  }
  $wsI = $wb.Worksheets.Item(1); $wsI.Name = 'INSTRUCCIONES'
  $txt = @(
    'SISTEMA FORMA — PLANILLA MAESTRA DE CARGA INICIAL (una sola vez)',
    '',
    '1. Nada se carga si la columna «accion» está vacía o dice PENDIENTE. CARGAR = alta o actualización; DESACTIVAR = deja de venderse y conserva su historial.',
    '2. Celda vacía = «no se sabe». No completar con estimaciones: precios, costos y cantidades solo si son reales y aprobados.',
    '3. Cada producto, variante, código de barras e insumo tiene un código único. Los códigos no se repiten entre hojas.',
    '4. A_REVENTA: artículos físicos con stock (librería, reventa). Precio fijo. El stock NO va acá: va en F (conteo real).',
    '5. B_SERVICIOS y C_PERSONALIZADOS: productos de la imprenta. Su precio puede ser fijo, por tramos, configurado (variantes en D) o a cotizar.',
    '6. D_VARIANTES: opciones y precios por cantidad. «producto» es el nombre (ayuda); «codigo_producto» se completa solo cuando el producto tiene código.',
    '7. E_INSUMOS: materiales internos (no se venden). F_INVENTARIO_INICIAL: SOLO conteo físico real, con fecha y responsable. Nunca stock de planillas viejas.',
    '8. G_HISTORICOS: productos viejos a decidir (no se cargan). Si se conservan, se copian a A, B o C. H_DISCONTINUADOS: registro de lo que no se vende más (no se carga).',
    '9. reglas_avanzadas: reglas de precio del sistema (encuadernado por medida, adicional de stickers, envíos). No modificar sin consultar.',
    '10. Antes de cargar: simulación completa sin escritura con el script de carga (deja un informe por fila: ALTA, MODIFICACION, SIN CAMBIOS, DESACTIVACION, ERROR). La carga real se confirma escribiendo CARGAR y se verifica contra esta planilla.',
    '',
    'Prellenado con el catálogo de referencia de FORMA PRUEBAS (17/11/2026), con la acción vacía: cada fila espera la decisión de administración.')
  for ($r = 0; $r -lt $txt.Count; $r++) { $wsI.Cells.Item($r + 1, 1).Value2 = $txt[$r] }
  $wsI.Cells.Item(1, 1).Font.Bold = $true; $wsI.Cells.Item(1, 1).Font.Size = 14; $wsI.Columns.Item(1).ColumnWidth = 150

  $catList = (($cat.categories | Sort-Object sort_order | ForEach-Object { $_.name }) -join ',')
  $wsL = $wb.Worksheets.Item(10); $wsL.Name = 'LISTAS'
  $i = 1; foreach ($c in ($cat.categories | Sort-Object sort_order)) { $wsL.Cells.Item($i, 1).Value2 = $c.name; $i++ }
  # Listas desplegables en rangos (no dependen del separador regional de Excel).
  $listCols = [ordered]@{ B = 'CARGAR,DESACTIVAR,PENDIENTE'; C = 'SI,NO'; D = 'fijo,tramos,configurado,a_cotizar'; E = 'cara,hoja'; F = 'personalizado,medida,diseno'; G = 'PASAR A A/B/C,DISCONTINUAR,PENDIENTE' }
  $ref = @{}
  foreach ($col in $listCols.Keys) { $vals = $listCols[$col] -split ','; for ($k = 0; $k -lt $vals.Count; $k++) { $wsL.Range("$col$($k + 1)").Value2 = $vals[$k] }; $ref[$listCols[$col]] = "=LISTAS!`$$col`$1:`$$col`$$($vals.Count)" }
  $wsL.Visible = 0

  [void](Hoja 2 'A_REVENTA' @('accion', 'codigo_interno', 'nombre', 'categoria', 'precio_venta', 'costo_unitario', 'codigo_barras', 'unidad_stock', 'stock_minimo', 'sinonimos', 'descripcion', 'imagen', 'destacado', 'observaciones') `
    @('CARGAR / DESACTIVAR / PENDIENTE', 'Único. Letras, números, . - _', 'Nombre comercial', 'Existente o nueva', 'Precio aprobado', 'Solo si se conoce', 'Escaneado o impreso', 'unidades, cajas…', 'Aviso de reposición', 'Separados por coma', 'Texto claro', 'https://… o assets/…', 'SI para destacar', 'Notas internas') `
    @() @(2, 7) @{ 1 = $acciones; 13 = 'SI,NO' })
  [void](Hoja 3 'B_SERVICIOS' @('accion', 'codigo_interno', 'nombre', 'categoria', 'forma_precio', 'precio', 'unidad_cobro', 'unidad_impresion', 'reglas_avanzadas', 'sinonimos', 'descripcion', 'imagen', 'destacado', 'observaciones') `
    @('CARGAR / DESACTIVAR / PENDIENTE', 'Único (obligatorio)', 'Nombre comercial', 'Existente o nueva', 'fijo / tramos / configurado / a_cotizar', 'Solo si es fijo', 'cara, plancha, copia…', 'Impresiones: cara u hoja', 'No modificar sin consultar', 'Separados por coma', 'Texto claro', 'https://… o assets/…', 'SI para destacar', 'Notas internas') `
    $rowsB @(2) @{ 1 = $acciones; 5 = 'fijo,tramos,configurado,a_cotizar'; 8 = 'cara,hoja'; 13 = 'SI,NO' })
  [void](Hoja 4 'C_PERSONALIZADOS' @('accion', 'codigo_interno', 'nombre', 'categoria', 'tipo', 'forma_precio', 'precio', 'unidad_cobro', 'reglas_avanzadas', 'sinonimos', 'descripcion', 'imagen', 'destacado', 'observaciones') `
    @('CARGAR / DESACTIVAR / PENDIENTE', 'Único (obligatorio)', 'Nombre comercial', 'Existente o nueva', 'personalizado / medida / diseno', 'fijo / tramos / configurado / a_cotizar', 'Solo si es fijo', 'unidad, metro, taza…', 'No modificar sin consultar', 'Separados por coma', 'Texto claro', 'https://… o assets/…', 'SI para destacar', 'Notas internas') `
    @() @(2) @{ 1 = $acciones; 5 = 'personalizado,medida,diseno'; 6 = 'fijo,tramos,configurado,a_cotizar'; 13 = 'SI,NO' })
  $wsD = Hoja 5 'D_VARIANTES' @('accion', 'producto', 'codigo_producto', 'codigo_variante', 'nombre', 'caracteristicas', 'precio', 'desde', 'hasta', 'observaciones') `
    @('CARGAR / DESACTIVAR / PENDIENTE', 'Nombre del producto (ayuda)', 'Se completa solo desde A, B o C', 'Único (obligatorio)', 'Nombre de la opción', 'clave=valor; clave=valor (tamano, faz, color, cantidad…)', 'Precio aprobado (vacío = a cotizar)', 'Tramo desde (vacío = sin límite)', 'Tramo hasta', 'Notas internas') `
    $rowsD @(4) @{ 1 = $acciones }
  # codigo_producto: se busca por nombre en A, B y C (el producto se codifica una sola vez).
  $f = '=IF(B{0}="","",IFERROR(INDEX(B_SERVICIOS!B:B,MATCH(B{0},B_SERVICIOS!C:C,0)),IFERROR(INDEX(C_PERSONALIZADOS!B:B,MATCH(B{0},C_PERSONALIZADOS!C:C,0)),IFERROR(INDEX(A_REVENTA!B:B,MATCH(B{0},A_REVENTA!C:C,0)),""))))'
  $wsD.Range('C3:C2000').NumberFormat = 'General'
  for ($r = 3; $r -le [Math]::Max(2 + $rowsD.Count, 400); $r++) { $wsD.Cells.Item($r, 3).Formula = ($f -f $r) }
  $wsD.Range('C3:C2000').Interior.Color = 0xF2F2F2
  [void](Hoja 6 'E_INSUMOS' @('accion', 'codigo_insumo', 'nombre', 'unidad', 'stock_minimo', 'costo_unitario', 'equivalencia_compra', 'proveedor_habitual', 'observaciones') `
    @('CARGAR / DESACTIVAR / PENDIENTE', 'Único (obligatorio)', 'Nombre del material', 'Unidad de CONSUMO: hoja, metro, unidad…', 'Aviso de reposición', 'Solo si se conoce', 'Ej.: resma = 500 hojas (informativo)', 'Informativo', 'Notas internas') `
    @() @(2) @{ 1 = $acciones })
  [void](Hoja 7 'F_INVENTARIO_INICIAL' @('codigo', 'cantidad_contada', 'fecha_conteo', 'contado_por', 'observaciones') `
    @('Código de A (reventa) o E (insumo)', 'Conteo físico real (0 si no hay)', 'Fecha del conteo', 'Quién contó', 'Notas') `
    @() @(1) @{})
  [void](Hoja 8 'G_HISTORICOS' @('codigo', 'nombre', 'origen', 'ultimo_precio_conocido', 'decision', 'observaciones') `
    @('Código anterior', 'Nombre', 'Planilla o sistema de donde viene', 'Informativo: NO se carga', 'PASAR A A/B/C · DISCONTINUAR · PENDIENTE', 'Notas') `
    @() @(1) @{ 5 = 'PASAR A A/B/C,DISCONTINUAR,PENDIENTE' })
  [void](Hoja 9 'H_DISCONTINUADOS' @('codigo', 'nombre', 'motivo', 'fecha_baja', 'observaciones') `
    @('Código', 'Nombre', 'Por qué no se vende más', 'Fecha', 'No se carga en el sistema') `
    @() @(1) @{})
  foreach ($n in 'A_REVENTA', 'B_SERVICIOS', 'C_PERSONALIZADOS', 'D_VARIANTES') {
    $dv = $wb.Worksheets.Item($n).Range('D3:D2000').Validation
    if ($n -ne 'D_VARIANTES' -and $catList) { $dv.Delete(); $dv.Add(3, 2, 1, '=LISTAS!$A:$A'); $dv.ShowError = $false }
  }
  $wsI.Activate()
  New-Item -ItemType Directory (Split-Path $Salida) -Force | Out-Null
  $wb.SaveAs($Salida, 51); $wb.Close($false)
  Write-Host "Plantilla creada: $Salida ($($rowsB.Count) productos y $($rowsD.Count) variantes de referencia, todas con la acción vacía)"
} finally { $xl.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl) }
