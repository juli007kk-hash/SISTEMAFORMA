-- SISTEMA FORMA | Trazabilidad mínima de inventario y costos (sin módulo de proveedores). Solo local hasta su autorización.
-- 1. Movimientos: tres datos OPCIONALES (referencia de compra o documento, costo unitario de entrada, nota). Los movimientos
--    anteriores quedan igual (las columnas nuevas en blanco). Fecha y responsable ya se guardaban (created_at, created_by).
-- 2. forma_inventory_move: el mismo movimiento que forma_inventory_adjust_stock (mismos motivos, validaciones y bloqueo) con esos
--    datos; puede actualizar el costo del ítem si administración lo pide. forma_inventory_adjust_stock no cambia.
-- 3. Historial de costos automático (igual al de precios): cada alta o cambio de costo de un ítem, con fecha y responsable.
-- 4. forma_inventory_history: movimientos con responsable, referencia, costo y nota, y el historial de costos (solo administración).

alter table public.forma_stock_movements add column if not exists reference text;
alter table public.forma_stock_movements add column if not exists unit_cost numeric(14,2);
alter table public.forma_stock_movements add column if not exists note text;
do $$ begin
 if not exists(select 1 from pg_constraint where conname='forma_stock_movements_trace_check') then
  alter table public.forma_stock_movements add constraint forma_stock_movements_trace_check check(
   (reference is null or length(reference) between 1 and 80) and (note is null or length(note) between 1 and 300)
   and (unit_cost is null or (unit_cost>=0 and quantity_delta>0)));
 end if; end $$;

-- Historial de costos (nunca se borra).
create table if not exists public.forma_cost_history(
 id uuid primary key default gen_random_uuid(),
 item_id uuid not null references public.forma_inventory_items(id),
 old_cost numeric(14,2), new_cost numeric(14,2),
 movement_id uuid references public.forma_stock_movements(id),
 changed_by uuid references public.profiles(id),
 changed_at timestamptz not null default now());
create index if not exists forma_cost_history_item_idx on public.forma_cost_history(item_id,changed_at desc);
alter table public.forma_cost_history enable row level security;
revoke all on public.forma_cost_history from anon,authenticated;

create or replace function public.forma_log_cost_change() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
  if new.cost is not null then insert into public.forma_cost_history(item_id,old_cost,new_cost,changed_by) values(new.id,null,new.cost,auth.uid()); end if;
 elsif new.cost is distinct from old.cost then
  insert into public.forma_cost_history(item_id,old_cost,new_cost,movement_id,changed_by)
  values(new.id,old.cost,new.cost,nullif(current_setting('forma.cost_movement',true),'')::uuid,auth.uid());
 end if;
 return new;
end $$;
revoke all on function public.forma_log_cost_change() from public,anon,authenticated;
drop trigger if exists forma_log_cost_change on public.forma_inventory_items;
create trigger forma_log_cost_change after insert or update of cost on public.forma_inventory_items
 for each row execute function public.forma_log_cost_change();

-- Movimiento con trazabilidad (mismas reglas que forma_inventory_adjust_stock).
create or replace function public.forma_inventory_move(p_item_id uuid,p_delta numeric,p_reason text,p_reference text,p_unit_cost numeric,p_note text,p_update_cost boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_item public.forma_inventory_items%rowtype; v_before numeric; v_after numeric; v_id uuid;
 v_ref text:=nullif(btrim(coalesce(p_reference,'')),''); v_note text:=nullif(btrim(coalesce(p_note,'')),'');
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'No autorizado para modificar inventario' using errcode='42501'; end if;
 if p_delta is null or p_delta=0 or p_delta<>trunc(p_delta,3) or abs(p_delta)>100000000 then
  raise exception 'La cantidad debe ser distinta de cero y tener hasta tres decimales' using errcode='22023'; end if;
 if p_reason is null or p_reason not in ('compra','consumo','devolucion','merma','correccion','stock_inicial') then raise exception 'Motivo de movimiento no válido' using errcode='22023'; end if;
 if v_ref is not null and length(v_ref)>80 then raise exception 'La referencia admite hasta 80 caracteres' using errcode='22023'; end if;
 if v_note is not null and length(v_note)>300 then raise exception 'La nota admite hasta 300 caracteres' using errcode='22023'; end if;
 if p_unit_cost is not null and (p_unit_cost<0 or p_unit_cost<>trunc(p_unit_cost,2) or p_unit_cost>100000000) then raise exception 'Costo unitario inválido' using errcode='22023'; end if;
 if p_unit_cost is not null and p_delta<0 then raise exception 'El costo unitario se registra solo en entradas' using errcode='22023'; end if;
 if coalesce(p_update_cost,false) and p_unit_cost is null then raise exception 'Para actualizar el costo indicá el costo unitario' using errcode='22023'; end if;
 select * into v_item from public.forma_inventory_items where id=p_item_id for update;
 if not found or not v_item.active then raise exception 'Insumo inexistente o inactivo' using errcode='22023'; end if;
 select coalesce(sum(quantity_delta),0) into v_before from public.forma_stock_movements where item_id=p_item_id;
 v_after:=v_before+p_delta;
 if v_after<0 then raise exception 'Stock insuficiente. Disponible: %',v_before using errcode='23514'; end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,created_by,reference,unit_cost,note)
 values(p_item_id,p_delta,p_reason,auth.uid(),v_ref,p_unit_cost,v_note) returning id into v_id;
 if coalesce(p_update_cost,false) and v_item.cost is distinct from p_unit_cost then
  perform set_config('forma.cost_movement',v_id::text,true);
  update public.forma_inventory_items set cost=p_unit_cost where id=p_item_id;
  perform set_config('forma.cost_movement','',true);
 end if;
 return jsonb_build_object('id',p_item_id,'movement_id',v_id,'before',v_before,'after',v_after,
  'cost',case when coalesce(p_update_cost,false) then p_unit_cost else v_item.cost end);
end $$;
revoke all on function public.forma_inventory_move(uuid,numeric,text,text,numeric,text,boolean) from public,anon;
grant execute on function public.forma_inventory_move(uuid,numeric,text,text,numeric,text,boolean) to authenticated;

-- Historial del ítem: movimientos con responsable y trazabilidad, y cambios de costo.
create or replace function public.forma_inventory_history(p_item_id uuid,p_limit integer default 50) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_lim int:=least(greatest(coalesce(p_limit,50),1),200);
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'No autorizado para consultar inventario' using errcode='42501'; end if;
 if not exists(select 1 from public.forma_inventory_items where id=p_item_id) then raise exception 'Insumo inexistente' using errcode='22023'; end if;
 return jsonb_build_object(
  'movements',(select coalesce(jsonb_agg(m order by m.created_at desc),'[]'::jsonb) from (
    select x.id,x.created_at,x.reason,x.quantity_delta,x.reference,x.unit_cost,x.note,o.order_number,
     coalesce(nullif(p.display_name,''),p.email,case when x.created_by is null then 'Sistema' else 'Usuario eliminado' end) responsible
    from public.forma_stock_movements x left join public.profiles p on p.id=x.created_by left join public.orders o on o.id=x.order_id
    where x.item_id=p_item_id order by x.created_at desc limit v_lim) m),
  'costs',(select coalesce(jsonb_agg(c order by c.changed_at desc),'[]'::jsonb) from (
    select h.changed_at,h.old_cost,h.new_cost,s.reference,coalesce(nullif(p.display_name,''),p.email,'Sistema') responsible
    from public.forma_cost_history h left join public.profiles p on p.id=h.changed_by left join public.forma_stock_movements s on s.id=h.movement_id
    where h.item_id=p_item_id order by h.changed_at desc limit v_lim) c));
end $$;
revoke all on function public.forma_inventory_history(uuid,integer) from public,anon;
grant execute on function public.forma_inventory_history(uuid,integer) to authenticated;
