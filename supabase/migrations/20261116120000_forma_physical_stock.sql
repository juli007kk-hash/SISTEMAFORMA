-- SISTEMA FORMA | Stock de artículos físicos (librería): descuento automático al vender.
-- Momento del descuento: cuando el pedido queda CONFIRMADO (estado 'confirmado', que ya exige el anticipo cobrado)
-- o cuando una venta de mostrador se crea directamente confirmada. Un presupuesto o un pedido esperando confirmación
-- no descuenta nada. Solo afecta a productos vinculados explícitamente a un ítem de inventario; los servicios de imprenta
-- siguen consumiendo insumos por recetas al terminar la producción (un producto no puede tener ambas cosas).
-- Una sola baja por renglón (índice único) y compensaciones por anulación o devolución: nunca se borran movimientos.
-- No carga stock inicial, no cambia precios ni costos.

-- 1. Vínculo producto (o variante) → ítem de inventario.
create table if not exists public.forma_stock_links(
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.products(id),
 variant_id uuid references public.product_variants(id),
 item_id uuid not null references public.forma_inventory_items(id),
 units_per_sale numeric(14,3) not null default 1 check(units_per_sale>0 and units_per_sale<=100000 and units_per_sale=trunc(units_per_sale,3)),
 active boolean not null default true,
 created_by uuid references public.profiles(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now());
create unique index if not exists forma_stock_links_product_unique on public.forma_stock_links(product_id) where variant_id is null and active;
create unique index if not exists forma_stock_links_variant_unique on public.forma_stock_links(variant_id) where variant_id is not null and active;
alter table public.forma_stock_links enable row level security;
revoke all on public.forma_stock_links from anon,authenticated;
grant select on public.forma_stock_links to authenticated;
drop policy if exists forma_stock_links_read on public.forma_stock_links;
create policy forma_stock_links_read on public.forma_stock_links for select to authenticated
 using(coalesce(public.forma_current_role(),'') in ('admin','seller','cashier'));

-- 2. Libro de movimientos de venta: una baja por renglón e ítem; anulaciones y devoluciones como compensación.
create table if not exists public.forma_stock_sale_movements(
 id uuid primary key default gen_random_uuid(),
 order_item_id uuid not null references public.order_items(id),
 item_id uuid not null references public.forma_inventory_items(id),
 kind text not null check(kind in ('venta','anulacion','devolucion')),
 quantity numeric(14,3) not null check(quantity>0),
 stock_movement_id uuid not null references public.forma_stock_movements(id),
 request_key uuid unique,
 created_by uuid references public.profiles(id),
 created_at timestamptz not null default now());
create unique index if not exists forma_stock_sale_once on public.forma_stock_sale_movements(order_item_id,item_id) where kind='venta';
create unique index if not exists forma_stock_cancel_once on public.forma_stock_sale_movements(order_item_id,item_id) where kind='anulacion';
alter table public.forma_stock_sale_movements enable row level security;
revoke all on public.forma_stock_sale_movements from anon,authenticated;

-- Vínculo activo del renglón: el de la variante prevalece sobre el general del producto.
create or replace function public.forma_stock_link_for(p_product_id uuid,p_variant_id uuid) returns public.forma_stock_links
language sql stable set search_path='' as $$
 select l.* from public.forma_stock_links l
 where l.active and l.product_id=p_product_id and (l.variant_id=p_variant_id or l.variant_id is null)
 order by (l.variant_id is null) limit 1
$$;
revoke all on function public.forma_stock_link_for(uuid,uuid) from public,anon,authenticated;

-- 3. Baja por venta (interna; la llaman los disparadores). Idempotente: si ya existe la baja del renglón, no hace nada.
create or replace function public.forma_stock_apply_sale(p_order_item_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_oi public.order_items%rowtype; v_status text; v_link public.forma_stock_links%rowtype; v_qty numeric; v_stock numeric; v_move uuid; v_name text;
begin
 select * into v_oi from public.order_items where id=p_order_item_id;
 if not found or v_oi.product_id is null then return; end if;
 select status into v_status from public.orders where id=v_oi.order_id;
 if v_status not in ('confirmado','en_produccion','listo','enviado','entregado') then return; end if;
 v_link:=public.forma_stock_link_for(v_oi.product_id,v_oi.variant_id);
 if v_link.id is null then return; end if;
 -- Serializa las bajas del mismo ítem (dos ventas simultáneas no pueden dejar stock negativo).
 select name into v_name from public.forma_inventory_items where id=v_link.item_id for update;
 if exists(select 1 from public.forma_stock_sale_movements where order_item_id=v_oi.id and item_id=v_link.item_id and kind='venta') then return; end if;
 v_qty:=round(v_oi.quantity*v_link.units_per_sale,3);
 select coalesce(sum(quantity_delta),0) into v_stock from public.forma_stock_movements where item_id=v_link.item_id;
 if v_stock<v_qty then
  raise exception 'STOCK_INSUFICIENTE: % · disponible %, se necesita %',v_name,v_stock,v_qty using errcode='23514';
 end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
 values(v_link.item_id,-v_qty,'venta',v_oi.order_id,auth.uid()) returning id into v_move;
 insert into public.forma_stock_sale_movements(order_item_id,item_id,kind,quantity,stock_movement_id,created_by)
 values(v_oi.id,v_link.item_id,'venta',v_qty,v_move,auth.uid());
end $$;
revoke all on function public.forma_stock_apply_sale(uuid) from public,anon,authenticated;

-- 4. Anulación: al cancelar un pedido que ya descontó, se reintegra lo vendido menos lo ya devuelto (una sola vez).
create or replace function public.forma_stock_reverse_order(p_order_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r record; v_move uuid; v_back numeric;
begin
 for r in select s.order_item_id,s.item_id,s.quantity from public.forma_stock_sale_movements s
  join public.order_items i on i.id=s.order_item_id where i.order_id=p_order_id and s.kind='venta' order by s.item_id loop
  perform 1 from public.forma_inventory_items where id=r.item_id for update;
  if exists(select 1 from public.forma_stock_sale_movements where order_item_id=r.order_item_id and item_id=r.item_id and kind='anulacion') then continue; end if;
  v_back:=r.quantity-coalesce((select sum(quantity) from public.forma_stock_sale_movements where order_item_id=r.order_item_id and item_id=r.item_id and kind='devolucion'),0);
  if v_back<=0 then continue; end if;
  insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
  values(r.item_id,v_back,'anulacion_venta',p_order_id,auth.uid()) returning id into v_move;
  insert into public.forma_stock_sale_movements(order_item_id,item_id,kind,quantity,stock_movement_id,created_by)
  values(r.order_item_id,r.item_id,'anulacion',v_back,v_move,auth.uid());
 end loop;
end $$;
revoke all on function public.forma_stock_reverse_order(uuid) from public,anon,authenticated;

-- 5. Disparadores: renglones de un pedido ya confirmado (venta de mostrador) y cambios de estado del pedido.
create or replace function public.forma_stock_on_item() returns trigger
language plpgsql security definer set search_path='' as $$
begin perform public.forma_stock_apply_sale(new.id); return new; end $$;
revoke all on function public.forma_stock_on_item() from public,anon,authenticated;
drop trigger if exists forma_stock_on_item on public.order_items;
create trigger forma_stock_on_item after insert on public.order_items for each row execute function public.forma_stock_on_item();

create or replace function public.forma_stock_on_order_status() returns trigger
language plpgsql security definer set search_path='' as $$
declare i record;
begin
 if new.status is not distinct from old.status then return new; end if;
 if new.status='cancelado' then perform public.forma_stock_reverse_order(new.id);
 elsif new.status in ('confirmado','en_produccion','listo','enviado','entregado') then
  for i in select id from public.order_items where order_id=new.id order by id loop perform public.forma_stock_apply_sale(i.id); end loop;
 end if;
 return new;
end $$;
revoke all on function public.forma_stock_on_order_status() from public,anon,authenticated;
drop trigger if exists forma_stock_on_order_status on public.orders;
create trigger forma_stock_on_order_status after update of status on public.orders for each row execute function public.forma_stock_on_order_status();

-- 6. Devolución de artículos de un pedido (administración). Idempotente por clave; no supera lo vendido.
create or replace function public.forma_stock_return(p_order_item_id uuid,p_quantity numeric,p_request_key uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.forma_stock_sale_movements%rowtype; v_prev public.forma_stock_sale_movements%rowtype; v_status text; v_left numeric; v_move uuid; v_order uuid;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración registra devoluciones' using errcode='42501'; end if;
 if p_request_key is null or p_quantity is null or p_quantity<=0 or p_quantity<>trunc(p_quantity,3) then raise exception 'Datos de devolución inválidos' using errcode='22023'; end if;
 select * into v_prev from public.forma_stock_sale_movements where request_key=p_request_key;
 if found then
  if v_prev.order_item_id<>p_order_item_id or v_prev.quantity<>p_quantity then raise exception 'Clave de reintento reutilizada con otros datos' using errcode='22023'; end if;
  return jsonb_build_object('replayed',true,'quantity',v_prev.quantity);
 end if;
 select * into s from public.forma_stock_sale_movements where order_item_id=p_order_item_id and kind='venta' for update;
 if not found then raise exception 'SIN_VENTA: este renglón no descontó stock' using errcode='22023'; end if;
 select o.status,o.id into v_status,v_order from public.orders o join public.order_items i on i.order_id=o.id where i.id=p_order_item_id;
 if v_status='cancelado' then raise exception 'PEDIDO_ANULADO: el stock ya se reintegró al cancelar' using errcode='23514'; end if;
 perform 1 from public.forma_inventory_items where id=s.item_id for update;
 v_left:=s.quantity-coalesce((select sum(quantity) from public.forma_stock_sale_movements where order_item_id=p_order_item_id and item_id=s.item_id and kind='devolucion'),0);
 if p_quantity>v_left then raise exception 'DEVOLUCION_EXCEDIDA: se pueden devolver hasta %',v_left using errcode='23514'; end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
 values(s.item_id,p_quantity,'devolucion',v_order,auth.uid()) returning id into v_move;
 insert into public.forma_stock_sale_movements(order_item_id,item_id,kind,quantity,stock_movement_id,request_key,created_by)
 values(p_order_item_id,s.item_id,'devolucion',p_quantity,v_move,p_request_key,auth.uid());
 return jsonb_build_object('replayed',false,'quantity',p_quantity,'remaining_returnable',v_left-p_quantity);
end $$;
revoke all on function public.forma_stock_return(uuid,numeric,uuid) from public,anon;
grant execute on function public.forma_stock_return(uuid,numeric,uuid) to authenticated;

-- 7. Administración de vínculos. Solo productos de tipo "artículo físico con stock" y sin receta de insumos.
create or replace function public.forma_admin_link_stock(p_product_id uuid,p_variant_id uuid,p_item_id uuid,p_units numeric default 1) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración vincula stock' using errcode='42501'; end if;
 if not exists(select 1 from public.products where id=p_product_id and active and metadata->>'kind'='stock') then
  raise exception 'NO_ES_ARTICULO_FISICO: marcá el producto como «Artículo físico con stock» antes de vincularlo' using errcode='23514'; end if;
 if p_variant_id is not null and not exists(select 1 from public.product_variants where id=p_variant_id and product_id=p_product_id and active) then
  raise exception 'Variante inválida para este producto' using errcode='22023'; end if;
 if not exists(select 1 from public.forma_inventory_items where id=p_item_id and active) then raise exception 'Ítem de inventario inexistente o inactivo' using errcode='22023'; end if;
 if exists(select 1 from public.forma_material_recipes where product_id=p_product_id) then
  raise exception 'PRODUCTO_CON_RECETA: este producto consume insumos por receta; no puede descontar stock directo' using errcode='23514'; end if;
 if p_units is null or p_units<=0 or p_units<>trunc(p_units,3) then raise exception 'Unidades por venta inválidas' using errcode='22023'; end if;
 update public.forma_stock_links set active=false,updated_at=now() where product_id=p_product_id and variant_id is not distinct from p_variant_id and active;
 insert into public.forma_stock_links(product_id,variant_id,item_id,units_per_sale,created_by) values(p_product_id,p_variant_id,p_item_id,p_units,auth.uid()) returning id into v_id;
 return jsonb_build_object('id',v_id);
end $$;
revoke all on function public.forma_admin_link_stock(uuid,uuid,uuid,numeric) from public,anon;
grant execute on function public.forma_admin_link_stock(uuid,uuid,uuid,numeric) to authenticated;

create or replace function public.forma_admin_unlink_stock(p_link_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración vincula stock' using errcode='42501'; end if;
 update public.forma_stock_links set active=false,updated_at=now() where id=p_link_id and active;
 return jsonb_build_object('unlinked',found);
end $$;
revoke all on function public.forma_admin_unlink_stock(uuid) from public,anon;
grant execute on function public.forma_admin_unlink_stock(uuid) to authenticated;

-- Un producto con stock directo no puede recibir receta (evita descontar dos veces).
create or replace function public.forma_guard_recipe_vs_stock() returns trigger
language plpgsql set search_path='' as $$
begin
 if exists(select 1 from public.forma_stock_links where product_id=new.product_id and active) then
  raise exception 'PRODUCTO_CON_STOCK_DIRECTO: este artículo descuenta stock al venderse; no lleva receta' using errcode='23514'; end if;
 return new;
end $$;
revoke all on function public.forma_guard_recipe_vs_stock() from public,anon,authenticated;
drop trigger if exists forma_guard_recipe_vs_stock on public.forma_material_recipes;
create trigger forma_guard_recipe_vs_stock before insert or update on public.forma_material_recipes for each row execute function public.forma_guard_recipe_vs_stock();

-- 8. Disponibilidad para la venta (admin y ventas): stock actual de los artículos vinculados.
create or replace function public.forma_stock_available() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','cashier') then raise exception 'Sin permisos' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('link_id',l.id,'product_id',l.product_id,'variant_id',l.variant_id,'item_id',l.item_id,'item_name',i.name,'unit',i.unit,
   'units_per_sale',l.units_per_sale,'stock',coalesce((select sum(m.quantity_delta) from public.forma_stock_movements m where m.item_id=l.item_id),0),'min_stock',i.min_stock)),'[]'::jsonb)
  from public.forma_stock_links l join public.forma_inventory_items i on i.id=l.item_id where l.active);
end $$;
revoke all on function public.forma_stock_available() from public,anon;
grant execute on function public.forma_stock_available() to authenticated;

-- 9. Control de conciliación (solo lectura, administración): libro de ventas vs. movimientos de inventario.
create or replace function public.forma_stock_sales_reconcile() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 return jsonb_build_object(
  'sale_rows',(select count(*) from public.forma_stock_sale_movements),
  'mismatched',(select count(*) from public.forma_stock_sale_movements s join public.forma_stock_movements m on m.id=s.stock_movement_id
    where m.item_id<>s.item_id or m.quantity_delta<>(case when s.kind='venta' then -s.quantity else s.quantity end)
      or m.reason<>(case s.kind when 'venta' then 'venta' when 'anulacion' then 'anulacion_venta' else 'devolucion' end)),
  'negative_stock',(select count(*) from (select item_id from public.forma_stock_movements group by item_id having sum(quantity_delta)<0) q),
  'returns_over_sold',(select count(*) from (select order_item_id,item_id from public.forma_stock_sale_movements group by order_item_id,item_id
    having coalesce(sum(quantity) filter(where kind in ('devolucion','anulacion')),0)>coalesce(sum(quantity) filter(where kind='venta'),0)) q));
end $$;
revoke all on function public.forma_stock_sales_reconcile() from public,anon;
grant execute on function public.forma_stock_sales_reconcile() to authenticated;
