-- SISTEMA FORMA | Bandeja de presupuestos (20261114120000). Base local de pruebas, datos ficticios, transacción REVERTIDA.
-- Aplica dentro de la transacción las migraciones aún no presentes en la base local y la nueva.
\set ON_ERROR_STOP off
begin;
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261106130000_forma_production_financial_privacy.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113120000_forma_staff_cash_capability.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113130000_forma_representative_payments_outside_store_cash.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113140000_forma_auth_new_user_inactive.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114120000_forma_quotes_inbox.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114130000_forma_customers_codes_print_unit.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261116120000_forma_physical_stock.sql
create temp table t_resultado(n serial, caso text, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    return jsonb_build_object('ok',true,'r',v);
  exception when others then reset role; return jsonb_build_object('ok',false,'estado',SQLSTATE,'error',SQLERRM);
  end;
end $f$;
create function pg_temp.chk(c text, p text, ok boolean, d text default null) returns void language sql as $f$
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300));
$f$;
create function pg_temp.no(r jsonb) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
-- Crea un presupuesto como la vendedora (mismo camino que Nueva venta) y devuelve su id.
create function pg_temp.presupuesto(p_uid uuid, p_cliente text, p_tel text, p_prod uuid, p_qty numeric, p_precio numeric) returns uuid language plpgsql as $f$
declare r jsonb;
begin
  r:=pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name',p_cliente,'phone',p_tel),
      'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0),
      'items',jsonb_build_array(jsonb_build_object('product_id',p_prod,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty))),
    gen_random_uuid()));
  return (r->'r'->>'id')::uuid;
end $f$;
create function pg_temp.accion(p_uid uuid, p_order uuid, p_accion text) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_quote_action(%L::uuid,%L)',p_order,p_accion))
$f$;
create function pg_temp.etiqueta(p_uid uuid, p_order uuid, p_arch boolean default false) returns text language sql as $f$
  select x->>'label' from jsonb_array_elements(pg_temp.como('authenticated',p_uid,format('select public.forma_quotes_inbox(null,%L)',p_arch))->'r'->'quotes') x
  where x->>'id'=p_order::text
$f$;
create function pg_temp.en_produccion(p_uid uuid, p_order uuid) returns boolean language sql as $f$
  select exists(select 1 from jsonb_array_elements(pg_temp.como('authenticated',p_uid,'select public.forma_production_board()')->'r'->'jobs') x where x->>'order_id'=p_order::text)
$f$;

do $t$
declare jul uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid(); dlv uuid:=gen_random_uuid();
  m_tr uuid; m_cash uuid; p1 uuid; p2 uuid; q1 uuid; q2 uuid; q3 uuid; q4 uuid; q6 uuid; r jsonb; n int; c0 int; o0 int; k int;
  hoy date:=(now() at time zone 'America/Argentina/La_Rioja')::date; cust uuid; items_antes jsonb;
begin
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(vani,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid'),(dlv,'delivery@prueba.invalid');
  update public.profiles set role='admin', active=true where id=jul;
  update public.profiles set role='seller', active=true where id=vani;
  update public.profiles set role='production', active=true where id=prd;
  update public.profiles set role='delivery', active=true where id=dlv;
  select id into m_tr from public.payment_methods where code='transfer';
  select id into m_cash from public.payment_methods where code='cash';
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-PQ1','Producto presupuesto grande','producto-presupuesto-grande',30000) returning id into p1;
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-PQ2','Producto presupuesto chico','producto-presupuesto-chico',2000) returning id into p2;

  -- Permisos y validez configurable.
  perform pg_temp.chk('P','Validez sugerida: 48 horas', public.forma_quote_validity_hours()=48);
  r:=pg_temp.como('authenticated',vani,'select public.forma_admin_set_quote_validity(24)');
  perform pg_temp.chk('P','La vendedora no cambia la validez', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',jul,'select public.forma_admin_set_quote_validity(72)');
  perform pg_temp.chk('P','Administración cambia la validez a 72 h', pg_temp.si(r) and public.forma_quote_validity_hours()=72, r::text);
  perform pg_temp.como('authenticated',jul,'select public.forma_admin_set_quote_validity(48)');
  r:=pg_temp.como('authenticated',prd,'select public.forma_quotes_inbox()');
  perform pg_temp.chk('P','Producción no ve la bandeja', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',dlv,'select public.forma_quotes_inbox()');
  perform pg_temp.chk('P','Reparto no ve la bandeja', pg_temp.no(r), r::text);
  r:=pg_temp.como('anon',null,'select public.forma_quotes_inbox()');
  perform pg_temp.chk('P','Sin sesión no hay acceso', pg_temp.no(r), r::text);

  -- 1. Presupuesto creado y nunca pagado.
  q1:=pg_temp.presupuesto(vani,'PRUEBA E2E Presupuesto Uno','3804 111111',p1,2,30000);
  perform pg_temp.chk('1','Presupuesto de 60.000 creado: "en preparación"', q1 is not null and pg_temp.etiqueta(vani,q1)='en_preparacion');
  perform pg_temp.chk('1','No entra a producción', not pg_temp.en_produccion(prd,q1));
  perform pg_temp.chk('1','No genera cobros ni movimientos de caja', not exists(select 1 from public.payments where order_id=q1)
    and not exists(select 1 from public.forma_cash_movements m join public.payments y on y.id=m.payment_id where y.order_id=q1));
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','confirmado',q1));
  perform pg_temp.chk('1','Confirmarlo sin pago: rechazado', pg_temp.no(r) and r->>'error' like '%PAGO_MINIMO%', r::text);
  r:=pg_temp.accion(vani,q1,'confirm');
  perform pg_temp.chk('1','Habilitar desde la bandeja sin pago: rechazado', pg_temp.no(r) and r->>'error' like '%PAGO_MINIMO%', r::text);
  r:=pg_temp.accion(vani,q1,'sent');
  perform pg_temp.chk('1','Marcado como enviado: "enviado" con vencimiento a 48 h', pg_temp.si(r) and pg_temp.etiqueta(vani,q1)='enviado'
    and (select quote_valid_until between now()+interval '47 hours' and now()+interval '49 hours' from public.orders where id=q1), r::text);

  -- 3. El cliente confirma pero no paga.
  r:=pg_temp.accion(vani,q1,'accepted');
  perform pg_temp.chk('3','Aceptación registrada: "confirmado pendiente de pago"', pg_temp.si(r) and pg_temp.etiqueta(vani,q1)='confirmado_pendiente_pago'
    and (select status='esperando_confirmacion' from public.orders where id=q1), r::text);
  perform pg_temp.chk('3','Sigue fuera de producción', not pg_temp.en_produccion(prd,q1));
  r:=pg_temp.accion(vani,q1,'confirm');
  perform pg_temp.chk('3','No se habilita por la sola aceptación', pg_temp.no(r), r::text);
  -- 8. Pago acreditado (verificado por Vani) que habilita producción.
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,20000,%L::uuid)',q1,m_tr,gen_random_uuid()));
  r:=pg_temp.accion(vani,q1,'confirm');
  perform pg_temp.chk('8','Con 20.000 de 30.000 exigidos sigue bloqueado', pg_temp.no(r) and not pg_temp.en_produccion(prd,q1), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,10000,%L::uuid)',q1,m_tr,gen_random_uuid()));
  select count(*) into o0 from public.orders; select count(*) into c0 from public.customers;
  r:=pg_temp.accion(vani,q1,'confirm');
  perform pg_temp.chk('8','Con el anticipo completo se habilita y entra a producción', pg_temp.si(r) and (select status='confirmado' from public.orders where id=q1) and pg_temp.en_produccion(prd,q1), r::text);
  -- 7. Conversión a pedido sin duplicados.
  perform pg_temp.chk('7','La conversión usa la misma fila: sin pedidos ni clientes nuevos', (select count(*) from public.orders)=o0 and (select count(*) from public.customers)=c0);
  perform pg_temp.chk('7','Pagos: exactamente los 2 registrados', (select count(*) from public.payments where order_id=q1)=2 and (select paid_amount=30000 from public.orders where id=q1));
  r:=pg_temp.accion(vani,q1,'confirm');
  perform pg_temp.chk('7','Repetir la confirmación: rechazado (ya es pedido)', pg_temp.no(r) and r->>'error' like '%YA_ES_PEDIDO%', r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('7','Un solo trabajo de producción por renglón', (select count(*) from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=q1)=1);
  perform pg_temp.chk('7','Ya no figura en la bandeja', pg_temp.etiqueta(vani,q1) is null);

  -- 2. Presupuesto enviado, vencido y pago tardío.
  q2:=pg_temp.presupuesto(vani,'PRUEBA E2E Presupuesto Dos','3804 222222',p2,5,2000);
  perform pg_temp.accion(vani,q2,'sent');
  update public.orders set quote_valid_until=now()-interval '1 hour' where id=q2;  -- simula el paso del tiempo
  perform pg_temp.chk('2','Sin respuesta pasada la validez: "vencido"', pg_temp.etiqueta(vani,q2)='vencido');
  r:=pg_temp.accion(vani,q2,'accepted');
  perform pg_temp.chk('2','Vencido y sin pago: no se acepta sin recotizar', pg_temp.no(r) and r->>'error' like '%PRESUPUESTO_VENCIDO%', r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,10000,%L::uuid)',q2,m_tr,gen_random_uuid()));
  perform pg_temp.chk('2','Pago tardío verificado (10.000, total)', pg_temp.si(r), r::text);
  r:=pg_temp.accion(vani,q2,'accepted');
  perform pg_temp.chk('2','Con el pago acreditado se acepta al precio cotizado y queda habilitado', pg_temp.si(r) and (select status='confirmado' and total=10000 from public.orders where id=q2)
    and pg_temp.en_produccion(prd,q2), r::text);

  -- 4. Presupuesto archivado.
  q3:=pg_temp.presupuesto(vani,'PRUEBA E2E Presupuesto Tres','3804 333333',p2,1,2000);
  select customer_id, (select jsonb_agg(to_jsonb(i) - 'created_at' order by i.id) from public.order_items i where i.order_id=q3) into cust, items_antes from public.orders where id=q3;
  r:=pg_temp.accion(vani,q3,'archive');
  perform pg_temp.chk('4','Archivado sin borrar: sale de pendientes y va a archivados', pg_temp.si(r) and pg_temp.etiqueta(vani,q3) is null
    and pg_temp.etiqueta(vani,q3,true)='archivado' and exists(select 1 from public.orders where id=q3), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,2000,%L::uuid)',q3,m_cash,gen_random_uuid()));
  perform pg_temp.chk('4','Archivado no recibe cobros', pg_temp.no(r) and r->>'error' like '%PRESUPUESTO_ARCHIVADO%', r::text);
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','esperando_confirmacion',q3));
  perform pg_temp.chk('4','Archivado no avanza de estado', pg_temp.no(r), r::text);
  r:=pg_temp.accion(vani,q3,'sent');
  perform pg_temp.chk('4','Archivado no se marca como enviado', pg_temp.no(r), r::text);
  r:=pg_temp.accion(vani,q2,'archive');
  perform pg_temp.chk('4','Un pedido con pago acreditado no se archiva', pg_temp.no(r), r::text);
  q4:=pg_temp.presupuesto(vani,'PRUEBA E2E Presupuesto Cuatro','3804 444444',p2,1,2000);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,500,%L::uuid)',q4,m_tr,gen_random_uuid()));
  r:=pg_temp.accion(vani,q4,'archive');
  perform pg_temp.chk('4','Un presupuesto con seña registrada no se archiva', pg_temp.no(r) and r->>'error' like '%PRESUPUESTO_CON_PAGO%', r::text);

  -- 5. Presupuesto reactivado.
  r:=pg_temp.accion(vani,q3,'reactivate');
  perform pg_temp.chk('5','Reactivado: vuelve a pendientes', pg_temp.si(r) and pg_temp.etiqueta(vani,q3) is not null, r::text);
  perform pg_temp.chk('5','Conserva cliente y renglones sin recargar datos', (select customer_id=cust from public.orders where id=q3)
    and (select jsonb_agg(to_jsonb(i) - 'created_at' order by i.id) from public.order_items i where i.order_id=q3)=items_antes);

  -- 6. Vencido que necesita recotización (cambió el precio oficial).
  q6:=pg_temp.presupuesto(vani,'PRUEBA E2E Presupuesto Seis','3804 666666',p2,3,2000);
  perform pg_temp.accion(vani,q6,'archive');
  update public.orders set created_at=now()-interval '5 days' where id=q6;  -- consulta vieja
  update public.products set base_price=2500 where id=p2;                  -- precio oficial actualizado
  r:=pg_temp.accion(vani,q6,'reactivate');
  perform pg_temp.chk('6','Al reactivar avisa que hay que recotizar', pg_temp.si(r) and (r->'r'->>'needs_requote')::boolean and pg_temp.etiqueta(vani,q6)='vencido', r::text);
  r:=pg_temp.accion(vani,q6,'accepted');
  perform pg_temp.chk('6','No se acepta con el precio viejo', pg_temp.no(r), r::text);
  r:=pg_temp.accion(vani,q6,'requote');
  perform pg_temp.chk('6','Recotizado con el precio vigente: 3 x 2.500 = 7.500', pg_temp.si(r) and (select total=7500 and deposit_required=7500 and balance_due=7500 from public.orders where id=q6)
    and (select unit_price=2500 and line_total=7500 from public.order_items where order_id=q6) and pg_temp.etiqueta(vani,q6)='en_preparacion', r::text);
  r:=pg_temp.accion(vani,q6,'accepted');
  perform pg_temp.chk('6','Recotizado se acepta y queda pendiente de pago', pg_temp.si(r) and pg_temp.etiqueta(vani,q6)='confirmado_pendiente_pago', r::text);
  r:=pg_temp.accion(vani,q2,'requote');
  perform pg_temp.chk('6','Un pedido ya confirmado no se recotiza', pg_temp.no(r), r::text);

  -- 9. Muchas consultas y presupuestos simultáneos.
  for k in 1..25 loop perform pg_temp.presupuesto(vani,'PRUEBA E2E Consulta '||k,'3804 9'||lpad(k::text,5,'0'),p2,1,2500); end loop;
  r:=pg_temp.como('authenticated',vani,'select public.forma_quotes_inbox()');
  perform pg_temp.chk('9','25 consultas nuevas + 3 abiertas en la bandeja (28)', jsonb_array_length(r->'r'->'quotes')=28 and (r->'r'->'counts'->>'open')::int=28, left(r::text,200));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quotes_inbox(%L)','900017'));
  perform pg_temp.chk('9','Búsqueda por teléfono encuentra una sola', jsonb_array_length(r->'r'->'quotes')=1 and r->'r'->'quotes'->0->>'customer_name'='PRUEBA E2E Consulta 17', left(r::text,200));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quotes_inbox(%L)','presupuesto seis'));
  perform pg_temp.chk('9','Búsqueda por nombre (sin mayúsculas)', jsonb_array_length(r->'r'->'quotes')=1, left(r::text,200));
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select count(distinct i.order_id) into n from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id
    join public.orders o on o.id=i.order_id where o.customer_id in (select id from public.customers where full_name like 'PRUEBA E2E %');
  perform pg_temp.chk('9','Producción recibe solo los 2 confirmados y pagados', n=2, n::text);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_admin_reports(%L::date,%L::date)',hoy,hoy));
  perform pg_temp.chk('9','Informe: ventas solo de pedidos (60.000 + 10.000 + seña de 2.000 = 72.000)', pg_temp.si(r) and (r->'r'->'sales'->>'gross_total')::numeric=72000, left(r->'r'->>'sales',300));
  -- "Seis" se creó hace 5 días (fuera del período de hoy).
  perform pg_temp.chk('9','Informe: 26 presupuestos de hoy sin cobro, aparte de las ventas (25 + Tres)', (r->'r'->'quotes'->>'open')::int=26 and (r->'r'->'quotes'->>'open_amount')::numeric=25*2500+2000, left(r->'r'->>'quotes',300));
  perform pg_temp.chk('9','Informe: cobrado = pagos reales (30.000 + 10.000 + 500)', (r->'r'->'payments'->>'collected')::numeric=40500, left(r->'r'->>'payments',200));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L::uuid,%L)',q6,'borrar'));
  perform pg_temp.chk('P','No existe acción de borrado', pg_temp.no(r), r::text);
  perform pg_temp.chk('P','Historial: cada acción queda registrada', (select count(*) from public.forma_order_events where order_id=q6 and event_type like 'quote_%')>=4);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS BANDEJA DE PRESUPUESTOS'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
