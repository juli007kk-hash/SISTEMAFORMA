-- SISTEMA FORMA | Política comercial (20261117130000) y caja individual (20261118120000).
-- Base local, personas y productos ficticios PRUEBA E2E, transacción REVERTIDA.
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
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300));
$f$;
create function pg_temp.no(r jsonb) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like p||'%' $f$;
create function pg_temp.esperado(p_shift uuid) returns numeric language sql as $f$ select public.forma_cash_expected(p_shift) $f$;
create function pg_temp.turno(p_uid uuid) returns uuid language sql as $f$ select id from public.forma_cash_shifts where opened_by=p_uid and closed_at is null $f$;
create function pg_temp.pedido(p_uid uuid, p_order jsonb, p_items jsonb, p_extra jsonb default '{}'::jsonb, p_rq uuid default gen_random_uuid()) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Caja'),'order',p_order,'items',p_items)||p_extra,p_rq))
$f$;
create function pg_temp.linea(p_prod uuid, p_qty numeric, p_precio numeric) returns jsonb language sql as $f$
  select case when p_precio is null then jsonb_build_object('product_id',p_prod,'quantity',p_qty,'is_quote',true)
   else jsonb_build_object('product_id',p_prod,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty) end
$f$;
create function pg_temp.cobrar(p_uid uuid, p_order uuid, p_metodo uuid, p_monto numeric) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_register_payment(%L::uuid,%L::uuid,%L::numeric,%L::uuid)',p_order,p_metodo,p_monto,gen_random_uuid()))
$f$;

do $t$
declare jul uuid:=gen_random_uuid(); lulu uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); otra uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  m_cash uuid; m_tr uuid; m_qr uuid; prod uuid; cotiz uuid; r jsonb; rq uuid; sv uuid; sl uuid; sv_old uuid; o1 uuid; o2 uuid; o3 uuid; o4 uuid; t1 uuid; t2 uuid; n int; e0 numeric;
begin
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(lulu,'lulu@prueba.invalid'),(vani,'vani@prueba.invalid'),(otra,'otra@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='Julián' where id=jul;
  update public.profiles set role='admin',active=true,display_name='Lulú' where id=lulu;
  update public.profiles set role='seller',active=true,display_name='Vani' where id=vani;
  update public.profiles set role='seller',active=true,display_name='Otra vendedora' where id=otra;
  update public.profiles set role='production',active=true where id=prd;
  select id into m_cash from public.payment_methods where code='cash';
  select id into m_tr from public.payment_methods where code='transfer';
  select id into m_qr from public.payment_methods where code='qr';
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-CJ1','PRUEBA E2E Servicio caja','prueba-cj-fijo','fixed',1000) returning id into prod;
  insert into public.products(master_code,name,slug,pricing_type) values('PRUEBA-CJ2','PRUEBA E2E Personalizado caja','prueba-cj-cotiz','quote') returning id into cotiz;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));

  -- ===== A2. Política comercial centralizada y recargo por cuotas =====
  r:=pg_temp.como('authenticated',vani,'select to_jsonb(public.forma_policy_deposit(60000))');
  perform pg_temp.chk('A2','Anticipo por la política: 60.000 → 30.000; 50.000 → 25.000 (desde el límite inclusive); 49.999 → 49.999', (r->>'r')::numeric=30000 and public.forma_policy_deposit(50000)=25000 and public.forma_policy_deposit(49999)=49999, r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0,'installments',true,'surcharge_amount',0),
    jsonb_build_array(pg_temp.linea(cotiz,1,null))); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('A2','Presupuesto solo con línea a cotizar y «cuotas»: se guarda el indicador (recargo hoy $0)', pg_temp.si(r)
    and (select installments and surcharge_amount=0 and total=0 from public.orders where id=o1), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quote_set_line_price(%L::uuid,10000,null)',(select id from public.order_items where order_id=o1)));
  perform pg_temp.chk('A2','Al cotizar 10.000 se aplica el 12 %: recargo 1.200, total 11.200, anticipo 11.200', pg_temp.si(r)
    and (select surcharge_amount=1200 and total=11200 and deposit_required=11200 and balance_due=11200 from public.orders where id=o1), r::text);
  update public.orders set quote_priced_at=now()-interval '10 days' where id=o1;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L::uuid,''requote'')',o1));
  perform pg_temp.chk('A2','Recotizar conserva el importe especial y el recargo (11.200)', pg_temp.si(r) and (select total=11200 and surcharge_amount=1200 from public.orders where id=o1), r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0,'installments',true,'surcharge_amount',0),
    jsonb_build_array(pg_temp.linea(prod,1,1000)));
  perform pg_temp.chk('A2','«Cuotas» con recargo informado mal: rechazado', pg_temp.err(r,'INVALID_SURCHARGE'), r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0,'installments',true,'surcharge_amount',120),
    jsonb_build_array(pg_temp.linea(prod,1,1000)));
  perform pg_temp.chk('A2','«Cuotas» con el 12 % correcto: aceptado (total 1.120)', pg_temp.si(r) and (select total=1120 and installments from public.orders where id=(r->'r'->>'id')::uuid), r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0,'surcharge_amount',120),
    jsonb_build_array(pg_temp.linea(prod,1,1000)));
  perform pg_temp.chk('A2','Pantalla anterior (sin indicador) sigue funcionando y marca cuotas', pg_temp.si(r) and (select installments from public.orders where id=(r->'r'->>'id')::uuid), r::text);
  update public.app_settings set value='10000'::jsonb where key='production_full_payment_limit';
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0),jsonb_build_array(pg_temp.linea(prod,20,1000))); o4:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('A2','Un solo parámetro gobierna el anticipo (límite 10.000 → pedido de 20.000 exige 10.000)', pg_temp.si(r) and (select deposit_required=10000 from public.orders where id=o4), r::text);
  update public.app_settings set value='50000'::jsonb where key='production_full_payment_limit';

  -- ===== B1. Apertura: varios turnos a la vez, uno por persona =====
  r:=pg_temp.como('authenticated',otra,'select public.forma_cash_open(0)');
  perform pg_temp.chk('B1','Una vendedora sin permiso de caja no abre caja', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(2000)'); sv:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B1','Vani abre su caja con 2.000', pg_temp.si(r) and sv is not null, r::text);
  r:=pg_temp.como('authenticated',lulu,'select public.forma_cash_open(5000)'); sl:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B1','Lulú abre la suya al mismo tiempo (5.000)', pg_temp.si(r) and sl is not null and sl<>sv, r::text);
  perform pg_temp.chk('B1','Vani no abre una segunda caja', pg_temp.err(pg_temp.como('authenticated',vani,'select public.forma_cash_open(0)'),'Ya tenés tu caja abierta'));
  perform pg_temp.chk('B1','Producción no abre caja', pg_temp.no(pg_temp.como('authenticated',prd,'select public.forma_cash_open(0)')));

  -- ===== B2. Cada cobro entra al turno de quien cobra =====
  r:=pg_temp.pedido(vani,jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',0),jsonb_build_array(pg_temp.linea(prod,10,1000))); o1:=(r->'r'->>'id')::uuid;
  r:=pg_temp.cobrar(vani,o1,m_cash,3000);
  perform pg_temp.chk('B2','Cobro en efectivo de Vani (3.000): entra en su turno', pg_temp.si(r) and (select shift_id=sv from public.payments where id=(r->'r'->>'payment_id')::uuid) and pg_temp.esperado(sv)=5000, r::text);
  r:=pg_temp.cobrar(lulu,o1,m_cash,2000);
  perform pg_temp.chk('B2','Cobro intercalado de Lulú (2.000) en el mismo pedido: entra en el turno de Lulú', pg_temp.si(r) and pg_temp.esperado(sl)=7000 and pg_temp.esperado(sv)=5000, r::text);
  r:=pg_temp.cobrar(vani,o1,m_tr,1500);
  perform pg_temp.chk('B2','Transferencia de 1.500: queda en el turno de Vani pero NO suma efectivo', pg_temp.si(r) and pg_temp.esperado(sv)=5000
    and exists(select 1 from public.forma_cash_movements where shift_id=sv and kind='payment' and amount=1500 and payment_method_id=m_tr), r::text);
  r:=pg_temp.cobrar(vani,o1,m_qr,500);
  perform pg_temp.chk('B2','QR de 500: tampoco suma efectivo', pg_temp.si(r) and pg_temp.esperado(sv)=5000, r::text);
  r:=pg_temp.cobrar(otra,o1,m_cash,100);
  perform pg_temp.chk('B2','Vendedora sin caja abierta no cobra (no queda efectivo sin turno)', pg_temp.err(r,'CAJA_NO_ABIERTA'), r::text);
  perform pg_temp.chk('B2','Saldo del pedido: 10.000 − 7.000 = 3.000', (select paid_amount=7000 and balance_due=3000 from public.orders where id=o1));

  -- ===== B3. Cobro combinado =====
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',4000),jsonb_build_array(pg_temp.linea(prod,4,1000)),
    jsonb_build_object('payments',jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',2500),jsonb_build_object('payment_method_id',m_tr,'amount',1500))));
  o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B3','Venta con cobro combinado 2.500 efectivo + 1.500 transferencia', pg_temp.si(r)
    and (select count(*)=2 and sum(amount)=4000 from public.payments where order_id=o2 and shift_id=sv), r::text);
  perform pg_temp.chk('B3','Solo los 2.500 en efectivo suman al esperado de Vani (7.500)', pg_temp.esperado(sv)=7500);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',4000),jsonb_build_array(pg_temp.linea(prod,4,1000)),
    jsonb_build_object('payments',jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',2000),jsonb_build_object('payment_method_id',m_tr,'amount',1500))));
  perform pg_temp.chk('B3','Partes que no suman lo pagado: rechazado', pg_temp.err(r,'INVALID_PAYMENT'), r::text);
  rq:=gen_random_uuid();
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payments(%L::uuid,%L::jsonb,%L::uuid)',o1,
    jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',1000),jsonb_build_object('payment_method_id',m_qr,'amount',2000)),rq));
  perform pg_temp.chk('B3','Saldo cobrado combinado (1.000 efectivo + 2.000 QR): saldo 0', pg_temp.si(r) and (select balance_due=0 and paid_amount=10000 from public.orders where id=o1), r::text);
  n:=(select count(*) from public.payments where order_id=o1);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payments(%L::uuid,%L::jsonb,%L::uuid)',o1,
    jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',1000),jsonb_build_object('payment_method_id',m_qr,'amount',2000)),rq));
  perform pg_temp.chk('B3','Reintento del mismo cobro combinado: no duplica pagos ni movimientos', pg_temp.si(r) and (r->'r'->>'replayed')::boolean
    and (select count(*) from public.payments where order_id=o1)=n and pg_temp.esperado(sv)=8500, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payments(%L::uuid,%L::jsonb,%L::uuid)',o1,
    jsonb_build_array(jsonb_build_object('payment_method_id',m_cash,'amount',1)),gen_random_uuid()));
  perform pg_temp.chk('B3','Cobrar por encima del saldo: rechazado', pg_temp.no(r), r::text);

  -- ===== B4. Operación sin conexión =====
  rq:=gen_random_uuid();
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',1000),jsonb_build_array(pg_temp.linea(prod,1,1000)),
    jsonb_build_object('payment_method_id',m_cash,'cash_shift_id',sv),rq);
  perform pg_temp.chk('B4','Venta con el turno capturado (abierto): entra en ese turno', pg_temp.si(r) and (select shift_id=sv from public.payments where order_id=(r->'r'->>'id')::uuid), r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',1000),jsonb_build_array(pg_temp.linea(prod,1,1000)),
    jsonb_build_object('payment_method_id',m_cash,'cash_shift_id',sl));
  perform pg_temp.chk('B4','Turno capturado de otra persona: rechazado', pg_temp.err(r,'CAJA_INVALIDA'), r::text);

  -- ===== B5. Movimientos autorizados =====
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L::uuid,''expense'',300,%L::uuid,''GASTO | Limpieza | prueba'')',sv,m_cash));
  perform pg_temp.chk('B5','Vani registra un egreso en su caja (−300)', pg_temp.si(r) and pg_temp.esperado(sv)=9200, r::text);
  perform pg_temp.chk('B5','Vani no registra egresos en la caja de Lulú', pg_temp.err(pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L::uuid,''expense'',10,%L::uuid,''GASTO prueba'')',sl,m_cash)),'CAJA_AJENA'));
  perform pg_temp.chk('B5','Vani no hace retiros personales', pg_temp.err(pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L::uuid,''withdrawal'',100,%L::uuid,''RETIRO PERSONAL'')',sv,m_cash)),'SOLO_ADMINISTRACION'));
  perform pg_temp.chk('B5','Vani no registra ajustes', pg_temp.err(pg_temp.como('authenticated',vani,format('select public.forma_cash_manual(%L::uuid,''adjustment'',100,%L::uuid,''ajuste'')',sv,m_cash)),'SOLO_ADMINISTRACION'));
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_manual(%L::uuid,''withdrawal'',200,%L::uuid,''RETIRO PERSONAL | Julián'')',sv,m_cash));
  perform pg_temp.chk('B5','Julián autoriza y registra un retiro personal de la caja de Vani (−200)', pg_temp.si(r) and pg_temp.esperado(sv)=9000
    and exists(select 1 from public.forma_cash_movements where shift_id=sv and kind='withdrawal' and amount=-200 and created_by=jul), r::text);
  begin update public.forma_cash_movements set amount=1 where shift_id=sv and kind='withdrawal';
    perform pg_temp.chk('B5','Los movimientos no se editan', false);
  exception when others then perform pg_temp.chk('B5','Los movimientos no se editan (ni con acceso directo)', SQLERRM like 'MOVIMIENTO_INMUTABLE%', SQLERRM); end;
  begin delete from public.forma_cash_movements where shift_id=sv;
    perform pg_temp.chk('B5','Los movimientos no se borran', false);
  exception when others then perform pg_temp.chk('B5','Los movimientos no se borran (ni con acceso directo)', SQLERRM like 'MOVIMIENTO_INMUTABLE%', SQLERRM); end;

  -- ===== B6. Traspasos =====
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_create(%L::uuid,50000,null)',sl));
  perform pg_temp.chk('B6','Traspasar más que el efectivo esperado: rechazado', pg_temp.err(r,'TRASPASO_EXCEDE_EFECTIVO'), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_create(%L::uuid,4000,''Cambio de turno'')',sl)); t1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B6','Vani envía 4.000 a Lulú: queda pendiente y no cambia ningún esperado', pg_temp.si(r) and pg_temp.esperado(sv)=9000 and pg_temp.esperado(sl)=7000, r::text);
  perform pg_temp.chk('B6','Quien envía no confirma su propio traspaso', pg_temp.no(pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_resolve(%L::uuid,''aceptar'')',t1))));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L::uuid,9000,null)',sv));
  perform pg_temp.chk('B6','No se cierra con un traspaso pendiente', pg_temp.err(r,'TRASPASO_PENDIENTE'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_transfer_resolve(%L::uuid,''aceptar'')',t1));
  perform pg_temp.chk('B6','Lulú confirma: Vani 9.000 → 5.000, Lulú 7.000 → 11.000', pg_temp.si(r) and pg_temp.esperado(sv)=5000 and pg_temp.esperado(sl)=11000, r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_transfer_resolve(%L::uuid,''aceptar'')',t1));
  perform pg_temp.chk('B6','Confirmar dos veces no duplica', pg_temp.si(r) and (r->'r'->>'already')::boolean and (select count(*)=2 from public.forma_cash_movements where transfer_id=t1), r::text);
  perform pg_temp.chk('B6','Un traspaso no se cuenta como ingreso (no hay cobros nuevos)', not exists(select 1 from public.forma_cash_movements where transfer_id=t1 and payment_id is not null));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_create(%L::uuid,1000,null)',sl)); t2:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_transfer_resolve(%L::uuid,''rechazar'')',t2));
  perform pg_temp.chk('B6','Traspaso rechazado: sin movimientos', pg_temp.si(r) and not exists(select 1 from public.forma_cash_movements where transfer_id=t2) and pg_temp.esperado(sv)=5000, r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_create(%L::uuid,1000,null)',sl)); t2:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_transfer_resolve(%L::uuid,''anular'')',t2));
  perform pg_temp.chk('B6','Quien lo envió lo anula antes de la confirmación', pg_temp.si(r) and (r->'r'->>'status')='anulado', r::text);

  -- ===== B7. Cierre con diferencia y revisión =====
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L::uuid,4800,null)',sv));
  perform pg_temp.chk('B7','Cerrar con diferencia (−200) sin motivo: rechazado', pg_temp.err(r,'DIFERENCIA_SIN_MOTIVO'), r::text);
  perform pg_temp.chk('B7','Otra persona sin permiso no cierra la caja de Vani', pg_temp.no(pg_temp.como('authenticated',otra,format('select public.forma_cash_close(%L::uuid,4800,''x'')',sv))));
  sv_old:=sv;
  r:=pg_temp.como('authenticated',vani,format('select public.forma_cash_close(%L::uuid,4800,''Faltan 200: vuelto mal dado'')',sv));
  perform pg_temp.chk('B7','Con motivo se cierra: diferencia −200, pendiente de revisión', pg_temp.si(r) and (r->'r'->>'difference')::numeric=-200 and r->'r'->>'difference_status'='pendiente_revision', r::text);
  perform pg_temp.chk('B7','Vani no revisa cierres', pg_temp.no(pg_temp.como('authenticated',vani,format('select public.forma_cash_review(%L::uuid,''ok'')',sv))));
  r:=pg_temp.como('authenticated',lulu,'select public.forma_cash_admin_board()');
  perform pg_temp.chk('B7','El tablero de administración muestra el cierre a revisar', pg_temp.si(r) and jsonb_array_length(r->'r'->'to_review')=1, left(r::text,200));
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_review(%L::uuid,''Revisado con Vani; se descuenta del vuelto'')',sv));
  perform pg_temp.chk('B7','Lulú revisa el cierre: queda registrado quién y cuándo', pg_temp.si(r) and (select difference_status='revisada' and reviewed_by=lulu from public.forma_cash_shifts where id=sv), r::text);
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',1000),jsonb_build_array(pg_temp.linea(prod,1,1000)),
    jsonb_build_object('payment_method_id',m_cash,'cash_shift_id',sv_old));
  perform pg_temp.chk('B4','Venta sin conexión sincronizada después del cierre: rechazada, no se imputa a otro turno', pg_temp.err(r,'CAJA_CERRADA')
    and not exists(select 1 from public.orders o where o.created_at=now() and o.total=1000 and o.paid_amount=1000 and exists(select 1 from public.payments p where p.order_id=o.id and p.shift_id is null)), r::text);
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(0)'); sv:=(r->'r'->>'id')::uuid;
  r:=pg_temp.pedido(vani,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',1000),jsonb_build_array(pg_temp.linea(prod,1,1000)),
    jsonb_build_object('payment_method_id',m_cash,'cash_shift_id',sv_old));
  perform pg_temp.chk('B4','Aunque Vani ya abrió otro turno, lo del turno cerrado sigue rechazado', pg_temp.err(r,'CAJA_CERRADA'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L::uuid,0,null)',sv));
  perform pg_temp.chk('B7','Administración no cierra una caja ajena sin motivo', pg_temp.err(r,'MOTIVO_REQUERIDO'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L::uuid,0,''Vani se retiró sin cerrar'')',sv));
  perform pg_temp.chk('B7','Con motivo, administración cierra la caja olvidada (queda como cierre forzado)', pg_temp.si(r) and (select forced_reason is not null and closed_by=lulu from public.forma_cash_shifts where id=sv), r::text);

  -- ===== B8. Reintegro de una anulación =====
  r:=pg_temp.pedido(lulu,jsonb_build_object('status','confirmado','delivery_type','retiro','paid_amount',3000),jsonb_build_array(pg_temp.linea(prod,3,1000)),jsonb_build_object('payment_method_id',m_cash));
  o3:=(r->'r'->>'id')::uuid; e0:=pg_temp.esperado(sl);
  perform pg_temp.como('authenticated',lulu,format('select public.forma_order_cancel(%L::uuid,''Cliente se arrepintió'')',o3));
  perform pg_temp.chk('B8','Anulada la venta cobrada: reintegro pendiente y efectivo sin cambios', (select refund_status='reintegro_pendiente' from public.forma_order_cancellations where order_id=o3) and pg_temp.esperado(sl)=e0);
  perform pg_temp.chk('B8','Vani no registra reintegros', pg_temp.no(pg_temp.como('authenticated',vani,format('select public.forma_cash_refund(%L::uuid,1000,%L::uuid,''Reintegro prueba'')',o3,m_cash))));
  perform pg_temp.chk('B8','No se reintegra más de lo cobrado', pg_temp.err(pg_temp.como('authenticated',lulu,format('select public.forma_cash_refund(%L::uuid,5000,%L::uuid,''Reintegro prueba'')',o3,m_cash)),'REINTEGRO_EXCEDIDO'));
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_refund(%L::uuid,1000,%L::uuid,''Reintegro parcial en efectivo'')',o3,m_cash));
  perform pg_temp.chk('B8','Reintegro parcial de 1.000: sale de la caja de Lulú y queda parcial', pg_temp.si(r) and pg_temp.esperado(sl)=e0-1000
    and (select refund_status='reintegro_parcial' and refunded_amount=1000 from public.forma_order_cancellations where order_id=o3), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_refund(%L::uuid,2000,%L::uuid,''Resto por transferencia'')',o3,m_tr));
  perform pg_temp.chk('B8','El resto por transferencia: reintegrado, sin tocar el efectivo', pg_temp.si(r) and pg_temp.esperado(sl)=e0-1000
    and (select refund_status='reintegrado' from public.forma_order_cancellations where order_id=o3), r::text);
  perform pg_temp.chk('B8','Los cobros originales se conservan y queda el evento de reintegro', (select count(*)=1 and sum(amount)=3000 from public.payments where order_id=o3)
    and (select count(*)=2 from public.forma_order_events where order_id=o3 and event_type='refund_registered'));
  perform pg_temp.chk('B8','Un pedido no anulado no admite reintegro', pg_temp.err(pg_temp.como('authenticated',lulu,format('select public.forma_cash_refund(%L::uuid,1,%L::uuid,''Reintegro prueba'')',o2,m_cash)),'REINTEGRO_SIN_ANULACION'));

  -- ===== B9. Consultas e informes =====
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_cash_close(%L::uuid,%s,null)',sl,pg_temp.esperado(sl)));
  perform pg_temp.chk('B9','Lulú cierra sin diferencia', pg_temp.si(r) and r->'r'->>'difference_status'='sin_diferencia', r::text);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_cash_report(%L::date,%L::date)',current_date,current_date));
  perform pg_temp.chk('B9','Informe por turno: 3 turnos (Vani ×2, Lulú)', pg_temp.si(r) and jsonb_array_length(r->'r'->'shifts')=3, left(r::text,250));
  perform pg_temp.chk('B9','Informe por empleado: Vani con efectivo cobrado 7.500 y transferencias/QR aparte',
    exists(select 1 from jsonb_array_elements(r->'r'->'employees') e where (e->>'user_id')::uuid=vani and (e->>'cash_payments')::numeric=7500 and (e->>'other_payments')::numeric=5500), left(r::text,400));
  perform pg_temp.chk('B9','Vani no consulta el informe de cajas', pg_temp.no(pg_temp.como('authenticated',vani,format('select public.forma_cash_report(%L::date,%L::date)',current_date,current_date))));
  perform pg_temp.chk('B9','Producción no ve cajas', pg_temp.no(pg_temp.como('authenticated',prd,'select public.forma_cash_my_shift()')));
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_my_shift()');
  perform pg_temp.chk('B9','Mi caja de Vani: sin turno abierto e historial con sus 2 cierres', pg_temp.si(r) and r->'r'->'shift'='null'::jsonb and jsonb_array_length(r->'r'->'history')=2, left(r::text,200));
  perform pg_temp.chk('B9','Ningún pago del local quedó sin turno', not exists(select 1 from public.payments p where p.shift_id is null and p.created_by in (jul,lulu,vani,otra)));
  perform pg_temp.chk('B9','Ningún cobro con dos movimientos', not exists(select payment_id from public.forma_cash_movements where payment_id is not null group by 1 having count(*)>1));
  r:=pg_temp.como('authenticated',vani,'with x as (insert into public.forma_cash_transfers(from_shift_id,to_shift_id,amount,created_by) values(gen_random_uuid(),gen_random_uuid(),1,gen_random_uuid()) returning 1) select to_jsonb(count(*)) from x');
  perform pg_temp.chk('B9','Nadie escribe traspasos directamente', pg_temp.no(r), r::text);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS POLITICA COMERCIAL Y CAJA INDIVIDUAL'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
