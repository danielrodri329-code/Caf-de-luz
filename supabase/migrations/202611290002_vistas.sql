create view public.mesero with (security_invoker=true) as
select c.mesa, p.id as pedido, p.enviada_en, l.producto, l.cantidad, l.estacion, l.estado
from public.cafe_cuentas c join public.cafe_comandas p on p.cuenta=c.id join public.cafe_lineas l on l.comanda=p.id where c.cobrada_en is null;
create view public.cocina with (security_invoker=true) as
select * from public.mesero where estacion='cocina' and estado <> 'entregado';
create view public.caja with (security_invoker=true) as
select c.id as cuenta, c.mesa, c.abierta_en, c.cobrada_en, coalesce(sum(l.precio_unitario::bigint*l.cantidad),0) as total
from public.cafe_cuentas c left join public.cafe_comandas p on p.cuenta=c.id left join public.cafe_lineas l on l.comanda=p.id group by c.id;
revoke all on public.mesero, public.cocina, public.caja from public, anon, authenticated;