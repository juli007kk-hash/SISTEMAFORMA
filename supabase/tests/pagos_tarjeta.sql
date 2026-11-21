-- SISTEMA FORMA | Cobros con tarjeta de débito y crédito (la evidencia faltante de la verificación de habilitación).
-- Base local, personas y productos ficticios PRUEBA, transacción REVERTIDA.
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
create function pg_temp.esperado(p_shift uuid) returns numeric language sql as $f$ select public.forma_cash_expected(p_shift) $f$;
create function pg_temp.pedido(p_uid uuid, p_total numeric, p_prod uuid) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Cliente Tarjeta'),
     'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0),
     'items',jsonb_build_array(jsonb_build_object('product_id',p_prod,'quantity',p_total/1000,'unit_price',1000,'line_total',p_total))),gen_random_uuid())) $f$;

do $t$
declare jul uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); prod uuid; m_cash uuid; m_deb uuid; m_cre uuid; sv uuid; sj uuid; o1 uuid; o2 uuid; o3 uuid; rq uuid; r jsonb; n int; rep jsonb;
begin
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(vani,'vani@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='PRUEBA Julián' where id=jul;
  update public.profiles set role='seller',active=true,display_name='PRUEBA Vani' where id=vani;
  select id into m_cash from public.payment_methods where code='cash';
  select id into m_deb from public.payment_methods where code='debit';
  select id into m_cre from public.payment_methods where code='credit';
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-TJ1','PRUEBA Servicio tarjeta','prueba-tj-fijo','fixed',1000) returning id into prod;
  perform pg_temp.como('authenticated',jul,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));
  sv:=(pg_temp.como('authenticated',vani,'select public.forma_cash_open(1000)')->'r'->>'id')::uuid;
  sj:=(pg_temp.como('authenticated',jul,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  perform pg_temp.chk('0','Medios de pago disponibles: efectivo, transferencia, QR, débito y crédito',
    (select count(*) from public.payment_methods where active and code in ('cash','transfer','qr','debit','credit'))=5);

  -- Débito: entra en el turno de quien cobra y no suma efectivo.
  o1:=(pg_temp.pedido(vani,5000,prod)->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,5000,%L::uuid)',o1,m_deb,gen_random_uuid()));
  perform pg_temp.chk('1','Cobro total con débito (5.000): queda en el turno de Vani, pedido saldado, efectivo esperado sin cambios (1.000)',
    pg_temp.si(r) and (select shift_id=sv and created_by=vani from public.payments where id=(r->'r'->>'payment_id')::uuid)
    and (select paid_amount=5000 and balance_due=0 from public.orders where id=o1) and pg_temp.esperado(sv)=1000, r::text);

  -- Pago parcial con crédito y saldo correcto; cobro por encima del saldo rechazado.
  o2:=(pg_temp.pedido(vani,8000,prod)->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,3000,%L::uuid)',o2,m_cre,gen_random_uuid()));
  perform pg_temp.chk('2','Seña con crédito (3.000 de 8.000): saldo 5.000', pg_temp.si(r) and (select paid_amount=3000 and balance_due=5000 from public.orders where id=o2), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,6000,%L::uuid)',o2,m_deb,gen_random_uuid()));
  perform pg_temp.chk('2','Cobrar 6.000 con saldo de 5.000: rechazado y sin pago nuevo', not pg_temp.si(r) and (select count(*) from public.payments where order_id=o2)=1, r::text);

  -- Combinado efectivo + débito + crédito, con reintento.
  rq:=gen_random_uuid();
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payments(%L::uuid,%L::jsonb,%L::uuid)',o2,
    jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',2000),jsonb_build_object('payment_method_id',m_deb,'amount',1500),jsonb_build_object('payment_method_id',m_cre,'amount',1500)),rq));
  perform pg_temp.chk('3','Saldo combinado: 2.000 efectivo + 1.500 débito + 1.500 crédito → saldo 0; solo el efectivo suma al esperado (3.000)',
    pg_temp.si(r) and (select paid_amount=8000 and balance_due=0 from public.orders where id=o2) and pg_temp.esperado(sv)=3000, r::text);
  n:=(select count(*) from public.payments where order_id=o2);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payments(%L::uuid,%L::jsonb,%L::uuid)',o2,
    jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',2000),jsonb_build_object('payment_method_id',m_deb,'amount',1500),jsonb_build_object('payment_method_id',m_cre,'amount',1500)),rq));
  perform pg_temp.chk('3','Reintento del mismo cobro combinado (doble clic o corte): no duplica pagos ni efectivo',
    pg_temp.si(r) and (r->'r'->>'replayed')::boolean and (select count(*) from public.payments where order_id=o2)=n and pg_temp.esperado(sv)=3000, r::text);

  -- Conciliación del día por medio de pago (informe de administración) y cierre de caja.
  rep:=pg_temp.como('authenticated',jul,format('select public.forma_admin_reports(%L::date,%L::date)',current_date,current_date))->'r';
  perform pg_temp.chk('4','Conciliación del día por medio: débito 6.500, crédito 4.500, efectivo 2.000',
    exists(select 1 from jsonb_array_elements(rep->'payments'->'by_method') x where x->>'method'='Tarjeta de débito' and (x->>'amount')::numeric=6500)
    and exists(select 1 from jsonb_array_elements(rep->'payments'->'by_method') x where x->>'method'='Tarjeta de crédito' and (x->>'amount')::numeric=4500)
    and exists(select 1 from jsonb_array_elements(rep->'payments'->'by_method') x where x->>'method'='Efectivo' and (x->>'amount')::numeric=2000), (rep->'payments')::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L::uuid,3000,null)',sv));
  perform pg_temp.chk('4','Cierre de Vani contando 3.000 en efectivo: sin diferencia (las tarjetas no se cuentan como efectivo)',
    pg_temp.si(r) and (select closed_at is not null and coalesce(difference,0)=0 from public.forma_cash_shifts where id=sv), r::text);
  rep:=pg_temp.como('authenticated',jul,format('select public.forma_cash_report(%L::date,%L::date)',current_date,current_date))->'r';
  perform pg_temp.chk('4','Informe por empleado: Vani con 2.000 en efectivo y 11.000 en otros medios',
    exists(select 1 from jsonb_array_elements(rep->'employees') x where (x->>'user_id')::uuid=vani and (x->>'cash_payments')::numeric=2000 and (x->>'other_payments')::numeric=11000), rep::text);

  -- Anulación y reintegro con tarjeta: no toca el efectivo.
  o3:=(pg_temp.pedido(jul,4000,prod)->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',jul,format('select public.forma_register_payment(%L::uuid,%L::uuid,4000,%L::uuid)',o3,m_deb,gen_random_uuid()));
  r:=pg_temp.como('authenticated',jul,format('select public.forma_order_cancel(%L::uuid,''PRUEBA anulación con tarjeta'')',o3));
  perform pg_temp.chk('5','Anulación de una venta cobrada con débito: reintegro pendiente', pg_temp.si(r) and r->'r'->>'refund_status'='reintegro_pendiente', r::text);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_refund(%L::uuid,4000,%L::uuid,''Contracargo en la terminal'')',o3,m_deb));
  perform pg_temp.chk('5','Reintegro por débito (4.000): reintegrado y el efectivo esperado de Julián sigue en 0',
    pg_temp.si(r) and (select refund_status='reintegrado' from public.forma_order_cancellations where order_id=o3) and pg_temp.esperado(sj)=0, r::text);
  perform pg_temp.chk('5','Los cobros originales se conservan', (select count(*) from public.payments where order_id=o3)=1);
  perform pg_temp.chk('6','Ningún pedido quedó con cobro mayor al total ni saldo negativo',
    not exists(select 1 from public.orders where id in (o1,o2,o3) and (paid_amount>total or balance_due<0)));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS COBROS CON TARJETA'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
