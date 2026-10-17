-- Staging only: lectura del personal activo sin permitir escritura directa.
create policy forma_settings_read on public.app_settings for select to authenticated
 using(public.forma_current_role() is not null);
create policy forma_staff_profiles_read on public.profiles for select to authenticated
 using(public.forma_current_role()='admin');
create policy forma_customers_read on public.customers for select to authenticated
 using(public.forma_current_role() in ('admin','seller','cashier')
   or (public.forma_current_role()='representative' and created_by=(select auth.uid())));
create policy forma_orders_read on public.orders for select to authenticated
 using(public.forma_current_role() in ('admin','seller','cashier','production')
   or (public.forma_current_role()='representative' and created_by=(select auth.uid()))
   or (public.forma_current_role()='delivery' and id in
      (select order_id from public.forma_delivery_jobs where assigned_to=(select auth.uid()))));
create policy forma_order_items_read on public.order_items for select to authenticated
 using(exists(select 1 from public.orders o where o.id=order_id));
create policy forma_payments_read on public.payments for select to authenticated
 using(public.forma_current_role() in ('admin','seller','cashier')
  or (public.forma_current_role()='representative' and exists
     (select 1 from public.orders o where o.id=order_id and o.created_by=(select auth.uid()))));
-- No insert/update/delete policies on core commercial tables: only SECURITY DEFINER RPC.
