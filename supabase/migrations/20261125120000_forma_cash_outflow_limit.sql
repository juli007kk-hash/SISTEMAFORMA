-- SISTEMA FORMA | Egresos y retiros en efectivo limitados al efectivo esperado de la caja.
-- Los traspasos ya lo controlaban (TRASPASO_EXCEDE_EFECTIVO); un egreso o retiro mayor que el efectivo de la caja dejaba
-- el esperado en negativo (prueba del 23/11: movimiento de 20.000 en la caja de Vanina). Físicamente no puede salir más
-- efectivo del que hay: se rechaza. Los ajustes de administración siguen permitidos (corrigen errores, con motivo).
-- No modifica ni borra movimientos existentes.
create or replace function public.forma_cash_manual(p_shift_id uuid,p_kind text,p_amount numeric,p_method_id uuid,p_note text) returns jsonb
language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare v_shift public.forma_cash_shifts; v_move uuid; v_code text; v_admin boolean:=public.forma_current_role()='admin'; v_pending numeric; v_expected numeric;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para registrar movimientos' using errcode='42501'; end if;
 if p_kind not in ('expense','adjustment','withdrawal') then raise exception 'Tipo de movimiento inválido'; end if;
 if p_amount is null or p_amount=0 or abs(p_amount)>1000000000 or p_amount<>round(p_amount,2) then raise exception 'Importe inválido'; end if;
 if p_kind in ('expense','withdrawal') and p_amount<0 then raise exception 'Ingresá el egreso como importe positivo'; end if;
 if length(trim(coalesce(p_note,'')))<3 then raise exception 'Indicá el motivo del movimiento'; end if;
 if p_kind in ('adjustment','withdrawal') and not v_admin then
  raise exception 'SOLO_ADMINISTRACION: ajustes y retiros los registran Julián o Lulú' using errcode='42501'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is not null then raise exception 'La caja no está abierta'; end if;
 if v_shift.opened_by<>auth.uid() and not (v_admin and p_kind in ('adjustment','withdrawal')) then
  raise exception 'CAJA_AJENA: solo registrás egresos en tu propia caja' using errcode='42501'; end if;
 select code into v_code from public.payment_methods where id=p_method_id and active;
 if v_code is null then raise exception 'Medio de pago inválido'; end if;
 if p_kind='withdrawal' and v_code<>'cash' then raise exception 'Un retiro es de efectivo'; end if;
 if p_kind in ('expense','withdrawal') and v_code='cash' then
  select coalesce(sum(amount),0) into v_pending from public.forma_cash_transfers where from_shift_id=p_shift_id and status='pendiente';
  v_expected:=public.forma_cash_expected(p_shift_id);
  if p_amount+v_pending>v_expected then
   raise exception 'EFECTIVO_INSUFICIENTE: la caja tiene % en efectivo%; no puede salir %', to_char(v_expected,'FM999G999G990D00'),
    case when v_pending>0 then ' (con '||to_char(v_pending,'FM999G999G990D00')||' en traspasos pendientes)' else '' end, to_char(p_amount,'FM999G999G990D00')
    using errcode='23514'; end if;
 end if;
 insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by)
 values(p_shift_id,p_kind,case when p_kind in ('expense','withdrawal') then -p_amount else p_amount end,p_method_id,trim(p_note),auth.uid())
 returning id into v_move;
 return jsonb_build_object('id',v_move,'expected_cash',public.forma_cash_expected(p_shift_id));
end $$;
revoke all on function public.forma_cash_manual(uuid,text,numeric,uuid,text) from public,anon;
grant execute on function public.forma_cash_manual(uuid,text,numeric,uuid,text) to authenticated;
