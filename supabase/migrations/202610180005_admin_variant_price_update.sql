-- Solo administradores autenticados pueden actualizar variantes.
create policy forma_admin_variants_update
on public.product_variants
for update to authenticated
using (public.forma_current_role() = 'admin')
with check (public.forma_current_role() = 'admin');
