-- SISTEMA FORMA | Stock de artículos físicos (20261116120000). Base local, artículo ficticio PRUEBA E2E, transacción REVERTIDA.
\set ON_ERROR_STOP off
begin;
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261106130000_forma_production_financial_privacy.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113120000_forma_staff_cash_capability.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113130000_forma_representative_payments_outside_store_cash.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113140000_forma_auth_new_user_inactive.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114120000_forma_quotes_inbox.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261114130000_forma_customers_codes_print_unit.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261116120000_forma_physical_stock.sql
-- Desde 20261117120000 las anulaciones se hacen con forma_order_cancel (motivo; venta cobrada solo por administración).
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261117120000_forma_special_quotes_base_price_cancellation.sql
create temp table t_resultado(n serial, caso text, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    -- Cada llamada es una petición propia: los disparadores diferidos (reventa → listo) se ejecutan al terminarla.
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
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;
-- Venta como la envía la pantalla (precio oficial 500 del artículo ficticio).
create function pg_temp.venta(p_uid uuid, p_prod uuid, p_var uuid, p_qty numeric, p_precio numeric, p_estado text, p_pago numeric, p_metodo uuid, p_rq uuid default gen_random_uuid()) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',jsonb_build_object('full_name','PRUEBA E2E Cliente Stock'),
      'order',jsonb_build_object('status',p_estado,'delivery_type','retiro','paid_amount',p_pago),'payment_method_id',p_metodo,
      'items',jsonb_build_array(jsonb_build_object('product_id',p_prod,'variant_id',p_var,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty))),p_rq))
$f$;
create function pg_temp.estado(p_uid uuid, p_order uuid, p_status text) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('with x as (update public.orders set status=%L where id=%L returning 1) select to_jsonb(count(*)) from x',p_status,p_order))
$f$;
create function pg_temp.anular(p_uid uuid, p_order uuid) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_order_cancel(%L::uuid,%L)',p_order,'PRUEBA E2E anulación'))
$f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  m_cash uuid; folio uuid; caja uuid; v_caja10 uuid; impr uuid; it uuid; it2 uuid; papel uuid; r jsonb; o1 uuid; o2 uuid; o3 uuid; o4 uuid; oi uuid; rq uuid; k uuid; s0 numeric; job uuid;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  update public.profiles set role='production',active=true where id=prd;
  select id into m_cash from public.payment_methods where code='cash';
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-ST1','PRUEBA E2E Folio ficticio','prueba-e2e-folio',500) returning id into folio;
  insert into public.products(master_code,name,slug,pricing_type) values('PRUEBA-ST2','PRUEBA E2E Caja de clips','prueba-e2e-clips','fixed') returning id into caja;
  insert into public.product_variants(product_id,code,name,attributes,price) values(caja,'PRUEBA-ST2-10','Caja x10','{"tamano":"x10"}',1000) returning id into v_caja10;
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-ST3','PRUEBA E2E Impresión ficticia','prueba-e2e-impresion',100) returning id into impr;
  -- Ítems de inventario ficticios con stock inicial cargado por administración (no se toca stock real).
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_create(''PRUEBA-INV-FOLIO'',''PRUEBA E2E Folio (inventario)'',''unidades'',2,null,10)');
  it:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('0','Admin crea el ítem con stock inicial 10 (conteo ficticio)', pg_temp.si(r) and pg_temp.stock(it)=10, r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_inventory_adjust_stock(%L::uuid,5,''compra'')',it));
  perform pg_temp.chk('0','La vendedora no registra ingresos de mercadería', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_inventory_adjust_stock(%L::uuid,5,''compra'')',it));
  perform pg_temp.chk('0','Ingreso de mercadería (+5): stock 15', pg_temp.si(r) and pg_temp.stock(it)=15, r::text);
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_create(''PRUEBA-INV-CLIPS'',''PRUEBA E2E Clips sueltos'',''unidades'',0,null,100)');
  it2:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_create(''PRUEBA-INV-PAPEL'',''PRUEBA E2E Papel'',''hojas'',0,null,500)');
  papel:=(r->'r'->>'id')::uuid;

  -- Vínculos: solo artículos físicos, solo admin, nunca junto con receta.
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',folio,it));
  perform pg_temp.chk('1','No se vincula un producto que no es «artículo físico con stock»', pg_temp.no(r) and r->>'error' like 'NO_ES_ARTICULO_FISICO%', r::text);
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,''stock'')',folio));
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,''stock'')',caja));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',folio,it));
  perform pg_temp.chk('1','La vendedora no vincula stock', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',folio,it));
  perform pg_temp.chk('1','Admin vincula el folio a su ítem de inventario', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,%L::uuid,%L::uuid,10)',caja,v_caja10,it2));
  perform pg_temp.chk('1','Variante «caja x10» descuenta 10 clips por unidad vendida', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_recipe_save(%L::uuid,null,%L::uuid,1)',folio,papel));
  perform pg_temp.chk('1','Un artículo con stock directo no admite receta (no descuenta dos veces)', pg_temp.no(r) and r->>'error' like 'PRODUCTO_CON_STOCK_DIRECTO%', r::text);
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,''stock'')',impr));
  perform pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,''servicio'')',impr));
  r:=pg_temp.como('authenticated',adm,format('select public.forma_recipe_save(%L::uuid,null,%L::uuid,1)',impr,papel));
  perform pg_temp.chk('1','Un servicio de imprenta sigue usando receta', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',impr,papel));
  perform pg_temp.chk('1','Un servicio (o producto con receta) no se vincula a stock directo', pg_temp.no(r), r::text);

  -- Momento del descuento: presupuesto no; confirmación sí.
  r:=pg_temp.venta(ven,folio,null,2,500,'presupuesto',0,null); o1:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('2','Presupuesto con 2 folios: NO descuenta', pg_temp.si(r) and pg_temp.stock(it)=15, r::text);
  r:=pg_temp.estado(ven,o1,'esperando_confirmacion');
  perform pg_temp.chk('2','Esperando confirmación: NO descuenta', pg_temp.si(r) and pg_temp.stock(it)=15, r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_register_payment(%L::uuid,%L::uuid,1000,%L::uuid)',o1,m_cash,gen_random_uuid()));
  perform pg_temp.chk('2','Cobro registrado sin confirmar: NO descuenta', pg_temp.si(r) and pg_temp.stock(it)=15, r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_quote_action(%L::uuid,''confirm'')',o1));
  perform pg_temp.chk('2','Al confirmar (anticipo cobrado) descuenta 2: stock 13', pg_temp.si(r) and pg_temp.stock(it)=13, r::text);
  perform pg_temp.chk('2','El movimiento es «venta», negativo y ligado al pedido', exists(select 1 from public.forma_stock_movements where item_id=it and reason='venta' and quantity_delta=-2 and order_id=o1));
  -- Avances posteriores no vuelven a descontar.
  select j.id into job from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=o1;
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select j.id into job from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=o1;
  perform pg_temp.como('authenticated',ven,format('select public.forma_production_update(%L::uuid,''in_progress'')',job));
  perform pg_temp.como('authenticated',ven,format('select public.forma_production_update(%L::uuid,''completed'')',job));
  r:=pg_temp.estado(ven,o1,'entregado');
  perform pg_temp.chk('3','En producción, listo y entregado: sin descuentos extra (stock 13)', pg_temp.si(r) and pg_temp.stock(it)=13 and (select count(*) from public.forma_stock_sale_movements s join public.order_items i on i.id=s.order_item_id where i.order_id=o1 and s.kind='venta')=1, r::text);

  -- Venta de mostrador creada ya confirmada (cobrada) + reintentos.
  rq:=gen_random_uuid();
  r:=pg_temp.venta(ven,folio,null,3,500,'confirmado',1500,m_cash,rq); o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('4','Venta de mostrador cobrada (3 folios): descuenta al crearla, stock 10', pg_temp.si(r) and pg_temp.stock(it)=10, r::text);
  r:=pg_temp.venta(ven,folio,null,3,500,'confirmado',1500,m_cash,rq);
  r:=pg_temp.venta(ven,folio,null,3,500,'confirmado',1500,m_cash,rq);
  perform pg_temp.chk('4','Doble clic / sincronización repetida (misma clave ×2): no vuelve a descontar', (r->'r'->>'replayed')::boolean and pg_temp.stock(it)=10, r::text);
  perform pg_temp.chk('4','Una sola baja registrada para ese renglón', (select count(*) from public.forma_stock_sale_movements s join public.order_items i on i.id=s.order_item_id where i.order_id=o2)=1);
  begin perform public.forma_stock_apply_sale((select id from public.order_items where order_id=o2));
    perform pg_temp.chk('4','Reaplicar la baja del mismo renglón (llamada interna repetida): sin efecto', pg_temp.stock(it)=10);
  exception when others then perform pg_temp.chk('4','Reaplicar la baja del mismo renglón: sin efecto',false,SQLERRM); end;

  -- Stock insuficiente.
  s0:=pg_temp.stock(it);
  r:=pg_temp.venta(ven,folio,null,11,500,'confirmado',5500,m_cash);
  perform pg_temp.chk('5','Vender 11 con 10 en stock: rechazado, sin pedido ni movimiento', pg_temp.no(r) and r->>'error' like 'STOCK_INSUFICIENTE%' and pg_temp.stock(it)=s0
    and not exists(select 1 from public.orders o join public.order_items i on i.order_id=o.id where i.product_id=folio and i.quantity=11), r::text);
  r:=pg_temp.venta(ven,folio,null,11,500,'presupuesto',0,null); o4:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('5','Presupuesto de 11 (sin stock suficiente) se puede guardar', pg_temp.si(r) and pg_temp.stock(it)=s0, r::text);
  perform pg_temp.como('authenticated',ven,format('select public.forma_register_payment(%L::uuid,%L::uuid,5500,%L::uuid)',o4,m_cash,gen_random_uuid()));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_quote_action(%L::uuid,''confirm'')',o4));
  perform pg_temp.chk('5','…pero no se confirma hasta reponer stock (queda en presupuesto)', pg_temp.no(r) and r->>'error' like '%STOCK_INSUFICIENTE%' and (select status='presupuesto' from public.orders where id=o4) and pg_temp.stock(it)=s0, r::text);

  -- Anulación (compensación) y que no se repita.
  r:=pg_temp.anular(ven,o2);
  perform pg_temp.chk('6','La vendedora no anula una venta cobrada (stock sigue en 10)', pg_temp.no(r) and pg_temp.stock(it)=10, r::text);
  r:=pg_temp.anular(adm,o2);
  perform pg_temp.chk('6','Administración anula la venta confirmada: reintegra 3, stock 13', pg_temp.si(r) and pg_temp.stock(it)=13
    and exists(select 1 from public.forma_stock_movements where item_id=it and reason='anulacion_venta' and quantity_delta=3 and order_id=o2), r::text);
  perform pg_temp.chk('6','El movimiento de venta original se conserva (historial)', exists(select 1 from public.forma_stock_movements where item_id=it and reason='venta' and quantity_delta=-3 and order_id=o2));
  r:=pg_temp.estado(ven,o2,'confirmado');
  perform pg_temp.chk('6','Un pedido cancelado no se reabre (no reintegra ni descuenta otra vez)', pg_temp.no(r) and pg_temp.stock(it)=13, r::text);
  perform public.forma_stock_reverse_order(o2);
  perform pg_temp.chk('6','Reaplicar la anulación: sin efecto', pg_temp.stock(it)=13 and (select count(*) from public.forma_stock_sale_movements s join public.order_items i on i.id=s.order_item_id where i.order_id=o2 and s.kind='anulacion')=1);
  r:=pg_temp.venta(ven,folio,null,1,500,'presupuesto',0,null);
  r:=pg_temp.anular(ven,(r->'r'->>'id')::uuid);
  perform pg_temp.chk('6','Cancelar un presupuesto (nunca descontó): no reintegra nada', pg_temp.si(r) and pg_temp.stock(it)=13, r::text);

  -- Devoluciones de un pedido entregado (o1: 2 folios).
  oi:=(select id from public.order_items where order_id=o1); k:=gen_random_uuid();
  r:=pg_temp.como('authenticated',ven,format('select public.forma_stock_return(%L::uuid,1,%L::uuid)',oi,k));
  perform pg_temp.chk('7','La vendedora no registra devoluciones', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_stock_return(%L::uuid,1,%L::uuid)',oi,k));
  perform pg_temp.chk('7','Devolución parcial de 1 folio: stock 14', pg_temp.si(r) and pg_temp.stock(it)=14, r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_stock_return(%L::uuid,1,%L::uuid)',oi,k));
  perform pg_temp.chk('7','Reintento de la misma devolución: no repone dos veces', pg_temp.si(r) and (r->'r'->>'replayed')::boolean and pg_temp.stock(it)=14, r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_stock_return(%L::uuid,2,%L::uuid)',oi,gen_random_uuid()));
  perform pg_temp.chk('7','No se devuelve más de lo vendido (quedaba 1)', pg_temp.no(r) and r->>'error' like 'DEVOLUCION_EXCEDIDA%' and pg_temp.stock(it)=14, r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_stock_return(%L::uuid,1,%L::uuid)',(select id from public.order_items where order_id=o2),gen_random_uuid()));
  perform pg_temp.chk('7','Pedido anulado: no admite devolución (ya se reintegró)', pg_temp.no(r) and pg_temp.stock(it)=14, r::text);

  -- Variante con unidades por venta y servicios sin descuento directo.
  r:=pg_temp.venta(ven,caja,v_caja10,2,1000,'confirmado',2000,m_cash); o3:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('8','2 cajas ×10 descuentan 20 clips (100 → 80)', pg_temp.si(r) and pg_temp.stock(it2)=80, r::text);
  r:=pg_temp.venta(ven,impr,null,50,100,'confirmado',5000,m_cash);
  perform pg_temp.chk('8','Venta confirmada de un servicio: NO descuenta stock directo (papel intacto)', pg_temp.si(r) and pg_temp.stock(papel)=500
    and not exists(select 1 from public.forma_stock_sale_movements s join public.order_items i on i.id=s.order_item_id where i.product_id=impr), r::text);

  -- Consulta de disponibilidad y conciliación.
  r:=pg_temp.como('authenticated',ven,'select public.forma_stock_available()');
  perform pg_temp.chk('9','Ventas ve el stock disponible del folio (14)', pg_temp.si(r) and exists(select 1 from jsonb_array_elements(r->'r') x where (x->>'product_id')::uuid=folio and (x->>'stock')::numeric=14), left(r::text,200));
  r:=pg_temp.como('authenticated',prd,'select public.forma_stock_available()');
  perform pg_temp.chk('9','Producción no consulta stock de venta', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',ven,'with x as (insert into public.forma_stock_links(product_id,item_id) values(gen_random_uuid(),gen_random_uuid()) returning 1) select to_jsonb(count(*)) from x');
  perform pg_temp.chk('9','Nadie escribe vínculos ni libro directamente', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,'select public.forma_stock_sales_reconcile()');
  perform pg_temp.chk('9','Conciliación: 0 diferencias, 0 negativos, 0 devoluciones excedidas', pg_temp.si(r) and (r->'r'->>'mismatched')::int=0 and (r->'r'->>'negative_stock')::int=0 and (r->'r'->>'returns_over_sold')::int=0, r::text);
  r:=pg_temp.como('authenticated',adm,'select public.forma_inventory_reconcile()');
  perform pg_temp.chk('9','La auditoría de inventario existente no marca las ventas como consumos sin vínculo', pg_temp.si(r) and (r->'r'->>'unlinked_order_consumptions')::int=0, r::text);
  -- Desvincular no borra historial.
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_unlink_stock(%L::uuid)',(select id from public.forma_stock_links where product_id=folio and active)));
  perform pg_temp.chk('9','Desvincular conserva todos los movimientos', pg_temp.si(r) and (select count(*) from public.forma_stock_movements where item_id=it)>=6, r::text);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS STOCK FISICO'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
