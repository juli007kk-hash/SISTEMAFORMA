-- SISTEMA FORMA | Producción sin información financiera. Base local de pruebas, datos ficticios, transacción REVERTIDA.
-- Requiere el entorno simulado de Supabase y las migraciones previas. Aplica 20261106130000 dentro de la transacción.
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
create temp table t_ids(k text primary key, v uuid) on commit drop;

-- Datos ficticios y estado ANTES de la corrección.
do $t$
declare a uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); p uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); d uuid:=gen_random_uuid();
  prod uuid; m_tr uuid; o uuid; r jsonb; payload jsonb;
begin
  insert into auth.users(id,email) values(a,'admin@prueba.invalid'),(s,'ventas@prueba.invalid'),(p,'produccion@prueba.invalid'),(c,'caja@prueba.invalid'),(d,'reparto@prueba.invalid');
  update public.profiles set role='admin' where id=a;
  update public.profiles set role='seller' where id=s;
  update public.profiles set role='production' where id=p;
  update public.profiles set role='cashier' where id=c;
  update public.profiles set role='delivery' where id=d;
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-PR','Producto producción','producto-produccion',1000) returning id into prod;
  select id into m_tr from public.payment_methods where code='transfer';
  payload:=jsonb_build_object('customer',jsonb_build_object('full_name','Cliente confidencial'),'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',3000),
    'payment_method_id',m_tr,'items',jsonb_build_array(jsonb_build_object('product_id',prod,'quantity',3,'unit_price',1000,'line_total',3000)));
  r:=pg_temp.como('authenticated',s,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  o:=(r->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',s,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','confirmado',o));
  insert into t_ids values('a',a),('s',s),('p',p),('c',c),('d',d),('o',o);
  r:=pg_temp.como('authenticated',p,format('select to_jsonb(array_agg(total)) from public.orders where id=%L',o));
  perform pg_temp.chk('ANTES de la corrección: producción lee el total del pedido (problema confirmado)', (r->'r'->>0)::numeric=3000, r::text);
  r:=pg_temp.como('authenticated',p,'select public.forma_production_board()');
  perform pg_temp.chk('ANTES de la corrección: el tablero le entrega paid_amount a producción', exists(select 1 from jsonb_array_elements(r->'r'->'jobs') j where (j->>'paid_amount')::numeric=3000), left(r::text,200));
end $t$;

\qecho '>> Aplicando 20261106130000 (dos veces: idempotencia)'
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261106130000_forma_production_financial_privacy.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261106130000_forma_production_financial_privacy.sql

do $t$
declare a uuid:=(select v from t_ids where k='a'); s uuid:=(select v from t_ids where k='s'); p uuid:=(select v from t_ids where k='p');
  c uuid:=(select v from t_ids where k='c'); o uuid:=(select v from t_ids where k='o'); r jsonb; j jsonb; job uuid;
begin
  r:=pg_temp.como('authenticated',p,'select to_jsonb(count(*)) from public.orders');
  perform pg_temp.chk('Producción ya no lee pedidos (total, saldo, pagos)', (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',p,'select to_jsonb(count(*)) from public.order_items');
  perform pg_temp.chk('Producción ya no lee precios de renglones', (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',p,'select to_jsonb(count(*)) from public.payments');
  perform pg_temp.chk('Producción no lee pagos', (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',p,'select to_jsonb(count(*)) from public.customers');
  perform pg_temp.chk('Producción no lee la tabla de clientes', (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',p,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','listo',o));
  perform pg_temp.chk('Producción no cambia estados de pedidos directamente', coalesce((r->>'r')::int,0)=0 or r->>'estado'='42501', r::text);

  r:=pg_temp.como('authenticated',p,'select public.forma_production_board()');
  select x into j from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o::text;
  perform pg_temp.chk('Tablero de producción: ve el trabajo (producto, cantidad, cliente, número)', j is not null and j->>'product_name'='Producto producción' and (j->>'quantity')::numeric=3 and j->>'customer_name' is not null and j->>'order_number' is not null, j::text);
  perform pg_temp.chk('Tablero de producción: sin importes (paid_amount y deposit_required vacíos)', j ? 'paid_amount' and j->'paid_amount'='null'::jsonb and j->'deposit_required'='null'::jsonb, j::text);
  perform pg_temp.chk('Tablero de producción: indica que el pago habilita producción', (j->>'payment_ok')::boolean, j::text);
  job:=(j->>'id')::uuid;
  r:=pg_temp.como('authenticated',p,format('select public.forma_production_update(%L::uuid,%L)',job,'in_progress'));
  perform pg_temp.chk('Producción inicia el trabajo (pedido pasa a en producción)', (r->>'ok')::boolean and (select status='en_produccion' from public.orders where id=o), r::text);
  r:=pg_temp.como('authenticated',p,format('select public.forma_production_update(%L::uuid,%L)',job,'completed'));
  perform pg_temp.chk('Producción completa el trabajo (pedido pasa a listo)', (r->>'ok')::boolean and (select status='listo' from public.orders where id=o), r::text);
  r:=pg_temp.como('authenticated',p,'select public.forma_production_materials()');
  perform pg_temp.chk('Producción consulta materiales sin costos', (r->>'ok')::boolean and position('"cost"' in (r->'r')::text)=0, left(r::text,200));
  r:=pg_temp.como('authenticated',p,'select public.forma_recipe_job_preview()');
  perform pg_temp.chk('Producción consulta recetas', (r->>'ok')::boolean, left(r::text,200));

  r:=pg_temp.como('authenticated',s,'select public.forma_production_board()');
  perform pg_temp.chk('Ventas sigue viendo importes en el tablero', exists(select 1 from jsonb_array_elements(r->'r'->'jobs') x where (x->>'paid_amount')::numeric=3000) or jsonb_array_length(r->'r'->'jobs')=0, left(r::text,200));
  r:=pg_temp.como('authenticated',a,'select public.forma_production_board()');
  perform pg_temp.chk('Admin sigue usando el tablero', (r->>'ok')::boolean, left(r::text,120));
  r:=pg_temp.como('authenticated',s,format('select to_jsonb(array_agg(total)) from public.orders where id=%L',o));
  perform pg_temp.chk('Ventas sigue leyendo pedidos con importes', (r->'r'->>0)::numeric=3000, r::text);
  r:=pg_temp.como('authenticated',c,format('select to_jsonb(count(*)) from public.orders where id=%L',o));
  perform pg_temp.chk('Caja sigue leyendo pedidos', (r->>'r')::int=1, r::text);
  r:=pg_temp.como('authenticated',a,format('select to_jsonb(count(*)) from public.order_items where order_id=%L',o));
  perform pg_temp.chk('Admin sigue leyendo renglones', (r->>'r')::int=1, r::text);
  r:=pg_temp.como('authenticated',s,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','entregado',o));
  perform pg_temp.chk('Ventas entrega el pedido listo (circuito completo intacto)', (select status='entregado' from public.orders where id=o), r::text);
exception when others then perform pg_temp.chk('ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS PRIVACIDAD FINANCIERA DE PRODUCCIÓN'
select n, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
