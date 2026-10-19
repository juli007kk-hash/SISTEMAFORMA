import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
const path = file => new URL('../' + file, import.meta.url);
const read = file => readFileSync(path(file), 'utf8');
const required = [
 'app.js','cliente.js','cliente.html','index.html','config.js','recipes.js','netlify.toml',
 'netlify/functions/admin-users.mts','01_PAGOS_ATOMICOS_PREPARACION.sql',
 'supabase/migrations/202610170000_forma_staging_bootstrap.sql',
 'supabase/migrations/202610170001_forma_operacion_integral.sql'
];
for(const file of required) assert.ok(existsSync(path(file)), 'Falta archivo: '+file);
const config=read('config.js');
assert.ok(config.includes('https://exlrbhwrsqncxjrknpnn.supabase.co'),'La web de staging no apunta a staging');
assert.ok(config.includes('sb_publishable_'),'Falta clave pública');
assert.ok(!config.includes('hhxjnkecdcyczloyhbdu'),'Prohibido apuntar staging a producción');
for(const f of ['config.js','app.js','cliente.js','index.html','cliente.html']) {
 const src=read(f);
 assert.ok(!/sb_secret_|SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*['"][^'"]+['"]/.test(src),'Posible secreto en '+f);
}
assert.ok(read('index.html').includes('recipes.js'),'La interfaz de recetas debe estar incluida en index.html');
assert.ok(read('scripts/build-cloudflare.mjs').includes("'recipes.js'"),'Cloudflare debe publicar recipes.js');
assert.ok(read('01_PAGOS_ATOMICOS_PREPARACION.sql').includes('forma_register_payment'));
assert.ok(read('netlify/functions/admin-users.mts').includes('forma_admin_update_profile'));
console.log('VALIDACIÓN ESTÁTICA OK: estructura y destino staging.');
console.log('No equivale a pruebas de integración, pagos ni permisos RLS.');
