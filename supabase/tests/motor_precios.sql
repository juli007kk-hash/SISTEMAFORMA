-- SISTEMA FORMA | Entrega 1: motor de precios (20261118130000). Base local, transacción REVERTIDA.
-- Usa una copia del catálogo activo (C:/FORMA/operacion/catalogo_vivo_prueba.sql) para comparar el precio anterior con el nuevo
-- en todos los casos válidos, y comprueba que las cantidades incompatibles ya no tomen el precio de otro tramo o paquete.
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
-- Catálogo real cargado ANTES del motor: la migración convierte sus reglas fijas en datos, como hará en FORMA PRUEBAS.
\i C:/FORMA/operacion/catalogo_vivo_prueba.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118130000_forma_price_engine.sql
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
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like p||'%' $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
-- Precio con la regla ANTERIOR (la de forma_create_order hasta 20261118120000), para comparar.
create function pg_temp.precio_viejo(p_var uuid, p_qty numeric) returns numeric language sql as $f$
 select round((v.price+case when p.slug='stickers-etiquetas' and v.attributes->>'tipo'='adicional agua'
   then (select b.price from public.product_variants b where b.product_id=p.id and b.active and b.attributes->>'tipo'='base' and b.attributes->>'tamano'=v.attributes->>'tamano' limit 1) else 0 end)
  * case when p.slug in ('encuadernado-espiral','wire-o') or v.attributes ? 'cantidad' or v.attributes ? 'hojas' then 1 else p_qty end,2)
 from public.product_variants v join public.products p on p.id=v.product_id where v.id=p_var
$f$;
create function pg_temp.vid(p_code text) returns uuid language sql as $f$ select id from public.product_variants where code=p_code $f$;
create function pg_temp.pid(p_slug text) returns uuid language sql as $f$ select id from public.products where slug=p_slug $f$;
create function pg_temp.linea(p_code text, p_qty numeric) returns jsonb language plpgsql as $f$
begin return jsonb_build_object('ok',true,'r',public.forma_price_line((select product_id from public.product_variants where code=p_code),pg_temp.vid(p_code),p_qty));
exception when others then return jsonb_build_object('ok',false,'error',SQLERRM); end $f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid(); m_cash uuid;
  v record; q numeric; n_casos int:=0; n_dif int:=0; n_rech int:=0; difs text:=''; r jsonb; o uuid; rq uuid; it jsonb;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  update public.profiles set role='production',active=true where id=prd;
  select id into m_cash from public.payment_methods where code='cash';

  -- ===== 1. Equivalencia con el catálogo real: en todo caso válido, precio nuevo = precio anterior =====
  perform pg_temp.chk('E0','Catálogo de prueba cargado: 49 productos, 122 variantes', (select count(*) from public.products)=49 and (select count(*) from public.product_variants)=122);
  perform pg_temp.chk('E0','Reglas fijas convertidas en datos (stickers, espiral, wire-o, envíos)',
    (select metadata ? 'addon' from public.products where slug='stickers-etiquetas') and (select count(*) from public.products where metadata->>'qty_mode'='measure')=2
    and (select (metadata->>'delivery_fee')::boolean from public.products where slug='envios'));
  for v in select pv.id,pv.code,pv.min_qty,pv.max_qty,pv.attributes,p.id pid from public.product_variants pv join public.products p on p.id=pv.product_id where pv.price is not null loop
    for q in select distinct x from unnest(array[
       case when v.attributes ? 'cantidad' then (v.attributes->>'cantidad')::numeric when v.attributes ? 'hojas' then (v.attributes->>'hojas')::numeric end,
       case when not (v.attributes ? 'cantidad' or v.attributes ? 'hojas') then coalesce(v.min_qty,1) end,
       case when not (v.attributes ? 'cantidad' or v.attributes ? 'hojas') then v.max_qty end,
       case when not (v.attributes ? 'cantidad' or v.attributes ? 'hojas') and v.min_qty is null and v.max_qty is null then 7 end]) x where x is not null loop
      -- Se compara solo si la pantalla elegiría esta variante para esa cantidad (misma resolución que el servidor).
      if public.forma_price_resolve(v.pid,v.attributes,q) is distinct from v.id then continue; end if;
      n_casos:=n_casos+1;
      begin
        r:=public.forma_price_line(v.pid,v.id,q);
        if (r->>'line_total')::numeric is distinct from pg_temp.precio_viejo(v.id,q) then n_dif:=n_dif+1; difs:=difs||v.code||'×'||q||' '; end if;
      exception when others then n_rech:=n_rech+1; difs:=difs||v.code||'×'||q||' RECHAZADO('||SQLERRM||') '; end;
    end loop;
  end loop;
  perform pg_temp.chk('E1','Casos válidos del catálogo comparados: '||n_casos, n_casos>=120, n_casos::text);
  perform pg_temp.chk('E1','Mismo precio que la regla anterior en todos los casos válidos', n_dif=0, difs);
  perform pg_temp.chk('E1','Ningún caso válido del catálogo queda rechazado', n_rech=0, difs);
  for v in select id,base_price,master_code from public.products where base_price is not null loop
    if (public.forma_price_line(v.id,null,3)->>'line_total')::numeric<>round(v.base_price*3,2) then n_dif:=n_dif+1; difs:=difs||coalesce(v.master_code,'?')||' '; end if;
  end loop;
  perform pg_temp.chk('E1','Productos de precio fijo: precio × cantidad, sin cambios', n_dif=0, difs);
  perform pg_temp.chk('E1','Sticker «adicional agua» A5 = 500 + base 1.500 = 2.000 (regla en datos)', (pg_temp.linea('510102',1)->'r'->>'line_total')::numeric=2000);
  perform pg_temp.chk('E1','Espiral A4 de 200 hojas: un trabajo de 2.200 (no multiplica)', (pg_temp.linea('430102',200)->'r'->>'line_total')::numeric=2200);
  perform pg_temp.chk('E1','Impresión A4 simple B/N, 50 caras: 50 × 90 = 4.500', (pg_temp.linea('210103',50)->'r'->>'line_total')::numeric=4500);

  -- ===== 2. Cantidades incompatibles: ya no toman el precio de otro tramo o paquete =====
  perform pg_temp.chk('T1','Tramo 1–10 usado para 50 caras: rechazado', pg_temp.err(pg_temp.linea('210101',50),'TRAMO_INCORRECTO'));
  perform pg_temp.chk('T1','Tramo 100+ usado para 5 caras (más barato): rechazado', pg_temp.err(pg_temp.linea('210104',5),'TRAMO_INCORRECTO'));
  perform pg_temp.chk('T1','Límites exactos del tramo 11–20: 11 y 20 aceptados, 10 y 21 rechazados',
    pg_temp.si(pg_temp.linea('210102',11)) and pg_temp.si(pg_temp.linea('210102',20)) and pg_temp.err(pg_temp.linea('210102',10),'TRAMO') and pg_temp.err(pg_temp.linea('210102',21),'TRAMO'));
  perform pg_temp.chk('T2','Paquete de 100 tarjetas pedido para 1.000: rechazado', pg_temp.err(pg_temp.linea('530111',1000),'CANTIDAD_DE_PAQUETE'));
  perform pg_temp.chk('T2','Paquete de 50 hojas de talonario pedido para 1: rechazado', pg_temp.err(pg_temp.linea('620101',1),'CANTIDAD_DE_PAQUETE'));
  perform pg_temp.chk('T3','Foto 10x15 sin tramo usada para 15 fotos (corresponde 12+): rechazado', pg_temp.err(pg_temp.linea('520103',15),'TRAMO_INCORRECTO'));
  perform pg_temp.chk('T3','Foto 10x15 tramo 12+ para 15: aceptado (15 × 800 = 12.000)', (pg_temp.linea('520109',15)->'r'->>'line_total')::numeric=12000);
  perform pg_temp.chk('T4','Espiral 1–160 hojas usado para 300 hojas: rechazado', pg_temp.err(pg_temp.linea('430101',300),'TRAMO_INCORRECTO'));
  perform pg_temp.chk('T5','Cantidad con más de 3 decimales o cero: rechazada', pg_temp.err(pg_temp.linea('210101',0),'INVALID_QUANTITY') and pg_temp.err(pg_temp.linea('210101',1.0001),'INVALID_QUANTITY'));

  -- ===== 3. Alta de pedidos: el servidor no acepta el precio de otro tramo =====
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','presupuesto','paid_amount',0),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('impresiones-a4'),'variant_id',pg_temp.vid('210104'),'quantity',5,'unit_price',50,'line_total',250))),gen_random_uuid()));
  perform pg_temp.chk('P1','Pedido con 5 caras al precio del tramo 100+ (enviado por la pantalla): rechazado', pg_temp.err(r,'TRAMO_INCORRECTO'), r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','presupuesto','paid_amount',0),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('tarjetas-7x4'),'variant_id',pg_temp.vid('530111'),'quantity',1000,'unit_price',9900,'line_total',9900))),gen_random_uuid()));
  perform pg_temp.chk('P1','Pedido de 1.000 tarjetas al precio del paquete de 100: rechazado', pg_temp.err(r,'CANTIDAD_DE_PAQUETE'), r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','presupuesto','paid_amount',0),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('impresiones-a4'),'variant_id',pg_temp.vid('210103'),'quantity',50,'unit_price',1,'line_total',50))),gen_random_uuid()));
  perform pg_temp.chk('P1','Precio arbitrario enviado desde la pantalla: rechazado (PRICE_CHANGED)', pg_temp.err(r,'PRICE_CHANGED'), r::text);
  rq:=gen_random_uuid();
  it:=jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('impresiones-a4'),'variant_id',pg_temp.vid('210103'),'quantity',50,'unit_price',90,'line_total',4500),
    jsonb_build_object('product_id',pg_temp.pid('encuadernado-espiral'),'variant_id',pg_temp.vid('430101'),'quantity',25,'unit_price',2000,'line_total',2000),
    jsonb_build_object('product_id',pg_temp.pid('folio-a4'),'quantity',3,'unit_price',500,'line_total',1500),
    jsonb_build_object('product_id',pg_temp.pid('stickers-etiquetas'),'variant_id',pg_temp.vid('510202'),'quantity',2,'unit_price',3000,'line_total',6000));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','confirmado','paid_amount',14000),'payment_method_id',m_cash,'items',it),rq)); o:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('P2','Pedido mixto (impresión, espiral, folio, sticker con adicional) cobrado: total 14.000', pg_temp.si(r) and (select total=14000 and status in ('confirmado','listo') from public.orders where id=o), r::text);
  perform pg_temp.chk('P2','Cada renglón guarda el precio oficial', (select string_agg(product_code||'='||line_total::text,',' order by product_code) from public.order_items where order_id=o)='210103=4500.00,420106=1500.00,430101=2000.00,510202=6000.00',
    (select string_agg(product_code||'='||line_total::text,',' order by product_code) from public.order_items where order_id=o));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','confirmado','paid_amount',14000),'payment_method_id',m_cash,'items',it),rq));
  perform pg_temp.chk('P3','Reintento con la misma clave: no duplica pedido ni cobro', pg_temp.si(r) and (r->'r'->>'replayed')::boolean
    and (select count(*) from public.orders where customer_id=(select customer_id from public.orders where id=o) and total=14000)=1 and (select count(*) from public.payments where order_id=o)=1, r::text);

  -- ===== 4. Consulta de precio oficial (pantallas y futuros canales) =====
  r:=pg_temp.como('authenticated',ven,format('select public.forma_price_quote(%L::jsonb,%L::jsonb)',jsonb_build_array(
     jsonb_build_object('product_id',pg_temp.pid('impresiones-a4'),'attributes',jsonb_build_object('faz','simple','color','B/N'),'quantity',50),
     jsonb_build_object('product_id',pg_temp.pid('fotos'),'attributes',jsonb_build_object('tamano','10x15 cm'),'quantity',15),
     jsonb_build_object('product_id',pg_temp.pid('fotos'),'attributes',jsonb_build_object('tamano','10x15 cm'),'quantity',3),
     jsonb_build_object('product_id',pg_temp.pid('invitaciones'),'quantity',100)),'{"installments":true}'));
  perform pg_temp.chk('Q1','Por características elige el tramo: 50 caras → 4.500; 15 fotos → 12.000 (12+); 3 fotos → 3.000',
    pg_temp.si(r) and (r->'r'->'items'->0->>'line_total')::numeric=4500 and (r->'r'->'items'->1->>'line_total')::numeric=12000 and (r->'r'->'items'->2->>'line_total')::numeric=3000, left(r::text,300));
  perform pg_temp.chk('Q1','Trabajo a cotizar marcado y totales con la política (12 % por cuotas, anticipo)', (r->'r'->>'has_quote_lines')::boolean
    and (r->'r'->>'subtotal')::numeric=19500 and (r->'r'->>'surcharge')::numeric=2340 and (r->'r'->>'total')::numeric=21840 and (r->'r'->>'deposit_required')::numeric=21840, left(r::text,300));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_price_quote(%L::jsonb)',jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('tarjetas-7x4'),'variant_id',pg_temp.vid('530111'),'quantity',30))));
  perform pg_temp.chk('Q2','Un renglón incompatible vuelve con su motivo, sin error general', pg_temp.si(r) and not (r->'r'->>'ok')::boolean and r->'r'->'items'->0->>'error' like 'esta opción es un paquete%', left(r::text,300));
  perform pg_temp.chk('Q3','Producción no consulta precios', not pg_temp.si(pg_temp.como('authenticated',prd,'select public.forma_price_quote(''[]''::jsonb)')));
  perform pg_temp.chk('Q3','Sin sesión no hay consulta', not pg_temp.si(pg_temp.como('anon',null,'select public.forma_price_quote(''[]''::jsonb)')));

  -- ===== 5. Recotizar toma el precio vigente del tramo correcto =====
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Motor'),
    'order',jsonb_build_object('status','presupuesto','paid_amount',0),'items',jsonb_build_array(jsonb_build_object('product_id',pg_temp.pid('impresiones-a4'),'variant_id',pg_temp.vid('210102'),'quantity',15,'unit_price',100,'line_total',1500))),gen_random_uuid()));
  o:=(r->'r'->>'id')::uuid;
  update public.product_variants set max_qty=12 where code='210102';
  update public.product_variants set min_qty=13 where code='210103';
  update public.orders set quote_priced_at=now()-interval '10 days' where id=o;
  r:=pg_temp.como('authenticated',ven,format('select public.forma_quote_action(%L::uuid,''requote'')',o));
  perform pg_temp.chk('R1','Si cambian los tramos, recotizar pasa al tramo que corresponde (15 caras → 13–99 a 90 = 1.350)', pg_temp.si(r)
    and (select product_code='210103' and line_total=1350 from public.order_items where order_id=o) and (select total=1350 from public.orders where id=o), r::text);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS MOTOR DE PRECIOS'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
