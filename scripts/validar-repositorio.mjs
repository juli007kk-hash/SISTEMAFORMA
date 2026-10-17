import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';

const path = file => new URL('../' + file, import.meta.url);
const read = file => readFileSync(path(file), 'utf8');
const required = [
  'app.js', 'cliente.js', 'cliente.html', 'index.html',
  'config.js', 'netlify.toml', 'netlify/functions/admin-users.mts',
  '01_PAGOS_ATOMICOS_PREPARACION.sql', 'SPRINT_01_ESTADO_Y_PRUEBAS.md'
];
for (const file of required) {
  assert.ok(existsSync(path(file)), 'Falta archivo: ' + file);
}
const config = read('config.js');
assert.ok(config.includes("supabaseUrl:''"), 'El entorno de desarrollo debe tener URL vacía');
assert.ok(config.includes("supabasePublishableKey:''"), 'El entorno de desarrollo debe tener clave pública vacía');
const sql = read('01_PAGOS_ATOMICOS_PREPARACION.sql');
assert.ok(sql.includes('forma_register_payment'), 'Falta SQL de pagos');
assert.ok(sql.includes('FOR UPDATE'), 'Falta bloqueo de fila en SQL de pagos');
assert.ok(sql.includes('ON CONFLICT (request_id) DO NOTHING'), 'Falta control de reintento');
assert.ok(read('app.js').includes('/rest/v1/rpc/forma_register_payment'), 'Falta llamada RPC');
assert.ok(read('netlify/functions/admin-users.mts').includes('requireAdmin'), 'Falta comprobación de admin');
console.log('VALIDACIÓN ESTÁTICA OK.');
console.log('Pendiente: integración real, permisos RLS, pruebas de pagos y respaldo.');
