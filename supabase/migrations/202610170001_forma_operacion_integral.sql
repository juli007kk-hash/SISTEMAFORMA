-- SISTEMA FORMA V3. Borrador de migración para staging; NO ejecutar en producción.
-- Extiende las tablas existentes sin eliminar registros.
create extension if not exists pgcrypto;
create or replace function public.forma_current_role() returns text language sql stable
security definer set search_path = '' as $$
 select role from public.profiles where id=(select auth.uid()) and active=true limit 1;
$$;
revoke all on function public.forma_current_role() from public,anon;
grant execute on function public.forma_current_role() to authenticated;

do $$
declare r record;
begin
 for r in select conname from pg_constraint where conrelid='public.profiles'::regclass
   and contype='c' and pg_get_constraintdef(oid) like '%role%'
 loop execute format('alter table public.profiles drop constraint %I',r.conname); end loop;
end $$;
alter table public.profiles add constraint forma_profiles_roles_check
 check(role in ('admin','seller','representative','production','delivery','cashier'));

create table if not exists public.forma_branches(
 id uuid primary key default gen_random_uuid(),code text unique not null,name text not null,
 active boolean not null default true,created_at timestamptz not null default now());
insert into public.forma_branches(code,name) values('LR-CENTRO','FORMA La Rioja')
on conflict(code) do nothing;
create table if not exists public.forma_representatives(
 id uuid primary key default gen_random_uuid(),user_id uuid not null unique references public.profiles(id),
 referral_code text not null unique,branch_id uuid references public.forma_branches(id),
 active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.forma_commission_rules(
 id uuid primary key default gen_random_uuid(),product_id uuid references public.products(id),
 category_id uuid references public.categories(id),rate numeric(7,4) not null check(rate between 0 and 1),
 active boolean not null default true,
 check((product_id is not null)::int+(category_id is not null)::int=1));
create table if not exists public.forma_commissions(
 id uuid primary key default gen_random_uuid(),representative_id uuid not null references public.forma_representatives(id),
 payment_id uuid not null references public.payments(id),order_id uuid not null references public.orders(id),
 commissionable_amount numeric(12,2) not null check(commissionable_amount>=0),
 amount numeric(12,2) not null check(amount>=0),
 status text not null default 'pending' check(status in ('pending','approved','settled','reversed')),
 created_at timestamptz not null default now(),unique(representative_id,payment_id));
create table if not exists public.forma_commission_settlements(
 id uuid primary key default gen_random_uuid(),representative_id uuid not null references public.forma_representatives(id),
 period_from date not null,period_to date not null,total numeric(12,2) not null check(total>=0),
 paid_at timestamptz,created_by uuid references public.profiles(id),
 created_at timestamptz not null default now(),check(period_to>=period_from));
create table if not exists public.forma_partners(
 id uuid primary key default gen_random_uuid(),name text not null,contact_name text,phone text,
 referral_code text unique not null,benefit jsonb not null default '{}'::jsonb,
 valid_from date,valid_to date,active boolean not null default true,
 created_at timestamptz not null default now());
create table if not exists public.forma_inventory_items(
 id uuid primary key default gen_random_uuid(),code text unique,name text not null,unit text not null,
 min_stock numeric(14,3) not null default 0 check(min_stock>=0),
 cost numeric(14,2) check(cost>=0),branch_id uuid references public.forma_branches(id),
 active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.forma_stock_movements(
 id uuid primary key default gen_random_uuid(),item_id uuid not null references public.forma_inventory_items(id),
 quantity_delta numeric(14,3) not null check(quantity_delta<>0),reason text not null,
 order_id uuid references public.orders(id),created_by uuid references public.profiles(id),
 created_at timestamptz not null default now());
create table if not exists public.forma_cash_shifts(
 id uuid primary key default gen_random_uuid(),branch_id uuid not null references public.forma_branches(id),
 opened_by uuid not null references public.profiles(id),opened_at timestamptz not null default now(),
 opening_cash numeric(12,2) not null default 0 check(opening_cash>=0),
 closed_by uuid references public.profiles(id),closed_at timestamptz,
 expected_cash numeric(12,2),counted_cash numeric(12,2),difference numeric(12,2),notes text,
 check((closed_at is null)=(closed_by is null)));
create unique index if not exists forma_one_open_shift on public.forma_cash_shifts(branch_id) where closed_at is null;
create table if not exists public.forma_cash_movements(
 id uuid primary key default gen_random_uuid(),shift_id uuid not null references public.forma_cash_shifts(id),
 payment_id uuid references public.payments(id),kind text not null
 check(kind in ('opening','payment','expense','refund','adjustment')),
 amount numeric(12,2) not null check(amount<>0),payment_method_id uuid references public.payment_methods(id),
 note text,created_by uuid not null references public.profiles(id),created_at timestamptz not null default now());
create table if not exists public.forma_production_jobs(
 id uuid primary key default gen_random_uuid(),order_item_id uuid not null unique references public.order_items(id),
 assigned_to uuid references public.profiles(id),priority integer not null default 0,
 status text not null default 'queued' check(status in ('queued','in_progress','proof_pending','approved','completed','blocked')),
 due_at timestamptz,started_at timestamptz,finished_at timestamptz,notes text,
 updated_at timestamptz not null default now());
create table if not exists public.forma_delivery_jobs(
 id uuid primary key default gen_random_uuid(),order_id uuid not null unique references public.orders(id),
 assigned_to uuid references public.profiles(id),
 status text not null default 'pending' check(status in ('pending','assigned','in_transit','delivered','failed')),
 address text,zone text,delivery_fee numeric(12,2) not null default 0 check(delivery_fee>=0),
 proof_path text,delivered_at timestamptz,notes text,updated_at timestamptz not null default now());
create table if not exists public.forma_order_files(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references public.orders(id),
 order_item_id uuid references public.order_items(id),storage_path text not null unique,
 original_name text not null,mime_type text,size_bytes bigint check(size_bytes>=0),
 kind text not null default 'customer' check(kind in ('customer','proof','approved','production','delivery')),
 uploaded_by uuid references public.profiles(id),approved_at timestamptz,
 created_at timestamptz not null default now());
create table if not exists public.forma_order_events(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references public.orders(id),
 event_type text not null,actor_id uuid references public.profiles(id),
 old_value jsonb,new_value jsonb,created_at timestamptz not null default now());
create table if not exists public.forma_public_order_access(
 order_id uuid primary key references public.orders(id),token_hash text not null unique,
 expires_at timestamptz,created_at timestamptz not null default now());
create table if not exists public.forma_idempotency(
 request_id uuid primary key,actor_id uuid references public.profiles(id),
 kind text not null,payload_hash text not null,result jsonb,created_at timestamptz not null default now());
create table if not exists public.forma_notifications(
 id uuid primary key default gen_random_uuid(),order_id uuid references public.orders(id),
 channel text not null check(channel in ('whatsapp','email','internal')),
 recipient text not null,template text not null,
 status text not null default 'pending' check(status in ('pending','sent','failed','cancelled')),
 attempts integer not null default 0 check(attempts>=0),
 created_at timestamptz not null default now(),sent_at timestamptz);
alter table public.orders add column if not exists branch_id uuid references public.forma_branches(id);
alter table public.orders add column if not exists representative_id uuid references public.forma_representatives(id);
alter table public.orders add column if not exists partner_id uuid references public.forma_partners(id);
alter table public.orders add column if not exists source_channel text;
alter table public.orders add column if not exists urgent boolean not null default false;

-- Ninguna de las tablas nuevas permite escrituras directas desde el navegador.
do $$
declare t text;
begin
 foreach t in array array[
 'forma_branches','forma_representatives','forma_commission_rules','forma_commissions',
 'forma_commission_settlements','forma_partners','forma_inventory_items','forma_stock_movements',
 'forma_cash_shifts','forma_cash_movements','forma_production_jobs','forma_delivery_jobs',
 'forma_order_files','forma_order_events','forma_public_order_access','forma_idempotency','forma_notifications'
 ] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from anon,authenticated',t);
 end loop;
end $$;
grant select on public.forma_branches,public.forma_representatives,
 public.forma_commissions to authenticated;
-- El costo es información exclusivamente administrativa; no otorgar SELECT general.
grant select (id,code,name,unit,min_stock,branch_id,active,created_at)
 on public.forma_inventory_items to authenticated;
create policy forma_branches_read on public.forma_branches for select to authenticated
 using(public.forma_current_role() is not null);
create policy forma_inventory_read on public.forma_inventory_items for select to authenticated
 using(public.forma_current_role() is not null);
create policy forma_rep_read on public.forma_representatives for select to authenticated
 using(user_id=(select auth.uid()) or public.forma_current_role()='admin');
create policy forma_commission_read on public.forma_commissions for select to authenticated
 using(public.forma_current_role()='admin' or representative_id in
 (select id from public.forma_representatives where user_id=(select auth.uid())));

-- La administración de usuarios se serializa para proteger al último admin.
create or replace function public.forma_admin_update_profile(
 p_actor uuid,p_target uuid,p_patch jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare old_row public.profiles%rowtype;
declare updated public.profiles%rowtype;
declare next_role text;
declare next_active boolean;
begin
 perform pg_advisory_xact_lock(910177,101);
 if not exists(select 1 from public.profiles where id=p_actor and role='admin' and active=true)
 then raise exception 'FORBIDDEN'; end if;
 select * into old_row from public.profiles where id=p_target for update;
 if not found then raise exception 'USER_NOT_FOUND'; end if;
 next_role:=coalesce(p_patch->>'role',old_row.role);
 next_active:=coalesce((p_patch->>'active')::boolean,old_row.active);
 if next_role not in ('admin','seller','representative','production','delivery','cashier')
 then raise exception 'INVALID_ROLE'; end if;
 if p_actor=p_target and (next_role<>'admin' or not next_active)
 then raise exception 'CANNOT_DEMOTE_SELF'; end if;
 if old_row.role='admin' and old_row.active and (next_role<>'admin' or not next_active)
 and (select count(*) from public.profiles where role='admin' and active)<=1
 then raise exception 'LAST_ADMIN'; end if;
 update public.profiles set role=next_role,active=next_active,
 display_name=case when p_patch ? 'display_name' then
 nullif(left(trim(p_patch->>'display_name'),120),'') else display_name end
 where id=p_target returning * into updated;
 return jsonb_build_object('id',updated.id,'role',updated.role,
 'active',updated.active,'display_name',updated.display_name);
end $$;
revoke all on function public.forma_admin_update_profile(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.forma_admin_update_profile(uuid,uuid,jsonb) to service_role;

-- PENDIENTE: RPC atómica de pedidos, guardas de estado, stock, caja, comisiones,
-- almacenamiento privado y pruebas integradas de RLS. No declarar producción lista.
