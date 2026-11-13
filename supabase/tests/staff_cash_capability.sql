-- SISTEMA FORMA | Permisos combinados vendedor + caja. Base local de pruebas, datos ficticios, transacción REVERTIDA.
-- Requiere el entorno simulado de Supabase y las migraciones previas. Aplica 20261113120000 dentro de la transacción.
\set ON_ERROR_STOP off
begin;
create temp table t_resultado(n serial, prueba text, ok boolean, detalle text) on commit drop;
create function pg_temp.como(p_rol text, p_uid uuid, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text,''), true);
  begin
    execute format('set local role %I', p_rol); execute p_sql into v; reset role;
    return jsonb_build_object('ok',true,'r',v);
  exception when others then return jsonb_build_object('ok',false,'estado',SQLSTATE,'error',SQLERRM);
  end;
end $f$;
create function pg_temp.chk(p text, ok boolean, d text default null) returns void language sql as $f$
  insert into t_resultado(prueba,ok,detalle) values(p, coalesce(ok,false), d);
$f$;
create function pg_temp.denegado(r jsonb) returns boolean language sql as $f$ select not (r->>'ok')::boolean and r->>'estado' in ('42501') $f$;
create temp table t_ids(k text primary key, v uuid) on commit drop;

-- Datos ficticios y estado ANTES de la migración (caja abierta por otro turno no debe existir en la base de prueba).
do $t$
declare a uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  p uuid:=gen_random_uuid(); d uuid:=gen_random_uuid(); rp uuid:=gen_random_uuid(); si uuid:=gen_random_uuid(); r jsonb;
begin
  insert into auth.users(id,email) values(a,'admin@prueba.invalid'),(v,'vendedora.caja@prueba.invalid'),(s2,'ventas2@prueba.invalid'),
    (c,'caja@prueba.invalid'),(p,'produccion@prueba.invalid'),(d,'reparto@prueba.invalid'),(rp,'preventista@prueba.invalid'),(si,'inactivo@prueba.invalid');
  update public.profiles set role='admin' where id=a;
  update public.profiles set role='seller' where id in (v,s2);
  update public.profiles set role='seller', active=false where id=si;
  update public.profiles set role='cashier' where id=c;
  update public.profiles set role='production' where id=p;
  update public.profiles set role='delivery' where id=d;
  update public.profiles set role='representative' where id=rp;
  insert into t_ids values('a',a),('v',v),('s2',s2),('c',c),('p',p),('d',d),('rp',rp),('si',si);
  r:=pg_temp.como('authenticated',v,'select public.forma_cash_snapshot()');
  perform pg_temp.chk('ANTES: un vendedor no opera caja', pg_temp.denegado(r), r::text);
  perform pg_temp.chk('Base de prueba sin caja abierta', not exists(select 1 from public.forma_cash_shifts where closed_at is null));
end $t$;

\qecho '>> Aplicando 20261113120000 (dos veces: idempotencia)'
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113120000_forma_staff_cash_capability.sql
\i C:/Users/User/Downloads/SISTEMAFORMA-desarrollo-sprint-02-consolidacion/supabase/migrations/20261113120000_forma_staff_cash_capability.sql

do $t$
declare a uuid:=(select t.v from t_ids t where t.k='a'); ven uuid:=(select t.v from t_ids t where t.k='v'); s2 uuid:=(select t.v from t_ids t where t.k='s2');
  c uuid:=(select t.v from t_ids t where t.k='c'); p uuid:=(select t.v from t_ids t where t.k='p'); d uuid:=(select t.v from t_ids t where t.k='d');
  rp uuid:=(select t.v from t_ids t where t.k='rp'); si uuid:=(select t.v from t_ids t where t.k='si');
  r jsonb; shift uuid; m_cash uuid; prod uuid; o uuid; payload jsonb; u text;
begin
  select id into m_cash from public.payment_methods where code='cash';
  -- Nadie puede otorgarse el permiso por su cuenta.
  r:=pg_temp.como('authenticated',ven,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',ven,'cash'));
  perform pg_temp.chk('El vendedor no puede habilitarse caja a sí mismo', pg_temp.denegado(r), r::text);
  r:=pg_temp.como('authenticated',c,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',ven,'cash'));
  perform pg_temp.chk('Caja no puede otorgar permisos', pg_temp.denegado(r), r::text);
  r:=pg_temp.como('authenticated',ven,format('with x as (insert into public.forma_staff_capabilities(user_id,capability,granted_by) values(%L,%L,%L) returning 1) select to_jsonb(count(*)) from x',ven,'cash',ven));
  perform pg_temp.chk('Sin inserción directa en la tabla de permisos', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ven,'select to_jsonb(count(*)) from public.forma_staff_capabilities');
  perform pg_temp.chk('Sin lectura directa de la tabla de permisos', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ven,format('with x as (update public.profiles set role=%L where id=%L returning 1) select to_jsonb(count(*)) from x','cashier',ven));
  perform pg_temp.chk('El vendedor no puede cambiar su propio rol', not (r->>'ok')::boolean or (r->>'r')::int=0, r::text);
  r:=pg_temp.como('anon',null,'select public.forma_can_operate_cash()');
  perform pg_temp.chk('Sin sesión no se ejecutan las funciones de permisos', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ven,'select public.forma_admin_staff_capabilities()');
  perform pg_temp.chk('El vendedor no lista permisos', pg_temp.denegado(r), r::text);

  -- Solo vendedores activos.
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',rp,'cash'));
  perform pg_temp.chk('Una preventista no puede recibir permiso de caja', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',p,'cash'));
  perform pg_temp.chk('Producción no puede recibir permiso de caja', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',si,'cash'));
  perform pg_temp.chk('Un vendedor inactivo no puede recibir permiso de caja', not (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',ven,'otro'));
  perform pg_temp.chk('Permiso desconocido rechazado', not (r->>'ok')::boolean, r::text);

  -- Admin habilita a la vendedora (dos veces: un solo permiso vigente, con registro de quién lo otorgó).
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',ven,'cash'));
  perform pg_temp.chk('Admin habilita caja a la vendedora', (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,true)',ven,'cash'));
  perform pg_temp.chk('Habilitar dos veces deja un solo permiso vigente, con autor registrado',
    (select count(*) from public.forma_staff_capabilities where user_id=ven and revoked_at is null)=1
    and (select granted_by from public.forma_staff_capabilities where user_id=ven and revoked_at is null)=a, r::text);
  r:=pg_temp.como('authenticated',a,'select public.forma_admin_staff_capabilities()');
  perform pg_temp.chk('Admin ve el permiso en la lista', exists(select 1 from jsonb_array_elements(r->'r') x where x->>'user_id'=ven::text and x->>'capability'='cash'), r::text);

  r:=pg_temp.como('authenticated',ven,'select to_jsonb(public.forma_can_operate_cash())');
  perform pg_temp.chk('La vendedora habilitada opera caja', (r->>'r')::boolean, r::text);
  r:=pg_temp.como('authenticated',s2,'select to_jsonb(public.forma_can_operate_cash())');
  perform pg_temp.chk('Otro vendedor sin permiso sigue sin caja', not (r->>'r')::boolean, r::text);
  r:=pg_temp.como('authenticated',s2,'select public.forma_cash_open(0)');
  perform pg_temp.chk('Otro vendedor sin permiso no abre caja', pg_temp.denegado(r), r::text);

  -- Circuito completo de caja con la vendedora habilitada.
  r:=pg_temp.como('authenticated',ven,'select public.forma_cash_open(1000)');
  shift:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('La vendedora abre caja con 1000', (r->>'ok')::boolean and (select opened_by=ven from public.forma_cash_shifts where id=shift), r::text);
  insert into public.products(master_code,name,slug,base_price) values('PRUEBA-VC','Producto vendedora caja','producto-vendedora-caja',2000) returning id into prod;
  payload:=jsonb_build_object('customer',jsonb_build_object('full_name','Cliente VC'),'order',jsonb_build_object('status','presupuesto','delivery_type','retiro','paid_amount',2000),
    'payment_method_id',m_cash,'items',jsonb_build_array(jsonb_build_object('product_id',prod,'quantity',1,'unit_price',2000,'line_total',2000)));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_create_order(%L::jsonb,%L::uuid)',payload,gen_random_uuid()));
  o:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('La vendedora sigue vendiendo: pedido con cobro en efectivo de 2000', (r->>'ok')::boolean and (r->'r'->>'paid_amount')::numeric=2000, r::text);
  perform pg_temp.chk('El cobro entra a su turno de caja', exists(select 1 from public.forma_cash_movements m join public.payments y on y.id=m.payment_id where y.order_id=o and m.shift_id=shift and m.amount=2000));
  r:=pg_temp.como('authenticated',ven,format('select public.forma_cash_manual(%L::uuid,%L,%s,%L::uuid,%L)',shift,'expense',300,m_cash,'Compra de insumos de prueba'));
  perform pg_temp.chk('La vendedora registra un egreso de 300', (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ven,'select public.forma_cash_snapshot()');
  perform pg_temp.chk('La vendedora consulta la caja', (r->>'ok')::boolean and r->'r'->'shift'->>'id'=shift::text, left(r::text,200));
  r:=pg_temp.como('authenticated',ven,format('select to_jsonb(count(*)) from public.orders where id=%L',o));
  perform pg_temp.chk('La vendedora sigue leyendo pedidos', (r->>'r')::int=1, r::text);
  r:=pg_temp.como('authenticated',ven,format('select public.forma_cash_close(%L::uuid,%s,%L)',shift,2700,'Cierre de prueba'));
  perform pg_temp.chk('La vendedora cierra: esperado 2700 (1000+2000-300), diferencia 0', (r->>'ok')::boolean and (r->'r'->>'expected_cash')::numeric=2700 and (r->'r'->>'difference')::numeric=0, r::text);
  perform pg_temp.chk('El cierre queda a nombre de la vendedora', (select closed_by=ven from public.forma_cash_shifts where id=shift));

  -- El permiso no se extiende a otros módulos.
  r:=pg_temp.como('authenticated',ven,'select public.forma_admin_staff_capabilities()');
  perform pg_temp.chk('Con caja habilitada sigue sin funciones de admin', pg_temp.denegado(r), r::text);

  -- Cambio de rol: el permiso deja de tener efecto.
  update public.profiles set role='representative' where id=ven;
  r:=pg_temp.como('authenticated',ven,'select public.forma_cash_open(0)');
  perform pg_temp.chk('Si deja de ser vendedora, el permiso no tiene efecto', pg_temp.denegado(r), r::text);
  update public.profiles set role='seller', active=false where id=ven;
  r:=pg_temp.como('authenticated',ven,'select public.forma_cash_snapshot()');
  perform pg_temp.chk('Si se desactiva la cuenta, no opera caja', pg_temp.denegado(r), r::text);
  update public.profiles set active=true where id=ven;

  -- Revocación con historial.
  r:=pg_temp.como('authenticated',a,format('select public.forma_admin_set_staff_capability(%L::uuid,%L,false)',ven,'cash'));
  perform pg_temp.chk('Admin quita el permiso', (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',ven,'select public.forma_cash_open(0)');
  perform pg_temp.chk('Sin permiso, la vendedora ya no abre caja', pg_temp.denegado(r), r::text);
  perform pg_temp.chk('El historial conserva quién otorgó y quién quitó', exists(select 1 from public.forma_staff_capabilities where user_id=ven and granted_by=a and revoked_by=a and revoked_at is not null));

  -- Los demás roles no cambian.
  r:=pg_temp.como('authenticated',c,'select public.forma_cash_open(0)');
  shift:=(r->'r'->>'id')::uuid;
  perform pg_temp.chk('Caja sigue abriendo turno', (r->>'ok')::boolean, r::text);
  r:=pg_temp.como('authenticated',a,format('select public.forma_cash_close(%L::uuid,0,null)',shift));
  perform pg_temp.chk('Admin sigue cerrando caja', (r->>'ok')::boolean, r::text);
  foreach u in array array['p','d','rp'] loop
    r:=pg_temp.como('authenticated',(select t.v from t_ids t where t.k=u),'select public.forma_cash_snapshot()');
    perform pg_temp.chk('Sin acceso a caja: '||case u when 'p' then 'producción' when 'd' then 'reparto' else 'preventista' end, pg_temp.denegado(r), r::text);
  end loop;
exception when others then perform pg_temp.chk('ERROR INESPERADO', false, SQLSTATE||' '||SQLERRM);
end $t$;
\qecho '>> RESULTADOS PERMISOS COMBINADOS VENDEDOR + CAJA'
select n, case when ok then 'APROBADA' else 'FALLIDA' end resultado, prueba, coalesce(detalle,'') detalle from t_resultado order by n;
select count(*) filter (where ok) aprobadas, count(*) filter (where not ok) fallidas from t_resultado;
rollback;
