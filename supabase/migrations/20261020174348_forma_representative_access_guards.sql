-- Preventistas: denegar acceso cuando falta sesión o perfil activo.
CREATE OR REPLACE FUNCTION public.forma_representative_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_role text; v_uid uuid:=auth.uid(); v_reps jsonb; v_orders jsonb; v_candidates jsonb; v_totals jsonb;
begin
 v_role=public.forma_current_role();
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','representative') then raise exception 'Sin permisos de preventistas' using errcode='42501'; end if;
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
   coalesce(p.display_name,p.email) representative_name,rep.referral_code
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
end $function$;

CREATE OR REPLACE FUNCTION public.forma_representative_commissions()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_role text:=public.forma_current_role(); v_uid uuid:=auth.uid(); v_terms jsonb; v_orders jsonb; v_summary jsonb;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','representative') then raise exception 'Sin permisos' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(t) order by t.effective_from desc),'[]'::jsonb)
 into v_terms from (
  select term.id,term.representative_id,term.rate_pct,term.effective_from,term.effective_until,
   rep.referral_code,coalesce(p.display_name,p.email) representative_name
  from public.forma_representative_commission_terms term
  join public.forma_representatives rep on rep.id=term.representative_id
  join public.profiles p on p.id=rep.user_id
  where v_role='admin' or rep.user_id=v_uid
 ) t;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) into v_orders
 from (
  select o.id,o.order_number,o.created_at,o.status,o.total,o.subtotal,o.paid_amount,o.balance_due,
   rep.id representative_id,rep.referral_code,
   coalesce(p.display_name,p.email) representative_name,
   term.rate_pct,term.effective_from,
   case when term.rate_pct is not null and o.status='entregado' and o.balance_due<=0.01 and o.paid_amount>=o.total-0.01
     then round(o.subtotal*term.rate_pct/100,2) else 0 end commission_estimate,
   case when term.id is null or term.rate_pct is null then 'sin_regla'
     when o.status='cancelado' then 'anulado'
     when o.status='entregado' and o.balance_due<=0.01 and o.paid_amount>=o.total-0.01 then 'estimado_elegible'
     else 'pendiente' end commission_status
  from public.orders o
  join public.forma_representatives rep on rep.id=o.representative_id
  join public.profiles p on p.id=rep.user_id
  left join lateral (
    select t.id,t.rate_pct,t.effective_from
    from public.forma_representative_commission_terms t
    where t.representative_id=rep.id and o.created_at>=t.effective_from
      and (t.effective_until is null or o.created_at<t.effective_until)
    order by t.effective_from desc limit 1
  ) term on true
  where v_role='admin' or rep.user_id=v_uid
  order by o.created_at desc limit 200
 ) x;
 select jsonb_build_object(
   'orders_with_terms',count(*) filter(where x->>'commission_status' not in ('sin_regla','anulado')),
   'eligible_orders',count(*) filter(where x->>'commission_status'='estimado_elegible'),
   'estimated_total',coalesce(sum((x->>'commission_estimate')::numeric),0)
 ) into v_summary from jsonb_array_elements(v_orders) x;
 return jsonb_build_object('terms',v_terms,'orders',v_orders,'summary',v_summary,
  'notice','Solo estimaciones sobre subtotal de pedidos entregados y totalmente cobrados; no generan pagos ni obligaciones contables.');
end $function$;

CREATE OR REPLACE FUNCTION public.forma_representative_manage(p_user_id uuid, p_referral_code text, p_active boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_code text; v_rep public.forma_representatives%rowtype;
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_user_id is null or not exists(select 1 from public.profiles where id=p_user_id and role='representative' and active=true)
 then raise exception 'El usuario debe tener rol preventista y estar activo' using errcode='22023'; end if;
 v_code:=upper(trim(coalesce(p_referral_code,'')));
 if v_code !~ '^[A-Z0-9_-]{4,24}$' then raise exception 'Código inválido (4-24 caracteres: letras, números, _ o -)' using errcode='22023'; end if;
 insert into public.forma_representatives(user_id,referral_code,active)
 values(p_user_id,v_code,coalesce(p_active,true))
 on conflict(user_id) do update set referral_code=excluded.referral_code,active=excluded.active
 returning * into v_rep;
 return jsonb_build_object('id',v_rep.id,'user_id',v_rep.user_id,'code',v_rep.referral_code,'active',v_rep.active);
end $function$;

CREATE OR REPLACE FUNCTION public.forma_representative_set_commission(p_representative_id uuid, p_rate_pct numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_now timestamptz:=clock_timestamp(); v_current public.forma_representative_commission_terms%rowtype; v_new public.forma_representative_commission_terms%rowtype;
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_representative_id is null or not exists(select 1 from public.forma_representatives where id=p_representative_id)
 then raise exception 'Preventista inexistente' using errcode='22023'; end if;
 if p_rate_pct is not null and (p_rate_pct<0 or p_rate_pct>100 or p_rate_pct<>round(p_rate_pct,3))
 then raise exception 'Porcentaje inválido' using errcode='22023'; end if;
 perform 1 from public.forma_representatives where id=p_representative_id for update;
 select * into v_current from public.forma_representative_commission_terms
 where representative_id=p_representative_id and effective_until is null for update;
 if found and v_current.rate_pct is not distinct from p_rate_pct then
  return jsonb_build_object('id',v_current.id,'rate_pct',v_current.rate_pct,'unchanged',true);
 end if;
 if found then
  update public.forma_representative_commission_terms
  set effective_until=greatest(v_now,v_current.effective_from+interval '1 microsecond')
  where id=v_current.id;
  v_now:=greatest(v_now,v_current.effective_from+interval '1 microsecond');
 end if;
 insert into public.forma_representative_commission_terms(representative_id,rate_pct,effective_from,updated_by)
 values(p_representative_id,p_rate_pct,v_now,auth.uid()) returning * into v_new;
 return jsonb_build_object('id',v_new.id,'rate_pct',v_new.rate_pct,'effective_from',v_new.effective_from,'unchanged',false);
end $function$;

