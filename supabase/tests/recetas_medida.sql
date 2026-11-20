-- SISTEMA FORMA | Recetas de encuadernados (productos por medida) con pedidos reales del puesto. Base local, datos ficticios PRUEBA, transacción REVERTIDA.
-- Verifica 20261120120000: una copia encuadernada de 19 hojas consume 1 espiral (no 19), con una y varias copias, espiral y wire-o,
-- base «unidad» y «hoja física», falta de stock, sin descuentos duplicados y sin cambios para impresiones ni recetas existentes.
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
-- Estado ANTES de la corrección: se guarda la cantidad que habría consumido la versión anterior.
create temp table t_antes on commit drop as select public.forma_recipe_quantity('unidad',19,'{"hojas_por_copia":19}'::jsonb) espiral_unidad_antes;
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261120120000_forma_recipe_measure_products.sql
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
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.stock(p_item uuid) returns numeric language sql as $f$ select coalesce(sum(quantity_delta),0) from public.forma_stock_movements where item_id=p_item $f$;
create function pg_temp.trabajo(p_order uuid, p_code text, p_n int default 1) returns uuid language sql as $f$
  select j.id from public.forma_production_jobs j join public.order_items i on i.id=j.order_item_id
  where i.order_id=p_order and i.product_code=p_code order by i.configuration->>'copia', i.id offset p_n-1 limit 1 $f$;

do $t$
declare lulu uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); prd uuid:=gen_random_uuid();
  esp constant uuid:='11bad56a-a362-4c1c-b58e-9cdf404275fa'; wo constant uuid:='ce0c2471-7e10-46cf-a436-7b082b1cbd03'; imp constant uuid:='99514f04-18ec-47bf-ad7b-93bde1cd8ca3';
  v_imp constant uuid:='543f5f74-a115-4cd8-8d9a-10b157457f33';
  i_esp uuid; i_tapa uuid; i_hilo uuid; i_wo uuid; i_hoja uuid; i_toner uuid; sv uuid; r jsonb; o1 uuid; o2 uuid; j uuid; n int; tr uuid; ef uuid;
begin
  insert into auth.users(id,email) values(lulu,'lulu@prueba.invalid'),(vani,'vani@prueba.invalid'),(prd,'produccion@prueba.invalid');
  update public.profiles set role='admin',active=true where id=lulu;
  update public.profiles set role='seller',active=true where id=vani;
  update public.profiles set role='production',active=true where id=prd;
  perform pg_temp.como('authenticated',lulu,format('select public.forma_admin_set_staff_capability(%L::uuid,''cash'',true)',vani));
  r:=pg_temp.como('authenticated',vani,'select public.forma_cash_open(5000)'); sv:=(r->'r'->>'id')::uuid;
  select id into tr from public.payment_methods where code='transfer';
  -- Insumos FICTICIOS con su conteo (solo en esta transacción).
  i_esp:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-ESP'',''PRUEBA Espiral A4'',''unidades'',0,null,10)')->'r'->>'id')::uuid;
  i_tapa:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-TAPA'',''PRUEBA Tapa transparente'',''unidades'',0,null,100)')->'r'->>'id')::uuid;
  i_hilo:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-HOJA-ENC'',''PRUEBA Insumo por hoja encuadernada'',''unidades'',0,null,100)')->'r'->>'id')::uuid;
  i_wo:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-WO'',''PRUEBA Anillo wire-o A4'',''unidades'',0,null,1)')->'r'->>'id')::uuid;
  i_hoja:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-A4'',''PRUEBA Hoja A4'',''hojas'',0,null,1000)')->'r'->>'id')::uuid;
  i_toner:=(pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-TONER'',''PRUEBA Tóner por cara'',''caras'',0,null,1000)')->'r'->>'id')::uuid;
  -- Recetas: espiral = 1 espiral + 2 tapas por copia (unidad) + 0,5 por hoja encuadernada (hoja física);
  -- wire-o = 1 anillo por copia; impresión A4 B/N doble = 1 hoja por hoja física + 1 tóner por cara (unidad).
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,null,%L,1)',esp,i_esp));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,null,%L,2)',esp,i_tapa));
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,null,%L,0.5)',esp,i_hilo));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_set_basis(%L,''hoja_fisica'')',r->'r'->>'id'));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,null,%L,1)',wo,i_wo));
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_imp,i_hoja));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_set_basis(%L,''hoja_fisica'')',r->'r'->>'id'));
  perform pg_temp.como('authenticated',lulu,format('select public.forma_recipe_save(%L,%L,%L,1)',imp,v_imp,i_toner));
  perform pg_temp.chk('0','Recetas cargadas desde las funciones de pantalla (6)', (select count(*) from public.forma_material_recipes where item_id in (i_esp,i_tapa,i_hilo,i_wo,i_hoja,i_toner))=6);

  -- Pedido 1: el mismo que armó el puesto (111 caras + 3 copias anilladas de 19 hojas), cobrado por transferencia.
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',replace(replace($p${"customer":{"id":null,"full_name":"PRUEBA Recetas","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":9552,"surcharge_amount":0,"installments":false,"total":9552,"deposit_required":9552,"paid_amount":9552,"balance_due":0,"notes":null},"items":[{"product_id":"99514f04-18ec-47bf-ad7b-93bde1cd8ca3","variant_id":"543f5f74-a115-4cd8-8d9a-10b157457f33","product_name":"Impresiones A4","product_code":"210114","configuration":{"faz":"doble","color":"B/N","archivos":2,"paginas_por_archivo":"12 + 25","paginas_por_copia":37,"copias":3,"caras":111,"hojas_por_copia":19,"hojas_fisicas":57,"trabajo":1,"parte":"principal"},"quantity":111,"unit_price":32,"line_total":3552,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"1 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"2 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null},{"product_id":"11bad56a-a362-4c1c-b58e-9cdf404275fa","variant_id":"4c7b8344-76d3-485d-8839-6e6d708645b8","product_name":"Encuadernado espiral","product_code":"430101","configuration":{"tamano":"A4","hojas_por_copia":19,"copia":"3 de 3","trabajo":1,"parte":"terminación"},"quantity":19,"unit_price":2000,"line_total":2000,"is_quote":false,"notes":null}],"payment_method_id":"MP","cash_shift_id":"SV"}$p$,'"MP"','"'||tr||'"'),'"SV"','"'||sv||'"'),gen_random_uuid()));
  o1:=(r->'r'->>'id')::uuid;
  -- Pedido 2: wire-o A4, 2 copias de 50 hojas ($6.400), cuando solo hay 1 anillo.
  r:=pg_temp.como('authenticated',vani,format('select public.forma_create_order(%L::jsonb,%L::uuid)',replace(replace($p${"customer":{"id":null,"full_name":"PRUEBA Recetas","phone":null,"instagram":null,"email":null,"address":null},"order":{"status":"confirmado","delivery_type":"retiro","delivery_amount":0,"subtotal":6400,"surcharge_amount":0,"installments":false,"total":6400,"deposit_required":6400,"paid_amount":6400,"balance_due":0,"notes":null},"items":[{"product_id":"ce0c2471-7e10-46cf-a436-7b082b1cbd03","variant_id":"d2987626-6ac2-40a6-aa77-a19512f0cf65","product_name":"Wire-O","product_code":"440101","configuration":{"tamano":"A4","hojas_por_copia":50,"copia":"1 de 2","trabajo":1,"parte":"terminación"},"quantity":50,"unit_price":3200,"line_total":3200,"is_quote":false,"notes":null},{"product_id":"ce0c2471-7e10-46cf-a436-7b082b1cbd03","variant_id":"d2987626-6ac2-40a6-aa77-a19512f0cf65","product_name":"Wire-O","product_code":"440101","configuration":{"tamano":"A4","hojas_por_copia":50,"copia":"2 de 2","trabajo":1,"parte":"terminación"},"quantity":50,"unit_price":3200,"line_total":3200,"is_quote":false,"notes":null}],"payment_method_id":"MP","cash_shift_id":"SV"}$p$,'"MP"','"'||tr||'"'),'"SV"','"'||sv||'"'),gen_random_uuid()));
  o2:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('0','Pedidos del puesto aceptados por el servidor (impresión + 3 espirales; 2 wire-o)', o1 is not null and o2 is not null, r::text);
  perform pg_temp.como('authenticated',prd,'select public.forma_production_board()');

  -- Vista previa de producción: una copia de 19 hojas pide 1 espiral, 2 tapas y 9,5 por hoja.
  r:=(pg_temp.como('authenticated',prd,'select public.forma_recipe_job_preview()')->'r');
  perform pg_temp.chk('1','Vista previa: una copia de 19 hojas requiere 1 espiral (antes: '||(select espiral_unidad_antes from t_antes)||'), 2 tapas y 9,5 por hoja encuadernada',
    exists(select 1 from jsonb_array_elements(r) e where e->>'job_id'=pg_temp.trabajo(o1,'430101',1)::text
      and (select (m->>'required')::numeric from jsonb_array_elements(e->'materials') m where m->>'id'=i_esp::text)=1
      and (select (m->>'required')::numeric from jsonb_array_elements(e->'materials') m where m->>'id'=i_tapa::text)=2
      and (select (m->>'required')::numeric from jsonb_array_elements(e->'materials') m where m->>'id'=i_hilo::text)=9.5), r::text);

  -- Una copia.
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o1,'430101',1)));
  perform pg_temp.chk('1','Una copia de 19 hojas terminada: espiral 10 → 9, tapas 100 → 98, por hoja 100 → 90,5', pg_temp.si(r)
    and pg_temp.stock(i_esp)=9 and pg_temp.stock(i_tapa)=98 and pg_temp.stock(i_hilo)=90.5, r::text||' esp='||pg_temp.stock(i_esp));
  -- Varias copias.
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o1,'430101',2)));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o1,'430101',3)));
  perform pg_temp.chk('2','Tres copias anilladas: 3 espirales (10 → 7), 6 tapas (100 → 94), 28,5 por hoja (100 → 71,5)', pg_temp.si(r)
    and pg_temp.stock(i_esp)=7 and pg_temp.stock(i_tapa)=94 and pg_temp.stock(i_hilo)=71.5, 'esp='||pg_temp.stock(i_esp)||' tapa='||pg_temp.stock(i_tapa)||' hilo='||pg_temp.stock(i_hilo));
  perform pg_temp.chk('2','La constancia del consumo registra cantidad de consumo 1 (unidad) y 19 (hoja física) en cada copia',
    (select count(*) from public.forma_recipe_job_applications a, jsonb_array_elements(a.recipe_snapshot) s
      where a.job_id in (pg_temp.trabajo(o1,'430101',1),pg_temp.trabajo(o1,'430101',2),pg_temp.trabajo(o1,'430101',3))
        and ((s->>'basis'='unidad' and (s->>'consumption_quantity')::numeric=1) or (s->>'basis'='hoja_fisica' and (s->>'consumption_quantity')::numeric=19)))=9);
  -- Impresión (no es por medida): sin cambios.
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o1,'210114',1)));
  perform pg_temp.chk('3','Impresión sin cambios: 57 hojas físicas (1000 → 943) y 111 caras de tóner (1000 → 889)', pg_temp.si(r)
    and pg_temp.stock(i_hoja)=943 and pg_temp.stock(i_toner)=889, r::text);
  perform pg_temp.chk('3','El pedido queda «listo» al terminar los 4 trabajos', (select status from public.orders where id=o1)='listo');

  -- Wire-o y falta de stock.
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o2,'440101',1)));
  perform pg_temp.chk('4','Wire-O, primera copia de 50 hojas: consume 1 anillo (1 → 0), no 50', pg_temp.si(r) and pg_temp.stock(i_wo)=0, r::text);
  j:=pg_temp.trabajo(o2,'440101',2);
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',j));
  perform pg_temp.chk('4','Sin anillos: la segunda copia no se puede terminar y lo informa', not pg_temp.si(r) and coalesce(r->>'error','') like '%Stock insuficiente%PRUEBA Anillo wire-o A4%', r::text);
  perform pg_temp.chk('4','Tras el rechazo no queda nada a medias: trabajo sin terminar, stock 0, sin consumo ni constancia',
    (select status from public.forma_production_jobs where id=j)<>'completed' and pg_temp.stock(i_wo)=0
    and not exists(select 1 from public.forma_production_material_usages where job_id=j) and not exists(select 1 from public.forma_recipe_job_applications where job_id=j));
  -- Se repone y se termina.
  perform pg_temp.como('authenticated',lulu,format('select public.forma_inventory_adjust_stock(%L,5,''compra'')',i_wo));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',j));
  perform pg_temp.chk('4','Con la compra registrada (+5) la segunda copia se termina: 5 → 4', pg_temp.si(r) and pg_temp.stock(i_wo)=4, r::text);

  -- Sin descuentos duplicados.
  n:=(select count(*) from public.forma_stock_movements where item_id in (i_esp,i_tapa,i_hilo,i_wo,i_hoja,i_toner));
  r:=pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o1,'430101',1)));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''in_progress'')',pg_temp.trabajo(o2,'440101',1)));
  perform pg_temp.como('authenticated',prd,format('select public.forma_production_update(%L,''completed'')',pg_temp.trabajo(o2,'440101',1)));
  perform public.forma_apply_job_recipe(pg_temp.trabajo(o1,'430101',2));
  perform pg_temp.chk('5','Volver a terminar, reabrir y terminar otra vez, o reaplicar la receta no descuenta de nuevo',
    (select count(*) from public.forma_stock_movements where item_id in (i_esp,i_tapa,i_hilo,i_wo,i_hoja,i_toner))=n and pg_temp.stock(i_esp)=7 and pg_temp.stock(i_wo)=4,
    'movimientos='||n);
  perform pg_temp.chk('5','Conciliación de inventario sin inconsistencias (consumos mal vinculados, repetidos, saldos negativos)',
    (select (x->>'mismatched_usages')::int=0 and (x->>'duplicate_requests')::int=0 and (x->>'negative_stock')::int=0
     from (select (pg_temp.como('authenticated',lulu,'select public.forma_inventory_reconcile()')->'r') x) q));

  -- Compatibilidad.
  perform pg_temp.chk('6','La función anterior (3 datos) sigue igual para pedidos y pantallas existentes',
    public.forma_recipe_quantity('unidad',19,'{"hojas_por_copia":19}'::jsonb)=(select espiral_unidad_antes from t_antes)
    and public.forma_recipe_quantity('hoja_fisica',111,'{"hojas_fisicas":57}'::jsonb)=57);
  perform pg_temp.chk('6','Productos que no son por medida: la versión nueva da lo mismo que la anterior (unidad y hoja física)',
    public.forma_recipe_quantity('unidad',111,'{"hojas_fisicas":57}'::jsonb,imp)=111 and public.forma_recipe_quantity('hoja_fisica',111,'{"hojas_fisicas":57}'::jsonb,imp)=57
    and public.forma_recipe_quantity('unidad',15,'{}'::jsonb,'17c42033-4e90-4e0b-a358-32b557a0a979')=15);
  perform pg_temp.chk('6','Hoja física en encuadernados sin dato de hojas: usa la medida del renglón',
    public.forma_recipe_quantity('hoja_fisica',40,'{}'::jsonb,esp)=40 and public.forma_recipe_quantity('unidad',40,'{}'::jsonb,wo)=1);
  perform pg_temp.chk('6','La versión nueva no se puede ejecutar sin sesión; aplicar receta sigue siendo interna',
    not has_function_privilege('anon','public.forma_recipe_quantity(text,numeric,jsonb,uuid)','EXECUTE')
    and not has_function_privilege('authenticated','public.forma_apply_job_recipe(uuid)','EXECUTE'));
  perform pg_temp.chk('6','Las recetas guardadas no cambiaron (cantidades y bases)',
    (select count(*) from public.forma_material_recipes where item_id in (i_esp,i_tapa,i_hilo,i_wo,i_hoja,i_toner))=6
    and (select basis from public.forma_material_recipes where item_id=i_hilo)='hoja_fisica' and (select quantity_per_unit from public.forma_material_recipes where item_id=i_tapa)=2);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS RECETAS DE ENCUADERNADOS'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
