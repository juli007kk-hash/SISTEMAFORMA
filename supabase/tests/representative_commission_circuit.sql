-- SISTEMA FORMA | Pruebas del circuito de la preventista (forma_test_b, transacción REVERTIDA, datos ficticios).
\set ON_ERROR_STOP off
begin;
create temp table t_resultado(n serial, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    return jsonb_build_object('ok',true,'r',v);
  exception when others then return jsonb_build_object('ok',false,'estado',SQLSTATE,'error',SQLERRM);
  end;
end $f$;
create function pg_temp.chk(p text, ok boolean, d text default null) returns void language sql as $f$
  insert into t_resultado(prueba,ok,detalle) values(p, coalesce(ok,false), d);
$f$;

do $t$
declare a uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); ra uuid:=gen_random_uuid(); rb uuid:=gen_random_uuid();
  prod uuid; m_tr uuid; job uuid; term_id uuid; payload jsonb; r jsonb; oa uuid; ob uuid; rep_a uuid;
begin
  insert into auth.users(id,email) values(a,'admin@prueba.invalid'),(s,'ventas@prueba.invalid'),(ra,'prev.a@prueba.invalid'),(rb,'prev.b@prueba.invalid');
  update public.profiles set role='admin' where id=a;
  update public.profiles set role='representative' where id in (ra,rb);
  update public.profiles set role='seller' where id=s;
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-P','Producto preventa','producto-preventa',1000) returning id into prod;
  select id into m_tr from public.payment_methods where code='transfer';
  payload:=jsonb_build_object('customer',jsonb_build_object('full_name','Cliente de Preventista A'),'order',jsonb_build_object('status','presupuesto','delivery_type','retiro'),
    'items',jsonb_build_array(jsonb_build_object('product_id',prod,'quantity',3,'unit_price',1000,'line_total',3000)));

  r:=pg_temp.como('authenticated',ra,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  perform pg_temp.chk('Preventista NO habilitada no puede vender', r->>'estado'='42501', r::text);

  r:=pg_temp.como('authenticated',a,format('select public.forma_representative_manage(%L::uuid,%L,true)',ra,'PREV-A'));
  rep_a:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('Admin habilita a la preventista A', (r->>'ok')::boolean and rep_a is not null, r::text);
  perform pg_temp.como('authenticated',a,format('select public.forma_representative_manage(%L::uuid,%L,true)',rb,'PREV-B'));
  r:=pg_temp.como('authenticated',a,format('select public.forma_representative_set_commission(%L::uuid,10)',rep_a));
  term_id:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('Admin fija una tasa de prueba (10 %, ficticia)', (r->>'ok')::boolean, r::text);

  r:=pg_temp.como('authenticated',ra,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  oa:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('Preventista A registra un presupuesto con precio oficial (3000)', (r->>'ok')::boolean and (select total=3000 and created_by=ra from public.orders where id=oa), r::text);
  perform pg_temp.chk('El pedido queda atribuido a la preventista A', (select representative_id=rep_a from public.orders where id=oa));
  r:=pg_temp.como('authenticated',ra,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_set(payload,'{items,0,unit_price}','800'),gen_random_uuid()));
  perform pg_temp.chk('Preventista no puede bajar el precio (PRICE_CHANGED)', r->>'error'='PRICE_CHANGED', r::text);

  r:=pg_temp.como('authenticated',ra,'select to_jsonb(count(*)) from public.orders');
  perform pg_temp.chk('Preventista A ve solo su pedido', (r->>'r')='1', r::text);
  r:=pg_temp.como('authenticated',rb,format('select to_jsonb(count(*)) from public.orders where id=%L',oa));
  perform pg_temp.chk('Preventista B no ve el pedido de A', (r->>'r')='0', r::text);
  r:=pg_temp.como('authenticated',rb,'select to_jsonb(count(*)) from public.customers');
  perform pg_temp.chk('Preventista B no ve clientes de A', (r->>'r')='0', r::text);
  r:=pg_temp.como('authenticated',ra,'select to_jsonb(count(*)) from public.customers');
  perform pg_temp.chk('Preventista A ve su cliente', (r->>'r')='1', r::text);
  r:=pg_temp.como('authenticated',s,format('select to_jsonb(count(*)) from public.orders where id=%L',oa));
  perform pg_temp.chk('Ventas ve el pedido de la preventista', (r->>'r')='1', r::text);

  r:=pg_temp.como('authenticated',ra,format('select public.forma_register_payment(%L,%L,500,%L)',oa,m_tr,gen_random_uuid()));
  perform pg_temp.chk('Preventista no registra cobros posteriores (regla actual)', r->>'estado'='42501', r::text);
  r:=pg_temp.como('authenticated',ra,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','cancelado',oa));
  perform pg_temp.chk('Preventista no cambia estados', coalesce((r->>'r')::int,0)=0 or r->>'estado'='42501', r::text);

  r:=pg_temp.como('authenticated',ra,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_set(jsonb_set(jsonb_set(payload,'{order,paid_amount}','500'),'{payment_method_id}',to_jsonb(m_tr::text)),'{customer,full_name}','"Cliente con anticipo"'),gen_random_uuid()));
  ob:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('INFORMATIVO: la preventista SÍ puede registrar un anticipo al crear el pedido', (r->>'ok')::boolean and (select count(*)=1 from public.payments where order_id=ob), r::text);

  r:=pg_temp.como('authenticated',s,format('select public.forma_register_payment(%L,%L,3000,%L)',oa,m_tr,gen_random_uuid()));
  perform pg_temp.chk('Ventas cobra el pedido de la preventista', (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ra,'select public.forma_representative_commissions()');
  -- Regla vigente: la comisión solo se estima con el pedido ENTREGADO y totalmente cobrado. Cobrado sin entregar = 0.
  perform pg_temp.chk('Preventista ve su pedido en comisiones; sin estimar hasta que se entregue (0)', (r->>'ok')::boolean and exists(select 1 from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text and (x->>'commission_estimate')::numeric=0), left(r::text,300));
  -- Circuito real hasta entregado: ventas confirma, producción completa (pasa a listo), ventas entrega (retiro).
  r:=pg_temp.como('authenticated',s,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','confirmado',oa));
  perform pg_temp.chk('Paso: ventas confirma el pedido cobrado', (select status='confirmado' from public.orders where id=oa), r::text||' | '||(select jsonb_build_object('status',status,'paid',paid_amount,'deposit',deposit_required,'total',total)::text from public.orders where id=oa));
  r:=pg_temp.como('authenticated',s,'select to_jsonb(public.forma_production_board()->''counts'')');
  perform pg_temp.chk('Paso: el pedido entra a la cola de producción', exists(select 1 from public.forma_production_jobs p join public.order_items i on i.id=p.order_item_id where i.order_id=oa), r::text);
  -- El id del trabajo se toma como la interfaz lo recibe del tablero; ventas no lee la tabla directamente.
  select p.id into job from public.forma_production_jobs p join public.order_items i on i.id=p.order_item_id where i.order_id=oa;
  r:=pg_temp.como('authenticated',s,format('select public.forma_production_update(%L::uuid,%L)',job,'in_progress'));
  r:=pg_temp.como('authenticated',s,format('select public.forma_production_update(%L::uuid,%L)',job,'completed'));
  perform pg_temp.chk('Paso: producción completa y el pedido queda listo', (select status='listo' from public.orders where id=oa), r::text||' | '||(select status from public.orders where id=oa));
  r:=pg_temp.como('authenticated',s,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','entregado',oa));
  perform pg_temp.chk('Ventas entrega el pedido (retiro) totalmente cobrado', (select status='entregado' and balance_due<=0.01 from public.orders where id=oa), r::text);
  -- La tasa se registra con clock_timestamp() y el pedido con now() (inicio de esta transacción): aquí la tasa queda
  -- "posterior" al pedido. La regla no es retroactiva, así que el pedido no tiene tasa aplicable.
  r:=pg_temp.como('authenticated',ra,'select public.forma_representative_commissions()');
  perform pg_temp.chk('No retroactiva: tasa posterior a la creación del pedido => sin_regla y 0', (r->>'ok')::boolean and exists(select 1 from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text and x->>'commission_status'='sin_regla' and (x->>'commission_estimate')::numeric=0), (select x::text from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text));
  -- Preparación de la prueba: simula que la tasa se fijó una hora antes de la venta (uso real).
  update public.forma_representative_commission_terms set effective_from=effective_from-interval '1 hour' where id=term_id;
  r:=pg_temp.como('authenticated',ra,'select public.forma_representative_commissions()');
  perform pg_temp.chk('POSITIVA: entregado y totalmente cobrado => comisión estimada 300 (10 % de 3000)', (r->>'ok')::boolean and exists(select 1 from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text and (x->>'commission_estimate')::numeric=300 and x->>'commission_status'='estimado_elegible') and (r->'r'->'summary'->>'estimated_total')::numeric=300, (select x::text from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text)||' | '||(r->'r'->'summary')::text);

  r:=pg_temp.como('authenticated',rb,'select public.forma_representative_commissions()');
  perform pg_temp.chk('Preventista B no ve comisiones de A', (r->>'ok')::boolean and not exists(select 1 from jsonb_array_elements(r->'r'->'orders') x where x->>'id'=oa::text), left(r::text,200));
  r:=pg_temp.como('authenticated',ra,format('select public.forma_representative_set_commission(%L::uuid,50)',rep_a));
  perform pg_temp.chk('Preventista no modifica su comisión', r->>'estado'='42501', r::text);
  r:=pg_temp.como('authenticated',ra,'select to_jsonb(count(cost)) from public.forma_inventory_items');
  perform pg_temp.chk('Preventista no ve costos', r->>'estado'='42501', r::text);

  perform pg_temp.como('authenticated',a,format('select public.forma_representative_manage(%L::uuid,%L,false)',ra,'PREV-A'));
  r:=pg_temp.como('authenticated',ra,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  perform pg_temp.chk('Preventista suspendida no puede vender', r->>'estado'='42501', r::text);
exception when others then perform pg_temp.chk('ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS PREVENTISTA'
select n, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
select (select count(*) from public.orders) pedidos, (select count(*) from auth.users) usuarios;
