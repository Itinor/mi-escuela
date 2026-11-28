-- =====================================================================
-- miescuela.com · ACTUALIZAR una base que YA tiene datos (no borra nada)
-- Agrega: código QR de acceso, cuentas de personal con el interruptor
-- «ver datos», CURP, plantillas de boleta y registro de cambios de correo. Pégalo completo en Supabase → SQL Editor → Run.
-- Se puede correr más de una vez.
-- =====================================================================
create extension if not exists pgcrypto with schema extensions;

-- Columnas nuevas
alter table public.personas add column if not exists cargo text;
alter table public.personas add column if not exists ver_datos boolean not null default false;
alter table public.personas add column if not exists curp text;
alter table public.accesos_log drop constraint if exists accesos_log_accion_check;
alter table public.accesos_log add constraint accesos_log_accion_check check (accion in ('creado','restablecido','cambiada','llave','permiso','baja','correo'));

-- Llaves de acceso (código QR): de un solo uso, vencen en 30 días. Solo se guarda su huella, nunca la llave.
create table if not exists public.llaves (
  huella     text primary key,
  persona_id uuid not null references public.personas(id) on delete cascade,
  vence      timestamptz not null default now() + interval '30 days',
  usada_en   timestamptz,
  creada_en  timestamptz not null default now()
);
alter table public.llaves enable row level security;   -- sin políticas: solo las funciones la usan

-- Plantillas de boleta
create table if not exists public.plantillas_boleta (
  id          bigint generated always as identity primary key,
  nombre      text not null,
  nivel       text check (nivel in ('kinder','primaria','secundaria','bachillerato','universidad')),
  fondo       text,                    -- imagen como data URL. Vacía = boleta sencilla de miescuela
  ancho       int,
  alto        int,
  campos      jsonb not null default '[]',
  opciones    jsonb not null default '{}',
  creada_por  uuid references public.personas(id) on delete set null,
  actualizada_en timestamptz not null default now()
);
alter table public.plantillas_boleta enable row level security;
drop policy if exists "personal maneja plantillas de boleta" on public.plantillas_boleta;
create policy "personal maneja plantillas de boleta" on public.plantillas_boleta for all to authenticated using (public.es_admin()) with check (public.es_admin());

-- El personal que ya existe conserva lo que podía hacer: la cuenta inicial («admin») queda como mantenimiento
-- y las demás como control escolar, todas con el interruptor encendido. Después la dirección lo ajusta.
update public.personas set cargo = case when usuario = 'admin' then 'mantenimiento' else 'control escolar' end, ver_datos = true
where rol = 'admin' and cargo is null;

-- Funciones
create or replace function public.es_admin() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select rol = 'admin' and estado = 'activo' and ver_datos from public.personas where auth_id = auth.uid()), false) $$;
create or replace function public.es_personal() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select rol = 'admin' and estado = 'activo' from public.personas where auth_id = auth.uid()), false) $$;
create or replace function public.mi_cargo() returns text language sql stable security definer set search_path = public as $$
  select cargo from public.personas where auth_id = auth.uid() and rol = 'admin' $$;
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
create or replace function public.dar_acceso(p_persona uuid) returns json language plpgsql security definer set search_path = public, extensions as $$
declare p public.personas; u uuid := gen_random_uuid(); clave text := public.clave_aleatoria(); v_usuario text; v_correo text;
begin
  select * into p from public.personas where id = p_persona;
  if p.id is null then raise exception 'No existe esa persona.'; end if;
  if p.auth_id is not null then raise exception '% ya tiene acceso. Si olvidó su contraseña, usa «Restablecer».', p.nombre; end if;
  v_usuario := coalesce(p.usuario, public.nuevo_usuario(p.rol)); v_correo := lower(v_usuario) || '@escuela.test';
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
  values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', v_correo, crypt(clave, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre', p.nombre), now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', v_correo, 'email_verified', true), 'email', now(), now(), now());
  update public.personas set auth_id = u, usuario = v_usuario, debe_cambiar = true where id = p_persona;
  insert into public.accesos_log (persona_id, accion, hecho_por) values (p_persona, 'creado', public.mi_persona());
  return json_build_object('usuario', v_usuario, 'contrasena', clave, 'llave', public.nueva_llave(p_persona), 'persona', p_persona);
end $$;
create or replace function public.crear_acceso(p_persona uuid) returns json language plpgsql security definer set search_path = public, extensions as $$
declare p public.personas;
begin
  select * into p from public.personas where id = p_persona;
  if p.rol = 'admin' then
    if not public.es_personal() or coalesce(public.mi_cargo(), '') not in ('director', 'mantenimiento') then raise exception 'Solo la dirección puede crear cuentas de personal.'; end if;
  elsif not public.es_admin() then raise exception 'Solo control escolar puede crear accesos.'; end if;
  return public.dar_acceso(p_persona);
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
  if p.rol = 'admin' then   -- personal: solo dirección o mantenimiento (con el interruptor encendido), nunca la propia; la de mantenimiento, solo la dirección
    if coalesce(public.mi_cargo(), '') not in ('director', 'mantenimiento') or p.id = public.mi_persona() then raise exception 'Solo la dirección puede restablecer cuentas de personal (y nunca la propia).'; end if;
    if p.cargo = 'mantenimiento' and public.mi_cargo() <> 'director' then raise exception 'La cuenta de mantenimiento solo la restablece la dirección.'; end if;
  end if;
  ok := lower(trim(coalesce(p_correo, ''))) <> '' and (lower(trim(p.correo)) = lower(trim(p_correo))
        or exists (select 1 from public.tutores t join public.personas x on x.id = t.padre_id where t.alumno_id = p.id and lower(trim(x.correo)) = lower(trim(p_correo))));
  if not coalesce(ok, false) then raise exception 'Ese correo no está registrado para esta cuenta. No se puede restablecer.'; end if;
  update auth.users set encrypted_password = crypt(clave, gen_salt('bf')), updated_at = now() where id = p.auth_id;
  -- Si no fue la dirección quien restableció a alguien del personal, su interruptor se apaga: así nadie se queda con una cuenta con permisos.
  update public.personas set debe_cambiar = true, ver_datos = case when rol = 'admin' and public.mi_cargo() <> 'director' then false else ver_datos end where id = p_persona;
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
create or replace function public.alta_personal(p_nombre text, p_cargo text, p_correo text, p_telefono text) returns json language plpgsql security definer set search_path = public, extensions as $$
declare v uuid;
begin
  if not public.es_personal() or coalesce(public.mi_cargo(), '') not in ('director', 'mantenimiento') then raise exception 'Solo la dirección puede dar de alta al personal.'; end if;
  if coalesce(trim(p_nombre), '') = '' then raise exception 'Falta el nombre.'; end if;
  if coalesce(trim(p_correo), '') = '' then raise exception 'Falta el correo: se usa para confirmar quién pide restablecer su contraseña.'; end if;
  if lower(trim(coalesce(p_cargo, ''))) in ('', 'mantenimiento') then raise exception 'Elige un cargo válido.'; end if;
  insert into public.personas (rol, nombre, cargo, correo, telefono, ver_datos)
  values ('admin', trim(p_nombre), lower(trim(p_cargo)), lower(trim(p_correo)), nullif(trim(coalesce(p_telefono, '')), ''), false) returning id into v;
  return public.dar_acceso(v);
end $$;
create or replace function public.permiso_datos(p_persona uuid, p_valor boolean) returns void language plpgsql security definer set search_path = public as $$
declare p public.personas;
begin
  select * into p from public.personas where id = p_persona and rol = 'admin';
  if p.id is null then raise exception 'Esa cuenta no es de personal.'; end if;
  if p.id = public.mi_persona() then raise exception 'Nadie puede cambiar su propio permiso.'; end if;
  if not public.es_admin() or coalesce(public.mi_cargo(), '') not in ('director', 'mantenimiento') then raise exception 'Solo la dirección puede cambiar este permiso.'; end if;
  if p.cargo = 'mantenimiento' and p_valor and public.mi_cargo() <> 'director' then raise exception 'El permiso de mantenimiento solo lo enciende la dirección.'; end if;
  if p_valor and p.estado <> 'activo' then raise exception 'Esta cuenta está dada de baja.'; end if;
  if p.ver_datos = p_valor then return; end if;
  update public.personas set ver_datos = p_valor where id = p.id;
  insert into public.accesos_log (persona_id, accion, hecho_por, detalle) values (p.id, 'permiso', public.mi_persona(), case when p_valor then 'Puede ver datos de alumnos, familias y profesores' else 'Ya no puede ver datos de alumnos, familias y profesores' end);
end $$;
create or replace function public.baja_personal(p_persona uuid, p_activo boolean) returns void language plpgsql security definer set search_path = public as $$
declare p public.personas;
begin
  select * into p from public.personas where id = p_persona and rol = 'admin';
  if p.id is null then raise exception 'Esa cuenta no es de personal.'; end if;
  if p.id = public.mi_persona() then raise exception 'No puedes darte de baja a ti mismo.'; end if;
  if not public.es_admin() or coalesce(public.mi_cargo(), '') not in ('director', 'mantenimiento') then raise exception 'Solo la dirección puede dar de baja al personal.'; end if;
  if p.cargo = 'mantenimiento' and public.mi_cargo() <> 'director' then raise exception 'La cuenta de mantenimiento solo la maneja la dirección.'; end if;
  update public.personas set estado = case when p_activo then 'activo' else 'baja' end, ver_datos = false where id = p.id;
  if p.auth_id is not null then update auth.users set banned_until = case when p_activo then null else 'infinity'::timestamptz end where id = p.auth_id; end if;
  insert into public.accesos_log (persona_id, accion, hecho_por, detalle) values (p.id, 'baja', public.mi_persona(), case when p_activo then 'Cuenta reactivada (sin permiso de ver datos)' else 'Cuenta dada de baja: ya no puede entrar' end);
end $$;

-- Si control escolar cambia el correo de alguien (el que sirve para restablecer la contraseña), queda en su registro y el dueño lo ve.
create or replace function public.registra_cambio_correo() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.mi_persona() is not null and coalesce(lower(trim(old.correo)), '') <> coalesce(lower(trim(new.correo)), '') then   -- cambios hechos desde la página (no los del SQL Editor)
    insert into public.accesos_log (persona_id, accion, hecho_por, detalle) values (new.id, 'correo', public.mi_persona(),
      'Correo de contacto: ' || coalesce(regexp_replace(lower(trim(old.correo)), '^(.).*(@.*)$', '\1•••\2'), '(vacío)') || ' → ' || coalesce(regexp_replace(lower(trim(new.correo)), '^(.).*(@.*)$', '\1•••\2'), '(vacío)'));
  end if;
  return new;
end $$;
drop trigger if exists cambio_correo on public.personas;
create trigger cambio_correo after update of correo on public.personas for each row execute function public.registra_cambio_correo();

-- Las cuentas de personal solo se crean o cambian con las funciones de arriba
drop policy if exists "admin da de alta personas" on public.personas;
drop policy if exists "admin cambia personas" on public.personas;
create policy "admin da de alta personas" on public.personas for insert to authenticated with check (public.es_admin() and rol <> 'admin');
create policy "admin cambia personas" on public.personas for update to authenticated using (public.es_admin() and rol <> 'admin') with check (public.es_admin() and rol <> 'admin');

revoke execute on function public.clave_aleatoria(), public.nuevo_usuario(text), public.nueva_llave(uuid), public.dar_acceso(uuid) from authenticated, anon, public;
grant execute on function public.canjear_llave(text) to anon, authenticated;

-- CURP: control escolar puede capturarla
grant insert (rol, nivel, nombre, grado, usuario, fecha_nacimiento, curp, estado, correo, telefono) on public.personas to authenticated;
grant update (nivel, nombre, grado, fecha_nacimiento, curp, estado, correo, telefono) on public.personas to authenticated;

notify pgrst, 'reload schema';
