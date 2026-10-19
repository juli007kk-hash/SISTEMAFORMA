// Genera una carpeta pública segura para Cloudflare Pages.
// NO publicar el repositorio entero: contiene migraciones y código de servidor.
import { mkdir, readdir, copyFile, rm, stat, writeFile } from 'node:fs/promises';
import { join, extname } from 'node:path';
const out = 'dist';
await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });
const rootFiles = new Set([
  'index.html', 'cliente.html', 'app.js', 'config.js', 'inventory.js',
  'delivery-guard.js', 'cash.js', 'production.js', 'recipes.js', 'reports.js', 'delivery.js', 'representatives.js',
  'cliente.js', 'manifest.json', 'sw.js', 'logo.png', 'favicon.ico'
]);
const imageExt = new Set(['.png', '.jpg', '.jpeg', '.webp', '.svg', '.gif', '.ico', '.avif']);
const allowedAssetExt = new Set([...imageExt, '.css', '.woff', '.woff2']);
let count = 0;
async function copy(from, to) {
  await mkdir(to.substring(0, to.lastIndexOf('/')) || '.', { recursive: true });
  await copyFile(from, to);
  count++;
}
for (const entry of await readdir('.', { withFileTypes: true })) {
  if (entry.isFile() && (rootFiles.has(entry.name) || imageExt.has(extname(entry.name).toLowerCase()))) {
    await copy(entry.name, join(out, entry.name));
  }
}
async function copyAssets(source, target) {
  for (const entry of await readdir(source, { withFileTypes: true })) {
    const src = join(source, entry.name), dst = join(target, entry.name);
    if (entry.isDirectory()) await copyAssets(src, dst);
    else if (entry.isFile() && allowedAssetExt.has(extname(entry.name).toLowerCase())) await copy(src, dst);
  }
}
for (const folder of ['assets', 'img', 'images']) {
  try { if ((await stat(folder)).isDirectory()) await copyAssets(folder, join(out, folder)); }
  catch (e) { if (e.code !== 'ENOENT') throw e; }
}
for (const required of ['index.html', 'app.js', 'config.js', 'recipes.js', 'reports.js', 'sw.js']) {
  if (!(await readdir(out)).includes(required)) throw Error('Falta archivo obligatorio: ' + required);
}
await writeFile(join(out, '_headers'), [
  '/*',
  '  X-Content-Type-Options: nosniff',
  '  Referrer-Policy: strict-origin-when-cross-origin',
  '  X-Frame-Options: DENY',
  '',
  '/sw.js',
  '  Cache-Control: no-store',
  '',
  '/config.js',
  '  Cache-Control: no-store',
  ''
].join('\n'));
console.log('SISTEMA FORMA: '+count+' archivos públicos preparados en dist/.');
