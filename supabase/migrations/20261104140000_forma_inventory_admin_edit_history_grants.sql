-- SISTEMA FORMA | Sprint 2 | Permisos mínimos para editar insumos y ver su historial.
-- inventory.js edita forma_inventory_items (PATCH) y lee forma_stock_movements, pero
-- "authenticated" no tenía esos privilegios: las políticas de administrador nunca se aplicaban.
-- Se otorga solo lo que usa la interfaz. Las políticas RLS existentes siguen decidiendo
-- quién puede hacerlo (forma_inventory_admin_update y forma_stock_movements_read: solo admin).
-- No se otorga SELECT sobre "cost" (dato administrativo) ni sobre created_by/order_id.

grant update (code, name, unit, min_stock, cost, active)
  on public.forma_inventory_items to authenticated;

grant select (item_id, quantity_delta, reason, created_at)
  on public.forma_stock_movements to authenticated;
