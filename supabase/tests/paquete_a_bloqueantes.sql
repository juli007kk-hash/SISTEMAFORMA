-- SISTEMA FORMA | Paquete A (20261117120000): presupuestos especiales, precio base y anulaciones.
-- Base local, productos y clientes ficticios PRUEBA E2E, transacción REVERTIDA.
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
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;
-- Pedido como lo envía la pantalla.
create function pg_temp.pedido(p_uid uuid, p_items jsonb, p_estado text, p_pago numeric, p_metodo uuid) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Paquete A'),
      'order',jsonb_build_object('status',p_estado,'delivery_type','retiro','paid_amount',p_pago),'payment_method_id',p_metodo,'items',p_items),gen_random_uuid()))
$f$;
create function pg_temp.linea(p_prod uuid, p_qty numeric, p_precio numeric) returns jsonb language sql as $f$
  select case when p_precio is null then jsonb_build_object('product_id',p_prod,'quantity',p_qty,'is_quote',true)
   else jsonb_build_object('product_id',p_prod,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty) end
$f$;
create function pg_temp.cotizar(p_uid uuid, p_item uuid, p_importe numeric) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_quote_set_line_price(%L::uuid,%L::numeric,%L)',p_item,p_importe,'prueba'))
$f$;
create function pg_temp.accion(p_uid uuid, p_order uuid, p_accion text) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_quote_action(%L::uuid,%L)',p_order,p_accion))
$f$;
create function pg_temp.estado(p_uid uuid, p_order uuid, p_status text) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x',p_status,p_order))
$f$;
create function pg_temp.anular(p_uid uuid, p_order uuid, p_motivo text) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_order_cancel(%L::uuid,%L)',p_order,p_motivo))
$f$;
create function pg_temp.cobrar(p_uid uuid, p_order uuid, p_metodo uuid, p_monto numeric) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_register_payment(%L::uuid,%L::uuid,%L::numeric,%L::uuid)',p_order,p_metodo,p_monto,gen_random_uuid()))
$f$;
create function pg_temp.precio_base(p_uid uuid, p_prod uuid, p_precio numeric) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_admin_set_base_price(%L::uuid,%L::numeric)',p_prod,p_precio))
$f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  m_cash uuid; fijo uuid; cotiz uuid; convar uuid; art uuid; it uuid; r jsonb;
  o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; o6 uuid; o7 uuid; o8 uuid; li uuid; lf uuid; j record; n int; s0 numeric;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  update public.profiles set role='production',active=true where id=prd;
  select id into m_cash from public.payment_methods where code='cash';
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-PA1','PRUEBA E2E Servicio fijo','prueba-pa-fijo','fixed',1000) returning id into fijo;
  insert into public.products(master_code,name,slug,pricing_type) values('PRUEBA-PA2','PRUEBA E2E Personalizado','prueba-pa-cotiz','quote') returning id into cotiz;
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-PA3','PRUEBA E2E Con variantes','prueba-pa-var','fixed',100) returning id into convar;
  insert into public.product_variants(product_id,code,name,attributes,price) values(convar,'PRUEBA-PA3-A','Variante A','{"tamano":"A"}',2000);
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-PA4','PRUEBA E2E Artículo con stock','prueba-pa-art','fixed',500) returning id into art;

  -- ===== 1. PRESUPUESTOS ESPECIALES =====
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(fijo,2,1000),pg_temp.linea(cotiz,1,null)),'presupuesto',0,null); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('Q1','Presupuesto con una línea fija (2.000) y una «a cotizar»: total 2.000', pg_temp.si(r) and (select total=2000 from public.orders where id=o1), r::text);
  select id into li from public.order_items where order_id=o1 and product_id=cotiz;
  select id into lf from public.order_items where order_id=o1 and product_id=fijo;
  perform pg_temp.chk('Q2','Con línea pendiente no se envía', pg_temp.err(pg_temp.accion(ven,o1,'sent'),'COTIZACION_PENDIENTE'));
  perform pg_temp.chk('Q2','Con línea pendiente no se registra la aceptación', pg_temp.err(pg_temp.accion(ven,o1,'accepted'),'COTIZACION_PENDIENTE'));
  perform pg_temp.chk('Q2','Con línea pendiente no se confirma por cambio de estado', pg_temp.no(pg_temp.estado(ven,o1,'confirmado')) and (select status='presupuesto' from public.orders where id=o1));
  perform pg_temp.chk('Q3','Cotizar en $0: rechazado', pg_temp.err(pg_temp.cotizar(ven,li,0),'IMPORTE_INVALIDO'));
  perform pg_temp.chk('Q3','Cotizar en negativo: rechazado', pg_temp.err(pg_temp.cotizar(ven,li,-5),'IMPORTE_INVALIDO'));
  perform pg_temp.chk('Q3','Cotizar con 3 decimales: rechazado', pg_temp.err(pg_temp.cotizar(ven,li,10.005),'IMPORTE_INVALIDO'));
  perform pg_temp.chk('Q3','Importe nulo: rechazado', pg_temp.err(pg_temp.cotizar(ven,li,null),'IMPORTE_INVALIDO'));
  perform pg_temp.chk('Q4','Producción no cotiza', pg_temp.no(pg_temp.cotizar(prd,li,5000)));
  perform pg_temp.chk('Q4','Una línea con precio oficial no se «cotiza» a mano', pg_temp.err(pg_temp.cotizar(ven,lf,5000),'LINEA_CON_PRECIO_OFICIAL'));
  perform pg_temp.chk('Q4','La línea sigue pendiente tras los rechazos', (select is_quote and not special_price from public.order_items where id=li));
  r:=pg_temp.cotizar(ven,li,15000);
  perform pg_temp.chk('Q5','Vani cotiza la línea en 15.000', pg_temp.si(r), r::text);
  perform pg_temp.chk('Q5','Línea: ya no pendiente, cotizada a mano, 15.000, con responsable y fecha',
    (select not is_quote and special_price and line_total=15000 and unit_price=15000 and priced_by=ven and priced_at is not null from public.order_items where id=li));
  perform pg_temp.chk('Q5','Pedido: subtotal y total 17.000, anticipo 17.000 (100 %), saldo 17.000',
    (select subtotal=17000 and total=17000 and deposit_required=17000 and balance_due=17000 from public.orders where id=o1));
  perform pg_temp.chk('Q5','Historial: importe anterior vacío, nuevo 15.000, responsable Vani',
    (select count(*)=1 from public.forma_quote_line_prices where order_item_id=li and old_line_total is null and new_line_total=15000 and set_by=ven));
  perform pg_temp.chk('Q5','Evento «quote_line_priced» en el pedido', exists(select 1 from public.forma_order_events where order_id=o1 and event_type='quote_line_priced' and actor_id=ven));
  r:=pg_temp.accion(ven,o1,'sent');
  perform pg_temp.chk('Q6','Ya cotizado se envía', pg_temp.si(r) and (select quote_sent_at is not null from public.orders where id=o1), r::text);
  r:=pg_temp.cotizar(adm,li,18000);
  perform pg_temp.chk('Q6','Corregir el importe (admin, 18.000) reinicia el envío: total 20.000', pg_temp.si(r)
    and (select quote_sent_at is null and quote_valid_until is null and total=20000 from public.orders where id=o1), r::text);
  perform pg_temp.chk('Q6','El historial conserva los dos importes', (select count(*)=2 from public.forma_quote_line_prices where order_item_id=li)
    and exists(select 1 from public.forma_quote_line_prices where order_item_id=li and old_line_total=15000 and new_line_total=18000 and set_by=adm));
  begin update public.order_items set line_total=0 where id=li; set constraints all immediate;
    perform pg_temp.chk('Q7','La base impide una línea cotizada en $0 (aun con acceso directo)', false);
  exception when check_violation then perform pg_temp.chk('Q7','La base impide una línea cotizada en $0 (aun con acceso directo)', true); end;
  r:=pg_temp.cobrar(ven,o1,m_cash,20000);
  r:=pg_temp.accion(ven,o1,'confirm');
  perform pg_temp.chk('Q8','Con el anticipo cobrado se habilita para producción', pg_temp.si(r) and (select status='confirmado' from public.orders where id=o1), r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('Q8','Producción recibe el trabajo de la línea cotizada', exists(select 1 from public.forma_production_jobs where order_item_id=li));
  perform pg_temp.chk('Q9','Pedido confirmado: el importe ya no se cambia', pg_temp.err(pg_temp.cotizar(ven,li,1000),'YA_ES_PEDIDO') and (select line_total=18000 from public.order_items where id=li));
  -- Recotización de un vencido: conserva lo cotizado a mano.
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(cotiz,3,null)),'presupuesto',0,null); o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.cotizar(ven,(select id from public.order_items where order_id=o2),9000);
  update public.orders set quote_priced_at=now()-interval '10 days' where id=o2;
  r:=pg_temp.accion(ven,o2,'requote');
  perform pg_temp.chk('Q10','Recotizar un vencido conserva el importe cotizado a mano (9.000)', pg_temp.si(r)
    and (select special_price and not is_quote and line_total=9000 from public.order_items where order_id=o2) and (select total=9000 from public.orders where id=o2), r::text);
  -- Lo cobrado nunca queda por encima del total.
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(cotiz,1,null),pg_temp.linea(fijo,1,1000)),'presupuesto',0,null); o3:=(r->'r'->>'id')::uuid;
  perform pg_temp.cotizar(ven,(select id from public.order_items where order_id=o3 and product_id=cotiz),10000);
  r:=pg_temp.cobrar(ven,o3,m_cash,11000);
  r:=pg_temp.cotizar(ven,(select id from public.order_items where order_id=o3 and product_id=cotiz),5000);
  perform pg_temp.chk('Q11','Bajar el importe por debajo de lo cobrado: rechazado (total sigue 11.000)', pg_temp.err(r,'COBRADO_SUPERA_TOTAL') and (select total=11000 from public.orders where id=o3), r::text);
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(cotiz,1,null)),'presupuesto',0,null); o4:=(r->'r'->>'id')::uuid;
  r:=pg_temp.cotizar(ven,(select id from public.order_items where order_id=o4),80000);
  perform pg_temp.chk('Q12','Más de $50.000: anticipo del 50 % (40.000), política sin cambios', pg_temp.si(r) and (select deposit_required=40000 from public.orders where id=o4), r::text);
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(cotiz,1,null)),'confirmado',0,null);
  perform pg_temp.chk('Q13','Un pedido con línea a cotizar no se crea confirmado', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',ven,'with x as (insert into public.forma_quote_line_prices(order_id,order_item_id,new_line_total,set_by) values(gen_random_uuid(),gen_random_uuid(),1,gen_random_uuid()) returning 1) select to_jsonb(count(*)) from x');
  perform pg_temp.chk('Q13','Nadie escribe el historial de cotizaciones directamente', pg_temp.no(r), r::text);

  -- ===== 2. PRECIO BASE =====
  perform pg_temp.chk('B1','Ventas no cambia precios base', pg_temp.no(pg_temp.precio_base(ven,fijo,1200)) and (select base_price=1000 from public.products where id=fijo));
  perform pg_temp.chk('B2','Precio $0: rechazado', pg_temp.err(pg_temp.precio_base(adm,fijo,0),'PRECIO_INVALIDO'));
  perform pg_temp.chk('B2','Producto «a cotizar»: rechazado', pg_temp.err(pg_temp.precio_base(adm,cotiz,500),'PRODUCTO_NO_ES_PRECIO_FIJO'));
  perform pg_temp.chk('B2','Producto con variantes: rechazado (se edita cada variante)', pg_temp.err(pg_temp.precio_base(adm,convar,500),'PRODUCTO_CON_VARIANTES'));
  r:=pg_temp.precio_base(adm,fijo,1200);
  perform pg_temp.chk('B3','Admin cambia el precio base 1.000 → 1.200', pg_temp.si(r) and (select base_price=1200 from public.products where id=fijo), r::text);
  perform pg_temp.chk('B3','Historial: anterior 1.000, nuevo 1.200, fecha y responsable',
    exists(select 1 from public.forma_price_history where product_id=fijo and variant_id is null and old_price=1000 and new_price=1200 and changed_by=adm and changed_at is not null));
  perform pg_temp.chk('B4','El pedido confirmado conserva su precio (línea 2.000, total 20.000)',
    (select unit_price=1000 and line_total=2000 from public.order_items where id=lf) and (select total=20000 from public.orders where id=o1));
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(fijo,1,1000)),'presupuesto',0,null);
  perform pg_temp.chk('B5','Un pedido nuevo con el precio viejo: rechazado (PRICE_CHANGED)', pg_temp.err(r,'PRICE_CHANGED'), r::text);
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(fijo,1,1200)),'presupuesto',0,null);
  perform pg_temp.chk('B5','Con el precio nuevo: aceptado', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('with x as (update public.products set base_price=1 where id=%L returning 1) select to_jsonb(count(*)) from x',fijo));
  perform pg_temp.chk('B6','Ni administración cambia el precio por acceso directo a la tabla', (select base_price=1200 from public.products where id=fijo), r::text);
  r:=pg_temp.precio_base(adm,fijo,1200);
  perform pg_temp.chk('B6','Guardar el mismo precio no agrega historial', pg_temp.si(r) and (r->'r'->>'unchanged')::boolean
    and (select count(*)=1 from public.forma_price_history where product_id=fijo), r::text);

  -- ===== 3. ANULACIONES =====
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(fijo,1,1200)),'presupuesto',0,null); o5:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('C1','Cancelar por cambio de estado directo (sin motivo): rechazado', pg_temp.err(pg_temp.estado(ven,o5,'cancelado'),'ANULAR_CON_MOTIVO'));
  perform pg_temp.chk('C1','Sin motivo suficiente: rechazado', pg_temp.err(pg_temp.anular(ven,o5,'no'),'MOTIVO_REQUERIDO'));
  r:=pg_temp.anular(ven,o5,'Cliente desistió por WhatsApp');
  perform pg_temp.chk('C2','Vani anula un presupuesto sin cobros, con motivo', pg_temp.si(r) and (select status='cancelado' from public.orders where id=o5), r::text);
  perform pg_temp.chk('C2','Queda el registro: motivo, estado anterior, quién, sin cobros',
    exists(select 1 from public.forma_order_cancellations where order_id=o5 and reason='Cliente desistió por WhatsApp' and previous_status='presupuesto' and cancelled_by=ven and refund_status='sin_cobros' and paid_amount=0));
  perform pg_temp.chk('C2','Evento «order_cancelled» con el motivo', exists(select 1 from public.forma_order_events where order_id=o5 and event_type='order_cancelled' and new_value->>'reason'='Cliente desistió por WhatsApp'));
  r:=pg_temp.anular(ven,o5,'Cliente desistió por WhatsApp');
  perform pg_temp.chk('C3','Repetir la anulación no duplica el registro', pg_temp.si(r) and (r->'r'->>'already')::boolean and (select count(*)=1 from public.forma_order_cancellations where order_id=o5), r::text);
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(fijo,1,1200)),'presupuesto',0,null); o6:=(r->'r'->>'id')::uuid;
  perform pg_temp.cobrar(ven,o6,m_cash,500);
  perform pg_temp.chk('C4','Vani no anula un presupuesto con cobros', pg_temp.err(pg_temp.anular(ven,o6,'Cliente desistió'),'ANULACION_REQUIERE_ADMIN') and (select status='presupuesto' from public.orders where id=o6));
  -- Venta confirmada de un artículo con stock.
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_create(''PRUEBA-INV-PA'',''PRUEBA E2E Artículo (inventario)'',''unidades'',0,null,10)');
  it:=(r->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,''stock'')',art));
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',art,it));
  r:=pg_temp.pedido(ven,jsonb_build_array(pg_temp.linea(art,3,500)),'confirmado',1500,m_cash); o7:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('C5','Venta cobrada de 3 artículos: stock 10 → 7', pg_temp.si(r) and pg_temp.stock(it)=7, r::text);
  perform pg_temp.chk('C5','Vani no anula una venta cobrada (función)', pg_temp.err(pg_temp.anular(ven,o7,'Error de carga'),'ANULACION_REQUIERE_ADMIN'));
  perform pg_temp.chk('C5','Vani no la anula por cambio de estado directo', pg_temp.no(pg_temp.estado(ven,o7,'cancelado')));
  perform pg_temp.chk('C5','Administración tampoco cancela sin motivo por cambio directo', pg_temp.err(pg_temp.estado(adm,o7,'cancelado'),'ANULAR_CON_MOTIVO'));
  perform pg_temp.chk('C5','Producción no anula', pg_temp.no(pg_temp.anular(prd,o7,'Motivo cualquiera')));
  perform pg_temp.chk('C5','El pedido sigue confirmado y el stock en 7', (select status in ('confirmado','listo') from public.orders where id=o7) and pg_temp.stock(it)=7);
  n:=(select count(*) from public.forma_cash_movements);
  r:=pg_temp.anular(adm,o7,'Cliente se arrepintió en el mostrador');
  perform pg_temp.chk('C6','Administración anula la venta cobrada con motivo', pg_temp.si(r) and (select status='cancelado' from public.orders where id=o7), r::text);
  perform pg_temp.chk('C6','Reversión de stock separada: 7 → 10 con «anulación de venta»', pg_temp.stock(it)=10
    and exists(select 1 from public.forma_stock_movements where item_id=it and reason='anulacion_venta' and quantity_delta=3 and order_id=o7));
  perform pg_temp.chk('C6','Reintegro de dinero NO automático: queda «reintegro pendiente» por 1.500',
    exists(select 1 from public.forma_order_cancellations where order_id=o7 and refund_status='reintegro_pendiente' and paid_amount=1500 and cancelled_by=adm and previous_status in ('confirmado','listo')));
  perform pg_temp.chk('C6','Los cobros se conservan (historial) y no se creó ningún movimiento de caja',
    (select count(*)=1 and sum(amount)=1500 from public.payments where order_id=o7) and (select count(*) from public.forma_cash_movements)=n
    and not exists(select 1 from public.forma_cash_movements where kind='refund'));
  perform pg_temp.chk('C6','Un pedido anulado no recibe cobros', pg_temp.no(pg_temp.cobrar(adm,o7,m_cash,100)));
  perform pg_temp.chk('C6','Historial de estados conservado', exists(select 1 from public.forma_order_events where order_id=o7 and event_type='status_changed' and new_value->>'status'='cancelado'));
  -- En producción y entregado.
  for j in select pj.id from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=o1 loop
    perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,''in_progress'')',j.id)); end loop;
  perform pg_temp.chk('C7','Vani no anula un pedido en producción', (select status='en_produccion' from public.orders where id=o1)
    and pg_temp.err(pg_temp.anular(ven,o1,'Cliente pidió cancelar'),'ANULACION_REQUIERE_ADMIN'));
  for j in select pj.id from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=o1 loop
    perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,''completed'')',j.id)); end loop;
  r:=pg_temp.estado(ven,o1,'entregado');
  perform pg_temp.chk('C8','Un pedido entregado no se anula (ni administración)', pg_temp.si(r) and pg_temp.err(pg_temp.anular(adm,o1,'Motivo de prueba'),'PEDIDO_ENTREGADO'), r::text);
  r:=pg_temp.como('authenticated',ven,format('with x as (insert into public.forma_order_cancellations(order_id,previous_status,reason,paid_amount,refund_status,cancelled_by) values(%L,''x'',''motivo falso'',0,''sin_cobros'',%L) returning 1) select to_jsonb(count(*)) from x',o6,ven));
  perform pg_temp.chk('C9','Nadie escribe anulaciones directamente', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',ven,format('select to_jsonb(count(*)) from public.forma_order_cancellations where order_id=%L',o7));
  perform pg_temp.chk('C9','Ventas consulta el registro de anulaciones', pg_temp.si(r) and (r->>'r')::int=1, r::text);
  r:=pg_temp.como('authenticated',prd,'select to_jsonb(count(*)) from public.forma_order_cancellations');
  perform pg_temp.chk('C9','Producción no ve anulaciones (importes)', pg_temp.no(r) or (r->>'r')::int=0, r::text);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS PAQUETE A'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
