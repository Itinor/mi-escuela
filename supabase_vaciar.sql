-- =====================================================================
-- miescuela.com · VACIAR LA BASE (conserva tu cuenta «admin»)
-- Borra alumnos, profesores, papás, personal, grupos, horarios, tareas,
-- calificaciones, mensajes, avisos, pagos y calendario.
-- Tu cuenta «admin» se queda igual: misma matrícula y misma contraseña,
-- con el interruptor «ver datos» encendido.
-- Al final agrega personal administrativo de prueba (nombres inventados,
-- todavía sin cuenta: sus accesos se crean en Administración → Personal).
--
-- Antes corre supabase_actualizar.sql. Después pega esto en
-- Supabase → SQL Editor → Run. No se puede deshacer.
-- =====================================================================
do $$
begin
  if not exists (select 1 from public.personas where usuario = 'admin' and rol = 'admin' and auth_id is not null) then
    raise exception 'No encontré la cuenta «admin» con acceso. No se borró nada.';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'personas' and column_name = 'curp') then
    raise exception 'Primero corre supabase_actualizar.sql. No se borró nada.';
  end if;
end $$;

-- Contenido de la escuela
delete from public.avisos_leidos;
delete from public.avisos;
delete from public.mensajes;
delete from public.anotaciones;
delete from public.entregas;
delete from public.tareas;
delete from public.capturas;
delete from public.formas_calificar;
delete from public.asistencia;
delete from public.calendario;
delete from public.pagos;
delete from public.historial;
delete from public.movimientos;
delete from public.tutores;
delete from public.inscripciones;
delete from public.grupos;
delete from public.llaves where persona_id <> (select id from public.personas where usuario = 'admin');
delete from public.accesos_log where persona_id <> (select id from public.personas where usuario = 'admin');

-- Cuentas de entrada de todos menos «admin»
delete from auth.identities where user_id in (
  select id from auth.users where email like '%@escuela.test' and id <> (select auth_id from public.personas where usuario = 'admin'));
delete from auth.users where email like '%@escuela.test' and id <> (select auth_id from public.personas where usuario = 'admin');

-- Personas: solo queda «admin»
delete from public.personas where usuario is distinct from 'admin';
update public.personas set cargo = 'mantenimiento', ver_datos = true, estado = 'activo' where usuario = 'admin';

-- Personal administrativo de prueba (sin cuenta todavía)
insert into public.personas (rol, nombre, cargo, correo, telefono, ver_datos) values
  ('admin', 'Dra. Patricia Mendoza Salgado', 'director',        'patricia.mendoza@ejemplo.com', '614 555 0101', false),
  ('admin', 'Mtro. Ricardo Ibarra Luna',     'subdirector',     'ricardo.ibarra@ejemplo.com',   '614 555 0102', false),
  ('admin', 'Lic. Fernanda Ortiz Cabrera',   'control escolar', 'fernanda.ortiz@ejemplo.com',   '614 555 0103', false),
  ('admin', 'Lic. Héctor Navarro Ruiz',      'control escolar', 'hector.navarro@ejemplo.com',   '614 555 0104', false),
  ('admin', 'Lic. Gabriela Solís Arroyo',    'trabajo social',  'gabriela.solis@ejemplo.com',   '614 555 0105', false),
  ('admin', 'Sr. Jorge Medina Torres',       'prefectura',      'jorge.medina@ejemplo.com',     '614 555 0106', false),
  ('admin', 'Mtra. Claudia Reyes Pineda',    'coordinacion',    'claudia.reyes@ejemplo.com',    '614 555 0107', false);

notify pgrst, 'reload schema';
select usuario as matricula, nombre, cargo, ver_datos from public.personas order by cargo = 'mantenimiento' desc, nombre;
