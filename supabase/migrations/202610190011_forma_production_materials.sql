-- Registro de consumo real por trabajo, idempotente y vinculado al pedido.
create table if not exists public.forma_production_material_usages (
 id uuid primary key default gen_random_uuid(),
 request_key uuid not null unique,
 job_id uuid not null references public.forma_production_jobs(id) on delete restrict,
 item_id uuid not null references public.forma_inventory_items(id) on delete restrict,
 stock_movement_id uuid not null unique references public.forma_stock_movements(id) on delete restrict,
 quantity numeric(18,3) not null check(quantity>0),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
create index if not exists forma_material_usage_job_idx on public.forma_production_material_usages(job_id,created_at desc);
alter table public.forma_production_material_usages enable row level security;
revoke all on public.forma_production_material_usages from anon,authenticated;

create or replace function public.forma_production_materials()
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text:=public.forma_current_role(); v_items jsonb; v_usage jsonb;
begin
 if v_role not in ('admin','production') then raise exception 'Sin permisos para consultar materiales' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(t) order by t.name),'[]'::jsonb) into v_items
 from (
  select i.id,i.code,i.name,i.unit,i.min_stock,i.active,coalesce(sum(m.quantity_delta),0) stock
  from public.forma_inventory_items i left join public.forma_stock_movements m on m.item_id=i.id
  where i.active group by i.id,i.code,i.name,i.unit,i.min_stock,i.active
 ) t;
 select coalesce(jsonb_agg(to_jsonb(u) order by u.created_at desc),'[]'::jsonb) into v_usage
 from (
  select mu.id,mu.job_id,mu.item_id,mu.quantity,mu.created_at,
   i.name item_name,i.unit,coalesce(p.display_name,p.email) actor
  from public.forma_production_material_usages mu
  join public.forma_inventory_items i on i.id=mu.item_id
  left join public.profiles p on p.id=mu.created_by
  order by mu.created_at desc limit 300
 ) u;
 return jsonb_build_object('items',v_items,'usages',v_usage);
end $$;

create or replace function public.forma_production_consume_material(
 p_job_id uuid,p_item_id uuid,p_quantity numeric,p_request_key uuid
) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text:=public.forma_current_role(); v_job public.forma_production_jobs%rowtype;
 v_item public.forma_inventory_items%rowtype; v_order public.orders%rowtype;
 v_before numeric;v_after numeric;v_move uuid;v_existing public.forma_production_material_usages%rowtype;
begin
 if v_role not in ('admin','production') then raise exception 'Sin permisos para consumir materiales' using errcode='42501'; end if;
 if p_request_key is null then raise exception 'Falta identificador de operación' using errcode='22023'; end if;
 if p_quantity is null or p_quantity<=0 or p_quantity<>trunc(p_quantity,3) or p_quantity>100000000
 then raise exception 'Cantidad inválida' using errcode='22023'; end if;
 -- Serializar solicitudes repetidas antes de descontar existencias.
 perform pg_advisory_xact_lock(hashtextextended(p_request_key::text,0));
 select * into v_existing from public.forma_production_material_usages where request_key=p_request_key;
 if found then
  if v_existing.job_id<>p_job_id or v_existing.item_id<>p_item_id or v_existing.quantity<>p_quantity
  then raise exception 'Identificador reutilizado con datos diferentes' using errcode='22023'; end if;
  return jsonb_build_object('id',v_existing.id,'duplicate',true,'quantity',v_existing.quantity);
 end if;
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo de producción inexistente' using errcode='22023'; end if;
 if v_job.status not in ('in_progress','proof_pending','approved')
 then raise exception 'El trabajo debe estar en producción o revisión para registrar consumo' using errcode='22023'; end if;
 select o.* into v_order from public.orders o join public.order_items oi on oi.order_id=o.id
 where oi.id=v_job.order_item_id for update of o;
 if not found or v_order.status='cancelado' or coalesce(v_order.paid_amount,0)<coalesce(v_order.deposit_required,0)
 then raise exception 'El pedido no cumple las condiciones de producción' using errcode='22023'; end if;
 select * into v_item from public.forma_inventory_items where id=p_item_id for update;
 if not found or not v_item.active then raise exception 'Insumo inexistente o archivado' using errcode='22023'; end if;
 if v_item.branch_id is not null and v_order.branch_id is not null and v_item.branch_id<>v_order.branch_id
 then raise exception 'El insumo pertenece a otra sucursal' using errcode='22023'; end if;
 select coalesce(sum(quantity_delta),0) into v_before from public.forma_stock_movements where item_id=p_item_id;
 v_after:=v_before-p_quantity;
 if v_after<0 then raise exception 'Stock insuficiente: % % disponibles',v_before,v_item.unit using errcode='22023'; end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
 values(p_item_id,-p_quantity,'consumo',v_order.id,auth.uid()) returning id into v_move;
 insert into public.forma_production_material_usages(request_key,job_id,item_id,stock_movement_id,quantity,created_by)
 values(p_request_key,p_job_id,p_item_id,v_move,p_quantity,auth.uid()) returning * into v_existing;
 return jsonb_build_object('id',v_existing.id,'duplicate',false,'before',v_before,'after',v_after,
  'low_stock',v_after<=v_item.min_stock,'unit',v_item.unit);
end $$;
revoke all on function public.forma_production_materials() from public,anon;
revoke all on function public.forma_production_consume_material(uuid,uuid,numeric,uuid) from public,anon;
grant execute on function public.forma_production_materials() to authenticated;
grant execute on function public.forma_production_consume_material(uuid,uuid,numeric,uuid) to authenticated;