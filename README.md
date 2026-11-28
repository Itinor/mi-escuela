# miescuela.com

Prototipo de rediseño de un portal escolar. Escuela, personas y datos ficticios.

## Dos modos

- **Demostración sin cuenta** (`#inicio`): todo funciona en el navegador con datos de ejemplo. Incluye las vistas de alumno, profesor (demo) y padres (demo).
- **Con cuentas** (`#entrar`): inicio de sesión real con Supabase. Cada quien entra a lo suyo según su rol y nivel, y la base de datos solo le entrega lo que tiene permitido ver.

## Activar el modo con cuentas

1. Crea un proyecto en [supabase.com](https://supabase.com).
2. En **SQL Editor**, pega todo `supabase.sql` y pulsa **Run**. Crea tablas, permisos (RLS), archivos privados y las cuentas de prueba. Se puede volver a correr: borra y vuelve a crear todo.
3. En `config.js`, pon la **Project URL** y la clave **publishable/anon** (Project Settings → API). Nunca la clave secreta.

## Cuentas de prueba (contraseña `Demo2026`)

| Usuario | Quién es |
|---|---|
| `pedro.primaria`, `pedro.secundaria`, `pedro.bachillerato`, `12345678` | Pedro Páramo García en cada etapa (alumno) |
| `mama.kinder`, `mama.secundaria`, `mama.bachillerato` | Su mamá, en cada etapa |
| `prof.kinder`, `prof.primaria`, `prof.secundaria`, `prof.bachillerato`, `prof.universidad` | Un profesor por nivel |
| `admin` | Control escolar |

## Empezar desde cero

`supabase_desde_cero.sql` crea la misma base (tablas, permisos y funciones) **sin datos de prueba**: solo una cuenta de control escolar con matrícula `admin`. Al correrlo en el SQL Editor, el resultado muestra su contraseña temporal (solo esa vez); al entrar, la página pide crear una propia. Desde ahí se dan de alta profesores, grupos, alumnos y familias, se crean los cobros y se imprimen los accesos. Ojo: borra todo lo que haya en la base.

`supabase.sql` sigue creando la base con los datos de prueba (Pedro Páramo en cada etapa).

## Quién ve qué

Con cuenta se usan las mismas pantallas completas de la demostración, con los datos de la base y ajustadas al nivel.

- **Alumno**: inicio, calificaciones por periodo (con el desglose de cada materia), horario, faltas, tareas, mensajes y calendario escolar. En universidad, además, kárdex, documentos y trayectoria. Ve sus pagos solo si ya cumplió 18 años; los datos fiscales se piden dentro de Pagos. En primaria no sube archivos (su maestro marca la entrega en el salón) y no tiene mensajes.
- **Mensajes del alumno según su nivel**: en primaria y secundaria no hay chat directo con el profesor; ven los avisos que su maestro manda a todo el grupo y dejan sus dudas como comentarios dentro de cada tarea. Desde bachillerato también pueden escribirle directo al profesor. Lo que un niño necesite decirle al maestro lo hace su papá o mamá desde su cuenta.
- **Fechas de examen**: el profesor las pone en Tareas; el alumno y sus papás las ven en el calendario y como recordatorio en su inicio unos días antes.
- **Papá o mamá**: resumen con la asistencia de la semana (clase por clase), horario de clases con qué maestro da cada materia, calificaciones y tareas (en kinder: actividades y notas de la maestra), mensajes, calendario escolar y colegiaturas con aviso de pago vencido.
- **Profesor**: su horario de la semana, grupos con pase de lista, tareas y entregas (vista previa y calificación), anotaciones por alumno, mensajes y calificaciones con su propia forma de calificar. En kinder no hay calificación numérica.
- **Administración**: resumen de la escuela, alumnos, calendario escolar por nivel, pagos con recordatorios de adeudo, avisos y profesores. El recordatorio de pago va a los papás si el alumno es menor de edad, o al alumno si ya cumplió 18.
- **Accesos (administración)**: la escuela crea las cuentas; la contraseña se genera sola y solo se ve una vez, en la hoja que se imprime para la familia (todos los hijos y sus papás en una hoja). La primera vez, cada persona crea su propia contraseña. Control escolar no puede ver contraseñas ni cambiar a quién pertenece una cuenta: solo restablecerla si quien la pide da el correo registrado, y cada cambio queda en un registro que también ve el dueño de la cuenta.
- **Personal de la escuela**: la cuenta inicial es de mantenimiento. Desde ella se crea la dirección y la dirección da de alta al resto (subdirección, control escolar, trabajo social, prefectura, coordinación…). Cada cuenta de personal tiene un interruptor «Ver datos»: encendido, ve alumnos, familias, profesores, horarios y fichas; apagado, solo ve la sección Personal. Nadie cambia su propio interruptor; lo cambian la dirección o mantenimiento si lo tienen encendido, y el de mantenimiento solo lo enciende la dirección. Si no fue la dirección quien restableció la contraseña de alguien del personal, su interruptor se apaga. Dar de baja a alguien bloquea su entrada.
- **Boletas**: en Administración → Boletas se elige el grupo y se generan las boletas de todos sus alumnos para imprimir. Sin plantilla sale una boleta sencilla; con «Subir plantilla» se sube la imagen de la boleta en blanco (la de la SEP o la de la escuela) y se coloca encima dónde va cada dato: nombre, CURP, grupo, tabla de calificaciones por materia y periodo, promedio, promovido, asistencia, fechas o texto fijo. Calificaciones de 5 a 10 truncadas a décimas (como la SEP), enteras o de 0 a 100. Se puede imprimir sin la imagen para usar la hoja oficial ya impresa.
- **Importar desde Excel**: se guarda en lotes, así miles de alumnos tardan segundos. No repite a nadie si se sube otra vez (alumnos por matrícula o por nombre y nivel; profesores y tutores por nombre o correo). Varios renglones de la misma materia (un día por renglón) se juntan en una sola con todo su horario. Columnas opcionales: CURP, Correo y Teléfono del tutor.
- **Vaciar la base**: `supabase_vaciar.sql` borra alumnos, profesores, familias, grupos y todo lo demás, pero conserva la cuenta «admin» con su contraseña, y agrega personal administrativo de prueba sin cuenta.
- **Ficha del alumno**: en Alumnos, al tocar un nombre se ven sus datos escolares, su horario y el contacto de su mamá, papá o tutor.
- **Código QR de acceso**: cada persona de la hoja trae su propio QR. Al escanearlo con la cámara se abre la página y le pide crear su contraseña; sirve una sola vez, vence en 30 días y deja de servir en cuanto la persona crea su contraseña. En la base solo se guarda la huella del código, no el código. El botón «Enviar por correo» abre el correo de la escuela con un respaldo (matrícula y enlace de cada quien, sin contraseñas) dirigido al correo registrado del papá o la mamá. Si tu base ya tiene datos, corre `supabase_actualizar.sql`: agrega lo nuevo sin borrar nada.
- **Papá con varios hijos**: entra y ve una tarjeta por hijo (aunque estén en niveles distintos), se cambia de uno a otro, ve el total pendiente de la familia en Colegiaturas, y sus mensajes dicen de qué hijo se trata. En la demostración, `mama.secundaria` tiene a Pedro (secundaria) y a Lucía (primaria).
- **Grupos (administración)**: armar grupos y materias a mano o importarlos desde Excel (`plantilla_grupos.xlsx`, con revisión antes de guardar), asignar o cambiar al profesor de cada materia, cambiar alumnos de grupo (con motivo, aviso a los papás y anotación si fue por conducta) y registrar bajas o transferencias a otra escuela. Todo queda en el historial; la asistencia y calificaciones no se borran.
