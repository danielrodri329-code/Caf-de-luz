create table public.cafe_catalogo(nombre text primary key,precio integer not null,estacion text not null);
alter table public.cafe_catalogo enable row level security;
revoke all on public.cafe_catalogo from public,anon,authenticated;
insert into public.cafe_catalogo values ('Expresso',5000,'barra'),
('Americano',3000,'barra'),
('Americano Premium Organico',6000,'barra'),
('Cafe Vietnamita',6000,'barra'),
('Cafe en leche',3500,'barra'),
('Cafe campesino',4000,'barra'),
('Cafe latte',3500,'barra'),
('Capuchino',7000,'barra'),
('Mocachino',8000,'barra'),
('Milo caliente',8000,'barra'),
('Avena caliente',7000,'barra'),
('Chocolate con queso',8000,'barra'),
('Agua panela con queso',8000,'barra'),
('Mazamorra de dulce',9000,'barra'),
('Vino caliente',16000,'barra'),
('Capuchino Baileys',9000,'barra'),
('Canelazo',7000,'barra'),
('Carajillo',7000,'barra'),
('Cafe granizado Agua',9000,'barra'),
('Cafe granizado Leche',9000,'barra'),
('Te granizado',9000,'barra'),
('Milo granizado',9000,'barra'),
('Avena helada',9000,'barra'),
('Hojitcha',11000,'barra'),
('Frozen Vainilla',11000,'barra'),
('Frozen Capuchino',11000,'barra'),
('Frozen Moka',11000,'barra'),
('Shakerato de limon',9000,'barra'),
('Malteada Vainilla',12000,'barra'),
('Malteada Chocolate',12000,'barra'),
('Malteada Brownie',12000,'barra'),
('Malteada Jumbo',12000,'barra'),
('Maracucoco',10000,'barra'),
('Limonada natural',8000,'barra'),
('Limonada de coco',10000,'barra'),
('Limonada cerezada',10000,'barra'),
('Limonada de hierbabuena',10000,'barra'),
('Jugos naturales agua',7000,'barra'),
('Jugos naturales granizados',8000,'barra'),
('Jugos naturales leche',8000,'barra'),
('Affogato',12000,'barra'),
('Frozen Baileys',12500,'barra'),
('Cafe Granizado Baileys',11000,'barra'),
('Malteadas Baileys',12500,'barra'),
('Shakerato Boyacense',10000,'barra'),
('Micheladas',8000,'barra'),
('Aromatica de hierbas',3000,'barra'),
('Aromatica de frutas',3500,'barra'),
('Desayunos',15000,'cocina'),
('Ensalada de frutas',12000,'cocina'),
('Banana Split',12000,'cocina'),
('Salpicon',8000,'cocina'),
('Salpicon con helado',11000,'cocina'),
('Empanadas',3000,'cocina'),
('Torta de chocolate',4500,'cocina'),
('Torta de cafe',4500,'cocina'),
('Torta de zanahoria',4500,'cocina'),
('Brownie con helado',9000,'cocina'),
('Queso con arequipe',8000,'cocina'),
('Papas de paquete',3000,'cocina'),
('Galletas hojaldre',5000,'cocina'),
('Galletas de avena',1500,'cocina'),
('Helado de cono',3500,'barra'),
('Paleta de agua',3500,'barra'),
('Tosh',3500,'barra'),
('Choco Cono',3500,'barra'),
('Artesanal',3500,'barra'),
('Bocatto',3500,'barra'),
('Dracula',3500,'barra'),
('Casero',3500,'barra'),
('Aloja Raspao',3500,'barra'),
('Polet',3500,'barra'),
('Tosh Pasion',3500,'barra'),
('Jet',3500,'barra'),
('Chocolisto',3500,'barra'),
('Shots de aguardiente',7000,'barra'),
('Cerveza Nacional',5000,'barra'),
('Cerveza Bruder',5000,'barra'),
('Club Colombia',6000,'barra'),
('Coca-Cola 250 ml',3000,'barra'),
('Postobon Manzana',2500,'barra'),
('Postobon Uva',2500,'barra'),
('Postobon Naranja',2500,'barra'),
('Postobon Hit',2500,'barra'),
('Agua mineral',3000,'barra'),
('Paletas de Arandano',3000,'barra'),
('Coca-Cola 400 ml',4500,'barra'),
('Mango maduro',12000,'barra'),
('Liche',12000,'barra'),
('Manzana verde',12000,'barra');
create function public.cafe_operar(accion text, datos jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare rol_actual text; mesa_n integer; cuenta_id uuid; pedido_id uuid; detalle record; resultado jsonb;
begin
select rol into rol_actual from public.cafe_personal where usuario=auth.uid();
if rol_actual is null then raise exception 'Usuario sin puesto asignado'; end if;
if accion='enviar' and rol_actual='mesero' then
 mesa_n:=(datos->>'mesa')::int; pedido_id:=(datos->>'pedido')::uuid;
 perform pg_advisory_xact_lock(7319,mesa_n);
 if exists(select 1 from public.cafe_comandas where id=pedido_id and mesero=auth.uid()) then return 'true'; end if;
 if jsonb_typeof(datos->'items') is distinct from 'object' or datos->'items'='{}' then raise exception 'Pedido vacío'; end if;
 select id into cuenta_id from public.cafe_cuentas where mesa=mesa_n and cobrada_en is null;
 if not found then insert into public.cafe_cuentas(mesa) values(mesa_n) returning id into cuenta_id; end if;
 insert into public.cafe_comandas(id,cuenta,mesero) values(pedido_id,cuenta_id,auth.uid());
 for detalle in select * from jsonb_each_text(datos->'items') loop
 insert into public.cafe_lineas(comanda,producto,precio_unitario,cantidad,estacion)
 select pedido_id,nombre,precio,detalle.value::int,estacion from public.cafe_catalogo where nombre=detalle.key;
 if not found then raise exception 'Producto desconocido'; end if;
 end loop;
elsif accion='listo' and rol_actual in ('barra','cocina') then
 update public.cafe_lineas set estado='listo' where id=(datos->>'id')::uuid and estacion=rol_actual and estado='pendiente';
elsif accion='cobrar' and rol_actual='caja' then
 cuenta_id:=(datos->>'id')::uuid;
 select mesa into strict mesa_n from public.cafe_cuentas where id=cuenta_id;
 perform pg_advisory_xact_lock(7319,mesa_n);
 update public.cafe_cuentas set cobrada_en=now() where id=cuenta_id and cobrada_en is null and
 (select total from public.caja where cuenta=cuenta_id)=(datos->>'total')::numeric;
 if not found then raise exception 'Cuenta modificada o ya cobrada. Actualiza antes de cobrar.';end if;
elsif accion='ver' then
 select jsonb_build_object('rol',rol_actual,'productos',case when rol_actual='mesero' then (select jsonb_agg(to_jsonb(p) order by nombre) from public.cafe_catalogo p) end,
 'cuentas',case when rol_actual='caja' then (select jsonb_agg(to_jsonb(c) order by mesa) from public.caja c where cobrada_en is null) end,
 'lineas',(select jsonb_agg(jsonb_build_object('id',l.id,'mesa',c.mesa,'producto',producto,'cantidad',cantidad,'estado',estado) order by p.enviada_en)
 from public.cafe_lineas l join public.cafe_comandas p on p.id=l.comanda join public.cafe_cuentas c on c.id=p.cuenta
 where (rol_actual in ('barra','cocina') and estacion=rol_actual and estado='pendiente') or (rol_actual in ('caja','mesero') and cobrada_en is null))) into resultado;
 return resultado;
else raise exception 'Operación no permitida';end if;
return 'true';
end $$;
revoke all on function public.cafe_operar(text,jsonb) from public,anon;
grant execute on function public.cafe_operar(text,jsonb) to authenticated;