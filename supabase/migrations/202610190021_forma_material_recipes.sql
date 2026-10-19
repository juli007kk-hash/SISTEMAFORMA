-- SISTEMA FORMA / Recetas de insumos por producto o variante.
-- Configuración explícita; nunca descuenta stock sin receta y finalización.
create table if not exists public.forma_material_recipes (
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.products(id),
 variant_id uuid references public.product_variants(id),
 item_id uuid not null references public.forma_inventory_items(id),
 quantity_per_unit numeric(16,3) not null check (quantity_per_unit>0 and quantity_per_unit<=100000000),
 updated_by uuid references public.profiles(id),
 updated_at timestamptz not null default now()
);
create unique index if not exists forma_recipe_product_item_unique on public.forma_material_recipes(product_id,item_id) where variant_id is null;
create unique index if not exists forma_recipe_variant_item_unique on public.forma_material_recipes(variant_id,item_id) where variant_id is not null;
create table if not exists public.forma_recipe_job_applications (
 job_id uuid primary key references public.forma_production_jobs(id),
 applied_at timestamptz not null default now(),
 applied_by uuid references public.profiles(id),
 recipe_snapshot jsonb not null default '[]'::jsonb
);
alter table public.forma_material_recipes enable row level security;
alter table public.forma_recipe_job_applications enable row level security;
revoke all on public.forma_material_recipes,public.forma_recipe_job_applications from anon,authenticated;

create or replace function public.forma_recipe_catalog()
returns jsonb language plpgsql stable security definer set search_path=public,pg_temp
as $function$
declare v_data jsonb;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración configura recetas' using errcode='42501'; end if;
 select jsonb_build_object(
 'products',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'code',master_code) order by name),'[]'::jsonb) from public.products where active),
 'variants',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'product_id',product_id,'name',name,'code',code) order by name),'[]'::jsonb) from public.product_variants where active),
 'materials',(select coalesce(jsonb_agg(to_jsonb(i) order by i.name),'[]'::jsonb) from (
   select a.id,a.name,a.code,a.unit,a.min_stock,a.cost,coalesce(sum(m.quantity_delta),0) stock
   from public.forma_inventory_items a left join public.forma_stock_movements m on m.item_id=a.id
   where a.active group by a.id,a.name,a.code,a.unit,a.min_stock,a.cost
 ) i),
 'recipes',(select coalesce(jsonb_agg(to_jsonb(r) order by r.updated_at desc),'[]'::jsonb) from public.forma_material_recipes r)
 ) into v_data;
 return v_data;
end $function$;

create or replace function public.forma_recipe_save(
 p_product_id uuid,p_variant_id uuid,p_item_id uuid,p_quantity_per_unit numeric
) returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $function$
declare v_id uuid;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración configura recetas' using errcode='42501'; end if;
 if not exists(select 1 from public.products where id=p_product_id and active) then raise exception 'Producto inválido'; end if;
 if p_variant_id is not null and not exists(select 1 from public.product_variants where id=p_variant_id and product_id=p_product_id and active)
 then raise exception 'Variante inválida para este producto'; end if;
 if not exists(select 1 from public.forma_inventory_items where id=p_item_id and active) then raise exception 'Insumo inexistente o inactivo'; end if;
 if p_quantity_per_unit is null or p_quantity_per_unit<0 or p_quantity_per_unit<>trunc(p_quantity_per_unit,3) or p_quantity_per_unit>100000000
 then raise exception 'Cantidad inválida (máximo tres decimales)'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_product_id::text||coalesce(p_variant_id::text,'general')||p_item_id::text,0));
 select id into v_id from public.forma_material_recipes
 where product_id=p_product_id and variant_id is not distinct from p_variant_id and item_id=p_item_id for update;
 if p_quantity_per_unit=0 then
   if v_id is not null then delete from public.forma_material_recipes where id=v_id; end if;
   return jsonb_build_object('deleted',true);
 end if;
 if v_id is null then
   insert into public.forma_material_recipes(product_id,variant_id,item_id,quantity_per_unit,updated_by)
   values(p_product_id,p_variant_id,p_item_id,p_quantity_per_unit,auth.uid()) returning id into v_id;
 else
   update public.forma_material_recipes set quantity_per_unit=p_quantity_per_unit,updated_by=auth.uid(),updated_at=now() where id=v_id;
 end if;
 return jsonb_build_object('id',v_id,'quantity_per_unit',p_quantity_per_unit);
end $function$;

-- Previsualización: la receta específica de variante prevalece sobre la general del producto
-- para todo el trabajo. Los consumos manuales ya registrados se descuentan de la necesidad.
create or replace function public.forma_recipe_job_preview()
returns jsonb language plpgsql stable security definer set search_path=public,pg_temp
as $function$
declare v_data jsonb;
begin
 if public.forma_current_role() not in ('admin','seller','production') then raise exception 'Sin permiso de producción' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'job_id',j.id,'configured',exists(select 1 from public.forma_material_recipes r where r.product_id=oi.product_id and
   (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))),
 'already_applied',exists(select 1 from public.forma_recipe_job_applications a where a.job_id=j.id),
 'materials',coalesce((select jsonb_agg(jsonb_build_object(
   'id',r.item_id,'name',m.name,'unit',m.unit,
   'required',round(r.quantity_per_unit*oi.quantity,3),
   'manual',coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0),
   'pending',greatest(0,round(r.quantity_per_unit*oi.quantity,3)-coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0)),
   'stock',coalesce((select sum(sm.quantity_delta) from public.forma_stock_movements sm where sm.item_id=r.item_id),0)
 ) order by m.name)
 from public.forma_material_recipes r join public.forma_inventory_items m on m.id=r.item_id
 where r.product_id=oi.product_id and
  (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))
 ),'[]'::jsonb)
 ) order by j.updated_at desc),'[]'::jsonb) into v_data
 from public.forma_production_jobs j join public.order_items oi on oi.id=j.order_item_id
 join public.orders o on o.id=oi.order_id
 where o.status not in ('cancelado','presupuesto','esperando_confirmacion') ;
 return v_data;
end $function$;

-- Interno: se ejecuta dentro de la transacción de finalización, con bloqueo de inventario.
create or replace function public.forma_apply_job_recipe(p_job_id uuid)
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $function$
declare v_job public.forma_production_jobs%rowtype;
 v_oi public.order_items%rowtype;v_order public.orders%rowtype;
 v_rec record;v_before numeric;v_pending numeric;v_used numeric;
 v_move uuid;v_snapshot jsonb:='[]'::jsonb;v_count integer:=0;
begin
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo inexistente'; end if;
 if exists(select 1 from public.forma_recipe_job_applications where job_id=p_job_id) then
  return jsonb_build_object('already_applied',true);
 end if;
 select * into v_oi from public.order_items where id=v_job.order_item_id;
 select * into v_order from public.orders where id=v_oi.order_id for update;
 if v_order.status not in ('confirmado','en_produccion','listo') or v_order.paid_amount<v_order.deposit_required
 then raise exception 'Pedido no habilitado para producción'; end if;
 -- Bloquear las recetas seleccionadas mientras se realiza el consumo.
 for v_rec in
  select r.item_id,r.quantity_per_unit,m.name,m.unit,m.active,m.branch_id
  from public.forma_material_recipes r join public.forma_inventory_items m on m.id=r.item_id
  where r.product_id=v_oi.product_id and
   (r.variant_id=v_oi.variant_id or (r.variant_id is null and not exists(
    select 1 from public.forma_material_recipes x where x.variant_id=v_oi.variant_id)))
  order by r.item_id for share of r
 loop
  v_count:=v_count+1;
  if not v_rec.active then raise exception 'El insumo % está inactivo',v_rec.name; end if;
  if v_rec.branch_id is not null and v_order.branch_id is not null and v_rec.branch_id<>v_order.branch_id
  then raise exception 'El insumo % pertenece a otra sucursal',v_rec.name; end if;
  -- Limita cantidades a la precisión real del inventario.
  if v_rec.quantity_per_unit*v_oi.quantity<>round(v_rec.quantity_per_unit*v_oi.quantity,3)
  then raise exception 'La receta de % necesita más de tres decimales para este pedido',v_rec.name; end if;
  select coalesce(sum(u.quantity),0) into v_used from public.forma_production_material_usages u
  where u.job_id=p_job_id and u.item_id=v_rec.item_id;
  v_pending:=greatest(0,round(v_rec.quantity_per_unit*v_oi.quantity,3)-v_used);
  v_snapshot:=v_snapshot||jsonb_build_array(jsonb_build_object('item_id',v_rec.item_id,'per_unit',v_rec.quantity_per_unit,
    'order_quantity',v_oi.quantity,'required',round(v_rec.quantity_per_unit*v_oi.quantity,3),'already_consumed',v_used,'auto_consumed',v_pending));
  if v_pending>0 then
   perform 1 from public.forma_inventory_items where id=v_rec.item_id for update;
   select coalesce(sum(quantity_delta),0) into v_before from public.forma_stock_movements where item_id=v_rec.item_id;
   if v_before<v_pending then raise exception 'Stock insuficiente para %: requiere % % y hay %',v_rec.name,v_pending,v_rec.unit,v_before; end if;
   insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
   values(v_rec.item_id,-v_pending,'consumo',v_order.id,auth.uid()) returning id into v_move;
   insert into public.forma_production_material_usages(request_key,job_id,item_id,stock_movement_id,quantity,created_by)
   values(gen_random_uuid(),p_job_id,v_rec.item_id,v_move,v_pending,auth.uid());
  end if;
 end loop;
 if v_count>0 then
  insert into public.forma_recipe_job_applications(job_id,applied_by,recipe_snapshot) values(p_job_id,auth.uid(),v_snapshot);
 end if;
 return jsonb_build_object('configured',v_count>0,'items',v_count,'snapshot',v_snapshot);
end $function$;
revoke all on function public.forma_apply_job_recipe(uuid) from public,anon,authenticated;

create or replace function public.forma_production_update(
 p_job_id uuid,p_status text,p_assigned_to uuid default null,p_due_at timestamptz default null,p_notes text default null
) returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $function$
declare v_job public.forma_production_jobs;v_order public.orders;v_old jsonb;v_new jsonb;v_recipe jsonb;
begin
 if public.forma_current_role() not in ('admin','seller','production') then raise exception 'Sin permisos para producción'; end if;
 if p_status not in ('queued','in_progress','proof_pending','approved','completed','blocked') then raise exception 'Estado inválido'; end if;
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo no encontrado'; end if;
 select o.* into v_order from public.orders o join public.order_items i on i.order_id=o.id where i.id=v_job.order_item_id for update of o;
 if v_order.status not in ('confirmado','en_produccion','listo') then raise exception 'Pedido fuera de producción'; end if;
 if v_order.paid_amount<greatest(0,v_order.deposit_required) then raise exception 'El anticipo requerido no está completo'; end if;
 if p_assigned_to is not null and not exists(select 1 from public.profiles where id=p_assigned_to and active and role in ('admin','seller','production')) then raise exception 'Responsable inválido'; end if;
 v_old=jsonb_build_object('status',v_job.status,'assigned_to',v_job.assigned_to,'due_at',v_job.due_at,'notes',v_job.notes);
 if p_status='completed' and v_job.status<>'completed' then
  v_recipe:=public.forma_apply_job_recipe(p_job_id);
 end if;
 update public.forma_production_jobs set status=p_status,assigned_to=p_assigned_to,due_at=p_due_at,
 notes=nullif(left(trim(coalesce(p_notes,'')),1000),''),
 started_at=case when p_status='in_progress' then coalesce(started_at,now()) else started_at end,
 finished_at=case when p_status='completed' then coalesce(finished_at,now()) else null end,
 updated_at=now() where id=p_job_id;
 v_new=jsonb_build_object('status',p_status,'assigned_to',p_assigned_to,'due_at',p_due_at,'notes',p_notes);
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(v_order.id,'production_updated',auth.uid(),v_old,v_new);
 if p_status='in_progress' and v_order.status='confirmado' then
  update public.orders set status='en_produccion' where id=v_order.id;
 end if;
 if not exists(select 1 from public.forma_production_jobs pj join public.order_items oi on oi.id=pj.order_item_id
   where oi.order_id=v_order.id and pj.status<>'completed')
   and v_order.status in ('confirmado','en_produccion') then
  update public.orders set status='listo' where id=v_order.id;
 end if;
 return jsonb_build_object('id',p_job_id,'status',p_status,'recipe',v_recipe);
end $function$;
revoke all on function public.forma_recipe_catalog(),public.forma_recipe_save(uuid,uuid,uuid,numeric),public.forma_recipe_job_preview() from public,anon;
grant execute on function public.forma_recipe_catalog(),public.forma_recipe_save(uuid,uuid,uuid,numeric),public.forma_recipe_job_preview() to authenticated;
