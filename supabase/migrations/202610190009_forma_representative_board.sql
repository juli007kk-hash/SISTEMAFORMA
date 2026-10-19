-- Preventistas: alta controlada, atribución automática de pedidos y tablero por permisos.
-- Los pedidos creados por preventistas se vinculan al representante activo.
create or replace function public.forma_representative_order_attribution()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text; v_rep uuid;
begin
 select role into v_role from public.profiles where id=new.created_by and active=true;
 if v_role='representative' then
  select id into v_rep from public.forma_representatives
  where user_id=new.created_by and active=true limit 1;
  if v_rep is null then raise exception 'PREVENTISTA_NO_HABILITADO' using errcode='42501'; end if;
  new.representative_id=v_rep;
  new.source_channel='preventista';
 end if;
 return new;
end $$;
drop trigger if exists forma_representative_attribution_on_orders on public.orders;
create trigger forma_representative_attribution_on_orders
before insert on public.orders for each row
execute function public.forma_representative_order_attribution();

create or replace function public.forma_representative_board()
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text; v_uid uuid:=auth.uid(); v_reps jsonb; v_orders jsonb; v_candidates jsonb; v_totals jsonb;
begin
 v_role=public.forma_current_role();
 if v_role not in ('admin','representative') then raise exception 'Sin permisos de preventistas' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) into v_reps
 from (
  select rep.id,rep.user_id,rep.referral_code,rep.active,rep.branch_id,rep.created_at,
   coalesce(p.display_name,p.email) name,p.email,
   (select count(*) from public.orders o where o.representative_id=rep.id) orders_count,
   (select coalesce(sum(o.total),0) from public.orders o where o.representative_id=rep.id and o.status<>'cancelado') sales_total
  from public.forma_representatives rep join public.profiles p on p.id=rep.user_id
  where v_role='admin' or rep.user_id=v_uid
 ) r;
 if v_role='admin' then
  select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(p.display_name,p.email),'email',p.email) order by p.email),'[]'::jsonb)
   into v_candidates from public.profiles p where p.role='representative' and p.active;
 else v_candidates='[]'::jsonb; end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) into v_orders
 from (
  select o.id,o.order_number,o.status,o.total,o.paid_amount,o.balance_due,o.created_at,
   c.full_name customer_name,
   coalesce(p.display_name,p.email) representative_name,
   rep.referral_code
  from public.orders o
  join public.forma_representatives rep on rep.id=o.representative_id
  join public.profiles p on p.id=rep.user_id
  left join public.customers c on c.id=o.customer_id
  where v_role='admin' or rep.user_id=v_uid
  order by o.created_at desc limit 100
 ) x;
 select jsonb_build_object(
  'active',count(*) filter(where rep.active),
  'inactive',count(*) filter(where not rep.active),
  'orders',coalesce(sum((select count(*) from public.orders o where o.representative_id=rep.id)),0),
  'sales',coalesce(sum((select coalesce(sum(o.total),0) from public.orders o where o.representative_id=rep.id and o.status<>'cancelado')),0)
 ) into v_totals from public.forma_representatives rep
 where v_role='admin' or rep.user_id=v_uid;
 return jsonb_build_object('role',v_role,'representatives',v_reps,'candidates',v_candidates,'orders',v_orders,'totals',v_totals);
end $$;

create or replace function public.forma_representative_manage(
 p_user_id uuid,p_referral_code text,p_active boolean default true
)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_code text; v_rep public.forma_representatives%rowtype;
begin
 if public.forma_current_role()<>'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_user_id is null or not exists(select 1 from public.profiles where id=p_user_id and role='representative' and active=true)
 then raise exception 'El usuario debe tener rol preventista y estar activo' using errcode='22023'; end if;
 v_code:=upper(trim(coalesce(p_referral_code,'')));
 if v_code !~ '^[A-Z0-9_-]{4,24}$' then raise exception 'Código inválido (4-24 caracteres: letras, números, _ o -)' using errcode='22023'; end if;
 insert into public.forma_representatives(user_id,referral_code,active)
 values(p_user_id,v_code,coalesce(p_active,true))
 on conflict(user_id) do update set referral_code=excluded.referral_code,active=excluded.active
 returning * into v_rep;
 return jsonb_build_object('id',v_rep.id,'user_id',v_rep.user_id,'code',v_rep.referral_code,'active',v_rep.active);
end $$;
revoke all on function public.forma_representative_board() from public,anon;
revoke all on function public.forma_representative_manage(uuid,text,boolean) from public,anon;
grant execute on function public.forma_representative_board() to authenticated;
grant execute on function public.forma_representative_manage(uuid,text,boolean) to authenticated;