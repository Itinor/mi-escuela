-- =====================================================================
-- miescuela.com · ACTUALIZACIÓN: código QR de acceso
-- Para una base que YA tiene datos: agrega lo del QR sin borrar nada.
-- Pégalo completo en Supabase → SQL Editor → Run (se puede correr más de una vez).
-- =====================================================================
create extension if not exists pgcrypto with schema extensions;

alter table public.accesos_log drop constraint if exists accesos_log_accion_check;
alter table public.accesos_log add constraint accesos_log_accion_check check (accion in ('creado','restablecido','cambiada','llave'));

-- Llaves de acceso (código QR): de un solo uso, vencen en 30 días. Solo se guarda su huella, nunca la llave.
create table if not exists public.llaves (
  huella     text primary key,
  persona_id uuid not null references public.personas(id) on delete cascade,
  vence      timestamptz not null default now() + interval '30 days',
  usada_en   timestamptz,
  creada_en  timestamptz not null default now()
);
alter table public.llaves enable row level security;   -- sin políticas: solo las funciones de abajo la usan

create or replace function public.clave_aleatoria() returns text language sql volatile set search_path = public, extensions as $$
  select string_agg(substr('abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 55), 1), '')
  from (select extensions.gen_random_bytes(10) b) x, generate_series(0, 9) i $$;
create or replace function public.nueva_llave(p_persona uuid) returns text language plpgsql security definer set search_path = public, extensions as $$
declare llave text;
begin
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789', 1 + (get_byte(b, i) % 55), 1), '') into llave
  from (select extensions.gen_random_bytes(24) b) x, generate_series(0, 23) i;
  update public.llaves set usada_en = now() where persona_id = p_persona and usada_en is null;   -- la anterior deja de servir
  insert into public.llaves (huella, persona_id) values (encode(extensions.digest(llave, 'sha256'), 'hex'), p_persona);
  return llave;
end $$;
create or replace function public.crear_acceso(p_persona uuid) returns json language plpgsql security definer set search_path = public, extensions as $$
declare p public.personas; u uuid := gen_random_uuid(); clave text := public.clave_aleatoria(); v_usuario text; v_correo text;
begin
  if not public.es_admin() then raise exception 'Solo control escolar puede crear accesos.'; end if;
  select * into p from public.personas where id = p_persona;
  if p.id is null then raise exception 'No existe esa persona.'; end if;
  if p.auth_id is not null then raise exception '% ya tiene acceso. Si olvidó su contraseña, usa «Restablecer».', p.nombre; end if;
  if p.rol = 'admin' then raise exception 'Las cuentas de control escolar se crean aparte.'; end if;
  v_usuario := coalesce(p.usuario, public.nuevo_usuario(p.rol)); v_correo := lower(v_usuario) || '@escuela.test';
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
  values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', v_correo, crypt(clave, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre', p.nombre), now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', v_correo, 'email_verified', true), 'email', now(), now(), now());
  update public.personas set auth_id = u, usuario = v_usuario, debe_cambiar = true where id = p_persona;
  insert into public.accesos_log (persona_id, accion, hecho_por) values (p_persona, 'creado', public.mi_persona());
  return json_build_object('usuario', v_usuario, 'contrasena', clave, 'llave', public.nueva_llave(p_persona));
end $$;
create or replace function public.canjear_llave(p_llave text) returns json language plpgsql security definer set search_path = public, extensions as $$
declare l public.llaves; p public.personas; clave text := public.clave_aleatoria();
begin
  select * into l from public.llaves where huella = encode(extensions.digest(coalesce(p_llave, ''), 'sha256'), 'hex') for update;
  if l.huella is null or l.usada_en is not null or l.vence < now() then raise exception 'Este código ya se usó o venció. Pide uno nuevo en control escolar.'; end if;
  select * into p from public.personas where id = l.persona_id;
  if p.auth_id is null or p.estado <> 'activo' then raise exception 'Este código ya no es válido. Pide uno nuevo en control escolar.'; end if;
  update public.llaves set usada_en = now() where huella = l.huella;
  update auth.users set encrypted_password = crypt(clave, gen_salt('bf')), updated_at = now() where id = p.auth_id;
  update public.personas set debe_cambiar = true where id = p.id;
  insert into public.accesos_log (persona_id, accion, detalle) values (p.id, 'llave', 'Entró con su código QR');
  return json_build_object('usuario', p.usuario, 'contrasena', clave);
end $$;
create or replace function public.restablecer_acceso(p_persona uuid, p_correo text) returns json language plpgsql security definer set search_path = public, extensions as $$
declare p public.personas; clave text := public.clave_aleatoria(); ok boolean;
begin
  if not public.es_admin() then raise exception 'Solo control escolar puede restablecer contraseñas.'; end if;
  select * into p from public.personas where id = p_persona;
  if p.auth_id is null then raise exception 'Esta persona todavía no tiene acceso; usa «Crear acceso».'; end if;
  if p.rol = 'admin' then raise exception 'Las cuentas de control escolar se restablecen aparte.'; end if;
  ok := lower(trim(coalesce(p_correo, ''))) <> '' and (lower(trim(p.correo)) = lower(trim(p_correo))
        or exists (select 1 from public.tutores t join public.personas x on x.id = t.padre_id where t.alumno_id = p.id and lower(trim(x.correo)) = lower(trim(p_correo))));
  if not coalesce(ok, false) then raise exception 'Ese correo no está registrado para esta cuenta. No se puede restablecer.'; end if;
  update auth.users set encrypted_password = crypt(clave, gen_salt('bf')), updated_at = now() where id = p.auth_id;
  update public.personas set debe_cambiar = true where id = p_persona;
  insert into public.accesos_log (persona_id, accion, hecho_por, detalle) values (p_persona, 'restablecido', public.mi_persona(),
    'Confirmado con el correo ' || regexp_replace(lower(trim(p_correo)), '^(.).*(@.*)$', '\1•••\2'));
  insert into public.mensajes (de, para, texto) values (public.mi_persona(), p_persona,
    'Control escolar restableció tu contraseña el ' || to_char(now() at time zone 'America/Mexico_City', 'DD/MM/YYYY HH24:MI') || '. Al entrar te pediremos crear una nueva. Si tú no lo pediste, avísanos.');
  return json_build_object('usuario', p.usuario, 'contrasena', clave, 'llave', public.nueva_llave(p_persona));
end $$;
create or replace function public.contrasena_cambiada() returns void language sql security definer set search_path = public as $$
  update public.personas set debe_cambiar = false where auth_id = auth.uid();
  update public.llaves set usada_en = now() where usada_en is null and persona_id = (select id from public.personas where auth_id = auth.uid());   -- su código QR deja de servir
  insert into public.accesos_log (persona_id, accion, hecho_por) select id, 'cambiada', id from public.personas where auth_id = auth.uid(); $$;
revoke execute on function public.clave_aleatoria(), public.nueva_llave(uuid) from authenticated, anon, public;
grant execute on function public.canjear_llave(text) to anon, authenticated;

notify pgrst, 'reload schema';
