create table public.cafe_meseros(numero bigint generated always as identity primary key,nombre text unique not null);
alter table public.cafe_meseros enable row level security;
revoke all on public.cafe_meseros from public,anon,authenticated;
alter table public.cafe_comandas add column atendido_por text;
alter table public.cafe_cuentas add column cajero text, add column caja_numero integer check(caja_numero in (1,2));
alter table public.cafe_lineas add column prioridad boolean not null default false;
create or replace function public.cafe_operar(accion text, datos jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare rol_actual text; mesa_n integer; cuenta_id uuid; pedido_id uuid; detalle record; resultado jsonb;
begin
select rol into rol_actual from public.cafe_personal where usuario=auth.uid();
if rol_actual is null then raise exception 'Usuario sin puesto asignado'; end if;
if accion in ('enviar','cobrar') and coalesce(length(trim(datos->>'nombre')),0) not between 1 and 60 then raise exception 'Escribe tu nombre'; end if;
if accion='enviar' and rol_actual='mesero' then
 mesa_n:=(datos->>'mesa')::int; pedido_id:=(datos->>'pedido')::uuid;
 perform pg_advisory_xact_lock(7319,mesa_n);
 if exists(select 1 from public.cafe_comandas where id=pedido_id and mesero=auth.uid()) then return 'true'; end if;
 if jsonb_typeof(datos->'items') is distinct from 'object' or datos->'items'='{}' then raise exception 'Pedido vacío'; end if;
 select id into cuenta_id from public.cafe_cuentas where mesa=mesa_n and cobrada_en is null;
 if not found then insert into public.cafe_cuentas(mesa) values(mesa_n) returning id into cuenta_id; end if;
 insert into public.cafe_meseros(nombre) values(lower(trim(datos->>'nombre'))) on conflict(nombre) do nothing;
 insert into public.cafe_comandas(id,cuenta,mesero,atendido_por) select pedido_id,cuenta_id,auth.uid(),'Mesero '||numero||' · '||trim(datos->>'nombre') from public.cafe_meseros where nombre=lower(trim(datos->>'nombre'));
 for detalle in select * from jsonb_each_text(datos->'items') loop
 insert into public.cafe_lineas(comanda,producto,precio_unitario,cantidad,estacion)
 select pedido_id,nombre,precio,detalle.value::int,estacion from public.cafe_catalogo where nombre=detalle.key;
 if not found then raise exception 'Producto desconocido'; end if;
 end loop;
elsif accion='listo' and rol_actual in ('barra','cocina') then
 update public.cafe_lineas set estado='listo' where id=(datos->>'id')::uuid and (rol_actual='cocina' or estacion=rol_actual) and estado='pendiente';
elsif accion='priorizar' and rol_actual in ('mesero','cocina','caja') then
 update public.cafe_lineas set prioridad=true where id=(datos->>'id')::uuid and estado='pendiente';
elsif accion='completar' and rol_actual='cocina' then
 update public.cafe_lineas set estado='listo' where comanda=(datos->>'pedido')::uuid and estado='pendiente';
elsif accion='cobrar' and rol_actual='caja' then
 if coalesce(datos->>'caja','') not in ('1','2') then raise exception 'Selecciona una caja'; end if;
 cuenta_id:=(datos->>'id')::uuid;
 select mesa into strict mesa_n from public.cafe_cuentas where id=cuenta_id;
 perform pg_advisory_xact_lock(7319,mesa_n);
 update public.cafe_cuentas set cobrada_en=now(), cajero=trim(datos->>'nombre'), caja_numero=(datos->>'caja')::integer where id=cuenta_id and cobrada_en is null and
 (select total from public.caja where cuenta=cuenta_id)=(datos->>'total')::numeric;
 if not found then raise exception 'Cuenta modificada o ya cobrada. Actualiza antes de cobrar.';end if;
elsif accion='ver' then
 select jsonb_build_object('rol',rol_actual,'productos',case when rol_actual='mesero' then (select jsonb_agg(to_jsonb(p) order by nombre) from public.cafe_catalogo p) end,
 'cuentas',case when rol_actual='caja' then (select jsonb_agg(to_jsonb(c) order by mesa) from public.caja c where cobrada_en is null) end,
 'lineas',(select jsonb_agg(jsonb_build_object('id',l.id,'pedido',p.id,'mesero',p.atendido_por,'prioridad',l.prioridad,'mesa',c.mesa,'producto',producto,'cantidad',cantidad,'estado',estado) order by (l.prioridad and estado='pendiente') desc,p.enviada_en)
 from public.cafe_lineas l join public.cafe_comandas p on p.id=l.comanda join public.cafe_cuentas c on c.id=p.cuenta
 where ((rol_actual='cocina' or (rol_actual='barra' and estacion='barra')) and (cobrada_en is null or estado='pendiente')) or (rol_actual in ('caja','mesero') and cobrada_en is null))) into resultado;
 return resultado;
else raise exception 'Operación no permitida';end if;
return 'true';
end $$;
