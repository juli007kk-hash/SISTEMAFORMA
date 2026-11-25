-- SISTEMA FORMA | Cierre V1.0 (25/11): límite de egresos en efectivo y ciclo producción → entrega tipo pedido #33.
-- Base local, personas y productos ficticios PRUEBA, transacción REVERTIDA. El pedido #33 real NO se toca: se reproduce su caso.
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
\i C:/FORMA/operacion/catalogo_vivo_prueba.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118130000_forma_price_engine.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118140000_forma_catalog_admin.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261120120000_forma_recipe_measure_products.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261121120000_forma_inventory_traceability.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261125120000_forma_cash_outflow_limit.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261125130000_forma_policy_deposit_inclusive.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261125140000_forma_cash_report_timezone.sql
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
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300)); $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like '%'||p||'%' $f$;
create function pg_temp.esperado(p_shift uuid) returns numeric language sql as $f$ select public.forma_cash_expected(p_shift) $f$;
create function pg_temp.movs(p_shift uuid) returns bigint language sql as $f$ select count(*) from public.forma_cash_movements where shift_id=p_shift $f$;
create function pg_temp.crear(p_uid uuid, p jsonb) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',p,gen_random_uuid())) $f$;
create function pg_temp.trabajos(p_order uuid) returns bigint language sql as $f$
  select count(*) from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=p_order $f$;
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;

do $t$
declare jul uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid(); lulu uuid:=gen_random_uuid(); f1 uuid; f2 uuid; f3 uuid; rep jsonb;
  imp constant uuid:='99514f04-18ec-47bf-ad7b-93bde1cd8ca3'; v_simple constant uuid:='775c430e-dd11-4b78-87c7-fd0fc1cf1109';
  ploter uuid; m_cash uuid; m_tr uuid; hoja uuid; sv uuid; sj uuid; r jsonb; o33 uuid; o2 uuid; job uuid; n0 bigint; s0 numeric; tr uuid;
begin
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(vani,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid'),(lulu,'lulu@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='PRUEBA Lulú' where id=lulu;
  update public.profiles set role='admin',active=true,display_name='PRUEBA Julián' where id=jul;
  update public.profiles set role='seller',active=true,display_name='PRUEBA Vani' where id=vani;
  update public.profiles set role='production',active=true,display_name='PRUEBA Producción' where id=prd;
  select id into m_cash from public.payment_methods where code='cash'; select id into m_tr from public.payment_methods where code='transfer';
  perform pg_temp.como('authenticated',jul,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));

  -- ===== A. Caja: egresos y retiros en efectivo no superan el efectivo de la caja =====
  sv:=(pg_temp.como('authenticated',vani,'select public.forma_cash_open(5000)')->'r'->>'id')::uuid;
  sj:=(pg_temp.como('authenticated',jul,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  perform pg_temp.chk('A1','Apertura de Vani con fondo de 5.000: esperado 5.000', sv is not null and pg_temp.esperado(sv)=5000);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L,''expense'',3000,%L,''PRUEBA compra de insumos'')',sv,m_cash));
  perform pg_temp.chk('A2','Egreso en efectivo de 3.000 con 5.000 en caja: aceptado, esperado 2.000', pg_temp.si(r) and pg_temp.esperado(sv)=2000, r::text);
  n0:=pg_temp.movs(sv);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L,''expense'',20000,%L,''PRUEBA egreso mayor que la caja'')',sv,m_cash));
  perform pg_temp.chk('A3','Caso del 23/11: egreso de 20.000 con 2.000 en caja → rechazado, sin movimiento y esperado sin cambios',
    pg_temp.err(r,'EFECTIVO_INSUFICIENTE') and pg_temp.movs(sv)=n0 and pg_temp.esperado(sv)=2000, r::text);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_manual(%L,''withdrawal'',20000,%L,''PRUEBA retiro mayor que la caja'')',sv,m_cash));
  perform pg_temp.chk('A3','Retiro de administración de 20.000 en la caja de Vani con 2.000 → rechazado', pg_temp.err(r,'EFECTIVO_INSUFICIENTE') and pg_temp.esperado(sv)=2000, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L,''withdrawal'',500,%L,''PRUEBA retiro de Vani'')',sv,m_cash));
  perform pg_temp.chk('A4','Vani no registra retiros (solo administración)', pg_temp.err(r,'SOLO_ADMINISTRACION'), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L,''expense'',20000,%L,''PRUEBA pago a proveedor por transferencia'')',sv,m_tr));
  perform pg_temp.chk('A5','Egreso por transferencia (no es efectivo): no está limitado y no cambia el efectivo esperado', pg_temp.si(r) and pg_temp.esperado(sv)=2000, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_create(%L,1500,''PRUEBA traspaso'')',sj)); tr:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L,''expense'',1000,%L,''PRUEBA egreso con traspaso pendiente'')',sv,m_cash));
  perform pg_temp.chk('A6','Con 1.500 en traspaso pendiente, egreso de 1.000 sobre 2.000 → rechazado (quedan 500 disponibles)', pg_temp.err(r,'EFECTIVO_INSUFICIENTE'), r::text);
  perform pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_resolve(%L,''anular'')',tr));
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_manual(%L,''withdrawal'',2000,%L,''PRUEBA retiro a administración'')',sv,m_cash));
  perform pg_temp.chk('A7','Traspaso anulado; retiro de administración por todo el efectivo (2.000): aceptado, esperado 0', pg_temp.si(r) and pg_temp.esperado(sv)=0, r::text);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_manual(%L,''adjustment'',-100,%L,''PRUEBA corrección de administración'')',sj,m_cash));
  perform pg_temp.chk('A8','Ajuste de administración (corrección con motivo) sigue permitido', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L,0,null)',sv));
  perform pg_temp.chk('A9','Cierre de Vani contando 0: sin diferencia', pg_temp.si(r) and (select closed_at is not null and coalesce(difference,0)=0 from public.forma_cash_shifts where id=sv), r::text);
  sv:=(pg_temp.como('authenticated',vani,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;

  -- ===== B. Caso pedido #33: plóter A3 × 5 = 12.500, presupuesto aceptado, pagado, en cola → producción → listo → entrega =====
  insert into public.products(master_code,name,slug,pricing_type,base_price,metadata) values('PRUEBA-PLOTER-A3','PRUEBA Plóter A3','prueba-ploter-a3','fixed',2500,'{"kind":"servicio"}') returning id into ploter;
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA CAMI','phone','3804 000333'),
    'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','delivery_amount',0,'subtotal',12500,'surcharge_amount',0,'total',12500,'deposit_required',12500,'paid_amount',0,'balance_due',12500),
    'items',jsonb_build_array(jsonb_build_object('product_id',ploter,'product_name','PRUEBA Plóter A3','product_code','PRUEBA-PLOTER-A3','quantity',5,'unit_price',2500,'line_total',12500,'is_quote',false)),'payment_method_id',null));
  o33:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B1','Presupuesto 12.500 sin cobro: no genera trabajo de producción', pg_temp.si(r) and pg_temp.trabajos(o33)=0, r::text);
  perform pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L,''sent'')',o33));
  perform pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,12500,%L::uuid)',o33,m_tr,gen_random_uuid()));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L,''confirm'')',o33));
  perform pg_temp.chk('B2','Aceptado y pagado: pedido confirmado, saldo 0', pg_temp.si(r) and (select status='confirmado' and balance_due=0 from public.orders where id=o33), r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.como('authenticated',vani,'select public.forma_production_board()');
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select pj.id into job from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=o33;
  perform pg_temp.chk('B3','Un solo trabajo «En cola» aunque el tablero se abra varias veces (sin duplicados)',
    pg_temp.trabajos(o33)=1 and (select status from public.forma_production_jobs where id=job)='queued', 'trabajos='||pg_temp.trabajos(o33));
  n0:=(select count(*) from public.forma_stock_movements);
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''in_progress'')',job));
  perform pg_temp.chk('B4','Inicio de producción: trabajo «En producción»', pg_temp.si(r) and (select status from public.forma_production_jobs where id=job)='in_progress',
    r::text||' pedido='||(select status from public.orders where id=o33));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',job));
  perform pg_temp.chk('B5','Finalización: trabajo terminado y pedido «listo»', pg_temp.si(r) and (select status from public.orders where id=o33)='listo', r::text);
  perform pg_temp.chk('B6','Sin receta configurada: no hay consumo automático de stock', (select count(*) from public.forma_stock_movements)=n0);
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',job));
  perform pg_temp.chk('B7','Terminar de nuevo no duplica trabajos ni movimientos', pg_temp.trabajos(o33)=1 and (select count(*) from public.forma_stock_movements)=n0, r::text);
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o33));
  perform pg_temp.chk('B8','Retiro sin deuda: Vani lo entrega y queda «entregado»; el cobro no se repite',
    pg_temp.si(r) and (select status='entregado' and paid_amount=12500 and balance_due=0 from public.orders where id=o33) and (select count(*) from public.payments where order_id=o33)=1, r::text);

  -- ===== C. Con receta: consume una sola vez al terminar =====
  hoja:=(pg_temp.como('authenticated',jul,'select public.forma_inventory_create(''PRUEBA-CIE-A4'',''PRUEBA Hoja A4 cierre'',''hojas'',0,null,100)')->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',jul,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_simple,hoja));
  perform pg_temp.como('authenticated',jul,format('select public.forma_recipe_set_basis(%L,''hoja_fisica'')',r->'r'->>'id'));
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Receta'),
    'order',jsonb_build_object('status','confirmado','delivery_type','retiro','delivery_amount',0,'subtotal',2250,'surcharge_amount',0,'total',2250,'deposit_required',2250,'paid_amount',2250,'balance_due',0),
    'items',jsonb_build_array(jsonb_build_object('product_id',imp,'variant_id',v_simple,'product_name','Impresiones A4','product_code','210103','quantity',25,'unit_price',90,'line_total',2250,'is_quote',false,
      'configuration',jsonb_build_object('faz','simple','color','B/N','caras',25,'hojas_fisicas',25))),
    'payment_method_id',m_cash,'cash_shift_id',sv)); o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select pj.id into job from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=o2;
  s0:=pg_temp.stock(hoja);
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''in_progress'')',job));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',job));
  perform pg_temp.chk('C1','Con receta: al terminar descuenta 25 hojas (100 → 75)', s0=100 and pg_temp.stock(hoja)=75, 'antes='||s0||' despues='||pg_temp.stock(hoja));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',job));
  perform pg_temp.chk('C2','Terminar de nuevo no vuelve a descontar', pg_temp.stock(hoja)=75, 'stock='||pg_temp.stock(hoja));
  -- ===== E. Seña desde 50.000 inclusive (regla del 25/11) =====
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Seña límite'),
    'order',jsonb_build_object('status','confirmado','delivery_type','retiro','delivery_amount',0,'subtotal',50000,'surcharge_amount',0,'total',50000,'deposit_required',25000,'paid_amount',25000,'balance_due',25000),
    'items',jsonb_build_array(jsonb_build_object('product_id',ploter,'product_name','PRUEBA Plóter A3','product_code','PRUEBA-PLOTER-A3','quantity',20,'unit_price',2500,'line_total',50000,'is_quote',false)),
    'payment_method_id',m_cash,'cash_shift_id',sv));
  perform pg_temp.chk('E1','Pedido de exactamente 50.000 con seña de 25.000: confirmado con saldo 25.000', pg_temp.si(r) and (select status='confirmado' and deposit_required=25000 and balance_due=25000 from public.orders where id=(r->'r'->>'id')::uuid), r::text);
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Seña bajo límite'),
    'order',jsonb_build_object('status','confirmado','delivery_type','retiro','delivery_amount',0,'subtotal',47500,'surcharge_amount',0,'total',47500,'deposit_required',23750,'paid_amount',23750,'balance_due',23750),
    'items',jsonb_build_array(jsonb_build_object('product_id',ploter,'product_name','PRUEBA Plóter A3','product_code','PRUEBA-PLOTER-A3','quantity',19,'unit_price',2500,'line_total',47500,'is_quote',false)),
    'payment_method_id',m_cash,'cash_shift_id',sv));
  perform pg_temp.chk('E2','Pedido de 47.500 (menor a 50.000) con media seña: no se confirma (pago completo obligatorio)', not pg_temp.si(r) or (select status<>'confirmado' from public.orders where id=(r->'r'->>'id')::uuid), r::text);
  -- ===== F. Día operativo de Caja en hora de La Rioja (servidor en UTC, como Supabase) =====
  perform set_config('timezone','UTC',true);
  f1:=(pg_temp.como('authenticated',lulu,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L,0,null)',f1));
  f2:=(pg_temp.como('authenticated',lulu,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L,0,null)',f2));
  f3:=(pg_temp.como('authenticated',lulu,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L,0,null)',f3));
  update public.forma_cash_shifts set opened_at='2026-11-20 20:30:00-03' where id=f1;
  update public.forma_cash_shifts set opened_at='2026-11-20 21:30:00-03' where id=f2;   -- 00:30 UTC del 21
  update public.forma_cash_shifts set opened_at='2026-11-21 00:30:00-03' where id=f3;   -- ya es el 21 en La Rioja
  rep:=pg_temp.como('authenticated',jul,'select public.forma_cash_report(''2026-11-20''::date,''2026-11-20''::date)')->'r';
  perform pg_temp.chk('F1','Informe de cajas del 20/11 (servidor en UTC): incluye las cajas abiertas a las 20:30 y a las 21:30 de La Rioja',
    exists(select 1 from jsonb_array_elements(rep->'shifts') x where (x->>'id')::uuid=f1) and exists(select 1 from jsonb_array_elements(rep->'shifts') x where (x->>'id')::uuid=f2), left(rep::text,200));
  perform pg_temp.chk('F2','Informe del 20/11: NO incluye la caja abierta a las 00:30 del 21 en La Rioja', not exists(select 1 from jsonb_array_elements(rep->'shifts') x where (x->>'id')::uuid=f3));
  rep:=pg_temp.como('authenticated',jul,'select public.forma_cash_report(''2026-11-21''::date,''2026-11-21''::date)')->'r';
  perform pg_temp.chk('F3','Informe del 21/11: solo la caja de las 00:30 del 21 (la de las 21:30 del 20 no se corre al día siguiente)',
    exists(select 1 from jsonb_array_elements(rep->'shifts') x where (x->>'id')::uuid=f3) and not exists(select 1 from jsonb_array_elements(rep->'shifts') x where (x->>'id')::uuid=f2), left(rep::text,200));
  perform pg_temp.chk('D','Ningún pedido quedó con cobro mayor al total ni saldo negativo', not exists(select 1 from public.orders where paid_amount>total or balance_due<0));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS CIERRE V1'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
