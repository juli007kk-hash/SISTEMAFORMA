# SISTEMA FORMA | Carga maestra controlada desde la PLANILLA MAESTRA (Excel).
# Modos:
#   Simulacion : hace TODA la carga dentro de una transacción con las funciones reales y la REVIERTE. No queda nada guardado.
#   Aplicar    : igual, y CONFIRMA solo si no hubo ningún error y la verificación contra la planilla es exacta; si no, revierte todo.
#   Prueba     : (solo bases de prueba) carga, verifica, vuelve a cargar la misma planilla (debe dar todo «SIN CAMBIOS») y revierte.
# Reintentos: lo ya cargado se reconoce por código y queda «SIN CAMBIOS»; el conteo inicial nunca se suma dos veces.
# La contraseña la escribe el responsable (psql la pide); no se guarda. Informe por fila en CSV junto a la planilla.
param(
  [Parameter(Mandatory)][string]$Planilla,
  [ValidateSet('Simulacion', 'Aplicar', 'Prueba')][string]$Modo = 'Simulacion',
  [string]$Proyecto,                  # referencia Supabase del destino (ej. la de FORMA PRODUCCIÓN); vacío con -Local
  [string]$HostPooler = 'aws-0-us-east-2.pooler.supabase.com',
  [switch]$Local, [string]$BaseLocal = 'forma_test_b',
  [Parameter(Mandatory)][string]$AdminEmail, # administrador que figura como autor de la carga
  [string]$Preambulo,                 # solo pruebas: SQL que se ejecuta dentro de la transacción antes de la carga
  [string]$Posterior,                 # solo pruebas: controles SQL después de la carga (antes de revertir)
  [string]$Salida,
  [switch]$SoloArmar                  # arma el SQL para revisarlo, sin conectarse
)
$ErrorActionPreference = 'Stop'
$aqui = $PSScriptRoot
if (-not (Test-Path $Planilla)) { throw "No existe la planilla $Planilla" }
if ($Modo -eq 'Prueba' -and -not $Local) { throw 'El modo Prueba solo se usa en una base local.' }
if (-not $Local -and $Proyecto -notmatch '^[a-z0-9]{20}$') { throw 'Indicá -Proyecto con la referencia del destino (20 letras/números) o -Local.' }
if (($Preambulo -or $Posterior) -and -not $Local) { throw 'El preámbulo y los controles posteriores son solo para pruebas locales.' }
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
if (-not $Salida) { $Salida = Join-Path (Split-Path $Planilla) ("informe_carga_{0}_{1}" -f $Modo.ToLower(), $stamp) }
New-Item -ItemType Directory $Salida -Force | Out-Null
$inv = [Globalization.CultureInfo]::InvariantCulture

# ---------- 1. Leer la planilla (solo lectura) ----------
$hojas = [ordered]@{
  A_REVENTA            = 't_a'; B_SERVICIOS = 't_b'; C_PERSONALIZADOS = 't_c'; D_VARIANTES = 't_d'
  E_INSUMOS            = 't_e'; F_INVENTARIO_INICIAL = 't_f'; G_HISTORICOS = 't_g'; H_DISCONTINUADOS = 't_h'
}
$datos = @{}
$xl = New-Object -ComObject Excel.Application; $xl.Visible = $false; $xl.DisplayAlerts = $false
try {
  $wb = $xl.Workbooks.Open((Resolve-Path $Planilla).Path, 0, $true)
  foreach ($h in $hojas.Keys) {
    $ws = $wb.Worksheets.Item($h)
    $ultimaCol = $ws.Cells.Item(1, $ws.Columns.Count).End(-4159).Column
    $tit = @(); for ($c = 1; $c -le $ultimaCol; $c++) { $tit += ([string]$ws.Cells.Item(1, $c).Value2).Trim() }
    $ultimaFila = $ws.UsedRange.Row + $ws.UsedRange.Rows.Count - 1
    $filas = @()
    if ($ultimaFila -ge 3) {
      $vals = $ws.Range($ws.Cells.Item(3, 1), $ws.Cells.Item($ultimaFila, $ultimaCol)).Value2
      for ($r = 1; $r -le $vals.GetLength(0); $r++) {
        $o = [ordered]@{ fila = $r + 2 }; $lleno = $false
        for ($c = 1; $c -le $ultimaCol; $c++) {
          $v = $vals[$r, $c]; $n = $tit[$c - 1]; if (-not $n) { continue }
          if ($v -is [double]) {
            if ($n -match 'fecha') { $v = [DateTime]::FromOADate($v).ToString('yyyy-MM-dd') }
            else { $v = ([decimal]$v).ToString($inv) }
          }
          $s = if ($null -eq $v) { '' } else { ([string]$v).Trim() }
          # La columna de ayuda «producto» y la fórmula de código no cuentan como fila llena por sí solas.
          if ($s -ne '' -and $n -notin 'producto', 'codigo_producto') { $lleno = $true }
          $o[$n] = $s
        }
        if ($lleno) { $filas += [pscustomobject]$o }
      }
    }
    $datos[$h] = $filas
  }
  $wb.Close($false)
} finally { $xl.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl) }
$resumen = ($hojas.Keys | ForEach-Object { "$_ = $($datos[$_].Count)" }) -join ' · '
Write-Host "Planilla leída: $resumen" -ForegroundColor Cyan

function Json($filas, $cols) {
  $lista = @($filas | ForEach-Object { $f = $_; $o = [ordered]@{ fila = $f.fila }; foreach ($c in $cols) { $o[$c] = if ($f.PSObject.Properties[$c]) { [string]$f.$c } else { '' } }; $o })
  $j = if ($lista.Count) { ConvertTo-Json -InputObject $lista -Depth 3 -Compress } else { '[]' }
  if ($j -like '*$j$*') { throw 'La planilla contiene la secuencia reservada $j$' }
  $j
}
function Tabla($nombre, $json, $cols) {
  "create temp table $nombre on commit drop as select * from jsonb_to_recordset(`$j`$$json`$j`$::jsonb) as x(fila int, " + (($cols | ForEach-Object { "$_ text" }) -join ', ') + ");"
}
$cA = 'accion', 'codigo', 'nombre', 'categoria', 'precio_venta', 'costo_unitario', 'codigo_barras', 'unidad_stock', 'stock_minimo', 'sinonimos', 'descripcion', 'imagen', 'destacado'
$cBC = 'accion', 'codigo', 'nombre', 'categoria', 'clasificacion', 'forma_precio', 'precio', 'unidad_cobro', 'unidad_impresion', 'reglas_avanzadas', 'sinonimos', 'descripcion', 'imagen', 'destacado'
$cD = 'accion', 'producto', 'codigo_producto', 'codigo', 'nombre', 'caracteristicas', 'precio', 'desde', 'hasta'
$cE = 'accion', 'codigo', 'nombre', 'unidad', 'stock_minimo', 'costo_unitario'
$cF = 'codigo', 'cantidad_contada', 'fecha_conteo', 'contado_por', 'observaciones'
$cG = 'codigo', 'nombre', 'decision'; $cH = 'codigo', 'nombre'
# En la planilla el código se llama codigo_interno / codigo_variante / codigo_insumo: se normaliza a «codigo».
foreach ($h in 'A_REVENTA', 'B_SERVICIOS', 'C_PERSONALIZADOS', 'E_INSUMOS', 'D_VARIANTES') {
  foreach ($f in $datos[$h]) { foreach ($k in 'codigo_interno', 'codigo_variante', 'codigo_insumo') { if ($f.PSObject.Properties[$k]) { $f | Add-Member -NotePropertyName codigo -NotePropertyValue $f.$k -Force } } }
}
$bc = @($datos.B_SERVICIOS | ForEach-Object { $_ | Add-Member -NotePropertyName seccion -NotePropertyValue 'B' -Force -PassThru }) + @($datos.C_PERSONALIZADOS | ForEach-Object { $_ | Add-Member -NotePropertyName seccion -NotePropertyValue 'C' -Force -PassThru })

# ---------- 2. Armar el SQL ----------
$motor = (Join-Path $aqui 'motor_carga.sql') -replace '\\', '/'
$out = $Salida -replace '\\', '/'
$sql = New-Object Text.StringBuilder
$adminSql = $AdminEmail -replace "[^A-Za-z0-9@._+-]", ''
[void]$sql.AppendLine("\set ON_ERROR_STOP on`n\pset format unaligned`n\pset footer off`n\set admin '$adminSql'")
[void]$sql.AppendLine('begin;')
if ($Preambulo) { [void]$sql.AppendLine("\i $((Resolve-Path $Preambulo).Path -replace '\\','/')") }
[void]$sql.AppendLine(@"
\qecho '##### DESTINO Y ADMINISTRADOR'
do `$g`$ begin
  if current_user <> 'postgres' or to_regprocedure('public.forma_admin_save_product(jsonb)') is null or to_regprocedure('public.forma_price_quote(jsonb,jsonb)') is null then
    raise exception 'DETENIDO: la base no tiene el núcleo comercial (catálogo administrable y motor de precios)'; end if;
end `$g`$;
select set_config('request.jwt.claim.sub',coalesce((select p.id::text from public.profiles p join auth.users u on u.id=p.id where lower(u.email)=lower(:'admin') and p.role='admin' and p.active),''),true) is not null as ok;
do `$g`$ begin if public.forma_current_role() is distinct from 'admin' then raise exception 'DETENIDO: % no es un administrador activo en esta base',current_setting('request.jwt.claim.sub',true); end if; end `$g`$;
select (select count(*) from public.products) productos_antes,(select count(*) from public.product_variants) variantes_antes,(select count(*) from public.forma_inventory_items) items_antes,(select count(*) from public.forma_stock_movements) movimientos_antes;
"@)
[void]$sql.AppendLine((Tabla 't_a' (Json $datos.A_REVENTA $cA) $cA))
[void]$sql.AppendLine((Tabla 't_bc' (Json $bc ($cBC + 'seccion')) ($cBC + 'seccion')))
[void]$sql.AppendLine((Tabla 't_d' (Json $datos.D_VARIANTES $cD) $cD))
[void]$sql.AppendLine((Tabla 't_e' (Json $datos.E_INSUMOS $cE) $cE))
[void]$sql.AppendLine((Tabla 't_f' (Json $datos.F_INVENTARIO_INICIAL $cF) $cF))
[void]$sql.AppendLine((Tabla 't_g' (Json $datos.G_HISTORICOS $cG) $cG))
[void]$sql.AppendLine((Tabla 't_h' (Json $datos.H_DISCONTINUADOS $cH) $cH))
[void]$sql.AppendLine(@"
\i $motor
\set ON_ERROR_STOP off
\qecho '##### VALIDACION'
select pg_temp.validar();
\qecho '##### CARGA (dentro de la transacción)'
select pg_temp.ejecutar();
\qecho '##### VERIFICACION CONTRA LA PLANILLA'
select pg_temp.verificar();
\set ON_ERROR_STOP on
\qecho '##### RESUMEN'
select resultado,count(*) filas from t_inf group by resultado order by resultado;
select count(*) diferencias_con_la_planilla from t_ver;
select (select count(*) from public.products) productos_despues,(select count(*) from public.product_variants) variantes_despues,(select count(*) from public.forma_inventory_items) items_despues,(select count(*) from public.forma_stock_movements) movimientos_despues;
\qecho '##### CAMBIOS DE PRECIO (anterior → planilla)'
select seccion,fila,codigo,detalle from t_inf where detalle like '%PRECIO%' order by seccion,fila;
\qecho '##### ERRORES'
select seccion,fila,codigo,detalle from t_inf where resultado='ERROR' order by seccion,fila;
select seccion,fila,codigo,problema from t_ver order by seccion,fila;
\copy (select seccion,fila,codigo,resultado,coalesce(detalle,'') detalle from t_inf order by case seccion when 'CAT' then 0 else 1 end,seccion,fila) to '$out/informe_filas.csv' with (format csv, header true, delimiter ';')
\copy (select seccion,fila,codigo,problema from t_ver order by seccion,fila) to '$out/verificacion.csv' with (format csv, header true, delimiter ';')
select (count(*) filter (where resultado='ERROR')=0 and (select count(*) from t_ver)=0) as todo_ok from t_inf \gset
"@)
if ($Posterior) { [void]$sql.AppendLine("\qecho '##### CONTROLES POSTERIORES (prueba)'`n\set ON_ERROR_STOP off`n\i $((Resolve-Path $Posterior).Path -replace '\\','/')`n\set ON_ERROR_STOP on") }
switch ($Modo) {
  'Simulacion' { [void]$sql.AppendLine("rollback;`n\qecho 'SIMULACION TERMINADA: se revirtió todo, no se guardó nada.'`n\if :todo_ok`n\qecho 'RESULTADO: LISTA PARA CARGAR (sin errores y verificada contra la planilla).'`n\else`n\qecho 'RESULTADO: HAY ERRORES O DIFERENCIAS: corregí la planilla y repetí la simulación.'`n\endif") }
  'Aplicar' { [void]$sql.AppendLine("\if :todo_ok`ncommit;`n\qecho 'CARGA CONFIRMADA: sin errores y verificada contra la planilla.'`n\else`nrollback;`n\qecho 'NO SE CARGÓ NADA: hubo errores o diferencias (ver informe).'`n\endif") }
  'Prueba' {
    [void]$sql.AppendLine(@"
\qecho '##### SEGUNDA PASADA CON LA MISMA PLANILLA (reintento: no debe cambiar nada)'
create temp table t_inf1 on commit drop as select * from t_inf;
delete from t_inf;
select (select count(*) from public.forma_stock_movements) movimientos_antes_reintento \gset
\set ON_ERROR_STOP off
select pg_temp.validar(); select pg_temp.ejecutar(); select pg_temp.verificar();
\set ON_ERROR_STOP on
select resultado,count(*) filas_reintento from t_inf group by resultado order by resultado;
select count(*) filter (where resultado in ('ALTA','MODIFICACION','DESACTIVACION')) cambios_en_reintento,count(*) filter (where resultado='ERROR') errores_en_reintento,
 (select count(*) from public.forma_stock_movements)-:movimientos_antes_reintento movimientos_nuevos_en_reintento,(select count(*) from t_ver) diferencias_en_reintento from t_inf;
select seccion,fila,codigo,resultado,detalle from t_inf where resultado not in ('SIN CAMBIOS','PENDIENTE','SIN ACCION') order by seccion,fila;
\copy (select seccion,fila,codigo,resultado,coalesce(detalle,'') detalle from t_inf order by seccion,fila) to '$out/informe_reintento.csv' with (format csv, header true, delimiter ';')
select to_regclass('pg_temp.t_precios_antes') is not null as hay_huella \gset
\if :hay_huella
select (select variantes from t_precios_antes)=(select md5(string_agg(code||'|'||coalesce(price::text,'-'),',' order by code)) from public.product_variants where code not like 'PRUEBA%') precios_de_variantes_sin_cambios,
       (select productos from t_precios_antes)=(select md5(string_agg(slug||'|'||coalesce(base_price::text,'-'),',' order by slug)) from public.products where slug not like 'prueba%') precios_de_productos_sin_cambios;
\endif
rollback;
\qecho 'PRUEBA TERMINADA: se revirtió todo.'
"@)
  }
}
$archivo = Join-Path $Salida 'carga.sql'
[IO.File]::WriteAllText($archivo, $sql.ToString(), (New-Object Text.UTF8Encoding $false))
if ($SoloArmar) { Write-Host "SQL armado (no se ejecutó): $archivo"; return }

# ---------- 3. Ejecutar ----------
Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
$env:PGCLIENTENCODING = 'UTF8'; $env:PGCONNECT_TIMEOUT = '20'
$psql = 'C:\Program Files\PostgreSQL\17\bin\psql.exe'
if ($Local) { $conn = "host=127.0.0.1 port=5432 dbname=$BaseLocal user=postgres"; $dest = "base LOCAL $BaseLocal" }
else { $conn = "host=$HostPooler port=5432 dbname=postgres user=postgres.$Proyecto sslmode=require"; $dest = "proyecto Supabase $Proyecto" }
Write-Host "SISTEMA FORMA - Carga maestra · modo $Modo · destino: $dest · autor: $AdminEmail" -ForegroundColor Cyan
if ($Modo -eq 'Aplicar') {
  Write-Host 'ATENCION: este modo GUARDA la carga si la simulación interna no encuentra errores.' -ForegroundColor Yellow
  do { $ok = (Read-Host "Escribí la referencia del destino ($Proyecto) para confirmar").Trim() } while ($ok -ne $Proyecto -and -not $Local)
  do { $ok = (Read-Host 'Escribí CARGAR y Enter para continuar').Trim().ToUpper() } while ($ok -ne 'CARGAR')
}
try { $Host.UI.RawUI.FlushInputBuffer() } catch {}
Write-Host 'psql pide la contraseña de la base de destino (no se ve al escribir).'
$cmd = '/d /c ""' + $psql + '" -X -W "' + $conn + '" -f "' + $archivo + '" -o "' + (Join-Path $Salida 'salida.txt') + '" 2>"' + (Join-Path $Salida 'errores.txt') + '""'
$p = Start-Process cmd.exe -ArgumentList $cmd -NoNewWindow -Wait -PassThru
"$($p.ExitCode)" | Set-Content (Join-Path $Salida 'codigo.txt')
# CSV con BOM para que Excel muestre bien los acentos.
foreach ($f in Get-ChildItem $Salida -Filter *.csv) { $t = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8); [IO.File]::WriteAllText($f.FullName, $t, (New-Object Text.UTF8Encoding $true)) }
Get-Content (Join-Path $Salida 'salida.txt') -Encoding UTF8 -ErrorAction SilentlyContinue | Select-String -Pattern '^(RESULTADO|SIMULACION|CARGA|NO SE|PRUEBA)' | ForEach-Object { Write-Host $_.Line -ForegroundColor Green }
Write-Host "Informe: $Salida (codigo $($p.ExitCode))"
