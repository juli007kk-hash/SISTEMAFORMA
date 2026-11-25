-- SISTEMA FORMA | Auditoría integral preoperativa V1.0: casos sin cobertura previa. Base local, datos ficticios PRUEBA, transacción REVERTIDA.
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
create function pg_temp.crear(p_uid uuid, p jsonb) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',p,gen_random_uuid())) $f$;
create function pg_temp.terminar(p_prd uuid, p_order uuid) returns void language plpgsql as $f$
declare j uuid;
begin
  perform pg_temp.como('authenticated',p_prd,'select public.forma_production_board()');
  for j in select pj.id from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=p_order loop
    perform pg_temp.como('authenticated',p_prd,format('select public.forma_production_update(%L,''completed'')',j));
  end loop;
end $f$;
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;

do $t$
declare jul uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  imp constant uuid:='99514f04-18ec-47bf-ad7b-93bde1cd8ca3'; v_simple constant uuid:='775c430e-dd11-4b78-87c7-fd0fc1cf1109'; v_doble constant uuid:='dd3eac0f-f4bd-4fb0-bf62-98a8d7b0946a';
  serv uuid; nokind uuid; m_cash uuid; m_tr uuid; hoja uuid; sv uuid; sj uuid; r jsonb; q jsonb; o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; job uuid; snap jsonb; n int; c0 numeric;
begin
  insert into auth.users(id,email) values(jul,'julian@prueba.invalid'),(vani,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='PRUEBA Julián' where id=jul;
  update public.profiles set role='seller',active=true,display_name='PRUEBA Vani' where id=vani;
  update public.profiles set role='production',active=true,display_name='PRUEBA Producción' where id=prd;
  select id into m_cash from public.payment_methods where code='cash'; select id into m_tr from public.payment_methods where code='transfer';
  perform pg_temp.como('authenticated',jul,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));
  sv:=(pg_temp.como('authenticated',vani,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  sj:=(pg_temp.como('authenticated',jul,'select public.forma_cash_open(0)')->'r'->>'id')::uuid;
  insert into public.products(master_code,name,slug,pricing_type,base_price,metadata) values('PRUEBA-AUD-SERV','PRUEBA Servicio con producción','prueba-aud-serv','fixed',1000,'{"kind":"servicio"}') returning id into serv;
  insert into public.products(master_code,name,slug,pricing_type,base_price) values('PRUEBA-AUD-SINTIPO','PRUEBA Producto sin clasificación','prueba-aud-sintipo','fixed',500) returning id into nokind;
  hoja:=(pg_temp.como('authenticated',jul,'select public.forma_inventory_create(''PRUEBA-AUD-A4'',''PRUEBA Hoja A4'',''hojas'',0,null,1000)')->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',jul,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_simple,hoja)); perform pg_temp.como('authenticated',jul,format('select public.forma_recipe_set_basis(%L,''hoja_fisica'')',r->'r'->>'id'));
  r:=pg_temp.como('authenticated',jul,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_doble,hoja)); perform pg_temp.como('authenticated',jul,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_doble,hoja));
  perform pg_temp.como('authenticated',jul,format('select public.forma_recipe_set_basis(%L,''hoja_fisica'')',(select id from public.forma_material_recipes where variant_id=v_doble and item_id=hoja)));

  -- ===== 2. Impresión simple y doble faz: precio por cara, consumo por hoja física =====
  q:=pg_temp.como('authenticated',vani,format('select public.forma_price_quote(%L::jsonb,''{}''::jsonb)',jsonb_build_array(
     jsonb_build_object('product_id',imp,'attributes',jsonb_build_object('faz','simple','color','B/N'),'quantity',37),
     jsonb_build_object('product_id',imp,'attributes',jsonb_build_object('faz','doble','color','B/N'),'quantity',37))))->'r';
  perform pg_temp.chk('2','Precio por cara: 37 caras simple faz B/N = 37 × 90 = 3.330 (tramo 21–99); 37 caras doble faz = 37 × 35 = 1.295',
    (q->'items'->0->>'line_total')::numeric=3330 and (q->'items'->1->>'line_total')::numeric=1295 and q->'items'->0->>'unit_label'='cara impresa', q::text);
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Cliente impresión'),
    'order',jsonb_build_object('status','confirmado','delivery_type','retiro','delivery_amount',0,'subtotal',4625,'surcharge_amount',0,'total',4625,'deposit_required',4625,'paid_amount',4625,'balance_due',0),
    'items',jsonb_build_array(
      jsonb_build_object('product_id',imp,'variant_id',v_simple,'product_name','Impresiones A4','product_code','210103','quantity',37,'unit_price',90,'line_total',3330,'is_quote',false,
        'configuration',jsonb_build_object('faz','simple','color','B/N','caras',37,'hojas_fisicas',37)),
      jsonb_build_object('product_id',imp,'variant_id',v_doble,'product_name','Impresiones A4','product_code','210113','quantity',37,'unit_price',35,'line_total',1295,'is_quote',false,
        'configuration',jsonb_build_object('faz','doble','color','B/N','caras',37,'hojas_fisicas',19))),
    'payment_method_id',m_cash,'cash_shift_id',sv)); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.terminar(prd,o1);
  perform pg_temp.chk('2','Consumo por hoja física al producir: simple faz 37 hojas + doble faz 19 hojas = 56 (1.000 → 944)', pg_temp.si(r) and pg_temp.stock(hoja)=944, r::text||' stock='||pg_temp.stock(hoja));

  -- ===== 5. Presupuesto convertido en pedido sin perder información =====
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Ana','phone','3804 111222'),
    'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','delivery_amount',0,'subtotal',3000,'surcharge_amount',0,'total',3000,'deposit_required',3000,'paid_amount',0,'balance_due',3000,'notes','Retira el viernes'),
    'items',jsonb_build_array(jsonb_build_object('product_id',serv,'product_name','PRUEBA Servicio con producción','product_code','PRUEBA-AUD-SERV','quantity',3,'unit_price',1000,'line_total',3000,'is_quote',false,
      'configuration',jsonb_build_object('trabajo',1,'parte','principal','color','azul'),'notes','Logo centrado')),'payment_method_id',null)); o2:=(r->'r'->>'id')::uuid;
  snap:=(select jsonb_agg(jsonb_build_object('p',product_id,'q',quantity,'u',unit_price,'c',configuration,'n',notes) order by id) from public.order_items where order_id=o2);
  perform pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L,''sent'')',o2));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,3000,%L::uuid)',o2,m_tr,gen_random_uuid()));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_quote_action(%L,''confirm'')',o2));
  perform pg_temp.chk('5','Presupuesto enviado, cobrado y confirmado: pasa a pedido «confirmado» con el pago',
    pg_temp.si(r) and (select status='confirmado' and paid_amount=3000 and notes='Retira el viernes' from public.orders where id=o2), r::text);
  perform pg_temp.chk('5','Los renglones no cambian al convertirse (producto, cantidad, precio, configuración y nota)',
    snap=(select jsonb_agg(jsonb_build_object('p',product_id,'q',quantity,'u',unit_price,'c',configuration,'n',notes) order by id) from public.order_items where order_id=o2), snap::text);
  r:=pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('5','Producción recibe el trabajo con su configuración y la nota del renglón',
    exists(select 1 from jsonb_array_elements(r->'r'->'jobs') x where (x->>'order_id')::uuid=o2 and x->'configuration'->>'color'='azul' and x->>'item_notes'='Logo centrado'), left(r::text,200));

  -- ===== 12–15. Saldo pendiente, delivery con tarifa del catálogo, reparto y entrega =====
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Cliente envío','phone','3804 555666','address','Calle Falsa 123'),
    'order',jsonb_build_object('status','confirmado','delivery_type','delivery','delivery_amount',2500,'subtotal',60000,'surcharge_amount',0,'total',62500,'deposit_required',31250,'paid_amount',31250,'balance_due',31250),
    'items',jsonb_build_array(jsonb_build_object('product_id',serv,'product_name','PRUEBA Servicio con producción','product_code','PRUEBA-AUD-SERV','quantity',60,'unit_price',1000,'line_total',60000,'is_quote',false)),
    'payment_method_id',m_cash,'cash_shift_id',sv));
  perform pg_temp.chk('15','Tarifa de envío fuera del catálogo ($2.500): el servidor la rechaza', not pg_temp.si(r), r::text);
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Cliente envío','phone','3804 555666','address','Calle Falsa 123'),
    'order',jsonb_build_object('status','confirmado','delivery_type','delivery','delivery_amount',2000,'subtotal',60000,'surcharge_amount',0,'total',62000,'deposit_required',31000,'paid_amount',31000,'balance_due',31000),
    'items',jsonb_build_array(jsonb_build_object('product_id',serv,'product_name','PRUEBA Servicio con producción','product_code','PRUEBA-AUD-SERV','quantity',60,'unit_price',1000,'line_total',60000,'is_quote',false)),
    'payment_method_id',m_cash,'cash_shift_id',sv)); o3:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('12/15','Pedido con envío del catálogo ($2.000 «+2 a 3 km»): total 62.000 con el envío incluido, seña 31.000, saldo 31.000',
    pg_temp.si(r) and (select total=62000 and delivery_amount=2000 and paid_amount=31000 and balance_due=31000 and status='confirmado' from public.orders where id=o3), r::text);
  perform pg_temp.terminar(prd,o3);
  perform pg_temp.chk('13','Al terminar producción el pedido queda «listo»', (select status from public.orders where id=o3)='listo');
  r:=pg_temp.como('authenticated',vani,'select public.forma_delivery_board()');
  select id into job from public.forma_delivery_jobs where order_id=o3;
  perform pg_temp.chk('15','El tablero de entregas lo incorpora con la tarifa ($2.000) y la dirección del cliente',
    job is not null and (select delivery_fee=2000 and address='Calle Falsa 123' and status='pending' from public.forma_delivery_jobs where id=job), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''in_transit'',%L,null,''Calle Falsa 123'',''Centro'',null,null)',job,vani));
  perform pg_temp.chk('15','No sale a reparto sin asignarlo antes', pg_temp.err(r,'Primero asigná'), r::text);
  perform pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''assigned'',%L,null,''Calle Falsa 123'',''Centro'',null,null)',job,vani));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''in_transit'',%L,null,''Calle Falsa 123'',''Centro'',null,null)',job,vani));
  perform pg_temp.chk('15','Asignado y «en reparto»: el pedido pasa a «enviado»', pg_temp.si(r) and (select status from public.orders where id=o3)='enviado', r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''delivered'',%L,null,''Calle Falsa 123'',''Centro'',null,''Juan'')',job,vani));
  perform pg_temp.chk('14','Entrega bloqueada con saldo de 31.000 (tablero de entregas)', pg_temp.err(r,'saldo pendiente'), r::text);
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o3));
  perform pg_temp.chk('14','Entrega bloqueada con saldo también por cambio directo de estado', not pg_temp.si(r) and (select status from public.orders where id=o3)='enviado', r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''failed'',%L,null,''Calle Falsa 123'',''Centro'',''No estaba'',null)',job,vani));
  perform pg_temp.chk('15','Incidencia («no estaba») registrada; luego se puede volver a salir', pg_temp.si(r) and (select status from public.forma_delivery_jobs where id=job)='failed', r::text);
  perform pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,31000,%L::uuid)',o3,m_cash,gen_random_uuid()));
  perform pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''in_transit'',%L,null,''Calle Falsa 123'',''Centro'',null,null)',job,vani));
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''delivered'',%L,null,''Calle Falsa 123'',''Centro'',null,null)',job,vani));
  perform pg_temp.chk('13','Sin indicar quién recibió no se confirma', pg_temp.err(r,'quién recibió'), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''delivered'',%L,null,''Calle Falsa 123'',''Centro'',null,''Juan Pérez'')',job,vani));
  perform pg_temp.chk('13','Saldo cobrado y receptor indicado: entrega confirmada y pedido «entregado»',
    pg_temp.si(r) and (select status from public.orders where id=o3)='entregado' and (select delivered_at is not null and recipient_name='Juan Pérez' from public.forma_delivery_jobs where id=job), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_delivery_update(%L,''in_transit'',%L,null,''Otra 1'',''Centro'',null,''Juan Pérez'')',job,vani));
  perform pg_temp.chk('13','Una entrega confirmada no se modifica después', pg_temp.err(r,'Entrega finalizada'), r::text);
  -- Retiro en el local de un pedido terminado.
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Retira'),
    'order',jsonb_build_object('status','confirmado','delivery_type','retiro','delivery_amount',0,'subtotal',2000,'surcharge_amount',0,'total',2000,'deposit_required',2000,'paid_amount',2000,'balance_due',0),
    'items',jsonb_build_array(jsonb_build_object('product_id',serv,'product_name','PRUEBA Servicio con producción','product_code','PRUEBA-AUD-SERV','quantity',2,'unit_price',1000,'line_total',2000,'is_quote',false)),
    'payment_method_id',m_cash,'cash_shift_id',sv)); o4:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o4));
  perform pg_temp.chk('13','Retiro: no se entrega antes de producir', not pg_temp.si(r), r::text);
  perform pg_temp.terminar(prd,o4);
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o4));
  perform pg_temp.chk('13','Retiro: terminado y pagado, Vani lo entrega desde Pedidos', pg_temp.si(r) and (select status from public.orders where id=o4)='entregado', r::text);

  -- ===== 7. Transferencia sin acreditación: el servidor no puede saberlo =====
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Transfer'),
    'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','delivery_amount',0,'subtotal',1000,'surcharge_amount',0,'total',1000,'deposit_required',1000,'paid_amount',0,'balance_due',1000),
    'items',jsonb_build_array(jsonb_build_object('product_id',serv,'product_name','PRUEBA Servicio con producción','product_code','PRUEBA-AUD-SERV','quantity',1,'unit_price',1000,'line_total',1000,'is_quote',false)),'payment_method_id',null)); o5:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('7','Sin cobro registrado el presupuesto no pasa a producción (queda con saldo)',
    pg_temp.si(r) and (select status='presupuesto' and paid_amount=0 from public.orders where id=o5)
    and not exists(select 1 from public.forma_production_jobs pj join public.order_items i on i.id=pj.order_item_id where i.order_id=o5), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_register_payment(%L::uuid,%L::uuid,1000,%L::uuid)',o5,m_tr,gen_random_uuid()));
  perform pg_temp.chk('7','RESTRICCIÓN CONFIRMADA: el servidor acepta una transferencia sin dato de acreditación (el control es la casilla de la pantalla y la conciliación diaria)',
    pg_temp.si(r), r::text);

  -- ===== 20. Cambio de precio sin alterar operaciones históricas =====
  c0:=(select total from public.orders where id=o1);
  r:=pg_temp.como('authenticated',jul,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('id',v_simple,'product_id',imp,'code','210103','name','A4 B/N simple 21 a 99',
     'attributes',jsonb_build_object('faz','simple','color','B/N'),'price',95,'min_qty',21,'max_qty',99,'active',true)));
  perform pg_temp.chk('20','Administración cambia el precio 90 → 95: queda en el historial con quién lo cambió',
    pg_temp.si(r) and exists(select 1 from public.forma_price_history where variant_id=v_simple and old_price=90 and new_price=95 and changed_by=jul), r::text);
  perform pg_temp.chk('20','El pedido anterior conserva su precio y total (90 por cara, total sin cambios)',
    (select unit_price from public.order_items where order_id=o1 and variant_id=v_simple)=90 and (select total from public.orders where id=o1)=c0);
  q:=pg_temp.como('authenticated',vani,format('select public.forma_price_quote(%L::jsonb,''{}''::jsonb)',jsonb_build_array(jsonb_build_object('product_id',imp,'variant_id',v_simple,'quantity',37))))->'r';
  perform pg_temp.chk('20','Una cotización nueva usa el precio nuevo (37 × 95 = 3.515)', (q->>'subtotal')::numeric=3515, q::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_admin_save_variant(%L::jsonb)',jsonb_build_object('id',v_simple,'product_id',imp,'code','210103','name','x','attributes','{}'::jsonb,'price',1,'active',true)));
  perform pg_temp.chk('20/23','Vani no cambia precios', not pg_temp.si(r), r::text);

  -- ===== 21–22. Sin clasificación, desactivado =====
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Sin tipo'),
    'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','delivery_amount',0,'subtotal',500,'surcharge_amount',0,'total',500,'deposit_required',500,'paid_amount',0,'balance_due',500),
    'items',jsonb_build_array(jsonb_build_object('product_id',nokind,'product_name','PRUEBA Producto sin clasificación','product_code','PRUEBA-AUD-SINTIPO','quantity',1,'unit_price',500,'line_total',500,'is_quote',false)),'payment_method_id',null));
  perform pg_temp.chk('21','HALLAZGO: un producto activo sin clasificación (tipo) se puede vender; la clasificación solo la exige la carga maestra', pg_temp.si(r), r::text);
  perform pg_temp.como('authenticated',jul,format('select public.forma_admin_set_active(''variant'',%L,false)',v_doble));
  q:=pg_temp.como('authenticated',vani,format('select public.forma_price_quote(%L::jsonb,''{}''::jsonb)',jsonb_build_array(jsonb_build_object('product_id',imp,'variant_id',v_doble,'quantity',37))))->'r';
  perform pg_temp.chk('22','Variante desactivada: la cotización la rechaza', not (q->>'ok')::boolean, q::text);
  perform pg_temp.como('authenticated',jul,format('select public.forma_admin_set_active(''product'',%L,false)',nokind));
  r:=pg_temp.crear(vani,jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA Sin tipo'),
    'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','delivery_amount',0,'subtotal',500,'surcharge_amount',0,'total',500,'deposit_required',500,'paid_amount',0,'balance_due',500),
    'items',jsonb_build_array(jsonb_build_object('product_id',nokind,'product_name','PRUEBA Producto sin clasificación','product_code','PRUEBA-AUD-SINTIPO','quantity',1,'unit_price',500,'line_total',500,'is_quote',false)),'payment_method_id',null));
  perform pg_temp.chk('22','Producto desactivado: el servidor no acepta pedidos nuevos', not pg_temp.si(r), r::text);
  perform pg_temp.chk('22','El pedido anterior con ese producto se conserva', (select count(*) from public.order_items where product_id=nokind)=1);

  -- ===== 24. Informes conciliados contra las operaciones de la prueba =====
  r:=pg_temp.como('authenticated',jul,format('select public.forma_admin_reports(%L::date,%L::date)',current_date,current_date));
  perform pg_temp.chk('24','Informe del día: cobrado = suma de pagos de la prueba, y por medio de pago',
    pg_temp.si(r) and (r->'r'->'payments'->>'collected')::numeric=(select sum(amount) from public.payments)
    and (select sum((x->>'amount')::numeric) from jsonb_array_elements(r->'r'->'payments'->'by_method') x)=(select sum(amount) from public.payments), left((r->'r'->'payments')::text,250));
  -- Regla del informe (20261114120000): un presupuesto sin cobro no es una venta.
  perform pg_temp.chk('24','Informe del día: pedidos y ventas brutas coinciden con las ventas (sin presupuestos impagos ni anulados)',
    (r->'r'->'sales'->>'orders_total')::int=(select count(*) from public.orders where status<>'cancelado' and not (status in ('presupuesto','esperando_confirmacion') and paid_amount=0))
    and (r->'r'->'sales'->>'gross_total')::numeric=(select sum(total) from public.orders where status<>'cancelado' and not (status in ('presupuesto','esperando_confirmacion') and paid_amount=0)), left((r->'r'->'sales')::text,250));
  perform pg_temp.chk('24','Entregas del día: 1 confirmada', ((r->'r'->'delivery'->>'delivered_in_period')::int)=1, (r->'r'->'delivery')::text);

  -- ===== 25. Trazabilidad =====
  perform pg_temp.chk('25','Historial del pedido con envío: alta, producción y reparto, cada uno con su responsable',
    (select count(distinct event_type) from public.forma_order_events where order_id=o3)>=3 and not exists(select 1 from public.forma_order_events where order_id=o3 and actor_id is null),
    (select string_agg(distinct event_type,', ') from public.forma_order_events where order_id=o3));
  perform pg_temp.chk('25','Ningún pedido de la prueba quedó con cobro mayor al total ni saldo negativo', not exists(select 1 from public.orders where paid_amount>total or balance_due<0));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS AUDITORIA PREOPERATIVA'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
