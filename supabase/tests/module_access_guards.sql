-- Staging only. Every fixture is rolled back; writes receive invalid inputs.
begin;
do $test$
declare actor uuid:=gen_random_uuid(); missing uuid:=gen_random_uuid(); role_name text;
 active_state boolean; spec record; should_allow boolean; permitted integer:=0; rejected integer:=0;
 observed text; observed_state text; original_counts jsonb;
begin
 select jsonb_build_object('users',(select count(*) from auth.users),'orders',(select count(*) from public.orders),'payments',(select count(*) from public.payments),'stock_movements',(select count(*) from public.forma_stock_movements)) into original_counts;
 insert into auth.users(id,email) values(actor,actor::text||'@example.invalid');
 foreach role_name in array array['admin','seller','production','cashier','representative','delivery','missing_profile','no_session','anonymous'] loop
  foreach active_state in array case when role_name in ('missing_profile','no_session','anonymous') then array[false] else array[true,false] end loop
   update public.profiles set role=case when role_name in ('missing_profile','no_session','anonymous') then 'seller' else role_name end,active=active_state where id=actor;
   perform set_config('request.jwt.claim.sub',case when role_name in ('no_session','anonymous') then '' when role_name='missing_profile' then missing::text else actor::text end,true);
   for spec in select * from (values ('select public.forma_cash_snapshot()',array['admin','cashier']::text[],null::text),
('select public.forma_cash_open(null)',array['admin','cashier']::text[],'Importe inicial inválido'::text),
('select public.forma_cash_close(null,null,null)',array['admin','cashier']::text[],'Efectivo contado inválido'::text),
('select public.forma_cash_manual(null,''invalid'',null,null,null)',array['admin','cashier']::text[],'Tipo de movimiento inválido'::text),
('select public.forma_production_board()',array['admin','seller','production']::text[],null::text),
('select public.forma_production_update(null,''invalid'',null,null,null)',array['admin','seller','production']::text[],'Estado inválido'::text),
('select public.forma_production_materials()',array['admin','production']::text[],null::text),
('select public.forma_production_consume_material(null,null,null,null)',array['admin','production']::text[],'Falta identificador de operación'::text),
('select public.forma_recipe_job_preview()',array['admin','seller','production']::text[],null::text)) as t(call,roles,expected_error) loop
    should_allow:=active_state and role_name=any(spec.roles);
    observed:=null;observed_state:=null;
    if role_name='anonymous' then execute 'set local role anon';else execute 'set local role authenticated';end if;
    begin execute spec.call;
    exception when others then observed:=SQLERRM;observed_state:=SQLSTATE;end;
    reset role;
    if should_allow then
     if observed is distinct from spec.expected_error then raise exception 'FAIL allowed % active=% call=% error=%',role_name,active_state,spec.call,observed;end if;
     permitted:=permitted+1;
    else
     if observed_state is distinct from '42501' then raise exception 'FAIL denied % active=% call=% state=% error=%',role_name,active_state,spec.call,observed_state,observed;end if;
     rejected:=rejected+1;
    end if;
   end loop;
  end loop;
 end loop;
 perform set_config('forma.test_result',jsonb_build_object('allowed_checks',permitted,'denied_checks',rejected,'total',permitted+rejected,'before_counts',original_counts,'fixture_rollback','transaction rollback follows')::text,true);
end $test$;
select current_setting('forma.test_result')::jsonb as permission_test_results;
rollback;
