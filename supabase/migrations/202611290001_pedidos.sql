begin;
create table public.cafe_personal (
  usuario uuid primary key references auth.users(id),
  rol text not null check (rol in ('mesero','barra','cocina','caja'))
);
create table public.cafe_cuentas (
  id uuid primary key default gen_random_uuid(),
  mesa integer not null check (mesa between 1 and 9),
  abierta_en timestamptz not null default now(),
  cobrada_en timestamptz
);
create unique index cafe_cuenta_abierta on public.cafe_cuentas(mesa) where cobrada_en is null;
create table public.cafe_comandas (
  id uuid primary key,
  cuenta uuid not null references public.cafe_cuentas(id),
  mesero uuid not null references public.cafe_personal(usuario),
  enviada_en timestamptz not null default now()
);
create table public.cafe_lineas (
  id uuid primary key default gen_random_uuid(),
  comanda uuid not null references public.cafe_comandas(id),
  producto text not null,
  precio_unitario integer not null check (precio_unitario >= 0),
  cantidad integer not null check (cantidad > 0),
  estacion text not null check (estacion in ('barra','cocina')),
  estado text not null default 'pendiente' check (estado in ('pendiente','en preparación','listo','entregado'))
);
alter table public.cafe_personal enable row level security;
alter table public.cafe_cuentas enable row level security;
alter table public.cafe_comandas enable row level security;
alter table public.cafe_lineas enable row level security;
revoke all on public.cafe_personal, public.cafe_cuentas, public.cafe_comandas, public.cafe_lineas from public, anon, authenticated;
commit;
