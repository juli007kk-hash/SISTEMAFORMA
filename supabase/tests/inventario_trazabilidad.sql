-- SISTEMA FORMA | Trazabilidad de inventario y costos (20261121120000). Base local, datos ficticios PRUEBA, transacción REVERTIDA.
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
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118130000_forma_price_engine.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261118140000_forma_catalog_admin.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261120120000_forma_recipe_measure_products.sql
-- Movimiento «anterior» (antes de la migración): sin datos nuevos y sin responsable.
create temp table t_previo on commit drop as select gen_random_uuid() item;
insert into public.forma_inventory_items(id,code,name,unit,min_stock,cost) select item,'PRUEBA-TR-ANT','PRUEBA insumo anterior','hoja',0,10 from t_previo;
insert into public.forma_stock_movements(item_id,quantity_delta,reason) select item,100,'stock_inicial' from t_previo;
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261121120000_forma_inventory_traceability.sql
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
  insert into t_resultado(caso,prueba,ok,detalle) values(c, p, coalesce(ok,false), left(d,300)); $f$;
create function pg_temp.si(r jsonb) returns boolean language sql as $f$ select coalesce((r->>'ok')::boolean,false) $f$;
create function pg_temp.err(r jsonb, p text) returns boolean language sql as $f$ select not coalesce((r->>'ok')::boolean,false) and coalesce(r->>'error','') like '%'||p||'%' $f$;

do $t$
declare lulu uuid:=gen_random_uuid(); vani uuid:=gen_random_uuid(); ant uuid:=(select item from t_previo); i uuid; r jsonb; h jsonb; m uuid; n int;
begin
  insert into auth.users(id,email) values(lulu,'lulu@prueba.invalid'),(vani,'vani@prueba.invalid');
  update public.profiles set role='admin',active=true,display_name='PRUEBA Lulú' where id=lulu;
  update public.profiles set role='seller',active=true,display_name='PRUEBA Vani' where id=vani;

  -- Compatibilidad.
  perform pg_temp.chk('1','Los movimientos anteriores siguen igual (columnas nuevas en blanco) y el stock no cambia',
    (select count(*) from public.forma_stock_movements where item_id=ant and reference is null and unit_cost is null and note is null)=1
    and (select sum(quantity_delta) from public.forma_stock_movements where item_id=ant)=100);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_adjust_stock(%L,-5,''merma'')',ant));
  perform pg_temp.chk('1','La función anterior de movimientos sigue funcionando (merma −5) y guarda el responsable',
    pg_temp.si(r) and (select created_by from public.forma_stock_movements where item_id=ant and reason='merma')=lulu, r::text);

  -- Alta de insumo con costo: queda el costo inicial en el historial.
  r:=pg_temp.como('authenticated',lulu,'select public.forma_inventory_create(''PRUEBA-TR-PAP'',''PRUEBA Papel A4 75 g'',''hoja'',500,10,0)'); i:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('2','Alta de insumo con costo $10: el historial de costos registra el costo inicial y quién lo cargó',
    exists(select 1 from public.forma_cost_history where item_id=i and old_cost is null and new_cost=10 and changed_by=lulu), r::text);

  -- Compra con referencia, costo y nota.
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,1500,''compra'',''FAC A 0001-00012345'',12.5,''3 resmas, proveedor habitual'',false)',i));
  m:=(r->'r'->>'movement_id')::uuid;
  perform pg_temp.chk('3','Compra +1500 con factura, costo unitario $12,50 y nota: todo queda en el movimiento con fecha y responsable',
    pg_temp.si(r) and exists(select 1 from public.forma_stock_movements where id=m and reference='FAC A 0001-00012345' and unit_cost=12.5 and note='3 resmas, proveedor habitual'
      and created_by=lulu and created_at is not null and quantity_delta=1500 and reason='compra'), r::text);
  perform pg_temp.chk('3','Sin pedir actualizar el costo, el costo del insumo sigue en $10', (select cost from public.forma_inventory_items where id=i)=10);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,500,''compra'',''REM 0002-000456'',13,null,true)',i));
  perform pg_temp.chk('3','Compra pidiendo actualizar el costo: el insumo pasa a $13 y el historial guarda $10 → $13 con el movimiento y el responsable',
    pg_temp.si(r) and (select cost from public.forma_inventory_items where id=i)=13
    and exists(select 1 from public.forma_cost_history h join public.forma_stock_movements s on s.id=h.movement_id where h.item_id=i and h.old_cost=10 and h.new_cost=13 and h.changed_by=lulu and s.reference='REM 0002-000456'), r::text);
  -- Edición del costo desde la pantalla (PATCH con la sesión de administración).
  r:=pg_temp.como('authenticated',lulu,format('with u as (update public.forma_inventory_items set cost=14.25 where id=%L returning id) select to_jsonb((select id from u))',i));
  perform pg_temp.chk('4','Editar el costo desde la pantalla queda en el historial: $13 → $14,25 con el responsable',
    pg_temp.si(r) and exists(select 1 from public.forma_cost_history where item_id=i and old_cost=13 and new_cost=14.25 and changed_by=lulu and movement_id is null), r::text);
  r:=pg_temp.como('authenticated',lulu,format('with u as (update public.forma_inventory_items set min_stock=600 where id=%L returning id) select to_jsonb((select id from u))',i));
  perform pg_temp.chk('4','Editar otros datos (mínimo) sin cambiar el costo no agrega historial de costos',
    pg_temp.si(r) and (select count(*) from public.forma_cost_history where item_id=i)=3);

  -- Historial para la pantalla.
  h:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_history(%L,50)',i))->'r';
  perform pg_temp.chk('5','Historial: muestra responsable, referencia, costo y nota de cada movimiento',
    jsonb_array_length(h->'movements')=2 and (select count(*) from jsonb_array_elements(h->'movements') x where x->>'responsible'='PRUEBA Lulú')=2
    and exists(select 1 from jsonb_array_elements(h->'movements') x where x->>'reference'='FAC A 0001-00012345' and (x->>'unit_cost')::numeric=12.5 and x->>'note'='3 resmas, proveedor habitual'), h::text);
  perform pg_temp.chk('5','Historial: muestra los cambios de costo con responsable y la referencia de la compra que lo cambió',
    jsonb_array_length(h->'costs')=3 and exists(select 1 from jsonb_array_elements(h->'costs') x where (x->>'old_cost')::numeric=10 and (x->>'new_cost')::numeric=13 and x->>'reference'='REM 0002-000456' and x->>'responsible'='PRUEBA Lulú'), h::text);
  h:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_history(%L,50)',ant))->'r';
  perform pg_temp.chk('5','Movimientos anteriores sin responsable se muestran como «Sistema»',
    exists(select 1 from jsonb_array_elements(h->'movements') x where x->>'reason'='stock_inicial' and x->>'responsible'='Sistema')
    and exists(select 1 from jsonb_array_elements(h->'movements') x where x->>'reason'='merma' and x->>'responsible'='PRUEBA Lulú'), h::text);

  -- Validaciones.
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,-10,''merma'',null,5,null,false)',i));
  perform pg_temp.chk('6','El costo unitario no se acepta en una salida', pg_temp.err(r,'solo en entradas'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,10,''compra'',null,-1,null,false)',i));
  perform pg_temp.chk('6','Costo negativo rechazado', pg_temp.err(r,'Costo unitario inválido'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,10,''compra'',null,null,null,true)',i));
  perform pg_temp.chk('6','Actualizar costo sin indicar costo: rechazado', pg_temp.err(r,'indicá el costo'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,10,''compra'',%L,null,null,false)',i,repeat('x',81)));
  perform pg_temp.chk('6','Referencia de más de 80 caracteres: rechazada', pg_temp.err(r,'80 caracteres'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,10,''regalo'',null,null,null,false)',i));
  perform pg_temp.chk('6','Motivo inexistente: rechazado', pg_temp.err(r,'Motivo'), r::text);
  r:=pg_temp.como('authenticated',lulu,format('select public.forma_inventory_move(%L,-999999,''merma'',null,null,null,false)',i));
  perform pg_temp.chk('6','Salida mayor al stock: rechazada y sin movimiento', pg_temp.err(r,'Stock insuficiente') and (select count(*) from public.forma_stock_movements where item_id=i)=2, r::text);
  begin
    insert into public.forma_stock_movements(item_id,quantity_delta,reason,unit_cost) values(i,-1,'merma',5);
    perform pg_temp.chk('6','La base tampoco acepta un costo en una salida', false);
  exception when check_violation then perform pg_temp.chk('6','La base tampoco acepta un costo en una salida', true); end;

  -- Permisos.
  r:=pg_temp.como('authenticated',vani,format('select public.forma_inventory_move(%L,10,''compra'',null,null,null,false)',i));
  perform pg_temp.chk('7','Ventas no registra movimientos de inventario', pg_temp.err(r,'No autorizado'), r::text);
  r:=pg_temp.como('authenticated',vani,format('select public.forma_inventory_history(%L,50)',i));
  perform pg_temp.chk('7','Ventas no consulta el historial ni los costos', pg_temp.err(r,'No autorizado'), r::text);
  r:=pg_temp.como('authenticated',lulu,'select to_jsonb(count(*)) from public.forma_cost_history');
  perform pg_temp.chk('7','El historial de costos no se lee directo de la tabla (solo por la función de administración)', not pg_temp.si(r), r::text);
  perform pg_temp.chk('7','Sin sesión no se ejecutan las funciones nuevas',
    not has_function_privilege('anon','public.forma_inventory_move(uuid,numeric,text,text,numeric,text,boolean)','EXECUTE')
    and not has_function_privilege('anon','public.forma_inventory_history(uuid,integer)','EXECUTE')
    and not has_function_privilege('authenticated','public.forma_log_cost_change()','EXECUTE'));
  r:=pg_temp.como('authenticated',lulu,'select public.forma_inventory_reconcile()');
  perform pg_temp.chk('8','La auditoría de inventario sigue sin inconsistencias', pg_temp.si(r) and (r->'r'->>'negative_stock')::int=0, r::text);
exception when others then perform pg_temp.chk('ERROR','ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS TRAZABILIDAD DE INVENTARIO Y COSTOS'
select n, caso, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
