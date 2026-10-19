-- SISTEMA FORMA / staging: corrección reproducible del error 403 en pedidos.
-- La policy forma_orders_read consulta forma_delivery_jobs para asignaciones
-- de repartidores. PostgreSQL exige SELECT sobre esa tabla incluso cuando
-- el usuario autenticado es vendedor interno o administrador.
-- El acceso a filas se restringe con RLS a las asignadas y a administradores.

grant select on table public.forma_delivery_jobs to authenticated;

create policy forma_delivery_jobs_read_assigned
on public.forma_delivery_jobs
for select to authenticated
using (
  assigned_to = (select auth.uid())
  or public.forma_current_role() = 'admin'
);
