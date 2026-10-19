-- Informes operativos de solo lectura, restringidos al rol administrador.
create or replace function public.forma_admin_reports(p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $function$
declare
  v_start timestamptz;
  v_end timestamptz;
  v_data jsonb;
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
        'orders_total', count(*),
        'orders_active', count(*) filter (where o.status <> 'cancelado'),
        'orders_cancelled', count(*) filter (where o.status = 'cancelado'),
        'gross_total', coalesce(sum(o.total) filter (where o.status <> 'cancelado'),0),
        'paid_on_orders', coalesce(sum(o.paid_amount) filter (where o.status <> 'cancelado'),0),
        'balance_due', coalesce(sum(o.balance_due) filter (where o.status <> 'cancelado'),0),
        'average_ticket', coalesce(round(avg(o.total) filter (where o.status <> 'cancelado'),2),0)
      )
      from public.orders o
      where o.created_at >= v_start and o.created_at < v_end
    ),
    'orders_by_status', (
      select coalesce(jsonb_agg(jsonb_build_object('status',s.status,'count',s.count) order by s.status),'[]'::jsonb)
      from (
        select o.status,count(*)::integer as count
        from public.orders o
        where o.created_at >= v_start and o.created_at < v_end
        group by o.status
      ) s
    ),
    'payments', (
      select jsonb_build_object(
        'collected',coalesce(sum(p.amount),0),
        'count',count(*),
        'by_method',coalesce((
          select jsonb_agg(jsonb_build_object('method',m.method,'amount',m.amount,'count',m.count) order by m.amount desc)
          from (
            select coalesce(pm.name,'Sin especificar') as method,sum(p2.amount) as amount,count(*)::integer as count
            from public.payments p2
            left join public.payment_methods pm on pm.id=p2.payment_method_id
            where p2.paid_at >= v_start and p2.paid_at < v_end
            group by coalesce(pm.name,'Sin especificar')
          ) m
        ),'[]'::jsonb)
      )
      from public.payments p
      where p.paid_at >= v_start and p.paid_at < v_end
    ),
    'top_products', (
      select coalesce(jsonb_agg(jsonb_build_object('product',p.product_name,'quantity',p.quantity,'amount',p.amount) order by p.quantity desc,p.amount desc),'[]'::jsonb)
      from (
        select i.product_name,sum(i.quantity) as quantity,coalesce(sum(i.line_total),0) as amount
        from public.order_items i
        join public.orders o on o.id=i.order_id
        where o.created_at >= v_start and o.created_at < v_end
          and o.status <> 'cancelado' and not i.is_quote
        group by i.product_name
        order by sum(i.quantity) desc,coalesce(sum(i.line_total),0) desc
        limit 10
      ) p
    ),
    'cash', (
      select jsonb_build_object(
        'closed_shifts',count(*) filter (where s.closed_at is not null),
        'difference_total',coalesce(sum(s.difference) filter (where s.closed_at is not null),0)
      )
      from public.forma_cash_shifts s
      where s.closed_at >= v_start and s.closed_at < v_end
    ),
    'production', (
      select jsonb_build_object(
        'completed_in_period',count(*) filter (where j.finished_at >= v_start and j.finished_at < v_end),
        'average_hours',coalesce(round(avg(extract(epoch from (j.finished_at-j.started_at))/3600)
          filter (where j.finished_at >= v_start and j.finished_at < v_end and j.started_at is not null and j.finished_at >= j.started_at),2),0),
        'active_backlog',count(*) filter (where j.status <> 'completed' and j.status <> 'blocked')
      )
      from public.forma_production_jobs j
    ),
    'delivery', jsonb_build_object(
      'delivered_in_period',(select count(*) from public.forma_delivery_jobs dj
        where dj.status='delivered' and dj.delivered_at >= v_start and dj.delivered_at < v_end),
      'by_status',(select coalesce(jsonb_agg(jsonb_build_object('status',d.status,'count',d.count) order by d.status),'[]'::jsonb)
        from (
          select dj.status,count(*)::integer as count
          from public.forma_delivery_jobs dj
          where dj.updated_at >= v_start and dj.updated_at < v_end
          group by dj.status
        ) d)
    ),
    'inventory', (
      with stock as (
        select i.id,i.name,i.unit,i.min_stock,coalesce(sum(m.quantity_delta),0) as quantity
        from public.forma_inventory_items i
        left join public.forma_stock_movements m on m.item_id=i.id
        where i.active
        group by i.id,i.name,i.unit,i.min_stock
      )
      select jsonb_build_object(
        'low_stock_count',count(*) filter (where s.quantity <= s.min_stock),
        'low_stock',coalesce(jsonb_agg(jsonb_build_object('item',s.name,'quantity',s.quantity,'unit',s.unit,'minimum',s.min_stock)
          order by s.quantity-s.min_stock) filter (where s.quantity <= s.min_stock),'[]'::jsonb)
      )
      from stock s
    ),
    'commissions', (
      select jsonb_build_object(
        'count',count(*),
        'amount',coalesce(sum(c.amount),0),
        'by_status',coalesce(jsonb_agg(jsonb_build_object('status',c.status,'count',c.count,'amount',c.amount) order by c.status),'[]'::jsonb)
      )
      from (
        select fc.status,count(*)::integer as count,sum(fc.amount) as amount
        from public.forma_commissions fc
        where fc.created_at >= v_start and fc.created_at < v_end
        group by fc.status
      ) c
    )
  ) into v_data;
  return v_data;
end
$function$;

revoke all on function public.forma_admin_reports(date,date) from public, anon;
grant execute on function public.forma_admin_reports(date,date) to authenticated;
