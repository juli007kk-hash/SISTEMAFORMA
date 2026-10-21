-- Ownership alone is insufficient: require a currently active business role.
-- forma_current_role reads profiles.active; no client-editable JWT metadata is trusted.
alter policy forma_delivery_jobs_read_assigned on public.forma_delivery_jobs
to authenticated using (
 (select public.forma_current_role()) = 'admin'
 or ((select public.forma_current_role()) = 'delivery' and assigned_to = (select auth.uid()))
);
alter policy forma_rep_read on public.forma_representatives
to authenticated using (
 (select public.forma_current_role()) = 'admin'
 or ((select public.forma_current_role()) = 'representative' and user_id = (select auth.uid()))
);
alter policy forma_commission_read on public.forma_commissions
to authenticated using (
 (select public.forma_current_role()) = 'admin'
 or ((select public.forma_current_role()) = 'representative' and representative_id in (
  select r.id from public.forma_representatives r where r.user_id = (select auth.uid())
 ))
);
