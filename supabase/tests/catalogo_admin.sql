-- SISTEMA FORMA | Entrega 2: administración del catálogo (20261118140000). Base local, datos PRUEBA E2E, transacción REVERTIDA.
\set ON_ERROR_STOP off
begin;
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261106130000_forma_production_financial_privacy.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113120000_forma_staff_cash_capability.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113130000_forma_representative_payments_outside_store_cash.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113140000_forma_auth_new_user_inactive.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114120000_forma_quotes_inbox.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114130000_forma_customers_codes_print_unit.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261116120000_forma_physical_stock.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261116130000_forma_resale_without_production.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261117120000_forma_special_quotes_base_price_cancellation.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261117130000_forma_commercial_policy.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118120000_forma_individual_cash.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118130000_forma_price_engine.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118140000_forma_catalog_admin.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/tests/fixture_turnos_abiertos.sql
create temp table t_resultado(n serial, caso text, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    set constraints all immediate; set constraints all deferred;
    return jsonb_build_object('ok',true,'r',v);
  exception when others then reset role; return jsonb_build_object('ok',false,'estado',SQLSTATE,'error',SQLERRM);
  end;
end $f$;
create function pg_temp.chk(c text, p text, ok boolean, d text default null) returns void language sql as $f$
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300));
$f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like p||'%' $f$;
create function pg_temp.adm(p_uid uuid, p_sql text) returns jsonb language sql as $f$ select pg_temp.como('authenticated',p_uid,p_sql) $f$;
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;
create function pg_temp.venta(p_uid uuid, p_prod uuid, p_qty numeric, p_precio numeric, p_m uuid) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Catálogo'),
   'order',jsonb_build_object('status','confirmado','paid_amount',p_precio*p_qty),'payment_method_id',p_m,
   'items',jsonb_build_array(jsonb_build_object('product_id',p_prod,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty))),gen_random_uuid()))
$f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); m_cash uuid; r jsonb; cat uuid; cat2 uuid; cuaderno uuid; item uuid; o1 uuid; prod uuid; var1 uuid; n int;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  select id into m_cash from public.payment_methods where code='cash';

  -- ===== Categorías =====
  r:=pg_temp.adm(adm,'select public.forma_admin_save_category(null,''PRUEBA E2E Librería'')'); cat:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('A0','Admin crea la categoría «PRUEBA E2E Librería» (con su identificador web)', pg_temp.si(r) and r->'r'->>'slug'='prueba-e2e-libreria', r::text);
  perform pg_temp.chk('A0','No se repite el nombre de categoría', pg_temp.err(pg_temp.adm(adm,'select public.forma_admin_save_category(null,''prueba e2e librería'')'),'CATEGORIA_DUPLICADA'));
  perform pg_temp.chk('A0','Ventas no crea categorías', not pg_temp.si(pg_temp.adm(ven,'select public.forma_admin_save_category(null,''Otra'')')));

  -- ===== 1. Cuaderno con código, costo, precio y stock =====
  r:=pg_temp.adm(adm,format('select public.forma_admin_quick_article(%L::jsonb)',jsonb_build_object('name','PRUEBA E2E Cuaderno A4 rayado','category_id',cat,'code','PRUEBA-CUA-01',
    'barcode','7790000099911','price',1500,'cost',900,'stock',10,'min_stock',2,'tags','anotador, libreta')));
  cuaderno:=(r->'r'->>'product_id')::uuid; item:=(r->'r'->>'item_id')::uuid;
  perform pg_temp.chk('A1','Alta rápida del cuaderno: precio 1.500, costo 900, stock 10, código de barras, sin configurar producción', pg_temp.si(r)
    and (select base_price=1500 and pricing_type='fixed' and metadata->>'kind'='stock' from public.products where id=cuaderno)
    and (select cost=900 from public.forma_inventory_items where id=item) and pg_temp.stock(item)=10
    and exists(select 1 from public.forma_stock_links where product_id=cuaderno and item_id=item and active)
    and exists(select 1 from public.forma_product_codes where code='7790000099911' and product_id=cuaderno and active), r::text);
  perform pg_temp.chk('A1','Sinónimos guardados para la búsqueda', (select metadata->'tags' ? 'libreta' from public.products where id=cuaderno));
  -- ===== 2. Visible de inmediato para Ventas =====
  r:=pg_temp.adm(ven,format('select to_jsonb(count(*)) from public.products where id=%L',cuaderno));
  perform pg_temp.chk('A2','Ventas ve el cuaderno en el catálogo al instante', pg_temp.si(r) and (r->>'r')::int=1, r::text);
  r:=pg_temp.adm(ven,'select public.forma_stock_available()');
  perform pg_temp.chk('A2','Ventas ve su disponibilidad (10)', exists(select 1 from jsonb_array_elements(r->'r') x where (x->>'product_id')::uuid=cuaderno and (x->>'stock')::numeric=10), left(r::text,200));
  r:=pg_temp.adm(ven,format('select to_jsonb(count(*)) from public.forma_product_codes where code=%L','7790000099911'));
  perform pg_temp.chk('A2','Ventas encuentra el código de barras (escáner)', pg_temp.si(r) and (r->>'r')::int=1, r::text);
  -- Venta y stock.
  r:=pg_temp.venta(ven,cuaderno,2,1500,m_cash); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('V1','Ventas vende 2 cuadernos: stock 10 → 8, sin pasar por producción', pg_temp.si(r) and pg_temp.stock(item)=8
    and not exists(select 1 from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=o1), r::text);
  r:=pg_temp.venta(ven,cuaderno,9,1500,m_cash);
  perform pg_temp.chk('V1','Vender 9 con 8 disponibles: rechazado (sin stock negativo)', pg_temp.err(r,'STOCK_INSUFICIENTE') and pg_temp.stock(item)=8, r::text);
  -- ===== 3. Cambio de precio sin alterar pedidos =====
  r:=pg_temp.adm(adm,format('select public.forma_admin_save_product(%L::jsonb)',jsonb_build_object('id',cuaderno,'category_id',cat,'name','PRUEBA E2E Cuaderno A4 rayado','master_code','PRUEBA-CUA-01','pricing_type','fixed','base_price',1800)));
  perform pg_temp.chk('A3','Admin cambia el precio a 1.800', pg_temp.si(r) and (select base_price=1800 from public.products where id=cuaderno), r::text);
  perform pg_temp.chk('A3','El pedido anterior conserva 1.500 por unidad (total 3.000)', (select unit_price=1500 and line_total=3000 from public.order_items where order_id=o1) and (select total=3000 from public.orders where id=o1));
  perform pg_temp.chk('A3','Historial: 1.500 → 1.800 con responsable', exists(select 1 from public.forma_price_history where product_id=cuaderno and old_price=1500 and new_price=1800 and changed_by=adm));
  perform pg_temp.chk('A3','Una venta nueva al precio viejo: rechazada', pg_temp.err(pg_temp.venta(ven,cuaderno,1,1500,m_cash),'PRICE_CHANGED'));
  perform pg_temp.chk('A3','Ventas no cambia precios ni artículos', not pg_temp.si(pg_temp.adm(ven,format('select public.forma_admin_save_product(%L::jsonb)',jsonb_build_object('id',cuaderno,'category_id',cat,'name','x','pricing_type','fixed','base_price',1)))));
  -- ===== 4. Desactivar sin borrar historial =====
  r:=pg_temp.adm(adm,format('select public.forma_admin_set_active(''product'',%L::uuid,false)',cuaderno));
  perform pg_temp.chk('A4','Admin desactiva el cuaderno', pg_temp.si(r), r::text);
  perform pg_temp.chk('A4','Ventas ya no lo ve ni lo puede vender', (pg_temp.adm(ven,format('select to_jsonb(count(*)) from public.products where id=%L',cuaderno))->>'r')::int=0
    and pg_temp.err(pg_temp.venta(ven,cuaderno,1,1800,m_cash),'PRODUCT_UNAVAILABLE'));
  perform pg_temp.chk('A4','El pedido, su renglón y el historial de stock se conservan', exists(select 1 from public.order_items where order_id=o1 and product_id=cuaderno)
    and (select count(*) from public.forma_stock_movements where item_id=item)>=2 and exists(select 1 from public.products where id=cuaderno));
  r:=pg_temp.adm(adm,'select public.forma_admin_catalog()');
  perform pg_temp.chk('A4','Administración lo sigue viendo (inactivo) para reactivarlo', exists(select 1 from jsonb_array_elements(r->'r'->'products') x where (x->>'id')::uuid=cuaderno and not (x->>'active')::boolean and (x->'stock'->>'stock')::numeric=8), left(r::text,200));
  perform pg_temp.chk('A4','Ventas no lee el catálogo de administración', not pg_temp.si(pg_temp.adm(ven,'select public.forma_admin_catalog()')));
  perform pg_temp.adm(adm,format('select public.forma_admin_set_active(''product'',%L::uuid,true)',cuaderno));
  -- ===== 5. Importación sin duplicar códigos =====
  r:=pg_temp.adm(adm,format('select public.forma_admin_import_articles(%L::jsonb,false)',jsonb_build_array(
    jsonb_build_object('nombre','PRUEBA E2E Lápiz HB','categoria','PRUEBA E2E Librería','codigo','PRUEBA-LAP-01','codigo_barras','7790000099928','precio','350','costo','180','stock','40','sinonimos','lapiz negro'),
    jsonb_build_object('nombre','PRUEBA E2E Goma','categoria','PRUEBA E2E Escolar','codigo','PRUEBA-GOM-01','precio','200,50','stock','15'),
    jsonb_build_object('nombre','PRUEBA E2E Cuaderno repetido','categoria','PRUEBA E2E Librería','codigo','PRUEBA-CUA-01','precio','1000'),
    jsonb_build_object('nombre','PRUEBA E2E Regla','categoria','PRUEBA E2E Librería','codigo','PRUEBA-REG-01','precio','400'),
    jsonb_build_object('nombre','PRUEBA E2E Regla otra','categoria','PRUEBA E2E Librería','codigo','PRUEBA-REG-01','precio','450'),
    jsonb_build_object('nombre','PRUEBA E2E Sin precio','categoria','PRUEBA E2E Librería','codigo','PRUEBA-SP-01','precio',''),
    jsonb_build_object('nombre','PRUEBA E2E Negativo','categoria','PRUEBA E2E Librería','codigo','PRUEBA-NEG-01','precio','100','stock','-5'),
    jsonb_build_object('nombre','PRUEBA E2E Barras repetido','categoria','PRUEBA E2E Librería','codigo','PRUEBA-BAR-01','codigo_barras','7790000099911','precio','100'))));
  perform pg_temp.chk('I1','Vista previa: 2 válidas, 6 con error, sin escribir nada', pg_temp.si(r) and (r->'r'->>'validas')::int=2 and (r->'r'->>'con_error')::int=6
    and not exists(select 1 from public.products where master_code in ('PRUEBA-LAP-01','PRUEBA-GOM-01')), left(r::text,300));
  perform pg_temp.chk('I1','Motivos claros: código existente, repetido en planilla, sin precio, stock negativo, código de barras usado',
    (select count(*) from jsonb_array_elements(r->'r'->'filas') f where f->>'error' like 'DUPLICADO%')=4
    and exists(select 1 from jsonb_array_elements(r->'r'->'filas') f where f->>'error' like 'falta el precio%')
    and exists(select 1 from jsonb_array_elements(r->'r'->'filas') f where f->>'error' like 'stock inválido%')
    and exists(select 1 from jsonb_array_elements(r->'r'->'filas') f where (f->>'categoria_nueva')::boolean), left((r->'r'->'filas')::text,300));
  r:=pg_temp.adm(adm,format('select public.forma_admin_import_articles(%L::jsonb,true)',jsonb_build_array(
    jsonb_build_object('nombre','PRUEBA E2E Lápiz HB','categoria','PRUEBA E2E Librería','codigo','PRUEBA-LAP-01','codigo_barras','7790000099928','precio','350','costo','180','stock','40','sinonimos','lapiz negro'),
    jsonb_build_object('nombre','PRUEBA E2E Goma','categoria','PRUEBA E2E Escolar','codigo','PRUEBA-GOM-01','precio','200,50','stock','15'),
    jsonb_build_object('nombre','PRUEBA E2E Cuaderno repetido','categoria','PRUEBA E2E Librería','codigo','PRUEBA-CUA-01','precio','1000'))));
  perform pg_temp.chk('I2','Aplicar: crea solo las válidas (lápiz con stock 40 y código de barras; goma en categoría nueva)', pg_temp.si(r) and (r->'r'->>'validas')::int=2
    and (select base_price=350 from public.products where master_code='PRUEBA-LAP-01') and (select base_price=200.50 from public.products where master_code='PRUEBA-GOM-01')
    and exists(select 1 from public.categories where name='PRUEBA E2E Escolar')
    and pg_temp.stock((select id from public.forma_inventory_items where code='PRUEBA-LAP-01'))=40
    and exists(select 1 from public.forma_product_codes where code='7790000099928' and active), left(r::text,300));
  perform pg_temp.chk('I2','El cuaderno existente no se pisa (sigue 1.800)', (select base_price=1800 and name='PRUEBA E2E Cuaderno A4 rayado' from public.products where master_code='PRUEBA-CUA-01'));
  n:=(select count(*) from public.products);
  r:=pg_temp.adm(adm,format('select public.forma_admin_import_articles(%L::jsonb,true)',jsonb_build_array(
    jsonb_build_object('nombre','PRUEBA E2E Lápiz HB','categoria','PRUEBA E2E Librería','codigo','PRUEBA-LAP-01','precio','350'))));
  perform pg_temp.chk('I3','Importar de nuevo la misma planilla: no duplica', pg_temp.si(r) and (r->'r'->>'validas')::int=0 and (select count(*) from public.products)=n, left(r::text,200));
  perform pg_temp.chk('I3','Ventas no importa', not pg_temp.si(pg_temp.adm(ven,format('select public.forma_admin_import_articles(%L::jsonb,false)','[{"nombre":"x"}]'))));

  -- ===== Servicios con variantes, tramos y paquetes =====
  r:=pg_temp.adm(adm,format('select public.forma_admin_save_product(%L::jsonb)',jsonb_build_object('category_id',cat,'name','PRUEBA E2E Copias especiales','master_code','PRUEBA-COP','pricing_type','tiered','kind','servicio','unit_label','copia')));
  prod:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('S1','Servicio por tramos creado sin precio base (lo dan sus variantes)', pg_temp.si(r) and (select base_price is null and metadata->>'unit_label'='copia' from public.products where id=prod), r::text);
  r:=pg_temp.adm(adm,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('product_id',prod,'code','PRUEBA-COP-1','name','1 a 9','attributes',jsonb_build_object('color','B/N'),'price',120,'min_qty',1,'max_qty',9)));
  var1:=(r->'r'->>'id')::uuid;
  perform pg_temp.adm(adm,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('product_id',prod,'code','PRUEBA-COP-10','name','10 o más','attributes',jsonb_build_object('color','B/N'),'price',90,'min_qty',10)));
  perform pg_temp.chk('S1','Tramos 1–9 y 10+ cargados desde Administración', (select count(*) from public.product_variants where product_id=prod)=2);
  perform pg_temp.chk('S1','Tramo superpuesto: rechazado', pg_temp.err(pg_temp.adm(adm,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('product_id',prod,'code','PRUEBA-COP-X','attributes',jsonb_build_object('color','B/N'),'price',80,'min_qty',5,'max_qty',20))),'TRAMO_SUPERPUESTO'));
  perform pg_temp.chk('S1','El motor usa los tramos nuevos: 12 copias → 12 × 90 = 1.080; tramo 1–9 para 12 rechazado',
    (public.forma_price_line(prod,public.forma_price_resolve(prod,'{"color":"B/N"}',12),12)->>'line_total')::numeric=1080
    and pg_temp.err(pg_temp.adm(ven,format('select public.forma_price_line(%L::uuid,%L::uuid,12)',prod,var1)),'TRAMO_INCORRECTO'));
  r:=pg_temp.adm(adm,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('product_id',prod,'code','PRUEBA-COP-P50','name','Paquete 50','attributes',jsonb_build_object('color','Color','cantidad',50),'price',3000)));
  perform pg_temp.chk('S2','Variante de paquete: el tramo se fija en la cantidad del paquete (50)', pg_temp.si(r) and (r->'r'->>'min_qty')::int=50 and (r->'r'->>'max_qty')::int=50, r::text);
  perform pg_temp.chk('S3','Código de variante repetido con un artículo: rechazado', pg_temp.err(pg_temp.adm(adm,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('product_id',prod,'code','PRUEBA-CUA-01','price',1))),'CODIGO_DUPLICADO'));
  perform pg_temp.chk('S3','Imagen con dirección insegura: rechazada', pg_temp.err(pg_temp.adm(adm,format('select public.forma_admin_save_product(%L::jsonb)',jsonb_build_object('id',prod,'category_id',cat,'name','PRUEBA E2E Copias especiales','pricing_type','tiered','image_url','javascript:alert(1)'))),'IMAGEN_INVALIDA'));
  perform pg_temp.chk('S3','Precio fijo sin precio: rechazado', pg_temp.err(pg_temp.adm(adm,format('select public.forma_admin_save_product(%L::jsonb)',jsonb_build_object('category_id',cat,'name','PRUEBA E2E Sin precio','pricing_type','fixed'))),'PRECIO_REQUERIDO'));
  perform pg_temp.chk('S4','Nadie escribe el catálogo por acceso directo (ventas)', not pg_temp.si(pg_temp.adm(ven,format('with x as (insert into public.categories(name,slug) values(%L,%L) returning 1) select to_jsonb(count(*)) from x','x','x'))));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS CATALOGO'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
