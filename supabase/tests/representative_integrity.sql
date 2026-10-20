-- Solo staging: fixtures temporales revertidos dentro de la prueba.
DO $test$
DECLARE a uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid();
 rep uuid; result jsonb; t timestamptz; o uuid:=gen_random_uuid(); n bigint; rejected boolean; q text; tests text[]:='{}'; before_counts jsonb; after_counts jsonb;
BEGIN
 select jsonb_build_object('orders',(select count(*) from orders),'users',(select count(*) from auth.users),'reps',(select count(*) from forma_representatives),'terms',(select count(*) from forma_representative_commission_terms)) into before_counts;
 BEGIN
 insert into auth.users(id,email) values(a,a::text||'@example.invalid'),(r,r::text||'@example.invalid'),(outsider,outsider::text||'@example.invalid');
 update profiles set role='admin' where id=a;
 update profiles set role='representative' where id in(r,outsider);
 perform set_config('request.jwt.claim.sub',a::text,true);
 result:=forma_representative_manage(r,'TEST_'||left(r::text,8),true);rep:=(result->>'id')::uuid;
 result:=forma_representative_set_commission(rep,10);t:=(result->>'effective_from')::timestamptz;
 select count(*) into n from forma_representative_commission_terms where representative_id=rep;
 result:=forma_representative_set_commission(rep,10);
 if result->>'unchanged'<>'true' or n<>(select count(*) from forma_representative_commission_terms where representative_id=rep) then raise exception 'FAIL duplicated rate';end if;
 tests:=array_append(tests,'Habilitación y tasa sin duplicaciones');
 perform set_config('request.jwt.claim.sub',r::text,true);
 insert into orders(id,order_number,status,delivery_type,subtotal,total,paid_amount,balance_due,created_by,created_at)
 overriding system value values(o,-3,'entregado','retiro',1000,1120,1120,0,r,t);
 if (select representative_id from orders where id=o) is distinct from rep then raise exception 'FAIL attribution';end if;
 result:=forma_representative_commissions();
 if not exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text and (x->>'commission_estimate')::numeric=100) then raise exception 'FAIL commission subtotal';end if;
 tests:=array_append(tests,'Pedido atribuido y comisión sobre subtotal');
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform forma_representative_set_commission(rep,20);
 result:=forma_representative_commissions();
 if not exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text and (x->>'commission_estimate')::numeric=100) then raise exception 'FAIL retroactive rate';end if;
 perform forma_representative_set_commission(rep,null);
 result:=forma_representative_commissions();
 if not exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text and (x->>'commission_estimate')::numeric=100) then raise exception 'FAIL suspension history';end if;
 tests:=array_append(tests,'Cambio y suspensión de tasa no retroactivos');
 update orders set status='cancelado' where id=o;
 result:=forma_representative_commissions();
 if exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text and (x->>'commission_estimate')::numeric<>0) then raise exception 'FAIL cancelled commission';end if;
 tests:=array_append(tests,'Pedido cancelado sin comisión');
 perform set_config('request.jwt.claim.sub',outsider::text,true);
 result:=forma_representative_board();
 if exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text) then raise exception 'FAIL other rep orders';end if;
 result:=forma_representative_commissions();
 if exists(select 1 from jsonb_array_elements(result->'orders') x where x->>'id'=o::text) then raise exception 'FAIL other rep commissions';end if;
 rejected:=false;
 begin perform forma_representative_set_commission(rep,50);
 exception when insufficient_privilege then rejected:=true;end;
 if not rejected then raise exception 'FAIL rep sets rates';end if;
 tests:=array_append(tests,'Preventista aislado; tasas solo por administración');
 perform set_config('request.jwt.claim.sub',a::text,true);
 perform forma_representative_manage(r,'TEST_'||left(r::text,8),false);
 perform set_config('request.jwt.claim.sub',r::text,true);
 rejected:=false;
 begin insert into orders(order_number,created_by) overriding system value values(-4,r);
 exception when insufficient_privilege then if SQLERRM='PREVENTISTA_NO_HABILITADO' then rejected:=true;else raise;end if;end;
 if not rejected then raise exception 'FAIL disabled rep order';end if;
 tests:=array_append(tests,'Preventista deshabilitado no crea pedidos');
 perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
 foreach q in array array[
 'select forma_representative_board()',
 'select forma_representative_commissions()',
 format('select forma_representative_manage(%L::uuid,%L,true)',r,'TEST_FAIL'),
 format('select forma_representative_set_commission(%L::uuid,50)',rep)
 ] loop
 rejected:=false;begin execute q;exception when insufficient_privilege then rejected:=true;end;
 if not rejected then raise exception 'FAIL missing profile: %',q;end if;
 end loop;
 update profiles set active=false where id=a;
 perform set_config('request.jwt.claim.sub',a::text,true);
 rejected:=false;begin perform forma_representative_manage(r,'TEST_FAIL',true);exception when insufficient_privilege then rejected:=true;end;
 if not rejected then raise exception 'FAIL inactive admin';end if;
 tests:=array_append(tests,'Perfil ausente e inactivo rechazado');
 raise exception using errcode='ZX001',message='ROLLBACK_FIXTURES';
 EXCEPTION WHEN SQLSTATE 'ZX001' THEN NULL;
 END;
 select jsonb_build_object('orders',(select count(*) from orders),'users',(select count(*) from auth.users),'reps',(select count(*) from forma_representatives),'terms',(select count(*) from forma_representative_commission_terms)) into after_counts;
 if before_counts is distinct from after_counts then raise exception 'FAIL fixtures persisted';end if;
 perform set_config('forma.rep_verification',jsonb_build_object('passed',tests,'rolled_back',true,'counts',after_counts)::text,true);
END $test$;
select current_setting('forma.rep_verification')::jsonb verification;