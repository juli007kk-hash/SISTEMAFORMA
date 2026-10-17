-- SOMOS FORMA V3.0.1 - Blindaje inicial
-- Ejecutar UNA VEZ en Supabase SQL Editor antes del piloto.

-- Impide que un administrador autenticado degrade su propia cuenta desde la app.
create or replace function public.somos_forma_prevent_self_admin_demotion()
returns trigger
language plpgsql
as $$
begin
  if old.id = auth.uid() and old.role = 'admin' and new.role <> 'admin' then
    raise exception 'No podés quitar tu propio rol de administrador';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_somos_forma_prevent_self_admin_demotion on public.profiles;
create trigger trg_somos_forma_prevent_self_admin_demotion
before update of role on public.profiles
for each row execute function public.somos_forma_prevent_self_admin_demotion();

-- Marca de versión de configuración.
insert into public.app_settings(key,value) values
('system_name', to_jsonb('SOMOS FORMA'::text)),
('production_full_payment_limit', '50000'::jsonb)
on conflict (key) do update set value=excluded.value, updated_at=now();
