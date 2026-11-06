-- SISTEMA FORMA | FORMA PRUEBAS (exlrbhwrsqncxjrknpnn) · SQL Editor · migración 20261104140000
-- Ejecutar los bloques EN ORDEN y de a uno. No contiene datos ni credenciales.
-- NO usar en FORMA PEDIDOS. NO usar supabase db push.

-- ═════ BLOQUE A · Estado previo (solo lectura). Guardar el resultado. ═════
select current_database() base,
 has_column_privilege('authenticated','public.forma_inventory_items','name','UPDATE')       as editar_insumo,   -- esperado: false
 has_column_privilege('authenticated','public.forma_inventory_items','cost','UPDATE')       as editar_costo,    -- esperado: false
 has_column_privilege('authenticated','public.forma_inventory_items','cost','SELECT')       as leer_costo,      -- esperado: false
 has_column_privilege('authenticated','public.forma_stock_movements','reason','SELECT')     as ver_historial,   -- esperado: false
 has_column_privilege('authenticated','public.forma_stock_movements','created_by','SELECT') as ver_autor;       -- esperado: false
select tablename, policyname, cmd, roles, qual, with_check
from pg_policies where schemaname='public' and tablename in ('forma_inventory_items','forma_stock_movements') order by 1,2;
-- Políticas esperadas: forma_inventory_read (SELECT), forma_inventory_admin_insert (INSERT, admin),
-- forma_inventory_admin_update (UPDATE, admin), forma_stock_movements_read (SELECT, admin).
-- Si editar_insumo o ver_historial ya dan true, NO ejecutar el bloque B: la migración ya está aplicada.

-- ═════ BLOQUE B · Cambio (solo permisos por columna; RLS sigue limitando a admin) ═════
begin;
grant update (code, name, unit, min_stock, cost, active) on public.forma_inventory_items to authenticated;
grant select (item_id, quantity_delta, reason, created_at) on public.forma_stock_movements to authenticated;
commit;

-- ═════ BLOQUE C · Verificación (solo lectura) ═════
select
 has_column_privilege('authenticated','public.forma_inventory_items','name','UPDATE')       as editar_insumo,   -- true
 has_column_privilege('authenticated','public.forma_inventory_items','cost','SELECT')       as leer_costo,      -- false (el costo sigue oculto)
 has_column_privilege('authenticated','public.forma_stock_movements','reason','SELECT')     as ver_historial,   -- true
 has_column_privilege('authenticated','public.forma_stock_movements','created_by','SELECT') as ver_autor,       -- false
 has_table_privilege('anon','public.forma_inventory_items','UPDATE')                        as anon_edita;      -- false
-- Las políticas del bloque A deben seguir idénticas.

-- ═════ BLOQUE R · Reversión (solo si algo falla y el bloque A dio false en todo) ═════
-- begin;
-- revoke update (code, name, unit, min_stock, cost, active) on public.forma_inventory_items from authenticated;
-- revoke select (item_id, quantity_delta, reason, created_at) on public.forma_stock_movements from authenticated;
-- commit;
