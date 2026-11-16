-- SISTEMA FORMA | Circuito de aceptación del sistema interno (casos F1–F14). Base local de pruebas, datos ficticios, transacción REVERTIDA.
-- Aplica dentro de la transacción las migraciones aún no presentes en la base local de pruebas:
-- 20261106130000 (producción sin importes), 20261113120000 (vendedor + caja), 20261113130000 (efectivo de preventistas fuera de la caja)
-- y 20261113140000 (cuentas nuevas de Auth desactivadas). Personas ficticias: Julián y Lulú (admin), Vani (vendedora + caja),
-- Delivery (repartidor), otra vendedora sin caja, producción y una preventista.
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

do $t$
declare jul uuid:=gen_random_uuid(); lulu uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); dlv uuid:=gen_random_uuid();
  dlv2 uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid(); rep uuid:=gen_random_uuid(); nuevo uuid:=gen_random_uuid();
  m_cash uuid; m_tr uuid; p1 uuid; p2 uuid; o1 uuid; o2 uuid; o3 uuid; shift uuid; job uuid; djob uuid; rep_id uuid;
  r jsonb; rq uuid; payload jsonb; payload2 jsonb; hoy date:=(now() at time zone 'America/Argentina/La_Rioja')::date; n int;
begin
  -- Personas ficticias (las cuentas creadas por la administración quedan activas con su rol).
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(lulu,'lulu@prueba.invalid'),(vani,'vani@prueba.invalid'),
    (dlv,'delivery@prueba.invalid'),(dlv2,'delivery2@prueba.invalid'),(s2,'ventas2@prueba.invalid'),(prd,'produccion@prueba.invalid'),(rep,'preventista@prueba.invalid');
  update public.profiles set role='admin', active=true where id in (jul,lulu);
  update public.profiles set role='seller', active=true where id in (vani,s2);
  update public.profiles set role='delivery', active=true where id in (dlv,dlv2);
  update public.profiles set role='production', active=true where id=prd;
  update public.profiles set role='representative', active=true where id=rep;
  select id into m_cash from public.payment_methods where code='cash';
  select id into m_tr from public.payment_methods where code='transfer';
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-AC1','Producto aceptación grande','producto-aceptacion-grande',30000) returning id into p1;
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-AC2','Producto aceptación chico','producto-aceptacion-chico',3000) returning id into p2;

  -- F1. Administración de usuarios (la función de la base que usa forma-admin-users).
  r:=to_jsonb(public.forma_admin_update_profile(jul,jul,'{"display_name":"Julián"}'::jsonb));
  perform pg_temp.chk('F1','Admin cambia su nombre visible a "Julián"', (select display_name='Julián' and role='admin' from public.profiles where id=jul), r::text);
  begin perform public.forma_admin_update_profile(vani,s2,'{"role":"admin"}'::jsonb); perform pg_temp.chk('F1','Una vendedora no administra usuarios',false);
  exception when others then perform pg_temp.chk('F1','Una vendedora no administra usuarios', SQLERRM like '%FORBIDDEN%', SQLERRM); end;
  begin perform public.forma_admin_update_profile(jul,jul,'{"role":"seller"}'::jsonb); perform pg_temp.chk('F1','El admin no puede quitarse su rol',false);
  exception when others then perform pg_temp.chk('F1','El admin no puede quitarse su rol', SQLERRM like '%CANNOT_DEMOTE_SELF%', SQLERRM); end;
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',vani,'cash'));
  perform pg_temp.chk('F1','Lulú (admin) habilita caja a Vani', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',vani,'select public.forma_admin_staff_capabilities()');
  perform pg_temp.chk('F1','Vani no ve ni administra permisos', pg_temp.no(r), r::text);

  -- Apertura de caja por Vani.
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(5000)');
  shift:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('F5','Vani abre la caja con 5.000', pg_temp.si(r) and shift is not null, r::text);

  -- F2. Presupuesto y pedido.
  payload:=jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Aceptación'),'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0),
    'items',jsonb_build_array(jsonb_build_object('product_id',p1,'quantity',2,'unit_price',30000,'line_total',60000)));
  rq:=gen_random_uuid();
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,rq));
  o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('F2','Vani crea un presupuesto de 60.000 (precio oficial)', pg_temp.si(r) and (select status='presupuesto' and total=60000 and deposit_required=30000 and balance_due=60000 from public.orders where id=o1), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,rq));
  perform pg_temp.chk('F13','Reenvío del mismo pedido (sincronización): no duplica', (r->'r'->>'replayed')::boolean and (select count(*) from public.orders where customer_id in (select id from public.customers where full_name='PRUEBA E2E Cliente Aceptación'))=1, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_set(payload,'{items,0,quantity}','3'),rq));
  perform pg_temp.chk('F13','Misma clave con otro contenido: rechazado', pg_temp.no(r) and r->>'error' like '%REQUEST_ID_REUSED%', r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_set(payload,'{items,0,unit_price}','25000'),gen_random_uuid()));
  perform pg_temp.chk('F2','Precio alterado en el navegador: rechazado', pg_temp.no(r) and r->>'error' like '%PRICE_CHANGED%', r::text);

  -- F3–F4. Anticipo y saldo; F12 sin duplicados.
  rq:=gen_random_uuid();
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,20000,%L::uuid)',o1,m_cash,rq));
  perform pg_temp.chk('F3','Anticipo en efectivo de 20.000', pg_temp.si(r) and (r->'r'->>'paid_amount')::numeric=20000, r::text);
  perform pg_temp.chk('F4','Saldo 40.000', (select balance_due=40000 and paid_amount=20000 from public.orders where id=o1));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,20000,%L::uuid)',o1,m_cash,rq));
  perform pg_temp.chk('F12','Reintento del mismo cobro: un solo pago y un solo movimiento de caja',
    (select count(*) from public.payments where order_id=o1)=1 and (select count(*) from public.forma_cash_movements m join public.payments y on y.id=m.payment_id where y.order_id=o1)=1, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,50000,%L::uuid)',o1,m_cash,gen_random_uuid()));
  perform pg_temp.chk('F4','Sobrepago (50.000 con saldo 40.000): rechazado', pg_temp.no(r), r::text);
  perform pg_temp.chk('F5','El anticipo en efectivo entra al turno de Vani', exists(select 1 from public.forma_cash_movements m join public.payments y on y.id=m.payment_id where y.order_id=o1 and m.shift_id=shift));

  -- F6. Bloqueos de producción.
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','confirmado',o1));
  perform pg_temp.chk('F6','Confirmar con 20.000 de 30.000 exigidos: rechazado', pg_temp.no(r) and r->>'error' like '%PAGO_MINIMO%', r::text);
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','en_produccion',o1));
  perform pg_temp.chk('F6','Saltar directo a producción: rechazado', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,10000,%L::uuid)',o1,m_tr,gen_random_uuid()));
  perform pg_temp.chk('F3','Segundo pago por transferencia: 10.000 (anticipo completo)', pg_temp.si(r) and (select paid_amount=30000 from public.orders where id=o1), r::text);
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','confirmado',o1));
  perform pg_temp.chk('F6','Con el anticipo completo se confirma', pg_temp.si(r) and (select status='confirmado' from public.orders where id=o1), r::text);

  -- F7. Producción.
  r:=pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select (x->>'id')::uuid into job from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o1::text;
  perform pg_temp.chk('F7','Producción ve el trabajo sin importes', job is not null and not exists(select 1 from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o1::text and (x->>'paid_amount') is not null), left(r::text,300));
  r:=pg_temp.como('authenticated',prd,'select to_jsonb(count(*)) from public.orders');
  perform pg_temp.chk('F11','Producción no lee pedidos ni importes', (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job,'in_progress'));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job,'completed'));
  perform pg_temp.chk('F7','Producción completa: el pedido queda listo', pg_temp.si(r) and (select status='listo' from public.orders where id=o1), r::text);

  -- Entrega en el local con saldo pendiente: bloqueada; luego se completa el saldo.
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','entregado',o1));
  perform pg_temp.chk('F9','Entregar con saldo de 30.000: rechazado', pg_temp.no(r) and r->>'error' like '%ENTREGA_BLOQUEADA%', r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,30000,%L::uuid)',o1,m_cash,gen_random_uuid()));
  perform pg_temp.chk('F9','Se completa el saldo en efectivo', pg_temp.si(r) and (select balance_due=0 and paid_amount=60000 from public.orders where id=o1), r::text);
  r:=pg_temp.como('authenticated',vani,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x','entregado',o1));
  perform pg_temp.chk('F9','Retiro en el local: entregado', pg_temp.si(r) and (select status='entregado' from public.orders where id=o1), r::text);

  -- F8. Pedido con delivery.
  payload2:=jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Delivery','address','Calle Ficticia 123'),'order',jsonb_build_object('status','confirmado','delivery_type','delivery','paid_amount',3000),
    'payment_method_id',m_cash,'items',jsonb_build_array(jsonb_build_object('product_id',p2,'quantity',1,'unit_price',3000,'line_total',3000)));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload2,gen_random_uuid()));
  o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('F8','Pedido con delivery pagado al 100 % (3.000 en efectivo)', pg_temp.si(r) and (select status='confirmado' and balance_due=0 from public.orders where id=o2), r::text);
  r:=pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select (x->>'id')::uuid into job from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o2::text;
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job,'in_progress'));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job,'completed'));
  r:=pg_temp.como('authenticated',vani,'select public.forma_delivery_board()');
  select (x->>'id')::uuid into djob from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o2::text;
  perform pg_temp.chk('F8','El pedido listo aparece para asignar', djob is not null, left(r::text,200));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L::uuid,%L,%L::uuid,null,%L,%L,null,null)',djob,'assigned',dlv,'Calle Ficticia 123','Centro'));
  perform pg_temp.chk('F8','Vani asigna la entrega a Delivery', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',dlv2,'select public.forma_delivery_board()');
  perform pg_temp.chk('F11','Otro repartidor no ve esa entrega', pg_temp.si(r) and not exists(select 1 from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o2::text), left(r::text,200));
  r:=pg_temp.como('authenticated',dlv,format('select public.forma_delivery_update(%L::uuid,%L,%L::uuid,null,%L,%L,null,null)',djob,'in_transit',dlv2,'Calle Ficticia 123','Centro'));
  perform pg_temp.chk('F11','Delivery no puede reasignar', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',dlv,format('select public.forma_delivery_update(%L::uuid,%L,%L::uuid,null,%L,%L,null,null)',djob,'in_transit',dlv,'Calle Ficticia 123','Centro'));
  perform pg_temp.chk('F8','Delivery sale a reparto (pedido "enviado")', pg_temp.si(r) and (select status='enviado' from public.orders where id=o2), r::text);
  r:=pg_temp.como('authenticated',dlv,format('select public.forma_delivery_update(%L::uuid,%L,%L::uuid,null,%L,%L,null,%L)',djob,'delivered',dlv,'Calle Ficticia 123','Centro','Receptor Ficticio'));
  perform pg_temp.chk('F8','Delivery confirma la entrega con receptor', pg_temp.si(r) and (select status='entregado' from public.orders where id=o2), r::text);
  r:=pg_temp.como('authenticated',dlv,format('select public.forma_register_payment(%L::uuid,%L::uuid,1,%L::uuid)',o1,m_cash,gen_random_uuid()));
  perform pg_temp.chk('F11','Delivery no registra cobros', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',dlv,'select public.forma_cash_snapshot()');
  perform pg_temp.chk('F11','Delivery no accede a la caja', pg_temp.no(r), r::text);

  -- Preventista: su anticipo en efectivo no entra a la caja del local.
  insert into public.forma_representatives(user_id,referral_code,active) values(rep,'PRUEBA-AC',true) returning id into rep_id;
  r:=pg_temp.como('authenticated',rep,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_set(jsonb_set(payload2,'{order,status}','"presupuesto"'),'{order,paid_amount}','1000'),gen_random_uuid()));
  o3:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('D','La preventista registra un pedido con anticipo de 1.000 en efectivo', pg_temp.si(r) and (select representative_id=rep_id and paid_amount=1000 from public.orders where id=o3), r::text);
  perform pg_temp.chk('D','Ese efectivo NO entra al turno de caja del local', not exists(select 1 from public.forma_cash_movements m join public.payments y on y.id=m.payment_id where y.order_id=o3));
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_snapshot()');
  perform pg_temp.chk('D','La caja lo informa aparte: en poder de preventistas 1.000', (r->'r'->'representative_pending'->>'total')::numeric=1000 and (r->'r'->'unlinked'->>'count')::int=0, left(r::text,300));
  r:=pg_temp.como('authenticated',rep,'select to_jsonb(count(*)) from public.orders');
  perform pg_temp.chk('F11','La preventista solo ve su pedido', (r->>'r')::int=1, r::text);
  r:=pg_temp.como('authenticated',rep,'select to_jsonb(count(*)) from public.customers');
  perform pg_temp.chk('F11','La preventista solo ve su cliente', (r->>'r')::int=1, r::text);

  -- F5/F9. Egreso, arqueo y cierre.
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L::uuid,%L,%s,%L::uuid,%L)',shift,'expense',500,m_cash,'PRUEBA E2E insumo'));
  perform pg_temp.chk('F5','Egreso de 500 con motivo', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',s2,format('select public.forma_cash_close(%L::uuid,0,null)',shift));
  perform pg_temp.chk('F11','Otra vendedora sin permiso no cierra la caja', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L::uuid,%s,%L)',shift,57500,'Cierre de aceptación'));
  perform pg_temp.chk('F9','Cierre: esperado 57.500 (5.000 + 20.000 + 30.000 + 3.000 − 500), diferencia 0',
    pg_temp.si(r) and (r->'r'->>'expected_cash')::numeric=57500 and (r->'r'->>'difference')::numeric=0, r::text);

  -- F10. Resultados para la administración.
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_admin_reports(%L::date,%L::date)',hoy,hoy));
  perform pg_temp.chk('F10','Informe: cobrado 64.000 (incluye 10.000 por transferencia y 1.000 de la preventista)', pg_temp.si(r) and (r->'r'->'payments'->>'collected')::numeric=64000, left(r::text,300));
  perform pg_temp.chk('F10','Informe: ventas brutas 66.000 y saldo pendiente 2.000', (r->'r'->'sales'->>'gross_total')::numeric=66000 and (r->'r'->'sales'->>'balance_due')::numeric=2000, left(r::text,300));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_admin_reports(%L::date,%L::date)',hoy,hoy));
  perform pg_temp.chk('F11','Vani no consulta informes de administración', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,'select to_jsonb(count(*)) from public.forma_inventory_items where cost is not null');
  perform pg_temp.chk('F11','Vani no ve costos', pg_temp.no(r), r::text);
  perform pg_temp.chk('F12','Sin movimientos de caja duplicados', not exists(select payment_id from public.forma_cash_movements where payment_id is not null group by 1 having count(*)>1));

  -- F14. Cuentas desactivadas y cuentas nuevas sin alta administrativa.
  update public.profiles set active=false where id=vani;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  perform pg_temp.chk('F14','Vani desactivada no crea pedidos', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,1,%L::uuid)',o3,m_cash,gen_random_uuid()));
  perform pg_temp.chk('F14','Vani desactivada no cobra', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(0)');
  perform pg_temp.chk('F14','Vani desactivada no abre caja (aunque tenga el permiso)', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,'select to_jsonb(count(*)) from public.orders');
  perform pg_temp.chk('F14','Vani desactivada no lee pedidos', (r->>'r')::int=0, r::text);
  insert into auth.users(id,email) values(nuevo,'registro.publico@prueba.invalid');
  perform pg_temp.chk('G','Una cuenta nueva de Auth nace desactivada', (select not active from public.profiles where id=nuevo));
  r:=pg_temp.como('authenticated',nuevo,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  perform pg_temp.chk('G','Esa cuenta no crea pedidos ni lee datos', pg_temp.no(r) and (pg_temp.como('authenticated',nuevo,'select to_jsonb(count(*)) from public.orders')->>'r')::int=0, r::text);
  update public.profiles set role='delivery', active=true where id=nuevo;  -- equivale al UPSERT de forma-admin-users
  r:=pg_temp.como('authenticated',nuevo,'select public.forma_delivery_board()');
  perform pg_temp.chk('G','Con el alta administrativa (UPSERT activo) la cuenta funciona', pg_temp.si(r), left(r::text,120));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS CIRCUITO DE ACEPTACION'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
