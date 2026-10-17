# SISTEMA FORMA — Desarrollo

Sistema comercial y operativo de **SOMOS FORMA** (La Rioja, Argentina).

## Estado verificado · 17/10/2026

- Repositorio **privado**. Rama principal `main` conservada sin despliegues automáticos.
- Rama de trabajo: `desarrollo/sprint-01`.
- Código recuperado de Netlify V3.1.1: **respaldado en Google Drive**, aún **no incorporado al repositorio**.
- Sprint 01: código y migración de cobros atómicos **preparados**, pero **no probados ni aplicados** a Supabase.
- Web de producción: https://preeminent-tartufo-ca31ac.netlify.app
- Supabase de producción: proyecto `FORMA PEDIDOS` (no ejecutar migraciones aquí sin pruebas).
- Cinco pedidos actuales: **de prueba**.

## Archivos oficiales

- [Documento Maestro V4](https://docs.google.com/document/d/12mB95nhbwFvBKq9mzce7yQ3G8HDKNzTE/edit)
- [Registro de continuidad](https://docs.google.com/document/d/1eb9jDUkniQ4VxfmLkFJNOJ2DHR8CP9i-jBqh27fyypU/edit)
- [Código recuperado V3.1.1](https://drive.google.com/file/d/1BKkiPQtYeOpFKIzjqLqIcZHLSFM6qx9J/view)
- [Sprint 01 preparado (ZIP)](https://drive.google.com/file/d/1ahebbTekAeCG_5WnShKRbYBET7tbKXT_/view)

## Próximo paso de desarrollo

1. Extraer el ZIP del Sprint 01 y cargar **los archivos y carpetas internos** a la rama `desarrollo/sprint-01` (no subir solo el ZIP).
2. Revisar el árbol cargado: `app.js`, `cliente.js`, `index.html`, `cliente.html`, `config.js`, `assets/`, `netlify/functions/`, migración SQL y documentación.
3. Configurar **Supabase y Netlify de pruebas**, sin conectar todavía a producción.
4. Probar pagos idempotentes y atómicos, RLS por rol y flujos de pedido.
5. Completar vendedor, representante, producción, delivery, caja, stock y portal cliente.
6. Integrar cambios aprobados a `main` solo después de pruebas.

## Seguridad

- Nunca subir `.env`, contraseñas, tokens, claves privadas ni volcados con datos personales.
- En navegador, usar únicamente la clave pública de Supabase.
- No conectar despliegue automático de producción ni aplicar la migración SQL hasta verificar el entorno de pruebas.
- Los archivos `somos_forma_v3_0_1_blindaje.sql` y `01_PAGOS_ATOMICOS_PREPARACION.sql` son referencias de desarrollo, **no instrucciones de ejecución inmediata**.
