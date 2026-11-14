-- SISTEMA FORMA | Bandeja de presupuestos (consultas de WhatsApp que todavía no son pedidos).
-- No agrega estados: un presupuesto es un pedido en 'presupuesto' o 'esperando_confirmacion' y se convierte en pedido
-- sobre la MISMA fila (sin duplicar cliente, pedido ni pagos). Las etiquetas visuales salen de estos campos:
--   en preparación  = presupuesto sin quote_sent_at       · enviado = presupuesto con quote_sent_at
--   esperando conf. = esperando_confirmacion sin aceptación · confirmado pendiente de pago = con quote_accepted_at
--   vencido         = sin aceptación y pasada la validez   · archivado = quote_archived_at (nunca se borra)
-- La política de anticipos, la cola de producción (solo 'confirmado' con anticipo) y la caja no cambian.
alter table public.orders add column if not exists quote_sent_at timestamptz;
alter table public.orders add column if not exists quote_accepted_at timestamptz;
alter table public.orders add column if not exists quote_valid_until timestamptz;
alter table public.orders add column if not exists quote_archived_at timestamptz;
alter table public.orders add column if not exists quote_priced_at timestamptz;
-- El navegador sigue pudiendo escribir solo "status"; estas columnas cambian únicamente por forma_quote_action.

-- Validez sugerida 48 h (configurable por administración; no es política definitiva).
insert into public.app_settings(key,value) values('quote_validity_hours','48'::jsonb) on conflict(key) do nothing;

create or replace function public.forma_quote_validity_hours() returns integer
language sql stable security definer set search_path='' as $$
 select coalesce((select case when jsonb_typeof(value)='number' then value::text::integer end
   from public.app_settings where key='quote_validity_hours'),48)
$$;
revoke all on function public.forma_quote_validity_hours() from public,anon;
grant execute on function public.forma_quote_validity_hours() to authenticated;

create or replace function public.forma_admin_set_quote_validity(p_hours integer) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración cambia la validez' using errcode='42501'; end if;
 if p_hours is null or p_hours<1 or p_hours>720 then raise exception 'Validez inválida: entre 1 y 720 horas' using errcode='22023'; end if;
 insert into public.app_settings(key,value,updated_at) values('quote_validity_hours',to_jsonb(p_hours),now())
 on conflict(key) do update set value=excluded.value,updated_at=now();
 return jsonb_build_object('hours',p_hours);
end $$;
revoke all on function public.forma_admin_set_quote_validity(integer) from public,anon;
grant execute on function public.forma_admin_set_quote_validity(integer) to authenticated;

-- Un presupuesto archivado no avanza ni recibe cobros hasta reactivarlo (se puede cancelar).
create or replace function public.forma_guard_archived_quote() returns trigger
language plpgsql set search_path='' as $$
begin
 if tg_table_name='orders' then
  if old.quote_archived_at is not null and new.status is distinct from old.status and new.status<>'cancelado' then
   raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de continuar' using errcode='23514';
  end if;
 elsif exists(select 1 from public.orders where id=new.order_id and quote_archived_at is not null) then
  raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de registrar un cobro' using errcode='23514';
 end if;
 return new;
end $$;
revoke all on function public.forma_guard_archived_quote() from public,anon,authenticated;
drop trigger if exists forma_guard_archived_quote on public.orders;
create trigger forma_guard_archived_quote before update of status on public.orders
for each row execute function public.forma_guard_archived_quote();
drop trigger if exists forma_guard_archived_quote_payment on public.payments;
create trigger forma_guard_archived_quote_payment before insert on public.payments
for each row execute function public.forma_guard_archived_quote();

-- Acciones de la bandeja: sent | accepted | archive | reactivate | requote | confirm.
create or replace function public.forma_quote_action(p_order_id uuid,p_action text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); o public.orders%rowtype; v_hours integer:=public.forma_quote_validity_hours();
 v_expired boolean; v_pending_quote boolean; v_sub numeric:=0; v_line numeric; v_price numeric; v_mult numeric; v_base numeric;
 i record; v_old jsonb; v_status text; v_total numeric;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'Sin permisos para presupuestos' using errcode='42501'; end if;
 if p_action is null or p_action not in ('sent','accepted','archive','reactivate','requote','confirm') then
  raise exception 'Acción inválida' using errcode='22023'; end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found then raise exception 'Presupuesto inexistente' using errcode='22023'; end if;
 if o.status not in ('presupuesto','esperando_confirmacion') then
  raise exception 'YA_ES_PEDIDO: el presupuesto ya fue confirmado o cancelado' using errcode='23514'; end if;
 v_old:=jsonb_build_object('status',o.status,'sent',o.quote_sent_at,'accepted',o.quote_accepted_at,'archived',o.quote_archived_at,'total',o.total);
 v_expired:=o.quote_accepted_at is null and coalesce(o.quote_valid_until,coalesce(o.quote_priced_at,o.created_at)+make_interval(hours=>v_hours))<now();
 v_pending_quote:=exists(select 1 from public.order_items where order_id=o.id and is_quote);
 if p_action<>'reactivate' and o.quote_archived_at is not null then
  raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de continuar' using errcode='23514'; end if;

 if p_action='sent' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  update public.orders set quote_sent_at=now(),quote_valid_until=now()+make_interval(hours=>v_hours),updated_at=now() where id=o.id;
 elsif p_action='accepted' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  -- Con un cobro ya verificado (pago tardío) se respeta el precio cotizado; sin cobro, un vencido se recotiza.
  if v_expired and o.paid_amount=0 then raise exception 'PRESUPUESTO_VENCIDO: recotizá antes de registrar la aceptación' using errcode='23514'; end if;
  -- La sola aceptación no habilita producción: pasa a confirmado solo si el anticipo ya está cobrado.
  v_status:=case when o.paid_amount+0.001>=o.deposit_required then 'confirmado' else 'esperando_confirmacion' end;
  update public.orders set quote_accepted_at=coalesce(quote_accepted_at,now()),status=v_status,updated_at=now() where id=o.id;
 elsif p_action='confirm' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  if o.paid_amount+0.001<o.deposit_required then
   raise exception 'PAGO_MINIMO_INSUFICIENTE: registrá el cobro verificado del anticipo (%)',o.deposit_required using errcode='23514'; end if;
  update public.orders set quote_accepted_at=coalesce(quote_accepted_at,now()),status='confirmado',updated_at=now() where id=o.id;
 elsif p_action='archive' then
  if o.paid_amount>0 or exists(select 1 from public.payments where order_id=o.id) then
   raise exception 'PRESUPUESTO_CON_PAGO: tiene cobros registrados y no se archiva' using errcode='23514'; end if;
  update public.orders set quote_archived_at=now(),updated_at=now() where id=o.id;
 elsif p_action='reactivate' then
  if o.quote_archived_at is null then return jsonb_build_object('id',o.id,'unchanged',true,'needs_requote',v_expired); end if;
  update public.orders set quote_archived_at=null,updated_at=now() where id=o.id;
 elsif p_action='requote' then
  if o.paid_amount>0 or exists(select 1 from public.payments where order_id=o.id) then
   raise exception 'PRESUPUESTO_CON_PAGO: con cobros registrados no se recotiza' using errcode='23514'; end if;
  -- Mismo cálculo que forma_create_order, con los precios oficiales vigentes.
  for i in select it.id,it.quantity,it.is_quote,p.id product_id,p.slug,p.active p_active,p.base_price,
     v.id variant_id,v.active v_active,v.price,v.attributes
   from public.order_items it left join public.products p on p.id=it.product_id
   left join public.product_variants v on v.id=it.variant_id where it.order_id=o.id loop
   if i.product_id is null or not i.p_active or (i.variant_id is not null and not coalesce(i.v_active,false)) then
    raise exception 'PRODUCTO_NO_DISPONIBLE: un producto del presupuesto ya no está a la venta' using errcode='23514'; end if;
   if i.variant_id is not null then
    v_price:=i.price;
    if i.slug='stickers-etiquetas' and i.attributes->>'tipo'='adicional agua' then
     select price into v_base from public.product_variants where product_id=i.product_id and active
      and attributes->>'tipo'='base' and attributes->>'tamano'=i.attributes->>'tamano' limit 1;
     if v_base is null then raise exception 'BASE_PRICE_MISSING'; end if;
     v_price:=v_price+v_base;
    end if;
    v_mult:=case when i.slug in ('encuadernado-espiral','wire-o') or i.attributes ? 'cantidad' or i.attributes ? 'hojas' then 1 else i.quantity end;
   else v_price:=i.base_price; v_mult:=i.quantity; end if;
   v_line:=case when v_price is null then null else round(v_price*v_mult,2) end;
   update public.order_items set unit_price=v_price,line_total=v_line,is_quote=v_price is null where id=i.id;
   v_sub:=v_sub+coalesce(v_line,0);
  end loop;
  v_total:=round(v_sub+o.delivery_amount+case when o.surcharge_amount>0 then round((v_sub+o.delivery_amount)*0.12,2) else 0 end,2);
  update public.orders set subtotal=v_sub,
   surcharge_amount=case when o.surcharge_amount>0 then round((v_sub+o.delivery_amount)*0.12,2) else 0 end,
   total=v_total,deposit_required=case when v_total>50000 then round(v_total*0.5,2) else v_total end,
   balance_due=v_total,status='presupuesto',quote_sent_at=null,quote_accepted_at=null,quote_valid_until=null,
   quote_priced_at=now(),updated_at=now() where id=o.id;
 end if;

 select * into o from public.orders where id=p_order_id;
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(o.id,'quote_'||p_action,auth.uid(),v_old,
  jsonb_build_object('status',o.status,'sent',o.quote_sent_at,'accepted',o.quote_accepted_at,'archived',o.quote_archived_at,'total',o.total));
 return jsonb_build_object('id',o.id,'status',o.status,'total',o.total,'deposit_required',o.deposit_required,
  'paid_amount',o.paid_amount,'valid_until',o.quote_valid_until,'archived',o.quote_archived_at is not null,
  'needs_requote',p_action='reactivate' and v_expired);
end $$;
revoke all on function public.forma_quote_action(uuid,text) from public,anon;
grant execute on function public.forma_quote_action(uuid,text) to authenticated;

-- Bandeja: presupuestos abiertos (o archivados), con etiqueta, búsqueda por nombre o teléfono y renglones para el mensaje.
create or replace function public.forma_quotes_inbox(p_search text default null,p_archived boolean default false) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); v_hours integer:=public.forma_quote_validity_hours(); v_q text; v_digits text; v_rows jsonb;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'Sin permisos para presupuestos' using errcode='42501'; end if;
 v_q:=nullif(trim(left(coalesce(p_search,''),80)),'');
 v_digits:=nullif(regexp_replace(coalesce(v_q,''),'\D','','g'),'');
 select coalesce(jsonb_agg(x order by x->>'created_at' desc),'[]'::jsonb) into v_rows from (
  select jsonb_build_object('id',o.id,'order_number',o.order_number,'created_at',o.created_at,'status',o.status,
   'customer_name',c.full_name,'customer_phone',c.phone,'total',o.total,'deposit_required',o.deposit_required,
   'paid_amount',o.paid_amount,'balance_due',o.balance_due,'delivery_type',o.delivery_type,'delivery_amount',o.delivery_amount,
   'surcharge_amount',o.surcharge_amount,'notes',o.notes,'sent_at',o.quote_sent_at,'accepted_at',o.quote_accepted_at,
   'archived_at',o.quote_archived_at,'valid_until',coalesce(o.quote_valid_until,coalesce(o.quote_priced_at,o.created_at)+make_interval(hours=>v_hours)),
   'label',case when o.quote_archived_at is not null then 'archivado'
     when o.quote_accepted_at is not null then 'confirmado_pendiente_pago'
     when coalesce(o.quote_valid_until,coalesce(o.quote_priced_at,o.created_at)+make_interval(hours=>v_hours))<now() then 'vencido'
     when o.status='esperando_confirmacion' then 'esperando_confirmacion'
     when o.quote_sent_at is not null then 'enviado' else 'en_preparacion' end,
   'items',(select coalesce(jsonb_agg(jsonb_build_object('name',it.product_name,'quantity',it.quantity,'line_total',it.line_total,
      'is_quote',it.is_quote,'configuration',it.configuration,'notes',it.notes) order by it.created_at),'[]'::jsonb)
     from public.order_items it where it.order_id=o.id)) x
  from public.orders o left join public.customers c on c.id=o.customer_id
  where o.status in ('presupuesto','esperando_confirmacion')
   and (o.quote_archived_at is not null)=coalesce(p_archived,false)
   and (v_q is null or c.full_name ilike '%'||replace(replace(v_q,'%',''),'_','')||'%'
     or (v_digits is not null and length(v_digits)>=3 and regexp_replace(coalesce(c.phone,''),'\D','','g') like '%'||v_digits||'%'))
  order by o.created_at desc limit 200) s;
 return jsonb_build_object('hours',v_hours,'quotes',v_rows,
  'counts',(select jsonb_build_object('open',count(*) filter(where quote_archived_at is null),'archived',count(*) filter(where quote_archived_at is not null))
   from public.orders where status in ('presupuesto','esperando_confirmacion')));
end $$;
revoke all on function public.forma_quotes_inbox(text,boolean) from public,anon;
grant execute on function public.forma_quotes_inbox(text,boolean) to authenticated;

-- Informes: un presupuesto sin cobros no es venta. Igual a 20261019172151 salvo el filtro de ventas/productos y el bloque "quotes".
create or replace function public.forma_admin_reports(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp
as $function$
declare v_start timestamptz; v_end timestamptz; v_data jsonb;
begin
  if public.forma_current_role() is distinct from 'admin' then
    raise exception 'Solo administración puede consultar informes' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 365 then
    raise exception 'Rango inválido: elegí fechas consecutivas de hasta 366 días' using errcode = '22023';
  end if;
  v_start := p_from::timestamp at time zone 'America/Argentina/La_Rioja';
  v_end := (p_to + 1)::timestamp at time zone 'America/Argentina/La_Rioja';
  select jsonb_build_object(
    'meta', jsonb_build_object('from',p_from,'to',p_to,'timezone','America/Argentina/La_Rioja'),
    'sales', (
      select jsonb_build_object(
        'orders_total', count(*) filter (where s.is_sale or s.status='cancelado'),
        'orders_active', count(*) filter (where s.is_sale),
        'orders_cancelled', count(*) filter (where s.status = 'cancelado'),
        'gross_total', coalesce(sum(s.total) filter (where s.is_sale),0),
        'paid_on_orders', coalesce(sum(s.paid_amount) filter (where s.is_sale),0),
        'balance_due', coalesce(sum(s.balance_due) filter (where s.is_sale),0),
        'average_ticket', coalesce(round(avg(s.total) filter (where s.is_sale),2),0)
      )
      from (select o.*, (o.status <> 'cancelado' and not (o.status in ('presupuesto','esperando_confirmacion') and o.paid_amount = 0)) as is_sale
        from public.orders o where o.created_at >= v_start and o.created_at < v_end) s
    ),
    'quotes', (
      select jsonb_build_object(
        'open', count(*) filter (where o.quote_archived_at is null),
        'open_amount', coalesce(sum(o.total) filter (where o.quote_archived_at is null),0),
        'archived', count(*) filter (where o.quote_archived_at is not null))
      from public.orders o
      where o.created_at >= v_start and o.created_at < v_end
        and o.status in ('presupuesto','esperando_confirmacion') and o.paid_amount = 0
    ),
    'orders_by_status', (
      select coalesce(jsonb_agg(jsonb_build_object('status',s.status,'count',s.count) order by s.status),'[]'::jsonb)
      from (select o.status,count(*)::integer as count from public.orders o
        where o.created_at >= v_start and o.created_at < v_end group by o.status) s
    ),
    'payments', (
      select jsonb_build_object(
        'collected',coalesce(sum(p.amount),0),
        'count',count(*),
        'by_method',coalesce((
          select jsonb_agg(jsonb_build_object('method',m.method,'amount',m.amount,'count',m.count) order by m.amount desc)
          from (
            select coalesce(pm.name,'Sin especificar') as method,sum(p2.amount) as amount,count(*)::integer as count
            from public.payments p2 left join public.payment_methods pm on pm.id=p2.payment_method_id
            where p2.paid_at >= v_start and p2.paid_at < v_end
            group by coalesce(pm.name,'Sin especificar')
          ) m
        ),'[]'::jsonb)
      )
      from public.payments p where p.paid_at >= v_start and p.paid_at < v_end
    ),
    'top_products', (
      select coalesce(jsonb_agg(jsonb_build_object('product',p.product_name,'quantity',p.quantity,'amount',p.amount) order by p.quantity desc,p.amount desc),'[]'::jsonb)
      from (
        select i.product_name,sum(i.quantity) as quantity,coalesce(sum(i.line_total),0) as amount
        from public.order_items i join public.orders o on o.id=i.order_id
        where o.created_at >= v_start and o.created_at < v_end
          and o.status <> 'cancelado' and not i.is_quote
          and not (o.status in ('presupuesto','esperando_confirmacion') and o.paid_amount = 0)
        group by i.product_name
        order by sum(i.quantity) desc,coalesce(sum(i.line_total),0) desc
        limit 10
      ) p
    ),
    'cash', (
      select jsonb_build_object(
        'closed_shifts',count(*) filter (where s.closed_at is not null),
        'difference_total',coalesce(sum(s.difference) filter (where s.closed_at is not null),0))
      from public.forma_cash_shifts s where s.closed_at >= v_start and s.closed_at < v_end
    ),
    'production', (
      select jsonb_build_object(
        'completed_in_period',count(*) filter (where j.finished_at >= v_start and j.finished_at < v_end),
        'average_hours',coalesce(round(avg(extract(epoch from (j.finished_at-j.started_at))/3600)
          filter (where j.finished_at >= v_start and j.finished_at < v_end and j.started_at is not null and j.finished_at >= j.started_at),2),0),
        'active_backlog',count(*) filter (where j.status <> 'completed' and j.status <> 'blocked'))
      from public.forma_production_jobs j
    ),
    'delivery', jsonb_build_object(
      'delivered_in_period',(select count(*) from public.forma_delivery_jobs dj
        where dj.status='delivered' and dj.delivered_at >= v_start and dj.delivered_at < v_end),
      'by_status',(select coalesce(jsonb_agg(jsonb_build_object('status',d.status,'count',d.count) order by d.status),'[]'::jsonb)
        from (select dj.status,count(*)::integer as count from public.forma_delivery_jobs dj
          where dj.updated_at >= v_start and dj.updated_at < v_end group by dj.status) d)
    ),
    'inventory', (
      with stock as (
        select i.id,i.name,i.unit,i.min_stock,coalesce(sum(m.quantity_delta),0) as quantity
        from public.forma_inventory_items i left join public.forma_stock_movements m on m.item_id=i.id
        where i.active group by i.id,i.name,i.unit,i.min_stock
      )
      select jsonb_build_object(
        'low_stock_count',count(*) filter (where s.quantity <= s.min_stock),
        'low_stock',coalesce(jsonb_agg(jsonb_build_object('item',s.name,'quantity',s.quantity,'unit',s.unit,'minimum',s.min_stock)
          order by s.quantity-s.min_stock) filter (where s.quantity <= s.min_stock),'[]'::jsonb))
      from stock s
    ),
    'commissions', (
      select jsonb_build_object(
        'count',count(*),
        'amount',coalesce(sum(c.amount),0),
        'by_status',coalesce(jsonb_agg(jsonb_build_object('status',c.status,'count',c.count,'amount',c.amount) order by c.status),'[]'::jsonb))
      from (select fc.status,count(*)::integer as count,sum(fc.amount) as amount
        from public.forma_commissions fc where fc.created_at >= v_start and fc.created_at < v_end group by fc.status) c
    )
  ) into v_data;
  return v_data;
end
$function$;
revoke all on function public.forma_admin_reports(date,date) from public, anon;
grant execute on function public.forma_admin_reports(date,date) to authenticated;
