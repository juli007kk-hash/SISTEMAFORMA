-- SISTEMA FORMA | Recetas de productos que se cobran por medida (espiral, wire-o: metadata.qty_mode='measure').
-- Problema corregido: en esos renglones la cantidad es la MEDIDA que elige el tramo (hojas por copia, por ejemplo 19)
-- y el precio se cobra una vez por renglón (un renglón = una copia encuadernada). La receta «por unidad» multiplicaba
-- por esa medida: 19 hojas consumían 19 espirales. Ahora:
--   base «unidad»      → 1 por renglón (una espiral por copia encuadernada)
--   base «hoja física» → las hojas encuadernadas del renglón (hojas físicas, o la medida si no están)
-- El resto de los productos no cambia. No toca recetas, stock, pedidos ni consumos ya aplicados.
-- Solo local hasta su autorización.

create or replace function public.forma_recipe_quantity(p_basis text,p_quantity numeric,p_conf jsonb,p_product_id uuid) returns numeric
language sql stable security definer set search_path='' as $$
 select case
  when coalesce((select p.metadata->>'qty_mode' from public.products p where p.id=p_product_id),'')='measure' then
   case when p_basis='hoja_fisica' then coalesce(
     case when coalesce(p_conf->>'hojas_fisicas','') ~ '^\d+(\.\d+)?$' then (p_conf->>'hojas_fisicas')::numeric end,
     case when coalesce(p_conf->>'hojas_por_copia','') ~ '^\d+(\.\d+)?$' then (p_conf->>'hojas_por_copia')::numeric end,
     p_quantity)
   else 1 end
  else public.forma_recipe_quantity(p_basis,p_quantity,p_conf) end
$$;
revoke all on function public.forma_recipe_quantity(text,numeric,jsonb,uuid) from public,anon;
grant execute on function public.forma_recipe_quantity(text,numeric,jsonb,uuid) to authenticated;

-- Igual a 20261114130000 salvo la cantidad de consumo (versión que conoce el producto).
CREATE OR REPLACE FUNCTION public.forma_recipe_job_preview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_data jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permiso de producción' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'job_id',j.id,'configured',exists(select 1 from public.forma_material_recipes r where r.product_id=oi.product_id and
   (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))),
 'already_applied',exists(select 1 from public.forma_recipe_job_applications a where a.job_id=j.id),
 'materials',coalesce((select jsonb_agg(jsonb_build_object(
   'id',r.item_id,'name',m.name,'unit',m.unit,
   'required',round(r.quantity_per_unit*public.forma_recipe_quantity(r.basis,oi.quantity,oi.configuration,oi.product_id),3),
   'manual',coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0),
   'pending',greatest(0,round(r.quantity_per_unit*public.forma_recipe_quantity(r.basis,oi.quantity,oi.configuration,oi.product_id),3)-coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0)),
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

-- Igual a 20261114130000 salvo la cantidad de consumo (versión que conoce el producto).
create or replace function public.forma_apply_job_recipe(p_job_id uuid)
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $function$
declare v_job public.forma_production_jobs%rowtype;
 v_oi public.order_items%rowtype;v_order public.orders%rowtype;
 v_rec record;v_before numeric;v_pending numeric;v_used numeric;v_qty numeric;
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
  select r.item_id,r.quantity_per_unit,r.basis,m.name,m.unit,m.active,m.branch_id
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
  v_qty:=public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration,v_oi.product_id);
  -- Limita cantidades a la precisión real del inventario.
  if v_rec.quantity_per_unit*v_qty<>round(v_rec.quantity_per_unit*v_qty,3)
  then raise exception 'La receta de % necesita más de tres decimales para este pedido',v_rec.name; end if;
  select coalesce(sum(u.quantity),0) into v_used from public.forma_production_material_usages u
  where u.job_id=p_job_id and u.item_id=v_rec.item_id;
  v_pending:=greatest(0,round(v_rec.quantity_per_unit*v_qty,3)-v_used);
  v_snapshot:=v_snapshot||jsonb_build_array(jsonb_build_object('item_id',v_rec.item_id,'per_unit',v_rec.quantity_per_unit,
    'order_quantity',v_oi.quantity,'basis',v_rec.basis,'consumption_quantity',v_qty,'required',round(v_rec.quantity_per_unit*v_qty,3),'already_consumed',v_used,'auto_consumed',v_pending));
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
