-- SISTEMA FORMA | Puesto de venta (pos.js) contra las funciones reales del servidor. Base local, datos ficticios PRUEBA, transacción REVERTIDA.
-- Los pedidos de t_pedidos son EXACTAMENTE los que armó el puesto en la prueba guiada de los 8 casos (simulación local del 18/11):
-- se reproducen con forma_create_order, se verifican con forma_price_quote y se siguen por caja, stock, producción, entrega y anulación.
-- Solo se traducen los identificadores de la simulación (usuarios, medios de pago, turno de caja y cliente) a los de esta base.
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
create temp table t_resultado(n serial, caso text, prueba text, ok boolean, detalle text) on commit drop;
create temp table t_pedidos(caso text, quien text, payload jsonb) on commit drop;
create temp table t_creados(caso text, id uuid, res jsonb) on commit drop;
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
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like '%'||p||'%' $f$;
create function pg_temp.trabajos(p_order uuid) returns int language sql as $f$
  select count(*)::int from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id where i.order_id=p_order $f$;
create function pg_temp.estado(p_order uuid) returns text language sql as $f$ select status from public.orders where id=p_order $f$;

do $t$
declare lulu uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); sincaja uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  lap uuid:='a0000000-0000-4000-8000-000000000001'; cua uuid:='a0000000-0000-4000-8000-000000000002';
  i_lap uuid; i_cua uuid; sv uuid; r jsonb; q jsonb; p jsonb; x record; o uuid; d text:=''; n int; ok boolean;
begin
  insert into auth.users(id,email) values(lulu,'lulu@prueba.invalid'),(vani,'vani@prueba.invalid'),(sincaja,'sincaja@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='Lulú' where id=lulu;
  update public.profiles set role='seller',active=true,display_name='Vani' where id=vani;
  update public.profiles set role='seller',active=true,display_name='Vendedor sin caja' where id=sincaja;
  update public.profiles set role='production',active=true where id=prd;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(5000)'); sv:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('0','Vani (ventas + caja) abre su caja', sv is not null, r::text);
  -- Artículos de librería FICTICIOS con stock (mismos identificadores que en la simulación).
  insert into public.products(id,master_code,name,slug,pricing_type,base_price,metadata) values
   (lap,'PRUEBA-LAP-AZ','Lapicera azul','prueba-lapicera-azul','fixed',800,'{"kind":"stock","tags":["birome"]}'),
   (cua,'PRUEBA-CUA-A4','Cuaderno A4 rayado 84 hojas','prueba-cuaderno-a4','fixed',2800,'{"kind":"stock"}');
  r:=pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-INV-LAP'',''PRUEBA Lapicera azul (inv.)'',''unidades'',2,null,20)'); i_lap:=(r->'r'->>'id')::uuid;
  r:=pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-INV-CUA'',''PRUEBA Cuaderno A4 (inv.)'',''unidades'',2,null,10)'); i_cua:=(r->'r'->>'id')::uuid;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',lap,i_lap));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_admin_link_stock(%L::uuid,null,%L::uuid,1)',cua,i_cua));

  insert into t_pedidos values('501','u-vani',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":4400,"surcharge_amount":0,"installments":false,"total":4400,"deposit_required":4400,"paid_amount":4400,"balance_due":0,"notes":null},"items":[{"product_id":"a0000000-0000-4000-8000-000000000001","variant_id":null,"product_name":"Lapicera azul","product_code":"PRUEBA-LAP-AZ","configuration":{},"quantity":2,"unit_price":800,"line_total":1600,"is_quote":false,"notes":null},{"product_id":"a0000000-0000-4000-8000-000000000002","variant_id":null,"product_name":"Cuaderno A4 rayado 84 hojas","product_code":"PRUEBA-CUA-A4","configuration":{},"quantity":1,"unit_price":2800,"line_total":2800,"is_quote":false,"notes":null}],"payment_method_id":"62cc447f-0dfc-4459-9f1b-c2f15ba43fe4","cash_shift_id":"turno-u-vani"}$p$::jsonb);
  insert into t_pedidos values('502','u-vani',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":9552,"surcharge_amount":0,"installments":false,"total":9552,"deposit_required":9552,"paid_amount":9552,"balance_due":0,"notes":null},"items":[{"product_id":"99514f04-18ec-47bf-ad7b-93bde1cd8ca3","variant_id":"543f5f74-a115-4cd8-8d9a-10b157457f33","product_name":"Impresiones A4","product_code":"210114","configuration":{"faz":"doble","color":"B/N","archivos":2,"paginas_por_archivo":"12 + 25","paginas_por_copia":37,"copias":3,"caras":111,"hojas_por_copia":19,"hojas_fisicas":57,"trabajo":1,"parte":"principal"},"quantity":111,"unit_price":32,"line_total":3552,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"1 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"2 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"3 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null}],"payment_method_id":"dd0c45b9-6e31-470b-8c6c-9e02151a518b","cash_shift_id":"turno-u-vani"}$p$::jsonb);
  insert into t_pedidos values('503','u-vani',$p${"customer":{"id":"c-ana","full_name":"PRUEBA Ana","phone":"3804 111222","instagram":null,"email":null,"address":null},"order":{"status":"presupuesto","delivery_type":"retiro","delivery_amount":0,"subtotal":30000,"surcharge_amount":0,"installments":false,"total":30000,"deposit_required":30000,"paid_amount":0,"balance_due":30000,"notes":null},"items":[{"product_id":"3dd71bcf-bbd1-42c8-a224-8c81d5f11106","variant_id":"eabe3470-3a4e-4533-8c90-bd429f059bc8","product_name":"Stickers y etiquetas","product_code":"510202","configuration":{"tipo":"adicional agua","tamano":"A4"},"quantity":10,"unit_price":3000,"line_total":30000,"is_quote":false,"notes":null}],"payment_method_id":null}$p$::jsonb);
  insert into t_pedidos values('504','u-vani',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":12000,"surcharge_amount":0,"installments":false,"total":12000,"deposit_required":12000,"paid_amount":12000,"balance_due":0,"notes":null},"items":[{"product_id":"17c42033-4e90-4e0b-a358-32b557a0a979","variant_id":"7e92635c-067e-4860-9673-e8724e29b1db","product_name":"Fotos","product_code":"520109","configuration":{"tamano":"10x15 cm"},"quantity":15,"unit_price":800,"line_total":12000,"is_quote":false,"notes":null}],"payment_method_id":"46db0966-2630-410a-9a85-41c9fabdf81c","cash_shift_id":"turno-u-vani"}$p$::jsonb);
  insert into t_pedidos values('505','u-vani',$p${"customer":{"id":null,"full_name":"PRUEBA Novios","phone":"3804 333444","instagram":null,"email":null,"address":null},"order":{"status":"presupuesto","delivery_type":"retiro","delivery_amount":0,"subtotal":0,"surcharge_amount":0,"installments":false,"total":0,"deposit_required":0,"paid_amount":0,"balance_due":0,"notes":null},"items":[{"product_id":"d73cc8aa-dc2c-4a87-b5a2-0799a100bd6c","variant_id":null,"product_name":"Invitaciones","product_code":"640101","configuration":{},"quantity":80,"unit_price":null,"line_total":null,"is_quote":true,"notes":"80 invitaciones de casamiento 10x15, papel opalina"}],"payment_method_id":null}$p$::jsonb);
  insert into t_pedidos values('506','u-vani',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":7390,"surcharge_amount":0,"installments":false,"total":7390,"deposit_required":7390,"paid_amount":7390,"balance_due":0,"notes":null},"items":[{"product_id":"a0000000-0000-4000-8000-000000000001","variant_id":null,"product_name":"Lapicera azul","product_code":"PRUEBA-LAP-AZ","configuration":{},"quantity":1,"unit_price":800,"line_total":800,"is_quote":false,"notes":null},{"product_id":"99514f04-18ec-47bf-ad7b-93bde1cd8ca3","variant_id":"dd3eac0f-f4bd-4fb0-bf62-98a8d7b0946a","product_name":"Impresiones A4","product_code":"210113","configuration":{"faz":"doble","color":"B/N","archivos":2,"paginas_por_archivo":"12 + 25","paginas_por_copia":37,"copias":2,"caras":74,"hojas_por_copia":19,"hojas_fisicas":38,"trabajo":1,"parte":"principal"},"quantity":74,"unit_price":35,"line_total":2590,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"1 de 2","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"2 de 2","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null}],"payment_method_id":"62cc447f-0dfc-4459-9f1b-c2f15ba43fe4","payments":[{"payment_method_id":"62cc447f-0dfc-4459-9f1b-c2f15ba43fe4","amount":3000},{"payment_method_id":"dd0c45b9-6e31-470b-8c6c-9e02151a518b","amount":4390}],"cash_shift_id":"turno-u-vani"}$p$::jsonb);
  insert into t_pedidos values('507','u-vani',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":70000,"surcharge_amount":0,"installments":false,"total":70000,"deposit_required":35000,"paid_amount":35000,"balance_due":35000,"notes":null},"items":[{"product_id":"99514f04-18ec-47bf-ad7b-93bde1cd8ca3","variant_id":"c3456433-57d2-43bd-ac96-89848917b9b6","product_name":"Impresiones A4","product_code":"210204","configuration":{"faz":"simple","color":"Color","archivos":1,"paginas_por_archivo":"1000","paginas_por_copia":1000,"copias":1,"caras":1000,"hojas_por_copia":1000,"hojas_fisicas":1000},"quantity":1000,"unit_price":70,"line_total":70000,"is_quote":false,"notes":null}],"payment_method_id":"62cc447f-0dfc-4459-9f1b-c2f15ba43fe4","cash_shift_id":"turno-u-vani"}$p$::jsonb);
  insert into t_pedidos values('508','u-s2',$p${"customer":{"id":null,"full_name":"Consumidor final","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"presupuesto","delivery_type":"retiro","delivery_amount":0,"subtotal":2800,"surcharge_amount":0,"installments":false,"total":2800,"deposit_required":2800,"paid_amount":0,"balance_due":2800,"notes":null},"items":[{"product_id":"a0000000-0000-4000-8000-000000000002","variant_id":null,"product_name":"Cuaderno A4 rayado 84 hojas","product_code":"PRUEBA-CUA-A4","configuration":{},"quantity":1,"unit_price":2800,"line_total":2800,"is_quote":false,"notes":null}],"payment_method_id":null}$p$::jsonb);
  insert into t_pedidos values('rechazado','u-s2',$p${"customer":{"id":null,"full_name":"PRUEBA Rechazo","phone":"3804 999000","instagram":null,"email":null,"address":null},"order":{"status":"presupuesto","delivery_type":"retiro","delivery_amount":0,"subtotal":11000,"surcharge_amount":0,"installments":false,"total":11000,"deposit_required":11000,"paid_amount":0,"balance_due":11000,"notes":null},"items":[{"product_id":"17c42033-4e90-4e0b-a358-32b557a0a979","variant_id":"7e92635c-067e-4860-9673-e8724e29b1db","product_name":"Fotos","product_code":"520109","configuration":{"tamano":"10x15 cm"},"quantity":15,"unit_price":733.33,"line_total":11000,"is_quote":false,"notes":null}],"payment_method_id":null}$p$::jsonb);
  -- Identificadores de la simulación → los de esta base (medios de pago por código, turno real de Vani, cliente sin id).
  update t_pedidos set payload=replace(replace(replace(replace(replace(replace(payload::text,
    '62cc447f-0dfc-4459-9f1b-c2f15ba43fe4',(select id::text from public.payment_methods where code='cash')),
    'dd0c45b9-6e31-470b-8c6c-9e02151a518b',(select id::text from public.payment_methods where code='transfer')),
    '46db0966-2630-410a-9a85-41c9fabdf81c',(select id::text from public.payment_methods where code='qr')),
    '81891abd-f15b-471f-ad32-3e287b5e553f',(select id::text from public.payment_methods where code='debit')),
    'a4bb8ecb-6d17-4a79-8ec9-e2c5de44b487',(select id::text from public.payment_methods where code='credit')),
    'turno-u-vani',sv::text)::jsonb;
  update t_pedidos set payload=jsonb_set(payload,'{customer,id}','null') where payload#>>'{customer,id}' is not null;

  -- 1. El precio que mostró el puesto es el oficial: forma_price_quote con los mismos renglones (características + cantidad).
  for x in select * from t_pedidos where caso<>'rechazado' order by caso loop
    q:=(pg_temp.como('authenticated',(case x.quien when 'u-s2' then sincaja else vani end),format('select public.forma_price_quote(%L::jsonb,%L::jsonb)',
      (select jsonb_agg(case when exists(select 1 from public.product_variants v where v.product_id=(i->>'product_id')::uuid)
         then jsonb_build_object('product_id',i->'product_id','attributes',i->'configuration','quantity',i->'quantity')
         else jsonb_build_object('product_id',i->'product_id','quantity',i->'quantity') end order by k) from jsonb_array_elements(x.payload->'items') with ordinality e(i,k)),
      jsonb_build_object('delivery_amount',x.payload#>'{order,delivery_amount}','installments',x.payload#>'{order,installments}'))))->'r';
    ok:=(q->>'ok')::boolean and (q->>'subtotal')::numeric=(x.payload#>>'{order,subtotal}')::numeric and (q->>'total')::numeric=(x.payload#>>'{order,total}')::numeric
      and (q->>'deposit_required')::numeric=(x.payload#>>'{order,deposit_required}')::numeric
      and not exists(select 1 from jsonb_array_elements(x.payload->'items') with ordinality a(i,k) join jsonb_array_elements(q->'items') with ordinality b(s,k2) on k=k2
        where coalesce((i->>'is_quote')::boolean,false)<>coalesce((s->>'quote')::boolean,false)
           or (not coalesce((i->>'is_quote')::boolean,false) and ((i->>'line_total')::numeric<>(s->>'line_total')::numeric or (i->>'variant_id') is distinct from (s->>'variant_id'))));
    perform pg_temp.chk('P'||x.caso,'Precio oficial del servidor = precio mostrado por el puesto (renglones, variante, total y seña)', ok, q::text);
  end loop;

  -- 2. Alta de cada pedido con forma_create_order, tal como lo envió el puesto.
  for x in select * from t_pedidos order by caso loop
    r:=pg_temp.como('authenticated',(case x.quien when 'u-s2' then sincaja when 'u-admin' then lulu else vani end),format('select public.forma_create_order(%L::jsonb,%L::uuid)',x.payload,gen_random_uuid()));
    insert into t_creados values(x.caso,(r->'r'->>'id')::uuid,r);
  end loop;
  select id into o from t_creados where caso='501';
  perform pg_temp.chk('1','Venta directa (2 lapiceras + cuaderno, $4.400 en efectivo): aceptada y «lista» sin pasar por Producción',
    (select pg_temp.si(res) from t_creados where caso='501') and pg_temp.estado(o)='listo' and (select total from public.orders where id=o)=4400, (select res::text from t_creados where caso='501'));
  -- El puesto la entrega en el momento con el mismo permiso de siempre (PATCH del estado).
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o));
  perform pg_temp.chk('1','La venta directa queda «entregada»', pg_temp.si(r) and pg_temp.estado(o)='entregado', r::text);
  perform pg_temp.chk('1','Stock descontado al confirmar: lapiceras 20 → 17 (2 de esta venta + 1 del pedido mixto), cuadernos 10 → 9 (el pedido sin cobrar no descuenta)',
    (select sum(quantity_delta) from public.forma_stock_movements where item_id=i_lap)=17 and (select sum(quantity_delta) from public.forma_stock_movements where item_id=i_cua)=9);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('1','Sin trabajos de producción', pg_temp.trabajos(o)=0);

  select id into o from t_creados where caso='502';
  perform pg_temp.chk('2','Impresión 111 caras + 3 espirales ($9.552, transferencia verificada): pedido «confirmado»',
    (select pg_temp.si(res) from t_creados where caso='502') and pg_temp.estado(o)='confirmado' and (select total from public.orders where id=o)=9552, (select res::text from t_creados where caso='502'));
  perform pg_temp.chk('2','Renglones guardados con el precio del servidor: 111 × 32 = 3.552 y 3 espirales de 2.000 (19 hojas cada uno)',
    (select count(*) from public.order_items where order_id=o and line_total=2000 and quantity=19 and configuration->>'hojas_por_copia'='19')=3
    and exists(select 1 from public.order_items where order_id=o and quantity=111 and unit_price=32 and line_total=3552));
  perform pg_temp.chk('2','El trabajo queda vinculado: los 4 renglones con «trabajo 1» (principal + 3 terminaciones) y caras, hojas por copia y hojas físicas',
    (select count(*) from public.order_items where order_id=o and configuration->>'trabajo'='1')=4
    and (select count(*) from public.order_items where order_id=o and configuration->>'parte'='terminación')=3
    and exists(select 1 from public.order_items where order_id=o and configuration->>'caras'='111' and configuration->>'hojas_fisicas'='57' and configuration->>'paginas_por_archivo'='12 + 25'));
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('2','Producción recibe los 4 renglones del trabajo', pg_temp.trabajos(o)=4);
  r:=pg_temp.como('authenticated',vani,format('with u as (update public.orders set status=''entregado'' where id=%L returning status) select to_jsonb((select status from u))',o));
  perform pg_temp.chk('2','Un pedido con producción NO se puede marcar entregado antes de producirlo', pg_temp.estado(o)='confirmado', r::text);
  perform pg_temp.chk('2','El cobro por transferencia entró en la caja de Vani',
    exists(select 1 from public.payments p join public.payment_methods m on m.id=p.payment_method_id where p.order_id=o and p.shift_id=sv and m.code='transfer' and p.amount=9552));

  select id into o from t_creados where caso='503';
  perform pg_temp.chk('3','Presupuesto de Ana (10 planchas A4 a prueba de agua, $30.000): «presupuesto», sin cobro',
    (select pg_temp.si(res) from t_creados where caso='503') and pg_temp.estado(o)='presupuesto' and (select total=30000 and paid_amount=0 from public.orders where id=o)
    and not exists(select 1 from public.payments where order_id=o), (select res::text from t_creados where caso='503'));
  perform pg_temp.chk('3','Renglón: variante «adicional agua» A4 a 3.000 por plancha (incluye la plancha base)',
    exists(select 1 from public.order_items i join public.product_variants v on v.id=i.variant_id where i.order_id=o and v.code='510202' and i.unit_price=3000 and i.quantity=10));

  select id into o from t_creados where caso='504';
  perform pg_temp.chk('4','15 fotos 10x15 con QR ($12.000, tramo 12 o más): confirmado y a Producción',
    (select pg_temp.si(res) from t_creados where caso='504') and pg_temp.estado(o)='confirmado'
    and exists(select 1 from public.order_items i join public.product_variants v on v.id=i.variant_id where i.order_id=o and v.code='520109' and i.line_total=12000), (select res::text from t_creados where caso='504'));

  select id into o from t_creados where caso='505';
  perform pg_temp.chk('6','Invitaciones a cotizar: presupuesto con el renglón sin precio y la descripción del cliente',
    (select pg_temp.si(res) from t_creados where caso='505') and pg_temp.estado(o)='presupuesto'
    and exists(select 1 from public.order_items where order_id=o and is_quote and line_total is null and quantity=80 and notes like '80 invitaciones%'), (select res::text from t_creados where caso='505'));
  p:=(select payload from t_pedidos where caso='505');
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_set(jsonb_set(p,'{order,status}','"confirmado"'),'{order,paid_amount}','0'),gen_random_uuid()));
  perform pg_temp.chk('6','El servidor tampoco acepta confirmar un pedido con renglones a cotizar', pg_temp.err(r,'QUOTE_MUST_BE_APPROVED'), r::text);

  select id into o from t_creados where caso='506';
  perform pg_temp.chk('M','Pedido mixto (lapicera + impresión con 2 espirales, $7.390, efectivo + transferencia): confirmado, no «listo»',
    (select pg_temp.si(res) from t_creados where caso='506') and pg_temp.estado(o)='confirmado', (select res::text from t_creados where caso='506'));
  perform pg_temp.chk('M','Cobro combinado: dos pagos (3.000 efectivo + 4.390 transferencia) en la caja de Vani',
    (select count(*) from public.payments where order_id=o and shift_id=sv)=2 and (select sum(amount) from public.payments where order_id=o)=7390);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('M','Producción recibe solo los 3 renglones del trabajo (la lapicera es reventa)', pg_temp.trabajos(o)=3);
  perform pg_temp.chk('M','La lapicera del pedido mixto se descontó al confirmar (movimiento de venta propio)', exists(select 1 from public.forma_stock_sale_movements s join public.order_items i on i.id=s.order_item_id where i.order_id=o and i.product_id=lap and s.kind='venta'));
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_order_cancel(%L::uuid,''PRUEBA anulación del pedido mixto'')',o));
  perform pg_temp.chk('M','Anulación (administración): el pedido queda anulado y el reintegro pendiente de definir', pg_temp.si(r) and pg_temp.estado(o)='cancelado', r::text);
  perform pg_temp.chk('M','Al anular se repone la lapicera (17 → 18); se conservan los 4 renglones y los 3 del trabajo mantienen su vínculo',
    (select sum(quantity_delta) from public.forma_stock_movements where item_id=i_lap)=18 and (select count(*) from public.order_items where order_id=o and configuration->>'trabajo'='1')=3
    and (select count(*) from public.order_items where order_id=o)=4);

  select id into o from t_creados where caso='507';
  perform pg_temp.chk('S','Pedido de $70.000 con seña de $35.000 (50 %): confirmado con saldo $35.000',
    (select pg_temp.si(res) from t_creados where caso='507') and pg_temp.estado(o)='confirmado' and (select deposit_required=35000 and paid_amount=35000 and balance_due=35000 from public.orders where id=o), (select res::text from t_creados where caso='507'));
  p:=(select payload from t_pedidos where caso='507');
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',jsonb_set(jsonb_set(jsonb_set(p,'{order,paid_amount}','30000'),'{order,balance_due}','40000'),'{payments}','null'),gen_random_uuid()));
  perform pg_temp.chk('S','Por debajo de la seña mínima el servidor no confirma', pg_temp.err(r,'DEPOSIT_REQUIRED'), r::text);

  select id into o from t_creados where caso='508';
  perform pg_temp.chk('E','Vendedor sin caja: «guardar sin cobrar» queda en presupuesto sin pagos ni descuento de stock',
    (select pg_temp.si(res) from t_creados where caso='508') and pg_temp.estado(o)='presupuesto' and not exists(select 1 from public.payments where order_id=o)
    and (select sum(quantity_delta) from public.forma_stock_movements where item_id=i_cua)=9, (select res::text from t_creados where caso='508'));
  p:=(select payload from t_pedidos where caso='508');
  r:=pg_temp.como('authenticated',sincaja,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_set(jsonb_set(jsonb_set(jsonb_set(p,'{order,status}','"confirmado"'),'{order,paid_amount}','2800'),'{order,balance_due}','0'),'{payment_method_id}',to_jsonb((select id from public.payment_methods where code='cash'))),gen_random_uuid()));
  perform pg_temp.chk('E','Y si intentara cobrar, el servidor lo rechaza (sin caja habilitada)', not pg_temp.si(r), r::text);

  perform pg_temp.chk('R','El pedido con un precio alterado en pantalla es rechazado por el servidor (PRICE_CHANGED)',
    (select pg_temp.err(res,'PRICE_CHANGED') from t_creados where caso='rechazado'), (select res::text from t_creados where caso='rechazado'));
  perform pg_temp.chk('C','Caja de Vani: 6 cobros por $68.342 (4.400 + 9.552 + 12.000 + 3.000 + 4.390 + 35.000)',
    (select count(*) from public.payments where shift_id=sv)=6 and (select sum(amount) from public.payments where shift_id=sv)=68342,
    (select count(*)||' / '||sum(amount) from public.payments where shift_id=sv));

  -- 3. Permisos en el servidor.
  r:=pg_temp.como('authenticated',prd,format('select public.forma_create_order(%L::jsonb,%L::uuid)',(select payload from t_pedidos where caso='503'),gen_random_uuid()));
  perform pg_temp.chk('X','Producción no puede crear pedidos', pg_temp.err(r,'FORBIDDEN'), r::text);
  r:=pg_temp.como('authenticated',prd,'select public.forma_price_quote(''[]''::jsonb,''{}''::jsonb)');
  perform pg_temp.chk('X','Producción no consulta precios de venta', not pg_temp.si(r), r::text);
  r:=pg_temp.como('anon',null,'select public.forma_price_quote(''[]''::jsonb,''{}''::jsonb)');
  perform pg_temp.chk('X','Sin sesión no se consultan precios', not pg_temp.si(r), r::text);
  perform pg_temp.chk('X','Ningún pedido de los casos quedó con un cobro mayor al total ni con saldo negativo',
    not exists(select 1 from public.orders o join t_creados c on c.id=o.id where o.paid_amount>o.total or o.balance_due<0));
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS PUESTO DE VENTA (POS V2) CONTRA EL SERVIDOR'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;