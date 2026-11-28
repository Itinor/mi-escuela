-- =====================================================================
-- miescuela.com · EMPEZAR DESDE CERO
-- Misma estructura y permisos que supabase.sql, pero SIN datos de prueba:
-- solo se crea la cuenta inicial (mantenimiento). Al terminar, abajo aparece su
-- matrícula y una contraseña temporal (solo se ve esta vez). Al entrar te
-- pedirá crear tu propia contraseña. Desde ahí se dan de alta profesores,
-- grupos, alumnos y familias, y se crean sus accesos.
-- ¡Ojo! Borra todo lo que haya en la base (también los datos de prueba).
-- =====================================================================
-- =====================================================================
-- miescuela.com · Base de datos para Supabase
-- Pégalo completo UNA vez en Supabase → SQL Editor → Run.
-- Si lo vuelves a correr, borra y vuelve a crear todo (incluidas las cuentas de prueba).
-- Todas las personas y datos son FICTICIOS.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- Limpieza (para poder correrlo otra vez) ----------
drop table if exists public.plantillas_boleta, public.llaves, public.accesos_log, public.movimientos, public.pagos, public.calendario, public.historial, public.capturas, public.formas_calificar, public.avisos_leidos, public.avisos,
  public.anotaciones, public.mensajes, public.entregas, public.tareas, public.asistencia,
  public.tutores, public.inscripciones, public.grupos, public.personas cascade;
delete from auth.identities where user_id in (select id from auth.users where email like '%@escuela.test');
delete from auth.users where email like '%@escuela.test';

-- ---------- Tablas ----------
-- Personas: alumnos, profesores, padres y administración. auth_id es su cuenta para entrar (los alumnos de kinder, por ejemplo, no tienen).
create table public.personas (
  id        uuid primary key default gen_random_uuid(),
  auth_id   uuid unique references auth.users(id) on delete set null,
  usuario   text unique,
  rol       text not null check (rol in ('alumno','profesor','padre','admin')),
  nivel     text check (nivel in ('kinder','primaria','secundaria','bachillerato','universidad')),
  nombre    text not null,
  grado     text,
  fecha_nacimiento date,
  curp      text,
  estado    text not null default 'activo' check (estado in ('activo','baja','transferido')),
  correo    text,                       -- correo real de contacto (para confirmar quién pide restablecer su contraseña)
  telefono  text,
  debe_cambiar boolean not null default false,   -- la primera vez (o tras restablecer) debe crear su propia contraseña
  cargo     text,                       -- solo personal: mantenimiento (la cuenta inicial), director, control escolar, trabajo social…
  ver_datos boolean not null default false,   -- solo personal: el interruptor que deja ver alumnos, familias y profesores
  creado_en timestamptz not null default now()
);

-- Grupos (o materias) con su profesor y su horario. horario: [{"dia":1..6,"inicio":"08:00","fin":"09:30"}]
create table public.grupos (
  id          text primary key,
  nombre      text not null,
  nivel       text not null check (nivel in ('kinder','primaria','secundaria','bachillerato','universidad')),
  materia     text not null,
  clave       text,
  profesor_id uuid references public.personas(id) on delete set null,
  horario     jsonb not null default '[]',
  aula        text,
  ciclo       text not null default '2026-2027',
  inicio      date not null default date '2026-08-17',
  fin         date not null default date '2026-12-11'
);

create table public.inscripciones (
  grupo_id  text references public.grupos(id) on delete cascade,
  alumno_id uuid references public.personas(id) on delete cascade,
  primary key (grupo_id, alumno_id)
);

-- Papás o tutores. En universidad, solo ven datos si el alumno lo autoriza (autorizado = true).
create table public.tutores (
  padre_id   uuid references public.personas(id) on delete cascade,
  alumno_id  uuid references public.personas(id) on delete cascade,
  parentesco text not null default 'Mamá',
  autorizado boolean not null default true,
  primary key (padre_id, alumno_id)
);

-- Pase de lista: P presente, R retardo, F falta.
create table public.asistencia (
  grupo_id       text references public.grupos(id) on delete cascade,
  fecha          date not null,
  alumno_id      uuid references public.personas(id) on delete cascade,
  estado         char(1) not null check (estado in ('P','R','F')),
  perdonado      boolean not null default false,
  nota           text,
  registrado_por uuid references public.personas(id) on delete set null,
  actualizado_en timestamptz not null default now(),
  primary key (grupo_id, fecha, alumno_id)
);

create table public.tareas (
  id          bigint generated always as identity primary key,
  grupo_id    text not null references public.grupos(id) on delete cascade,
  titulo      text not null,
  descripcion text,
  requisitos  text[] not null default '{}',
  entrega     timestamptz not null,
  periodo     int,
  creada_por  uuid references public.personas(id) on delete set null,
  creada_en   timestamptz not null default now()
);

create table public.entregas (
  tarea_id       bigint references public.tareas(id) on delete cascade,
  alumno_id      uuid references public.personas(id) on delete cascade,
  archivo_ruta   text,
  archivo_nombre text,
  entregada_en   timestamptz not null default now(),
  calificacion   numeric(5,2) check (calificacion between 0 and 100),
  comentario     text,
  calificada_en  timestamptz,
  primary key (tarea_id, alumno_id)
);

-- Mensajes: a una persona (para) o a todo un grupo (grupo_id sin para). Pueden llevar foto, audio o archivo.
create table public.mensajes (
  id             bigint generated always as identity primary key,
  de             uuid not null references public.personas(id) on delete cascade,
  para           uuid references public.personas(id) on delete cascade,
  grupo_id       text references public.grupos(id) on delete cascade,
  texto          text,
  adjunto_ruta   text,
  adjunto_nombre text,
  adjunto_tipo   text,
  tarea_id       bigint references public.tareas(id) on delete cascade,   -- comentario sobre una tarea
  sobre_alumno   uuid references public.personas(id) on delete set null,  -- papá con varios hijos: de cuál hijo se trata
  creado_en      timestamptz not null default now(),
  check (para is not null or grupo_id is not null),
  check (coalesce(length(texto),0) > 0 or adjunto_ruta is not null)
);

-- Anotaciones del profesor sobre un alumno (fortalezas, qué reforzar, conducta…).
create table public.anotaciones (
  id             bigint generated always as identity primary key,
  alumno_id      uuid not null references public.personas(id) on delete cascade,
  autor_id       uuid references public.personas(id) on delete set null,
  grupo_id       text references public.grupos(id) on delete set null,
  tipo           text not null default 'general' check (tipo in ('fortaleza','reforzar','conducta','salud','general')),
  texto          text not null,
  visible_padres boolean not null default true,
  creado_en      timestamptz not null default now()
);

-- Avisos de la escuela (nivel vacío = para todos) y quién ya los leyó.
create table public.avisos (
  id        bigint generated always as identity primary key,
  autor_id  uuid references public.personas(id) on delete set null,
  titulo    text not null,
  texto     text not null,
  nivel     text check (nivel in ('kinder','primaria','secundaria','bachillerato','universidad')),
  creado_en timestamptz not null default now()
);
create table public.avisos_leidos (
  aviso_id   bigint references public.avisos(id) on delete cascade,
  persona_id uuid references public.personas(id) on delete cascade,
  leido_en   timestamptz not null default now(),
  primary key (aviso_id, persona_id)
);

-- Forma de calificar de cada grupo (la que eligió el profesor) y calificaciones que él captura (exámenes, participación…).
create table public.formas_calificar (
  grupo_id       text primary key references public.grupos(id) on delete cascade,
  esquema        jsonb not null,
  actualizado_por uuid references public.personas(id) on delete set null,
  actualizado_en timestamptz not null default now()
);
create table public.capturas (
  grupo_id  text references public.grupos(id) on delete cascade,
  alumno_id uuid references public.personas(id) on delete cascade,
  rubro     text not null,
  periodo   int not null default 1,
  valor     numeric(5,2) check (valor between 0 and 100),
  primary key (grupo_id, alumno_id, rubro, periodo)
);

-- Calendario escolar: días sin clase, exámenes, eventos, inicio y fin. nivel vacío = toda la escuela.
create table public.calendario (
  id          bigint generated always as identity primary key,
  nivel       text check (nivel in ('kinder','primaria','secundaria','bachillerato','universidad')),
  fecha       date not null,
  fecha_fin   date,
  tipo        text not null check (tipo in ('sin_clase','examen','evento','junta','inicio','fin')),
  titulo      text not null,
  descripcion text,
  grupo_id    text references public.grupos(id) on delete cascade,   -- con grupo: fecha que pone el profesor (ej. su examen)
  creado_por  uuid references public.personas(id) on delete set null
);

-- Pagos (colegiaturas, inscripción…). recordado_en = cuándo se mandó el último aviso de adeudo.
create table public.pagos (
  id           bigint generated always as identity primary key,
  alumno_id    uuid not null references public.personas(id) on delete cascade,
  concepto     text not null,
  monto        numeric(10,2) not null,
  vence        date not null,
  pagado_en    date,
  recordado_en timestamptz
);

-- Calificaciones de ciclos anteriores (kárdex).
create table public.historial (
  alumno_id    uuid references public.personas(id) on delete cascade,
  ciclo        text not null,
  semestre     int,
  clave        text not null,
  materia      text not null,
  fecha        date,
  calificacion numeric(5,2),
  primary key (alumno_id, ciclo, clave)
);

-- Historial de cambios de grupo, bajas y transferencias (lo maneja control escolar).
create table public.movimientos (
  id              bigint generated always as identity primary key,
  alumno_id       uuid not null references public.personas(id) on delete cascade,
  tipo            text not null check (tipo in ('alta','cambio_grupo','baja','transferencia')),
  de_grupo        text,
  a_grupo         text,
  motivo          text,
  detalle         text,
  escuela_destino text,
  hecho_por       uuid references public.personas(id) on delete set null,
  fecha           timestamptz not null default now()
);

-- Registro de accesos: quién creó o restableció cada cuenta y cuándo. La persona ve el suyo.
-- Plantillas de boleta: la imagen de la boleta en blanco (la de la SEP o la de la escuela) y dónde va cada dato.
create table public.plantillas_boleta (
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
create table public.accesos_log (
  id         bigint generated always as identity primary key,
  persona_id uuid not null references public.personas(id) on delete cascade,
  accion     text not null check (accion in ('creado','restablecido','cambiada','llave','permiso','baja','correo')),
  hecho_por  uuid references public.personas(id) on delete set null,
  detalle    text,
  fecha      timestamptz not null default now()
);

-- Llaves de acceso (código QR): de un solo uso, vencen en 30 días. Solo se guarda su huella, nunca la llave.
create table public.llaves (
  huella     text primary key,
  persona_id uuid not null references public.personas(id) on delete cascade,
  vence      timestamptz not null default now() + interval '30 days',
  usada_en   timestamptz,
  creada_en  timestamptz not null default now()
);

create index on public.asistencia (alumno_id, fecha);
create index on public.pagos (alumno_id);
create index on public.calendario (fecha);
create index on public.mensajes (para);
create index on public.mensajes (grupo_id);
create index on public.anotaciones (alumno_id);
create index on public.tareas (grupo_id);

-- ---------- Funciones de permiso ----------
create or replace function public.mi_persona() returns uuid language sql stable security definer set search_path = public as $$
  select id from public.personas where auth_id = auth.uid() $$;
create or replace function public.mi_rol() returns text language sql stable security definer set search_path = public as $$
  select rol from public.personas where auth_id = auth.uid() $$;
-- es_admin: personal activo CON el interruptor «ver datos» encendido. Todo lo de alumnos, familias y profesores depende de esto.
create or replace function public.es_admin() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select rol = 'admin' and estado = 'activo' and ver_datos from public.personas where auth_id = auth.uid()), false) $$;
-- es_personal: cualquier cuenta de personal activa, tenga o no el interruptor encendido.
create or replace function public.es_personal() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select rol = 'admin' and estado = 'activo' from public.personas where auth_id = auth.uid()), false) $$;
create or replace function public.mi_cargo() returns text language sql stable security definer set search_path = public as $$
  select cargo from public.personas where auth_id = auth.uid() and rol = 'admin' $$;
create or replace function public.da_clase(g text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.grupos where id = g and profesor_id = public.mi_persona()) $$;
create or replace function public.esta_inscrito(g text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.inscripciones where grupo_id = g and alumno_id = public.mi_persona()) $$;
create or replace function public.es_tutor_de(a uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tutores where padre_id = public.mi_persona() and alumno_id = a and autorizado) $$;
create or replace function public.es_mi_alumno(a uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.inscripciones i join public.grupos g on g.id = i.grupo_id where i.alumno_id = a and g.profesor_id = public.mi_persona()) $$;
create or replace function public.ve_alumno(a uuid) returns boolean language sql stable security definer set search_path = public as $$
  select a = public.mi_persona() or public.es_admin() or public.es_tutor_de(a) or public.es_mi_alumno(a) $$;
create or replace function public.ve_grupo(g text) returns boolean language sql stable security definer set search_path = public as $$
  select public.es_admin() or public.da_clase(g) or public.esta_inscrito(g)
      or exists (select 1 from public.inscripciones i join public.tutores t on t.alumno_id = i.alumno_id
                 where i.grupo_id = g and t.padre_id = public.mi_persona() and t.autorizado) $$;
-- ¿Puedo escribirle a esta persona? Alumno ↔ sus profesores; papá ↔ profesores de su hijo; profesor ↔ sus alumnos y los papás de ellos; todos ↔ administración.
create or replace function public.puede_escribir_a(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select public.es_admin()
      or exists (select 1 from public.personas where id = p and rol = 'admin')
      or public.es_mi_alumno(p)
      or exists (select 1 from public.tutores t where t.padre_id = p and public.es_mi_alumno(t.alumno_id))
      or exists (select 1 from public.grupos g where g.profesor_id = p and public.ve_grupo(g.id)) $$;

-- ---------- Permisos (RLS): cada quien ve solo lo suyo ----------
alter table public.personas enable row level security;
alter table public.grupos enable row level security;
alter table public.inscripciones enable row level security;
alter table public.tutores enable row level security;
alter table public.asistencia enable row level security;
alter table public.tareas enable row level security;
alter table public.entregas enable row level security;
alter table public.mensajes enable row level security;
alter table public.anotaciones enable row level security;
alter table public.avisos enable row level security;
alter table public.avisos_leidos enable row level security;
alter table public.formas_calificar enable row level security;
alter table public.capturas enable row level security;
alter table public.calendario enable row level security;
alter table public.pagos enable row level security;
alter table public.historial enable row level security;
alter table public.movimientos enable row level security;
alter table public.accesos_log enable row level security;
alter table public.llaves enable row level security;   -- sin políticas: solo las funciones de abajo la usan
alter table public.plantillas_boleta enable row level security;
create policy "personal maneja plantillas de boleta" on public.plantillas_boleta for all to authenticated using (public.es_admin()) with check (public.es_admin());
create policy "ver registro de accesos" on public.accesos_log for select to authenticated using (public.es_admin() or persona_id = public.mi_persona());
create policy "admin maneja movimientos" on public.movimientos for all to authenticated using (public.es_admin()) with check (public.es_admin());

-- El calendario escolar lo ve toda la comunidad; solo administración lo cambia.
create policy "ver calendario" on public.calendario for select to authenticated using (grupo_id is null or public.ve_grupo(grupo_id));
create policy "admin maneja calendario" on public.calendario for all to authenticated using (public.es_admin()) with check (public.es_admin());
-- El profesor pone las fechas de sus grupos (exámenes, entregas importantes) y las puede quitar.
create policy "profesor pone fechas de su grupo" on public.calendario for insert to authenticated with check (grupo_id is not null and public.da_clase(grupo_id) and creado_por = public.mi_persona());
create policy "profesor quita fechas de su grupo" on public.calendario for delete to authenticated using (grupo_id is not null and public.da_clase(grupo_id));
-- Pagos: el alumno, sus papás (si están autorizados) y administración.
create policy "ver pagos" on public.pagos for select to authenticated using (public.es_admin() or alumno_id = public.mi_persona() or public.es_tutor_de(alumno_id));
create policy "admin maneja pagos" on public.pagos for all to authenticated using (public.es_admin()) with check (public.es_admin());
-- Kárdex: el alumno, sus papás y administración.
create policy "ver historial" on public.historial for select to authenticated using (public.es_admin() or alumno_id = public.mi_persona() or public.es_tutor_de(alumno_id));
create policy "admin maneja historial" on public.historial for all to authenticated using (public.es_admin()) with check (public.es_admin());

-- Personas: tú, tus alumnos o hijos, tus profesores, tus compañeros de grupo, los papás de tus alumnos y administración.
create policy "ver personas" on public.personas for select to authenticated using (
  id = public.mi_persona() or public.es_admin() or public.ve_alumno(id) or rol = 'admin'
  or exists (select 1 from public.grupos g where g.profesor_id = personas.id and public.ve_grupo(g.id))
  or exists (select 1 from public.inscripciones i where i.alumno_id = personas.id and public.esta_inscrito(i.grupo_id))
  or exists (select 1 from public.tutores t where t.padre_id = personas.id and public.es_mi_alumno(t.alumno_id)));
-- Las cuentas de personal no se crean ni se cambian aquí: solo con las funciones de «Personal» (más abajo), que revisan quién puede.
create policy "admin da de alta personas" on public.personas for insert to authenticated with check (public.es_admin() and rol <> 'admin');
create policy "admin cambia personas" on public.personas for update to authenticated using (public.es_admin() and rol <> 'admin') with check (public.es_admin() and rol <> 'admin');

create policy "ver grupos" on public.grupos for select to authenticated using (public.ve_grupo(id));
create policy "admin maneja grupos" on public.grupos for all to authenticated using (public.es_admin()) with check (public.es_admin());

create policy "ver inscripciones" on public.inscripciones for select to authenticated using (public.ve_grupo(grupo_id));
create policy "admin inscribe" on public.inscripciones for all to authenticated using (public.es_admin()) with check (public.es_admin());

create policy "ver tutores" on public.tutores for select to authenticated using (padre_id = public.mi_persona() or public.es_admin() or public.es_mi_alumno(alumno_id));
create policy "admin maneja tutores" on public.tutores for all to authenticated using (public.es_admin()) with check (public.es_admin());

create policy "ver asistencia" on public.asistencia for select to authenticated using (public.da_clase(grupo_id) or public.ve_alumno(alumno_id));
create policy "profesor pasa lista" on public.asistencia for insert to authenticated with check (public.da_clase(grupo_id) or public.es_admin());
create policy "profesor corrige lista" on public.asistencia for update to authenticated using (public.da_clase(grupo_id) or public.es_admin()) with check (public.da_clase(grupo_id) or public.es_admin());

create policy "ver tareas" on public.tareas for select to authenticated using (public.ve_grupo(grupo_id));
create policy "profesor publica tareas" on public.tareas for insert to authenticated with check (public.da_clase(grupo_id));
create policy "profesor cambia tareas" on public.tareas for update to authenticated using (public.da_clase(grupo_id)) with check (public.da_clase(grupo_id));
create policy "profesor borra tareas" on public.tareas for delete to authenticated using (public.da_clase(grupo_id));

create policy "ver entregas" on public.entregas for select to authenticated using (
  public.ve_alumno(alumno_id) and (alumno_id = public.mi_persona() or public.es_admin() or public.es_tutor_de(alumno_id)
    or exists (select 1 from public.tareas t where t.id = tarea_id and public.da_clase(t.grupo_id))));
create policy "alumno entrega" on public.entregas for insert to authenticated with check (
  alumno_id = public.mi_persona() and calificacion is null
  and exists (select 1 from public.tareas t where t.id = tarea_id and public.esta_inscrito(t.grupo_id)));
create policy "alumno cambia su entrega antes de calificar" on public.entregas for update to authenticated
  using (alumno_id = public.mi_persona() and calificacion is null) with check (alumno_id = public.mi_persona() and calificacion is null);
-- En kinder y primaria el maestro registra que el niño entregó (los niños no suben archivos).
create policy "profesor registra entrega" on public.entregas for insert to authenticated with check (
  exists (select 1 from public.tareas t join public.grupos g on g.id = t.grupo_id where t.id = tarea_id and public.da_clase(t.grupo_id) and g.nivel in ('kinder','primaria')));
create policy "profesor quita entrega" on public.entregas for delete to authenticated using (
  exists (select 1 from public.tareas t join public.grupos g on g.id = t.grupo_id where t.id = tarea_id and public.da_clase(t.grupo_id) and g.nivel in ('kinder','primaria')));
create policy "profesor califica" on public.entregas for update to authenticated
  using (exists (select 1 from public.tareas t where t.id = tarea_id and public.da_clase(t.grupo_id)))
  with check (exists (select 1 from public.tareas t where t.id = tarea_id and public.da_clase(t.grupo_id)));

create policy "ver mensajes" on public.mensajes for select to authenticated using (
  de = public.mi_persona() or para = public.mi_persona() or public.es_admin()
  or (para is null and grupo_id is not null and public.ve_grupo(grupo_id)));
-- Alumnos de primaria y secundaria: no hay chat directo con el profesor; solo comentarios dentro de una tarea.
create or replace function public.solo_por_tarea() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select rol = 'alumno' and nivel in ('primaria','secundaria') from public.personas where auth_id = auth.uid()), false) $$;
create policy "mandar mensajes" on public.mensajes for insert to authenticated with check (
  de = public.mi_persona() and (
    (para is not null and public.puede_escribir_a(para) and (tarea_id is not null or not public.solo_por_tarea()))
    or (para is null and grupo_id is not null and (public.da_clase(grupo_id) or public.es_admin()))));

create policy "ver anotaciones" on public.anotaciones for select to authenticated using (
  public.es_admin() or autor_id = public.mi_persona() or public.es_mi_alumno(alumno_id)
  or (visible_padres and public.es_tutor_de(alumno_id)));
create policy "profesor anota" on public.anotaciones for insert to authenticated with check (
  autor_id = public.mi_persona() and (public.es_mi_alumno(alumno_id) or public.es_admin()));
create policy "autor corrige su anotación" on public.anotaciones for update to authenticated using (autor_id = public.mi_persona()) with check (autor_id = public.mi_persona());
create policy "autor borra su anotación" on public.anotaciones for delete to authenticated using (autor_id = public.mi_persona() or public.es_admin());

create policy "ver avisos" on public.avisos for select to authenticated using (
  nivel is null or public.es_admin() or public.mi_rol() = 'profesor'
  or exists (select 1 from public.personas p where p.id = public.mi_persona() and p.nivel = avisos.nivel)
  or exists (select 1 from public.tutores t join public.personas a on a.id = t.alumno_id where t.padre_id = public.mi_persona() and a.nivel = avisos.nivel));
create policy "admin publica avisos" on public.avisos for insert to authenticated with check (public.es_admin() and autor_id = public.mi_persona());
create policy "admin borra avisos" on public.avisos for delete to authenticated using (public.es_admin());

create policy "ver lecturas" on public.avisos_leidos for select to authenticated using (persona_id = public.mi_persona() or public.es_admin());
create policy "marcar enterado" on public.avisos_leidos for insert to authenticated with check (persona_id = public.mi_persona());

create policy "ver forma de calificar" on public.formas_calificar for select to authenticated using (public.ve_grupo(grupo_id));
create policy "profesor elige forma" on public.formas_calificar for insert to authenticated with check (public.da_clase(grupo_id));
create policy "profesor cambia forma" on public.formas_calificar for update to authenticated using (public.da_clase(grupo_id)) with check (public.da_clase(grupo_id));

create policy "ver capturas" on public.capturas for select to authenticated using (public.da_clase(grupo_id) or public.ve_alumno(alumno_id));
create policy "profesor captura" on public.capturas for insert to authenticated with check (public.da_clase(grupo_id));
create policy "profesor corrige captura" on public.capturas for update to authenticated using (public.da_clase(grupo_id)) with check (public.da_clase(grupo_id));
create policy "profesor borra captura" on public.capturas for delete to authenticated using (public.da_clase(grupo_id));

-- Para que la pantalla de entrada sepa si ya se corrió este archivo (solo devuelve cuántas cuentas hay).
create or replace function public.estado_demo() returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.personas where auth_id is not null $$;
grant usage on schema public to anon;
grant execute on function public.estado_demo() to anon;

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke all on all tables in schema public from anon;
grant execute on all functions in schema public to authenticated;
-- Nadie (ni control escolar) puede cambiar a mano a qué cuenta corresponde una persona, ni su usuario, ni saltarse el cambio de contraseña:
-- eso solo lo hacen las funciones de abajo, que dejan registro.
revoke insert, update on public.personas from authenticated;
grant insert (rol, nivel, nombre, grado, usuario, fecha_nacimiento, curp, estado, correo, telefono) on public.personas to authenticated;
grant update (nivel, nombre, grado, fecha_nacimiento, curp, estado, correo, telefono) on public.personas to authenticated;

-- ---------- Accesos: la escuela crea las cuentas; la contraseña se genera sola y solo se ve una vez ----------
create or replace function public.clave_aleatoria() returns text language sql volatile set search_path = public, extensions as $$
  select string_agg(substr('abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 55), 1), '')
  from (select extensions.gen_random_bytes(10) b) x, generate_series(0, 9) i $$;
create or replace function public.nuevo_usuario(p_rol text) returns text language plpgsql set search_path = public as $$
declare pre text := case p_rol when 'alumno' then 'A' when 'padre' then 'F' else 'P' end || to_char(current_date, 'YY'); n int := 1; u text;
begin
  loop u := pre || lpad(n::text, 4, '0'); exit when not exists (select 1 from public.personas where lower(usuario) = lower(u)); n := n + 1; end loop;
  return u;
end $$;
-- dar_acceso (interna): crea la cuenta de entrada con contraseña temporal y su código QR. Las de abajo revisan quién la pide.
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
create or replace function public.nueva_llave(p_persona uuid) returns text language plpgsql security definer set search_path = public, extensions as $$
declare llave text;
begin
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789', 1 + (get_byte(b, i) % 55), 1), '') into llave
  from (select extensions.gen_random_bytes(24) b) x, generate_series(0, 23) i;
  update public.llaves set usada_en = now() where persona_id = p_persona and usada_en is null;   -- la anterior deja de servir
  insert into public.llaves (huella, persona_id) values (encode(extensions.digest(llave, 'sha256'), 'hex'), p_persona);
  return llave;
end $$;
-- Canjear una llave (al escanear el QR): da una contraseña temporal para entrar y pedir la propia. Funciona sin haber entrado.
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
-- Restablecer: solo si quien lo pide da el correo que la escuela tiene registrado (el suyo o, si es alumno, el de su mamá o papá).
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
-- Quien entra cambia su contraseña (con su propia sesión); esto solo deja el registro y quita el aviso.
create or replace function public.contrasena_cambiada() returns void language sql security definer set search_path = public as $$
  update public.personas set debe_cambiar = false where auth_id = auth.uid();
  update public.llaves set usada_en = now() where usada_en is null and persona_id = (select id from public.personas where auth_id = auth.uid());   -- su código QR deja de servir
  insert into public.accesos_log (persona_id, accion, hecho_por) select id, 'cambiada', id from public.personas where auth_id = auth.uid(); $$;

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

-- ---------- Personal de la escuela ----------
-- La cuenta inicial es de mantenimiento. Desde ella se crea la dirección; la dirección crea al resto del personal.
-- Interruptor «ver datos»: nadie lo cambia para sí mismo. Lo cambian dirección o mantenimiento si lo tienen encendido;
-- el de mantenimiento solo lo enciende la dirección. Así la dirección puede apagar el de mantenimiento y nadie más lo vuelve a encender.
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
revoke execute on function public.clave_aleatoria(), public.nuevo_usuario(text), public.nueva_llave(uuid), public.dar_acceso(uuid) from authenticated, anon, public;
grant execute on function public.canjear_llave(text) to anon, authenticated;

-- ---------- Archivos: entregas de tareas y adjuntos de mensajes (privados) ----------
insert into storage.buckets (id, name, public) values ('entregas','entregas',false), ('adjuntos','adjuntos',false) on conflict (id) do nothing;
drop policy if exists "subir mi entrega" on storage.objects;
drop policy if exists "ver entregas permitidas" on storage.objects;
drop policy if exists "reemplazar mi entrega" on storage.objects;
drop policy if exists "subir mis adjuntos" on storage.objects;
drop policy if exists "ver adjuntos de mis mensajes" on storage.objects;
-- Entregas: ruta tarea_id/alumno_id/archivo
create policy "subir mi entrega" on storage.objects for insert to authenticated with check (
  bucket_id = 'entregas' and (storage.foldername(name))[2] = public.mi_persona()::text);
create policy "reemplazar mi entrega" on storage.objects for update to authenticated using (
  bucket_id = 'entregas' and (storage.foldername(name))[2] = public.mi_persona()::text);
create policy "ver entregas permitidas" on storage.objects for select to authenticated using (
  bucket_id = 'entregas' and (
    (storage.foldername(name))[2] = public.mi_persona()::text or public.es_admin()
    or exists (select 1 from public.tareas t where t.id::text = (storage.foldername(name))[1] and public.da_clase(t.grupo_id))
    or public.es_tutor_de(((storage.foldername(name))[2])::uuid)));
-- Adjuntos: ruta persona_id/archivo; los ve quien puede ver el mensaje.
create policy "subir mis adjuntos" on storage.objects for insert to authenticated with check (
  bucket_id = 'adjuntos' and (storage.foldername(name))[1] = public.mi_persona()::text);
create policy "ver adjuntos de mis mensajes" on storage.objects for select to authenticated using (
  bucket_id = 'adjuntos' and ((storage.foldername(name))[1] = public.mi_persona()::text
    or exists (select 1 from public.mensajes m where m.adjunto_ruta = storage.objects.name)));

-- =====================================================================
-- Cuenta inicial de control escolar
-- =====================================================================
create temp table acceso_inicial (matricula text, contrasena_temporal text);
do $$
declare u uuid := gen_random_uuid(); clave text := public.clave_aleatoria(); p uuid;
begin
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
  values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'admin@escuela.test', extensions.crypt(clave, extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{"nombre":"Mantenimiento"}', now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'admin@escuela.test', 'email_verified', true), 'email', now(), now(), now());
  insert into public.personas (auth_id, rol, nombre, usuario, debe_cambiar, cargo, ver_datos) values (u, 'admin', 'Mantenimiento', 'admin', true, 'mantenimiento', true) returning id into p;
  insert into public.accesos_log (persona_id, accion, detalle) values (p, 'creado', 'Cuenta inicial (mantenimiento)');
  insert into acceso_inicial values ('admin', clave);
end $$;

notify pgrst, 'reload schema';
-- Anota estos datos: la contraseña temporal no se vuelve a mostrar.
select matricula, contrasena_temporal from acceso_inicial;
