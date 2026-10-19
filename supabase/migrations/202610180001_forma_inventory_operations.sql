
-- FORMA · Inventario: funciones transaccionales y permisos de administrador.
-- Exclusivamente base de pruebas; no ejecutar en producción sin validación.
drop policy if exists forma_inventory_admin_insert on public.forma_inventory_items;
create policy forma_inventory_admin_insert on public.forma_inventory_items for insert to authenticated
with check (public.forma_current_role() = 'admin');
drop policy if exists forma_inventory_admin_update on public.forma_inventory_items;
create policy forma_inventory_admin_update on public.forma_inventory_items for update to authenticated
using (public.forma_current_role() = 'admin')
with check (public.forma_current_role() = 'admin');
drop policy if exists forma_stock_movements_read on public.forma_stock_movements;
create policy forma_stock_movements_read on public.forma_stock_movements for select to authenticated
using (public.forma_current_role() = 'admin');
-- No permitir escritura directa de movimientos: solo vía RPC transaccional.
create or replace function public.forma_inventory_adjust_stock(
 p_item_id uuid, p_delta numeric, p_reason text
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_item public.forma_inventory_items%rowtype; v_before numeric; v_after numeric;
begin
 if (select public.forma_current_role()) is distinct from 'admin' then
   raise exception 'No autorizado para modificar inventario';
 end if;
 if p_delta is null or p_delta = 0 or p_delta <> trunc(p_delta,3) or abs(p_delta) > 100000000 then
   raise exception 'La cantidad debe ser distinta de cero y tener hasta tres decimales';
 end if;
 if p_reason not in ('compra','consumo','devolucion','merma','correccion','stock_inicial') or p_reason is null then
   raise exception 'Motivo de movimiento no válido';
 end if;
 select * into v_item from public.forma_inventory_items where id = p_item_id for update;
 if not found or not v_item.active then raise exception 'Insumo inexistente o inactivo'; end if;
 select coalesce(sum(quantity_delta),0) into v_before
 from public.forma_stock_movements where item_id = p_item_id;
 v_after := v_before + p_delta;
 if v_after < 0 then raise exception 'Stock insuficiente. Disponible: %',v_before; end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,created_by)
 values(p_item_id,p_delta,p_reason,(select auth.uid()));
 return jsonb_build_object('id',p_item_id,'before',v_before,'after',v_after);
end $$;
revoke all on function public.forma_inventory_adjust_stock(uuid,numeric,text) from public,anon;
grant execute on function public.forma_inventory_adjust_stock(uuid,numeric,text) to authenticated;

create or replace function public.forma_inventory_create(
 p_code text, p_name text, p_unit text, p_min_stock numeric,
 p_cost numeric, p_opening_stock numeric
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_id uuid; v_code text; v_name text; v_unit text;
begin
 if (select public.forma_current_role()) is distinct from 'admin' then
   raise exception 'No autorizado para crear insumos';
 end if;
 v_code := nullif(btrim(p_code),'');
 v_name := btrim(coalesce(p_name,''));
 v_unit := btrim(coalesce(p_unit,''));
 if length(v_name)<2 or length(v_name)>150 then raise exception 'Nombre inválido'; end if;
 if length(v_unit)<1 or length(v_unit)>30 then raise exception 'Unidad inválida'; end if;
 if v_code is not null and length(v_code)>50 then raise exception 'Código demasiado largo'; end if;
 if p_min_stock is null or p_min_stock<0 or p_min_stock<>trunc(p_min_stock,3) then raise exception 'Stock mínimo inválido'; end if;
 if p_cost is not null and (p_cost<0 or p_cost<>trunc(p_cost,2)) then raise exception 'Costo inválido'; end if;
 if p_opening_stock is null or p_opening_stock<0 or p_opening_stock<>trunc(p_opening_stock,3) then raise exception 'Stock inicial inválido'; end if;
 insert into public.forma_inventory_items(code,name,unit,min_stock,cost)
 values(v_code,v_name,v_unit,p_min_stock,p_cost) returning id into v_id;
 if p_opening_stock>0 then
   insert into public.forma_stock_movements(item_id,quantity_delta,reason,created_by)
   values(v_id,p_opening_stock,'stock_inicial',(select auth.uid()));
 end if;
 return jsonb_build_object('id',v_id,'stock',p_opening_stock);
end $$;
revoke all on function public.forma_inventory_create(text,text,text,numeric,numeric,numeric) from public,anon;
grant execute on function public.forma_inventory_create(text,text,text,numeric,numeric,numeric) to authenticated;

create or replace function public.forma_inventory_snapshot()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_data jsonb;
begin
 if (select public.forma_current_role()) is distinct from 'admin' then
   raise exception 'No autorizado para consultar inventario';
 end if;
 select coalesce(jsonb_agg(to_jsonb(i) || jsonb_build_object('stock',coalesce(m.stock,0),
  'movement_count',coalesce(m.movements,0)) order by i.name), '[]'::jsonb)
 into v_data from public.forma_inventory_items i
 left join (select item_id,sum(quantity_delta) stock,count(*) movements
   from public.forma_stock_movements group by item_id) m on m.item_id=i.id;
 return v_data;
end $$;
revoke all on function public.forma_inventory_snapshot() from public,anon;
grant execute on function public.forma_inventory_snapshot() to authenticated;
