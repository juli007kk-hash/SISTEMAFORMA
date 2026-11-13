-- Una cuenta nueva de Supabase Auth ya no se convierte en vendedor ACTIVO: su perfil nace desactivado y sin acceso.
-- El personal se sigue creando desde la función forma-admin-users, que actualiza el perfil (UPSERT) con el rol elegido y active=true.
-- Obligatorio antes de habilitar cualquier registro público (clientes de la web comercial). No modifica perfiles existentes.
create or replace function public.forma_new_auth_user() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,email,display_name,role,active)
 values(new.id,new.email,coalesce(nullif(new.raw_user_meta_data->>'display_name',''),new.email),'seller',false)
 on conflict(id) do nothing;
 return new;
end $$;
revoke execute on function public.forma_new_auth_user() from public, anon, authenticated;
