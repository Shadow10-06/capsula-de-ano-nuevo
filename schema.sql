-- =============================================================
--  Bajo el Árbol · esquema de Supabase (Postgres)
--  Sirve para las 3 versiones: navidad, reyes y anonuevo.
--
--  Cómo usarlo: Supabase → SQL Editor → New query → pega todo → Run.
--
--  Seguridad:
--  * Las tablas tienen RLS activado y NINGUNA política: con la llave
--    pública (anon) nadie puede leerlas ni escribirlas directamente.
--  * Antes de la fecha, el dueño solo puede ver QUIÉN le dejó cada caja (gift_senders), nunca el mensaje.
--  * Todo pasa por funciones RPC "security definer" que deciden qué
--    se entrega. Los mensajes solo salen con el código del dueño y
--    solo después de la fecha de apertura, aunque alguien modifique
--    el JavaScript de la página.
--  * El código de acceso y los tokens para borrar se guardan como
--    hash SHA-256, nunca en texto plano.
-- =============================================================

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.trees (
  id          text primary key,
  theme       text not null check (theme in ('navidad','reyes','anonuevo')),
  name        text not null check (char_length(name) between 1 and 40),
  style       jsonb not null default '{}'::jsonb,
  code_hash   text not null unique,
  open_at     timestamptz not null,
  created_at  timestamptz not null default now()
);

create table if not exists public.gifts (
  id          uuid primary key default gen_random_uuid(),
  tree_id     text not null references public.trees(id) on delete cascade,
  box         jsonb not null default '{}'::jsonb,
  from_name   text not null check (char_length(from_name) between 1 and 40),
  message     text not null check (char_length(message) between 1 and 400),
  token_hash  text not null,
  created_at  timestamptz not null default now()
);
create index if not exists gifts_tree_idx on public.gifts(tree_id, created_at);

alter table public.trees enable row level security;
alter table public.gifts enable row level security;
revoke all on public.trees from anon, authenticated;
revoke all on public.gifts from anon, authenticated;

-- ---------- utilidades internas ----------
create or replace function public._h(p text) returns text
language sql immutable set search_path = public, extensions as $$
  select encode(extensions.digest(convert_to(p, 'utf8'), 'sha256'), 'hex');
$$;

create or replace function public._norm(p text) returns text
language sql immutable as $$
  select regexp_replace(upper(coalesce(p, '')), '[^A-Z0-9]', '', 'g');
$$;

create or replace function public._rand(n int, alphabet text) returns text
language plpgsql volatile set search_path = public, extensions as $$
declare b bytea := extensions.gen_random_bytes(n); out text := ''; i int;
begin
  for i in 0..n-1 loop
    out := out || substr(alphabet, (get_byte(b, i) % length(alphabet)) + 1, 1);
  end loop;
  return out;
end $$;

-- Fecha de apertura: 25 dic / 6 ene / 1 ene a las 00:00 en la zona horaria de quien crea.
create or replace function public._open_at(p_theme text, p_tz text) returns timestamptz
language plpgsql stable as $$
declare tz text := coalesce(nullif(p_tz, ''), 'America/Mexico_City'); m int; d int; y int; c timestamptz;
begin
  if not exists (select 1 from pg_timezone_names where name = tz) then tz := 'America/Mexico_City'; end if;
  if p_theme = 'navidad' then m := 12; d := 25;
  elsif p_theme = 'reyes' then m := 1; d := 6;
  else m := 1; d := 1; end if;
  y := extract(year from (now() at time zone tz))::int;
  c := make_timestamptz(y, m, d, 0, 0, 0, tz);
  if now() > c + interval '10 days' then c := make_timestamptz(y + 1, m, d, 0, 0, 0, tz); end if;
  return c;
end $$;

-- ---------- API pública (RPC) ----------

create or replace function public.create_tree(p_theme text, p_name text, p_style jsonb, p_tz text default null)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare v_id text; v_code text;
begin
  if p_theme not in ('navidad','reyes','anonuevo') then raise exception 'Tema inválido'; end if;
  if char_length(trim(coalesce(p_name,''))) = 0 then raise exception 'Escribe tu nombre'; end if;
  if pg_column_size(p_style) > 800 then raise exception 'Estilo demasiado grande'; end if;
  loop
    v_id := _rand(6, 'abcdefghjkmnpqrstuvwxyz23456789');
    exit when not exists (select 1 from trees where id = v_id);
  end loop;
  v_code := _rand(12, 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789');
  insert into trees (id, theme, name, style, code_hash, open_at)
  values (v_id, p_theme, left(trim(p_name), 40), coalesce(p_style, '{}'::jsonb), _h(v_code), _open_at(p_theme, p_tz));
  return json_build_object('id', v_id, 'code', v_code);
end $$;

-- Datos públicos: nombre, estilo y la APARIENCIA de cada caja. Nunca mensajes ni remitentes.
create or replace function public.get_tree(p_id text)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', t.id, 'theme', t.theme, 'name', t.name, 'style', t.style,
    'open_at', t.open_at, 'created_at', t.created_at,
    'gifts', coalesce((select json_agg(json_build_object('id', g.id, 'box', g.box, 'created_at', g.created_at) order by g.created_at)
                       from gifts g where g.tree_id = t.id), '[]'::json))
  from trees t where t.id = lower(p_id);
$$;

create or replace function public.login_with_code(p_code text)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('id', id) from trees where code_hash = _h(_norm(p_code));
$$;

create or replace function public.update_style(p_id text, p_code text, p_style jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if pg_column_size(p_style) > 800 then raise exception 'Estilo demasiado grande'; end if;
  update trees set style = p_style where id = lower(p_id) and code_hash = _h(_norm(p_code));
  if not found then raise exception 'Código incorrecto'; end if;
  return true;
end $$;

create or replace function public.add_gift(p_tree text, p_box jsonb, p_from text, p_message text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare v_token text; v_id uuid; v_n int;
begin
  if not exists (select 1 from trees where id = lower(p_tree)) then raise exception 'No existe'; end if;
  select count(*) into v_n from gifts where tree_id = lower(p_tree);
  if v_n >= 300 then raise exception 'Ya no cabe nada más aquí'; end if;
  if pg_column_size(p_box) > 400 then raise exception 'Caja inválida'; end if;
  if char_length(trim(coalesce(p_from,''))) = 0 then raise exception 'Pon tu nombre'; end if;
  if char_length(trim(coalesce(p_message,''))) = 0 then raise exception 'Escribe un mensaje'; end if;
  v_token := _rand(16, 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789');
  insert into gifts (tree_id, box, from_name, message, token_hash)
  values (lower(p_tree), coalesce(p_box, '{}'::jsonb), left(trim(p_from), 40), left(trim(p_message), 400), _h(v_token))
  returning id into v_id;
  return json_build_object('id', v_id, 'token', v_token);
end $$;

-- Quien dejó el regalo puede borrarlo (con su token) mientras no se haya abierto.
create or replace function public.delete_gift(p_gift uuid, p_token text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from gifts g using trees t
   where g.id = p_gift and g.tree_id = t.id and g.token_hash = _h(p_token) and now() < t.open_at;
  return found;
end $$;

-- Mensajes: solo con el código del dueño y solo a partir de la fecha de apertura.
create or replace function public.open_gifts(p_id text, p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare t trees;
begin
  select * into t from trees where id = lower(p_id) and code_hash = _h(_norm(p_code));
  if not found then raise exception 'Código incorrecto'; end if;
  if now() < t.open_at then raise exception 'not_yet'; end if;
  return coalesce((select json_agg(json_build_object('id', g.id, 'box', g.box, 'from_name', g.from_name, 'message', g.message, 'created_at', g.created_at) order by g.created_at)
                   from gifts g where g.tree_id = t.id), '[]'::json);
end $$;

-- Remitentes (sin mensajes): solo el dueño, para ver de quién es cada caja antes de la fecha.
create or replace function public.gift_senders(p_id text, p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare t trees;
begin
  select * into t from trees where id = lower(p_id) and code_hash = _h(_norm(p_code));
  if not found then raise exception 'Código incorrecto'; end if;
  return coalesce((select json_agg(json_build_object('id', g.id, 'from_name', g.from_name) order by g.created_at)
                   from gifts g where g.tree_id = t.id), '[]'::json);
end $$;

-- Permisos: solo las funciones públicas se pueden llamar con la llave anon.
revoke execute on function public._h(text), public._norm(text), public._rand(int, text), public._open_at(text, text) from public, anon, authenticated;
revoke execute on function public.create_tree(text, text, jsonb, text), public.get_tree(text), public.login_with_code(text),
  public.update_style(text, text, jsonb), public.add_gift(text, jsonb, text, text), public.delete_gift(uuid, text),
  public.open_gifts(text, text), public.gift_senders(text, text) from public;
grant execute on function public.create_tree(text, text, jsonb, text) to anon, authenticated;
grant execute on function public.get_tree(text)                          to anon, authenticated;
grant execute on function public.login_with_code(text)                   to anon, authenticated;
grant execute on function public.update_style(text, text, jsonb)          to anon, authenticated;
grant execute on function public.add_gift(text, jsonb, text, text)        to anon, authenticated;
grant execute on function public.delete_gift(uuid, text)                  to anon, authenticated;
grant execute on function public.open_gifts(text, text)                   to anon, authenticated;
grant execute on function public.gift_senders(text, text)                 to anon, authenticated;
