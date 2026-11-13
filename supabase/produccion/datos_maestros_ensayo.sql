-- SISTEMA FORMA | Datos maestros FICTICIOS solo para el ensayo local de FORMA PRODUCCIÓN. No usar en ningún proyecto real.
-- En producción se cargan los datos maestros exportados de FORMA PRUEBAS (catálogo, precios, medios de pago y ajustes aprobados).
insert into public.categories(name,slug,sort_order) values('Ensayo impresiones','ensayo-impresiones',1) on conflict do nothing;
insert into public.products(category_id,master_code,name,slug,base_price,sort_order)
select id,'ENSAYO-1','Producto de ensayo','producto-de-ensayo',1000,1 from public.categories where slug='ensayo-impresiones' on conflict do nothing;
insert into public.app_settings(key,value) values('ensayo','true'::jsonb) on conflict do nothing;
