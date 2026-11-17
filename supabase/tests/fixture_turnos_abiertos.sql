-- SISTEMA FORMA | Solo para las suites de regresión escritas antes de la caja individual (20261118120000).
-- Desde esa migración todo cobro exige el turno abierto de quien cobra. Estas suites no prueban la caja:
-- este disparador (dentro de su transacción revertida) le abre el turno a cada persona de administración o ventas
-- al darla de alta, como si hubiera abierto su caja antes de atender. No se usa en la suite de caja ni en la de aceptación.
create function public.fx_prueba_turno_abierto() returns trigger language plpgsql as $f$
begin
 if new.active and new.role in ('admin','seller','cashier')
  and not exists(select 1 from public.forma_cash_shifts where opened_by=new.id and closed_at is null) then
  insert into public.forma_cash_shifts(branch_id,opened_by,opening_cash)
  select id,new.id,0 from public.forma_branches where active order by created_at limit 1;
 end if;
 return new;
end $f$;
create trigger fx_prueba_turno_abierto after insert or update of role,active on public.profiles
 for each row execute function public.fx_prueba_turno_abierto();
