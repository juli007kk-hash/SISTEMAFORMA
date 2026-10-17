-- FORMA staging bootstrap. Empty schema; no production customers or orders copied.
create extension if not exists pgcrypto;
create type public.forma_pricing_type as enum ('fixed','tiered','configured','quote');

create table public.categories(
 id uuid primary key default gen_random_uuid(), name text not null unique, slug text not null unique,
 sort_order integer not null default 0,active boolean not null default true,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.products(
 id uuid primary key default gen_random_uuid(),category_id uuid references public.categories(id),
 master_code text unique,name text not null,slug text not null unique,description text,
 pricing_type public.forma_pricing_type not null default 'fixed',base_price numeric(14,2),
 image_url text,quote_label text default 'Solicitar cotización',
 active boolean not null default true,sort_order integer not null default 0,
 metadata jsonb not null default '{}'::jsonb,created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),check(base_price is null or base_price>=0));
create table public.product_variants(
 id uuid primary key default gen_random_uuid(),product_id uuid not null references public.products(id),
 code text unique,name text not null,attributes jsonb not null default '{}'::jsonb,
 min_qty integer,max_qty integer,price numeric(14,2),price_delta numeric(14,2) not null default 0,
 active boolean not null default true,sort_order integer not null default 0,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(min_qty is null or min_qty>0),check(max_qty is null or max_qty>=coalesce(min_qty,1)),
 check(price is null or price>=0));
create table public.profiles(
 id uuid primary key references auth.users(id) on delete cascade,email text,display_name text,
 role text not null default 'seller' check(role in ('admin','seller')),
 active boolean not null default true,created_at timestamptz not null default now(),
 updated_at timestamptz not null default now());
create table public.customers(
 id uuid primary key default gen_random_uuid(),full_name text not null,phone text,instagram text,
 email text,address text,notes text,created_by uuid default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.orders(
 id uuid primary key default gen_random_uuid(),order_number bigint generated always as identity unique,
 customer_id uuid references public.customers(id),
 status text not null default 'presupuesto'
 check(status in ('presupuesto','esperando_confirmacion','confirmado','en_produccion','listo','enviado','entregado','cancelado')),
 delivery_type text not null default 'retiro' check(delivery_type in ('retiro','delivery','preventista')),
 delivery_amount numeric(14,2) not null default 0,subtotal numeric(14,2) not null default 0,
 surcharge_amount numeric(14,2) not null default 0,total numeric(14,2) not null default 0,
 deposit_required numeric(14,2) not null default 0,paid_amount numeric(14,2) not null default 0,
 balance_due numeric(14,2) not null default 0,notes text,created_by uuid default auth.uid(),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(delivery_amount>=0 and subtotal>=0 and surcharge_amount>=0 and total>=0 and
 deposit_required>=0 and paid_amount>=0 and balance_due>=0));
create table public.order_items(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references public.orders(id),
 product_id uuid references public.products(id),variant_id uuid references public.product_variants(id),
 product_name text not null,product_code text,configuration jsonb not null default '{}'::jsonb,
 quantity numeric(14,3) not null default 1 check(quantity>0),unit_price numeric(14,2),
 line_total numeric(14,2),is_quote boolean not null default false,notes text,
 created_at timestamptz not null default now());
create table public.payment_methods(
 id uuid primary key default gen_random_uuid(),code text not null unique,name text not null,
 active boolean not null default true,sort_order integer not null default 0);
create table public.payments(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references public.orders(id),
 payment_method_id uuid references public.payment_methods(id),amount numeric(14,2) not null check(amount>0),
 reference text,notes text,paid_at timestamptz not null default now(),
 created_by uuid default auth.uid(),created_at timestamptz not null default now());
create table public.app_settings(
 key text primary key,value jsonb not null,updated_at timestamptz not null default now());
insert into public.payment_methods(code,name,sort_order) values
 ('cash','Efectivo',10),('transfer','Transferencia',20),('debit','Tarjeta de débito',30),
 ('credit','Tarjeta de crédito',40),('qr','QR',50);
insert into public.app_settings(key,value) values
 ('system_name',to_jsonb('SOMOS FORMA'::text)),('production_full_payment_limit','50000'::jsonb);

-- Auth user creation creates seller profile; admin promotion is manual or service-role only.
create or replace function public.forma_new_auth_user() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,email,display_name,role,active)
 values(new.id,new.email,coalesce(nullif(new.raw_user_meta_data->>'display_name',''),new.email),'seller',true)
 on conflict(id) do nothing;
 return new;
end $$;
create trigger forma_auth_user_created after insert on auth.users
for each row execute function public.forma_new_auth_user();

-- Restrict writes by default. Public catalogue is read-only.
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_variants enable row level security;
alter table public.profiles enable row level security;
alter table public.customers enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payment_methods enable row level security;
alter table public.payments enable row level security;
alter table public.app_settings enable row level security;
create policy public_categories_read on public.categories for select to anon,authenticated using(active=true);
create policy public_products_read on public.products for select to anon,authenticated using(active=true);
create policy public_variants_read on public.product_variants for select to anon,authenticated using(active=true);
create policy public_methods_read on public.payment_methods for select to anon,authenticated using(active=true);
create policy self_profile_read on public.profiles for select to authenticated using(id=(select auth.uid()));
-- The original frontend will be refactored to call secure RPCs instead of direct REST writes.
-- No direct writes to customers/orders/order_items/payments are allowed.
-- No public access to app_settings or profiles beyond the owner's row.
