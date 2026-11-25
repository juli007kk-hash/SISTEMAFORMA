-- SISTEMA FORMA | Operación de mostrador (20261114130000): clientes recurrentes, códigos existentes, unidad de cobro,
-- tablero de producción con características y uso intensivo. Base local, datos ficticios, transacción REVERTIDA.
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
-- Venta como lo envía la pantalla: cliente (con o sin id), un renglón con precio oficial y pago opcional.
create function pg_temp.venta(p_uid uuid, p_cliente jsonb, p_prod uuid, p_var uuid, p_qty numeric, p_precio numeric, p_pago numeric, p_metodo uuid, p_rq uuid default gen_random_uuid(), p_conf jsonb default '{}', p_notas text default null) returns jsonb language sql as $f$
  select pg_temp.como('authenticated',p_uid,format('select public.forma_create_order(%L::jsonb,%L::uuid)',
    jsonb_build_object('customer',p_cliente,
      'order',jsonb_build_object('status',case when p_pago>=(case when p_precio*p_qty>=50000 then p_precio*p_qty/2 else p_precio*p_qty end) then 'confirmado' else 'presupuesto' end,
        'delivery_type','retiro','paid_amount',p_pago,'notes','PRUEBA E2E observación general'),
      'payment_method_id',p_metodo,
      'items',jsonb_build_array(jsonb_build_object('product_id',p_prod,'variant_id',p_var,'quantity',p_qty,'unit_price',p_precio,'line_total',p_precio*p_qty,'configuration',p_conf,'notes',p_notas))),
    p_rq))
$f$;

do $t$
declare adm uuid:=gen_random_uuid(); ven uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid(); rep uuid:=gen_random_uuid();
  m_cash uuid; p1 uuid; pimp uuid; v1 uuid; r jsonb; o1 uuid; o2 uuid; c1 uuid; c0 int; n int; k int; rq uuid; cid uuid; job jsonb;
begin
  insert into auth.users(id,email) values(adm,'admin@prueba.invalid'),(ven,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid'),(rep,'preventista@prueba.invalid');
  update public.profiles set role='admin',active=true where id=adm;
  update public.profiles set role='seller',active=true where id=ven;
  update public.profiles set role='production',active=true where id=prd;
  update public.profiles set role='representative',active=true where id=rep;
  insert into public.forma_representatives(user_id,referral_code,active) values(rep,'PRUEBA-OP',true);
  select id into m_cash from public.payment_methods where code='cash';
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-OP1','Folio ficticio','folio-ficticio',500) returning id into p1;
  insert into public.products(master_code,name,slug,pricing_type) values('PRUEBA-OP2','Impresión ficticia','impresion-ficticia','tiered') returning id into pimp;
  insert into public.product_variants(product_id,code,name,attributes,price) values(pimp,'PRUEBA-OP2-D','Impresión ficticia doble','{"faz":"doble","color":"B/N"}',50) returning id into v1;

  -- Clientes recurrentes.
  select count(*) into c0 from public.customers;
  r:=pg_temp.venta(ven,'{"full_name":"PRUEBA E2E Cliente Frecuente","phone":"3804 55-1234","address":"Dirección ficticia 1"}',p1,null,2,500,1000,m_cash);
  o1:=(r->'r'->>'id')::uuid; c1:=(r->'r'->>'customer_id')::uuid;
  perform pg_temp.chk('C','Primera compra: crea el cliente', pg_temp.si(r) and c1 is not null and (select count(*) from public.customers)=c0+1, r::text);
  r:=pg_temp.venta(ven,'{"full_name":"Otro nombre escrito","phone":"+54 9 3804 551234","address":"Dirección ficticia 2"}',p1,null,1,500,500,m_cash);
  perform pg_temp.chk('C','Mismo teléfono con otro formato: reutiliza el cliente (no duplica)', pg_temp.si(r) and (r->'r'->>'customer_id')::uuid=c1 and (select count(*) from public.customers)=c0+1, r::text);
  perform pg_temp.chk('C','No pisa el nombre y actualiza la dirección a la última', (select full_name='PRUEBA E2E Cliente Frecuente' and address='Dirección ficticia 2' from public.customers where id=c1));
  r:=pg_temp.venta(ven,jsonb_build_object('id',c1,'full_name','PRUEBA E2E Cliente Frecuente'),p1,null,1,500,500,m_cash);
  perform pg_temp.chk('C','Cliente elegido de la lista (por id): reutilizado', pg_temp.si(r) and (r->'r'->>'customer_id')::uuid=c1, r::text);
  r:=pg_temp.venta(ven,jsonb_build_object('id',gen_random_uuid(),'full_name','X'),p1,null,1,500,500,m_cash);
  perform pg_temp.chk('C','Cliente inexistente: rechazado', pg_temp.no(r) and r->>'error' like '%CUSTOMER_NOT_FOUND%', r::text);
  r:=pg_temp.venta(ven,'{"full_name":"PRUEBA E2E Sin teléfono"}',p1,null,1,500,500,m_cash);
  r:=pg_temp.venta(ven,'{"full_name":"PRUEBA E2E Sin teléfono"}',p1,null,1,500,500,m_cash);
  perform pg_temp.chk('C','Sin teléfono ni selección: no se adivina (alta nueva)', (select count(*) from public.customers where full_name='PRUEBA E2E Sin teléfono')=2);
  r:=pg_temp.venta(rep,'{"full_name":"PRUEBA E2E Cliente Preventista","phone":"3804551234"}',p1,null,1,500,0,null);
  perform pg_temp.chk('C','La preventista no se apropia de clientes del local (alta propia, como antes)', pg_temp.si(r) and (r->'r'->>'customer_id')::uuid<>c1, r::text);
  rq:=gen_random_uuid();
  r:=pg_temp.venta(ven,'{"full_name":"PRUEBA E2E Cliente Frecuente","phone":"3804551234"}',p1,null,1,500,500,m_cash,rq);
  r:=pg_temp.venta(ven,'{"full_name":"PRUEBA E2E Cliente Frecuente","phone":"3804551234"}',p1,null,1,500,500,m_cash,rq);
  perform pg_temp.chk('C','Reintento de la misma venta: un solo pedido', (r->'r'->>'replayed')::boolean and (select count(*) from public.forma_idempotency where request_id=rq)=1, r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_customer_search(%L)','551234'));
  -- Dentro de una transacción todas las fechas son iguales: se verifica el contenido, no el orden.
  perform pg_temp.chk('C','Búsqueda por teléfono: el cliente del local con sus 4 compras (y la ficha de la preventista aparte)', pg_temp.si(r)
    and exists(select 1 from jsonb_array_elements(r->'r') x where (x->>'id')::uuid=c1 and (x->>'orders_count')::int=4), left(r::text,300));
  perform pg_temp.chk('C','Con una ficha de preventista con el mismo teléfono, la venta del local va a la ficha del local', (r->'r') is not null
    and (select count(*) from public.orders where customer_id=c1)=4);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_customer_search(%L)','frecuente'));
  perform pg_temp.chk('C','Búsqueda por nombre', pg_temp.si(r) and jsonb_array_length(r->'r')=1, left(r::text,200));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_customer_search(%L)','frecuente'));
  perform pg_temp.chk('C','Producción no busca clientes', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',rep,format('select public.forma_customer_history(%L::uuid)',c1));
  perform pg_temp.chk('C','La preventista no ve historiales ajenos', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_customer_history(%L::uuid)',c1));
  perform pg_temp.chk('C','Historial con renglones para repetir', pg_temp.si(r) and jsonb_array_length(r->'r')=4 and (r->'r'->0->'items'->0->>'product_id')::uuid=p1, left(r::text,300));

  -- Códigos existentes.
  r:=pg_temp.como('authenticated',ven,format('select public.forma_admin_link_code(%L,%L)','7790001112223','PRUEBA-OP2-D'));
  perform pg_temp.chk('K','La vendedora no vincula códigos', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_code(%L,%L)','7790001112223','PRUEBA-OP2-D'));
  perform pg_temp.chk('K','Admin vincula un código de barras a la variante', pg_temp.si(r) and (select variant_id=v1 and product_id=pimp from public.forma_product_codes where code='7790001112223'), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_code(%L,%L)','7790001112223','PRUEBA-OP1'));
  perform pg_temp.chk('K','Un código ya vinculado no se reasigna sin confirmar', pg_temp.no(r) and r->>'error' like '%CODIGO_YA_VINCULADO%', r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_code(%L,%L,true)','7790001112223','PRUEBA-OP1'));
  perform pg_temp.chk('K','Con «reemplazar» se reasigna', pg_temp.si(r) and (select product_id=p1 and variant_id is null from public.forma_product_codes where code='7790001112223'), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_code(%L,%L)','PRUEBA-OP1','PRUEBA-OP2-D'));
  perform pg_temp.chk('K','No se reutiliza un código interno como código externo', pg_temp.no(r) and r->>'error' like '%CODIGO_INTERNO%', r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_code(%L,%L)','ABC 123','PRUEBA-OP1'));
  perform pg_temp.chk('K','Código con caracteres inválidos: rechazado', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_link_codes(%L::jsonb)','[{"code":"7790000000017","internal":"PRUEBA-OP2-D"},{"code":"7790000000024","internal":"NO-EXISTE"},{"code":"7790001112223","internal":"PRUEBA-OP2-D"}]'));
  perform pg_temp.chk('K','Importación: 1 vinculado, 1 sin producto, 1 ya vinculado (sin reemplazar)', pg_temp.si(r) and (r->'r'->0->>'ok')::boolean and not (r->'r'->1->>'ok')::boolean and not (r->'r'->2->>'ok')::boolean
    and (select product_id=p1 from public.forma_product_codes where code='7790001112223'), left(r::text,300));
  r:=pg_temp.como('authenticated',ven,'select to_jsonb(count(*)) from public.forma_product_codes where active');
  perform pg_temp.chk('K','La vendedora lee los códigos para el escáner', pg_temp.si(r) and (r->>'r')::int=2, r::text);
  r:=pg_temp.como('anon',null,'select to_jsonb(count(*)) from public.forma_product_codes');
  perform pg_temp.chk('K','Sin sesión no se leen códigos', pg_temp.no(r) or (r->>'r')::int=0, r::text);
  r:=pg_temp.como('authenticated',ven,'with x as (insert into public.forma_product_codes(code,product_id) values(''HACK1'',gen_random_uuid()) returning 1) select to_jsonb(count(*)) from x');
  perform pg_temp.chk('K','Nadie escribe la tabla directamente', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_unlink_code(%L)','7790000000017'));
  perform pg_temp.chk('K','Desvincular deja el registro inactivo (no se borra)', pg_temp.si(r) and (select not active from public.forma_product_codes where code='7790000000017'), r::text);

  -- Unidad de cobro de impresiones (definición de administración).
  r:=pg_temp.como('authenticated',ven,format('select public.forma_admin_set_print_unit(%L::uuid,%L)',pimp,'cara'));
  perform pg_temp.chk('U','La vendedora no define la unidad de cobro', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_set_print_unit(%L::uuid,%L)',pimp,'litro'));
  perform pg_temp.chk('U','Unidad inválida: rechazada', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_set_print_unit(%L::uuid,%L)',pimp,'cara'));
  perform pg_temp.chk('U','Admin define «por cara»', pg_temp.si(r) and (select metadata->>'print_unit'='cara' from public.products where id=pimp), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_set_print_unit(%L::uuid,null)',pimp));
  perform pg_temp.chk('U','Se puede volver a «sin definir»', pg_temp.si(r) and (select not metadata ? 'print_unit' from public.products where id=pimp), r::text);

  r:=pg_temp.como('authenticated',adm,format('select public.forma_admin_set_product_kind(%L::uuid,%L)',pimp,'servicio'));
  perform pg_temp.chk('U','Admin define el tipo operativo (servicio configurable)', pg_temp.si(r) and (select metadata->>'kind'='servicio' from public.products where id=pimp), r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_admin_set_product_kind(%L::uuid,%L)',pimp,'stock'));
  perform pg_temp.chk('U','La vendedora no cambia el tipo operativo', pg_temp.no(r), r::text);
  -- Características hasta producción: 3 archivos de 20 páginas, doble faz, 2 juegos = 120 caras / 60 hojas.
  r:=pg_temp.venta(ven,jsonb_build_object('id',c1,'full_name','PRUEBA E2E Cliente Frecuente'),pimp,v1,120,50,6000,m_cash,gen_random_uuid(),
    '{"faz":"doble","color":"B/N","archivos":3,"paginas_por_archivo":20,"juegos":2,"caras":120,"hojas_fisicas":60}','Papel obra, abrochar cada juego');
  o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('B','Pedido de impresión con anticipo completo', pg_temp.si(r) and (select status='confirmado' and total=6000 from public.orders where id=o2), r::text);
  r:=pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  select x into job from jsonb_array_elements(r->'r'->'jobs') x where x->>'order_id'=o2::text;
  perform pg_temp.chk('B','Producción ve características, indicaciones y observaciones', job is not null and job->'configuration'->>'hojas_fisicas'='60' and job->>'item_notes'='Papel obra, abrochar cada juego'
    and job->>'order_notes'='PRUEBA E2E observación general' and job->>'delivery_type'='retiro', left(job::text,300));
  perform pg_temp.chk('B','Producción sigue sin ver importes', job->>'paid_amount' is null and job->>'deposit_required' is null and (job->>'payment_ok')::boolean, left(job::text,200));

  -- Reglas confirmadas: impresiones por cara; papel por hoja física.
  perform pg_temp.chk('R','Impresiones A4/A5/oficio quedan «por cara» (si existen en esta base)', not exists(select 1 from public.products where slug in ('impresiones-a4','impresiones-a5','impresiones-oficio') and coalesce(metadata->>'print_unit','')<>'cara'));
  insert into public.forma_inventory_items(code,name,unit) values('PRUEBA-PAPEL','Papel ficticio A4','hojas') returning id into cid;
  insert into public.forma_stock_movements(item_id,quantity_delta,reason) values(cid,1000,'ajuste');
  r:=pg_temp.como('authenticated',adm,format('select public.forma_recipe_save(%L::uuid,null,%L::uuid,1)',pimp,cid));
  perform pg_temp.chk('R','Receta: 1 hoja de papel por unidad', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_recipe_set_basis(%L::uuid,%L)',(r->'r'->>'id'),'hoja_fisica'));
  perform pg_temp.chk('R','La vendedora no cambia la base de consumo', pg_temp.no(r), r::text);
  r:=pg_temp.como('authenticated',adm,format('select public.forma_recipe_set_basis(%L::uuid,%L)',(select id from public.forma_material_recipes where product_id=pimp and item_id=cid),'hoja_fisica'));
  perform pg_temp.chk('R','Admin define consumo por hoja física', pg_temp.si(r), r::text);
  r:=pg_temp.como('authenticated',prd,'select public.forma_recipe_job_preview()');
  perform pg_temp.chk('R','Vista previa: 120 caras cobradas requieren 60 hojas de papel', exists(select 1 from jsonb_array_elements(r->'r') x, jsonb_array_elements(x->'materials') m
    where (x->>'job_id')::uuid=(job->>'id')::uuid and (m->>'required')::numeric=60), left(r::text,300));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job->>'id','in_progress'));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L::uuid,%L)',job->>'id','completed'));
  perform pg_temp.chk('R','Al terminar se descuentan 60 hojas (no 120)', pg_temp.si(r) and (select sum(quantity_delta) from public.forma_stock_movements where item_id=cid)=940, r::text);
  -- Historial de precios y tramos sin superposición.
  r:=pg_temp.como('authenticated',adm,format('with x as (update public.product_variants set price=55 where id=%L returning 1) select to_jsonb(count(*)) from x',v1));
  perform pg_temp.chk('P2','Cambio de precio queda en el historial (50 → 55, con autor)', pg_temp.si(r) and exists(select 1 from public.forma_price_history where variant_id=v1 and old_price=50 and new_price=55 and changed_by=adm), r::text);
  update public.products set base_price=550 where id=p1;
  perform pg_temp.chk('P2','Cambio de precio base de un producto también queda en el historial (500 → 550)', exists(select 1 from public.forma_price_history where product_id=p1 and variant_id is null and old_price=500 and new_price=550));
  update public.products set base_price=500 where id=p1;
  r:=pg_temp.como('authenticated',ven,'select to_jsonb(count(*)) from public.forma_price_history');
  perform pg_temp.chk('P2','La vendedora no lee el historial de precios', pg_temp.no(r) or (r->>'r')::int=0, r::text);
  insert into public.product_variants(product_id,code,name,attributes,min_qty,max_qty,price) values(pimp,'PRUEBA-T1','Tramo 1 a 10','{"faz":"simple","color":"B/N","tramo":"1 a 10"}',1,10,100);
  insert into public.product_variants(product_id,code,name,attributes,min_qty,max_qty,price) values(pimp,'PRUEBA-T2','Tramo 11 o más','{"faz":"simple","color":"B/N","tramo":"11+"}',11,null,80);
  begin insert into public.product_variants(product_id,code,name,attributes,min_qty,max_qty,price) values(pimp,'PRUEBA-T3','Tramo pisado','{"faz":"simple","color":"B/N"}',5,20,90);
    perform pg_temp.chk('P2','Tramo superpuesto: rechazado',false);
  exception when others then perform pg_temp.chk('P2','Tramo superpuesto: rechazado', SQLERRM like 'TRAMO_SUPERPUESTO%', SQLERRM); end;
  begin insert into public.product_variants(product_id,code,name,attributes,min_qty,max_qty,price) values(pimp,'PRUEBA-T4','Color 1 a 10','{"faz":"simple","color":"Color"}',1,10,200);
    perform pg_temp.chk('P2','Mismo intervalo con otras características (color): permitido',true);
  exception when others then perform pg_temp.chk('P2','Mismo intervalo con otras características (color): permitido',false,SQLERRM); end;
  begin update public.product_variants set min_qty=8 where code='PRUEBA-T2';
    perform pg_temp.chk('P2','Editar un tramo para que se pise: rechazado',false);
  exception when others then perform pg_temp.chk('P2','Editar un tramo para que se pise: rechazado', SQLERRM like 'TRAMO_SUPERPUESTO%', SQLERRM); end;
  -- Uso intensivo: 40 ventas seguidas de 10 clientes frecuentes, con 5 reintentos de red.
  select count(*) into c0 from public.customers;
  for k in 1..40 loop
    rq:=gen_random_uuid();
    r:=pg_temp.venta(ven,jsonb_build_object('full_name','PRUEBA E2E Frecuente '||(k%10),'phone','3804 70'||lpad((k%10)::text,4,'0')),p1,null,1+(k%3),500,(1+(k%3))*500*(k%2),m_cash,rq);
    if not pg_temp.si(r) then perform pg_temp.chk('I','Venta '||k,false,r::text); end if;
    if k%8=0 then r:=pg_temp.venta(ven,jsonb_build_object('full_name','PRUEBA E2E Frecuente '||(k%10),'phone','3804 70'||lpad((k%10)::text,4,'0')),p1,null,1+(k%3),500,(1+(k%3))*500*(k%2),m_cash,rq); end if;
  end loop;
  perform pg_temp.chk('I','40 ventas de 10 clientes: exactamente 10 clientes nuevos', (select count(*) from public.customers)=c0+10, ((select count(*) from public.customers)-c0)::text);
  select count(*) into n from public.orders o join public.customers c on c.id=o.customer_id where c.full_name like 'PRUEBA E2E Frecuente %';
  perform pg_temp.chk('I','40 pedidos (los reintentos no duplican)', n=40, n::text);
  perform pg_temp.chk('I','Cada cliente acumula 4 compras', not exists(select 1 from public.customers c where c.full_name like 'PRUEBA E2E Frecuente %' group by c.id having (select count(*) from public.orders o where o.customer_id=c.id)<>4));
  perform pg_temp.chk('I','Pagos: uno por venta cobrada, sin duplicados', (select count(*) from public.payments y join public.orders o on o.id=y.order_id join public.customers c on c.id=o.customer_id where c.full_name like 'PRUEBA E2E Frecuente %')=20);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');
  perform pg_temp.chk('I','Producción recibe solo las 20 ventas pagadas, no los 20 presupuestos', (select count(distinct i.order_id) from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id join public.orders o on o.id=i.order_id join public.customers c on c.id=o.customer_id where c.full_name like 'PRUEBA E2E Frecuente %')=20);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS OPERACION DE MOSTRADOR'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
