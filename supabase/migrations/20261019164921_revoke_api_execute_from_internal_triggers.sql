-- These functions are invoked only by PostgreSQL triggers, never through the Supabase Data API.
-- Existing triggers keep their bindings; client roles must not call the SECURITY DEFINER functions directly.
revoke execute on function public.forma_cash_payment_trigger() from public, anon, authenticated;
revoke execute on function public.forma_new_auth_user() from public, anon, authenticated;
revoke execute on function public.forma_representative_order_attribution() from public, anon, authenticated;
