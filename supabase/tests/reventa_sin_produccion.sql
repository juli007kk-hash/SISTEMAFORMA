-- SISTEMA FORMA | Reventa sin etapa de producción (20261116130000). Base local, datos ficticios PRUEBA E2E, transacción REVERTIDA.
-- La prueba corre en una sola transacción: el control diferido "listo si todo es reventa" se dispara con SET CONSTRAINTS ... IMMEDIATE
-- después de cada operación (en el sistema real se ejecuta al confirmar cada llamada).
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
create temp table t_resultado(n serial, caso text, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    -- Equivale al fin de la llamada en el sistema real: se ejecutan los controles diferidos.
    set constraints all immediate; set constraints all deferred;
    return jsonb_build_object('ok',true,'r',v);
  exception when others then reset role; return jsonb_build_object('ok',false,'estado',SQLSTATE,'error',SQLERRM);
  end;
end $f$;
create function pg_temp.chk(c text, p text, ok boolean, d text default null) returns void language sql as $f$
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300));
$f$;
create function pg_temp.no(r jsonb) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.venta(p_uid uuid, p_items jsonb, p_estado text, p_pago numeric, p_metodo uuid) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Reventa'),
      'order',jsonb_build_object('status',p_estado,'delivery_type','retiro','paid_amount',p_pago),'payment_method_id',p_metodo,'items',p_items),gen_random_uuid()))
$f$;
create function pg_temp.trabajos(p_order uuid) returns int language sql as $f$
  select count(*)::int from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=p_order
$f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  m_cash uuid; folio uuid; serv uuid; it uuid; r jsonb; o1 uuid; o2 uuid; o3 uuid; job uuid;
  lf jsonb; ls jsonb;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  update public.profiles set role='production',active=true where id=prd;
  select id into m_cash from public.payment_methods where code='cash';
  insert into public.products(master_code,name,slug,base_price,metadata) values('PRUEBA-RV1','PRUEBA E2E Folio reventa','prueba-e2e-folio-rv',500,'{"kind":"stock"}') returning id into folio;
  insert into public.products(master_code,name,slug,base_price,metadata) values('PRUEBA-RV2','PRUEBA E2E Plastificado','prueba-e2e-plast-rv',1700,'{"kind":"servicio"}') returning id into serv;
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_create(''PRUEBA-INV-RV'',''PRUEBA E2E Folio reventa (inv.)'',''unidades'',0,null,20)');
  it:=(r->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',folio,it));
  lf:=jsonb_build_object('product_id',folio,'quantity',2,'unit_price',500,'line_total',1000);
  ls:=jsonb_build_object('product_id',serv,'quantity',1,'unit_price',1700,'line_total',1700);

  -- 1. Venta de mostrador solo reventa, cobrada: lista para entregar sin Producción.
  r:=pg_temp.venta(ven,jsonb_build_array(lf),'confirmado',1000,m_cash); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('1','Solo reventa cobrada: el pedido queda «listo» al crearse', pg_temp.si(r) and (select status='listo' from public.orders where id=o1), r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('1','No genera trabajos de producción', pg_temp.trabajos(o1)=0);
  r:=pg_temp.como('authenticated',ven,format('with x as (update public.orders set status=''entregado'' where id=%L returning 1) select to_jsonb(count(*)) from x',o1));
  perform pg_temp.chk('1','Retiro en el local: se entrega directamente', pg_temp.si(r) and (select status='entregado' from public.orders where id=o1), r::text);
  perform pg_temp.chk('1','Stock descontado una sola vez (20 → 18)', (select sum(quantity_delta) from public.forma_stock_movements where item_id=it)=18);

  -- 2. Pedido mixto: solo el servicio va a Producción; al terminarlo queda listo.
  r:=pg_temp.venta(ven,jsonb_build_array(lf,ls),'confirmado',2700,m_cash); o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('2','Mixto cobrado: sigue «confirmado» (espera el servicio)', pg_temp.si(r) and (select status='confirmado' from public.orders where id=o2), r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('2','Producción recibe solo el plastificado (1 trabajo)', pg_temp.trabajos(o2)=1
    and exists(select 1 from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=o2 and i.product_id=serv));
  select j.id into job from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=o2;
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,''in_progress'')',job));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,''completed'')',job));
  perform pg_temp.chk('2','Al terminar el servicio, el pedido queda «listo»', pg_temp.si(r) and (select status='listo' from public.orders where id=o2), r::text);

  -- 3. Presupuesto solo reventa: no descuenta ni se marca listo; al confirmarse con pago, sí.
  r:=pg_temp.venta(ven,jsonb_build_array(lf),'presupuesto',0,null); o3:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('3','Presupuesto de reventa: queda en presupuesto y sin descontar', pg_temp.si(r) and (select status='presupuesto' from public.orders where id=o3)
    and (select sum(quantity_delta) from public.forma_stock_movements where item_id=it)=16, r::text);
  perform pg_temp.como('authenticated',ven,format('select public.forma_register_payment(%L::uuid,%L::uuid,1000,%L::uuid)',o3,m_cash,gen_random_uuid()));
  perform pg_temp.chk('3','Con el cobro registrado pero sin confirmar: sigue en presupuesto', (select status='presupuesto' from public.orders where id=o3));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_quote_action(%L::uuid,''confirm'')',o3));
  perform pg_temp.chk('3','Al confirmar desde Presupuestos: descuenta y queda «listo»', pg_temp.si(r) and (select status='listo' from public.orders where id=o3)
    and (select sum(quantity_delta) from public.forma_stock_movements where item_id=it)=14, r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('3','Sin trabajos de producción', pg_temp.trabajos(o3)=0);

  -- 4. Servicio solo: comportamiento anterior intacto.
  r:=pg_temp.venta(ven,jsonb_build_array(ls),'confirmado',1700,m_cash);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('4','Un servicio solo sigue yendo a Producción y queda «confirmado»', pg_temp.si(r) and pg_temp.trabajos((r->'r'->>'id')::uuid)=1
    and (select status='confirmado' from public.orders where id=(r->'r'->>'id')::uuid), r::text);
  perform pg_temp.chk('5','Historial: el pase a «listo» por reventa queda registrado', (select count(*) from public.forma_order_events where event_type='resale_ready')=2);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS REVENTA SIN PRODUCCION'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
