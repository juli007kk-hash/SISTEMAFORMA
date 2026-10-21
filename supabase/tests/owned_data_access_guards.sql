-- Staging only. Uses existing payment as a read-only FK reference; all fixtures roll back.
begin;
do $test$
declare actor uuid:=gen_random_uuid(); other_actor uuid:=gen_random_uuid(); missing uuid:=gen_random_uuid();
 r1 uuid:=gen_random_uuid();r2 uuid:=gen_random_uuid();d1 uuid:=gen_random_uuid();d2 uuid:=gen_random_uuid();c1 uuid:=gen_random_uuid();c2 uuid:=gen_random_uuid();
 o1 uuid:=gen_random_uuid();o2 uuid:=gen_random_uuid();pay uuid;pay_order uuid;n bigint;
 role_name text;active_state boolean;spec record;seen integer;expected integer;checks integer:=0;
begin
 insert into auth.users(id,email) values(actor,actor::text||'@example.invalid'),(other_actor,other_actor::text||'@example.invalid');
 select id,order_id into pay,pay_order from public.payments order by id limit 1;
 if pay is null then raise exception 'This staging test needs an existing payment (read only reference)';end if;
 select least(coalesce(min(order_number),0),0)-1 into n from public.orders;
 insert into public.orders(id,order_number,created_by) overriding system value values(o1,n,actor),(o2,n-1,other_actor);
 insert into public.forma_delivery_jobs(id,order_id,assigned_to) values(d1,o1,actor),(d2,o2,other_actor);
 insert into public.forma_representatives(id,user_id,referral_code) values(r1,actor,'TEST_'||left(actor::text,8)),(r2,other_actor,'TEST_'||left(other_actor::text,8));
 insert into public.forma_commissions(id,representative_id,payment_id,order_id,commissionable_amount,amount)
 values(c1,r1,pay,pay_order,0,0),(c2,r2,pay,pay_order,0,0);

 foreach role_name in array array['admin','seller','production','cashier','representative','delivery','missing_profile','no_session','anonymous'] loop
  foreach active_state in array case when role_name in ('missing_profile','no_session','anonymous') then array[false] else array[true,false] end loop
   update public.profiles set role=case when role_name in ('missing_profile','no_session','anonymous') then 'seller' else role_name end,active=active_state where id=actor;
   perform set_config('request.jwt.claim.sub',case when role_name in ('no_session','anonymous') then '' when role_name='missing_profile' then missing::text else actor::text end,true);
   for spec in select * from (values
    ('forma_delivery_jobs','delivery',d1,d2),
    ('forma_representatives','representative',r1,r2),
    ('forma_commissions','representative',c1,c2)
   ) t(tbl,owner_role,own_id,other_id) loop
    expected:=case when active_state and role_name='admin' then 2 when active_state and role_name=spec.owner_role then 1 else 0 end;
    if role_name='anonymous' then set local role anon;else set local role authenticated;end if;
    begin
     execute format('select count(*) from public.%I where id in ($1,$2)',spec.tbl) into seen using spec.own_id,spec.other_id;
    exception when insufficient_privilege then
     if role_name<>'anonymous' then raise;end if;seen:=0;
    end;
    reset role;
    if seen<>expected then raise exception 'FAIL role=% active=% table=% expected=% seen=%',role_name,active_state,spec.tbl,expected,seen;end if;
    if expected=1 then
     set local role authenticated;
     execute format('select count(*) from public.%I where id=$1',spec.tbl) into seen using spec.own_id;
     reset role;
     if seen<>1 then raise exception 'FAIL ownership isolation %',spec.tbl;end if;
     checks:=checks+1;
    end if;
    checks:=checks+1;
   end loop;
  end loop;
 end loop;
 -- Sales suspension is distinct from login deactivation: historical commissions stay readable.
 update public.profiles set role='representative',active=true where id=actor;
 update public.forma_representatives set active=false where id=r1;
 perform set_config('request.jwt.claim.sub',actor::text,true);
 set local role authenticated;
 select count(*) into seen from public.forma_commissions where id=c1;
 reset role;
 if seen<>1 then raise exception 'FAIL historical commission after sales suspension';end if;
 checks:=checks+1;
 perform set_config('forma.rls_result',jsonb_build_object('checks',checks,'status','passed','fixtures','rolled back after result')::text,true);
end $test$;
select current_setting('forma.rls_result')::jsonb as result;
rollback;
