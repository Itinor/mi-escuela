// =====================================================================
// miescuela.com · Boletas de calificaciones
// La escuela sube la imagen de su boleta en blanco (la de la SEP o la suya),
// coloca dónde va cada dato y la página la llena para cada alumno del grupo.
// Sin plantilla se usa una boleta sencilla de miescuela.
// =====================================================================
const BOL_DATOS = {
  nombre_completo: 'Nombre completo', nombres: 'Nombre(s)', ap_paterno: 'Primer apellido', ap_materno: 'Segundo apellido',
  curp: 'CURP', matricula: 'Matrícula', nivel: 'Nivel', grado: 'Grado', grupo: 'Grupo', ciclo: 'Ciclo escolar',
  escuela: 'Nombre de la escuela', cct: 'CCT (clave de la escuela)', turno: 'Turno', director: 'Nombre del director(a)', tutor: 'Mamá, papá o tutor',
  promedio: 'Promedio general', promedio_entero: 'Promedio (entero)', promedio_decimal: 'Promedio (decimal)',
  asistencia_pct: '% de asistencia', asistencias: 'Asistencias', faltas: 'Faltas',
  fecha: 'Fecha de expedición', dia: 'Día', mes: 'Mes', anio: 'Año'
};
const BOL_MARCAS = {promovido: 'Marca «Promovido»', no_promovido: 'Marca «No promovido»'};
const BOL_COLS = {materia: 'Materia', p1: 'Periodo 1', p2: 'Periodo 2', p3: 'Periodo 3', final: 'Final', faltas: 'Faltas'};
const BOL_MUESTRA = {nombre_completo: 'María José Valencia Montes', nombres: 'María José', ap_paterno: 'Valencia', ap_materno: 'Montes', curp: 'VAMM140212MCHLNRA3', matricula: 'S1A-07',
  nivel: 'Secundaria', grado: '1.º de secundaria', grupo: 'Secundaria 1.º A', ciclo: '2026-2027', escuela: 'Escuela de prueba', cct: '08PES0000X', turno: 'Matutino', director: 'Dra. Patricia Mendoza Salgado',
  tutor: 'Laura Montes Ríos', promedio: '8.6', promedio_entero: '8', promedio_decimal: '6', asistencia_pct: '96 %', asistencias: '182', faltas: '8', fecha: '11/12/2026', dia: '11', mes: '12', anio: '2026'};
const bolEscuela = () => { try { return JSON.parse(localStorage.getItem('boleta_escuela') || '{}'); } catch { return {}; } };
const bolGuardaEscuela = o => { try { localStorage.setItem('boleta_escuela', JSON.stringify(o)); } catch {} };

// Calificación con las reglas de la plantilla: escala 0–10 truncada a décimas (como la SEP) o 0–100.
function bolNum(v, op) {
  if (v == null || isNaN(v)) return '';
  if (op.escala === '100') return String(Math.round(v));
  let x = Math.floor(+v) / 10; if (op.minimo && x < 5) x = 5;
  return op.enteros ? String(Math.floor(x)) : x.toFixed(1);
}
function bolPartesNombre(n, orden) {
  const w = String(n || '').trim().split(/\s+/);
  if (w.length < 3) return orden === 'apellido' ? {ap_paterno: w[0] || '', ap_materno: '', nombres: w.slice(1).join(' ')} : {nombres: w[0] || '', ap_paterno: w[1] || '', ap_materno: ''};
  return orden === 'apellido' ? {ap_paterno: w[0], ap_materno: w[1], nombres: w.slice(2).join(' ')} : {nombres: w.slice(0, -2).join(' '), ap_paterno: w.at(-2), ap_materno: w.at(-1)};
}
// Todo lo que lleva la boleta de un alumno
function bolDatos(a, salon, notas, op, extra) {
  const filas = salon.grupos.slice().sort((x, y) => x.materia.localeCompare(y.materia)).map(g => ({g, materia: /^Grupo/.test(g.materia) ? 'Titular del grupo' : g.materia, n: notas?.[a.id]?.[g.id]}));
  const finales = filas.map(f => f.n?.final).filter(v => v != null), prom = finales.length ? finales.reduce((x, y) => x + y, 0) / finales.length : null;
  const P = filas.reduce((s, f) => s + (f.n?.P || 0) + (f.n?.R || 0), 0), F = filas.reduce((s, f) => s + (f.n?.F || 0), 0);
  const p10 = prom == null ? null : Math.max(op.minimo ? 5 : 0, Math.floor(prom) / 10), hoy = new Date();
  const promTxt = bolNum(prom, op);
  return {filas, prom, aprobado: p10 != null && p10 >= 6, valores: {
    nombre_completo: a.nombre, ...bolPartesNombre(a.nombre, op.orden), curp: a.curp || '', matricula: a.usuario || '', nivel: NIVELES[a.nivel] || '', grado: a.grado || '',
    grupo: salon.nombre, ciclo: salon.grupos[0]?.ciclo || '', escuela: extra.escuela || '', cct: extra.cct || '', turno: extra.turno || '', director: extra.director || '', tutor: extra.tutor || '',
    promedio: promTxt, promedio_entero: promTxt ? promTxt.split('.')[0] : '', promedio_decimal: promTxt.includes('.') ? promTxt.split('.')[1] : '',
    asistencia_pct: P + F ? Math.round(P / (P + F) * 100) + ' %' : '', asistencias: P + F ? String(P) : '', faltas: P + F ? String(F) : '',
    fecha: `${String(hoy.getDate()).padStart(2, '0')}/${String(hoy.getMonth() + 1).padStart(2, '0')}/${hoy.getFullYear()}`, dia: String(hoy.getDate()).padStart(2, '0'), mes: String(hoy.getMonth() + 1).padStart(2, '0'), anio: String(hoy.getFullYear())}};
}
// Un campo colocado sobre la imagen. Posición y tamaño en % de la hoja; letra en % del ancho (cqw).
function bolCampo(c, i, d, op, editando) {
  const pos = `left:${c.x}%;top:${c.y}%;width:${c.w}%;${c.tipo === 'tabla' ? `height:${c.h}%;` : ''}font-size:${c.tam}cqw;text-align:${c.alin || 'left'}`;
  let html;
  if (c.tipo === 'tabla') {
    const cols = (c.cols || ['materia', 'p1', 'p2', 'p3', 'final']).filter(k => BOL_COLS[k]), pesos = cols.map(k => +(c.pesos?.[k]) || (k === 'materia' ? 3 : 1));
    const filas = bolFilasTabla(c, d);
    html = `<div class="bol-tabla" style="grid-template-columns:${pesos.map(p => p + 'fr').join(' ')};grid-template-rows:repeat(${c.n || 8},1fr)">${filas.map(f => cols.map(k => {
      const v = k === 'materia' ? (f ? f.materia : '') : !f || !f.n ? (f && editando ? '9.0' : '') : k === 'final' ? bolNum(f.n.final, op) : k === 'faltas' ? String(f.n.F ?? '') : bolNum(f.n.periodos?.[+k.slice(1) - 1], op);
      return `<span class="${k === 'materia' ? 'mat' : ''}">${esc(v)}</span>`; }).join('')).join('')}</div>`;
  } else if (c.tipo === 'marca') html = (c.clave === 'promovido' ? d.aprobado : !d.aprobado) || editando ? 'X' : '';
  else if (c.tipo === 'texto') html = esc(c.texto || (editando ? 'Texto' : ''));
  else html = esc(d.valores[c.clave] ?? '');
  return `<div class="bol-campo ${c.tipo === 'tabla' ? 'es-tabla' : ''}" data-i="${i}" style="${pos}">${html}${editando && c.tipo === 'tabla' ? '<i class="asa"></i>' : ''}</div>`;
}
// Renglones de la tabla: si la plantilla ya trae impresas las materias, se ponen en el mismo orden; las demás se acomodan después.
function bolFilasTabla(c, d) {
  const n = c.n || 8, pedidas = (c.materias || []).map(x => normal(x || '')), usadas = new Set(), out = Array(n).fill(null);
  pedidas.forEach((p, i) => { if (!p || i >= n) return; const f = d.filas.find(f => !usadas.has(f) && (normal(f.materia).includes(p) || p.includes(normal(f.materia)))); if (f) { out[i] = f; usadas.add(f); } });
  const resto = d.filas.filter(f => !usadas.has(f));
  for (let i = 0; i < n && resto.length; i++) if (!out[i] && !pedidas[i]) out[i] = resto.shift();
  return out;
}
function bolPagina(pl, d, op, editando) {
  if (!pl.fondo) return bolSencilla(d, op);
  return `<div class="bol-pag" style="aspect-ratio:${pl.ancho}/${pl.alto};background-image:url('${pl.fondo}')">${(pl.campos || []).map((c, i) => bolCampo(c, i, d, op, editando)).join('')}</div>`;
}
// Boleta sencilla (sin plantilla)
function bolSencilla(d, op) {
  const v = d.valores, nper = Math.max(1, ...d.filas.map(f => f.n?.periodos?.length || 0));
  return `<div class="bol-pag bol-sencilla"><div class="bs">
    <div class="fila" style="align-items:flex-start"><div><b style="font-size:3.2cqw">${esc(v.escuela || 'miescuela.com')}</b><div style="color:#666">${v.cct ? 'CCT ' + esc(v.cct) + ' · ' : ''}${esc(v.turno || '')}${v.turno ? ' · ' : ''}Ciclo escolar ${esc(v.ciclo)}</div></div><b style="font-size:2.6cqw;text-align:right">Boleta de calificaciones</b></div>
    <div class="bs-datos"><div><small>Alumno(a)</small>${esc(v.nombre_completo)}</div><div><small>CURP</small>${esc(v.curp || '—')}</div><div><small>Matrícula</small>${esc(v.matricula || '—')}</div><div><small>Grado y grupo</small>${esc(v.grado)} · ${esc(v.grupo)}</div></div>
    <table><thead><tr><th style="text-align:left">Materia</th>${Array.from({length: nper}, (_, i) => `<th>Periodo ${i + 1}</th>`).join('')}<th>Final</th><th>Faltas</th></tr></thead>
    <tbody>${d.filas.map(f => `<tr><td style="text-align:left">${esc(f.materia)}</td>${Array.from({length: nper}, (_, i) => `<td>${bolNum(f.n?.periodos?.[i], op)}</td>`).join('')}<td><b>${bolNum(f.n?.final, op)}</b></td><td>${f.n ? f.n.F : ''}</td></tr>`).join('')}</tbody></table>
    <div class="bs-datos"><div><small>Promedio general</small><b style="font-size:3cqw">${esc(v.promedio || '—')}</b></div><div><small>Asistencia</small>${esc(v.asistencia_pct || '—')}</div><div><small>Resultado</small>${d.prom == null ? '—' : d.aprobado ? 'Promovido(a)' : 'No promovido(a)'}</div><div><small>Fecha</small>${esc(v.fecha)}</div></div>
    <div class="bs-firmas"><div>${esc(v.director || '')}<span>Director(a)</span></div><div>${esc(v.tutor || '')}<span>Firma de la madre, padre o tutor</span></div></div>
  </div></div>`;
}

// ---------- Pantalla ----------
let estBol = {nivel: '', salon: '', plantilla: '', enCurso: false};
async function vAdminBoletas() {
  marcoC('c/admin/boletas', 'Boletas', cargando());
  const [pls, d] = await Promise.all([db().leer('plantillas_boleta', {}, {orden: 'nombre'}), datosGrupos()]);
  const salones = Object.values(d.salones).filter(s => s.alumnos.size).sort((a, b) => Object.keys(NIVELES).indexOf(a.nivel) - Object.keys(NIVELES).indexOf(b.nivel) || a.nombre.localeCompare(b.nombre, 'es', {numeric: true}));
  if (!estBol.nivel) estBol.nivel = salones[0]?.nivel || 'primaria';
  const esc0 = bolEscuela();
  const pinta = () => {
    const sal = salones.filter(s => s.nivel === estBol.nivel), plsN = pls.filter(p => !p.nivel || p.nivel === estBol.nivel);
    main().innerHTML = `
    <section class="tarjeta"><h2>Generar boletas</h2>
     <div class="form"><label>Nivel<select id="bniv">${Object.entries(NIVELES).map(([k, t]) => `<option value="${k}" ${k === estBol.nivel ? 'selected' : ''}>${t}</option>`).join('')}</select></label>
      <label>Grupo<select id="bsal">${sal.map(s => `<option value="${esc(s.k)}" ${s.k === estBol.salon ? 'selected' : ''}>${esc(s.nombre)} (${s.alumnos.size})</option>`).join('') || '<option value="">Sin grupos con alumnos</option>'}</select></label>
      <label>Plantilla<select id="bpl"><option value="">Boleta sencilla de miescuela</option>${plsN.map(p => `<option value="${p.id}" ${String(p.id) === String(estBol.plantilla) ? 'selected' : ''}>${esc(p.nombre)}</option>`).join('')}</select></label></div>
     <div class="form"><label>Nombre de la escuela<input id="besc" value="${esc(esc0.escuela || '')}"></label><label>CCT<input id="bcct" value="${esc(esc0.cct || '')}"></label><label>Turno<input id="btur" value="${esc(esc0.turno || '')}" placeholder="Matutino"></label></div>
     <label style="display:flex;gap:8px;align-items:center;font-size:14px"><input type="checkbox" id="bcur" ${estBol.enCurso ? 'checked' : ''} style="width:auto"> Incluir el periodo que todavía no cierra (lo que lleva hasta hoy)</label>
     <div><button class="btn" id="bgen" ${sal.length ? '' : 'disabled'}>Generar boletas del grupo</button></div></section>
    <section class="tarjeta"><div class="fila"><h2>Plantillas</h2><label class="btn sec" style="padding:9px 14px;font-size:13px;cursor:pointer">+ Subir plantilla<input type="file" id="bsub" accept="image/png,image/jpeg,image/webp" hidden></label></div>
     <div class="lista">${pls.map(p => `<div class="it"><div class="t"><b>${esc(p.nombre)}</b><span>${p.nivel ? NIVELES[p.nivel] : 'Todos los niveles'} · ${(p.campos || []).length} datos colocados</span></div><button class="btn sec mini" data-bed="${p.id}">Editar</button></div>`).join('') || '<p class="vacio" style="margin:0">Sube la imagen de tu boleta en blanco (foto o captura en JPG o PNG) y coloca dónde va cada dato.</p>'}</div></section>`;
    const guardaEsc = () => bolGuardaEscuela({escuela: main().querySelector('#besc').value.trim(), cct: main().querySelector('#bcct').value.trim(), turno: main().querySelector('#btur').value.trim()});
    main().querySelector('#bniv').onchange = e => { estBol.nivel = e.target.value; estBol.salon = ''; guardaEsc(); pinta(); };
    main().querySelector('#bsal').onchange = e => estBol.salon = e.target.value;
    main().querySelector('#bpl').onchange = e => estBol.plantilla = e.target.value;
    main().querySelector('#bcur').onchange = e => estBol.enCurso = e.target.checked;
    ['#besc', '#bcct', '#btur'].forEach(q => main().querySelector(q).onchange = guardaEsc);
    main().querySelector('#bgen').onclick = async e => { guardaEsc(); const s = salones.find(x => x.k === main().querySelector('#bsal').value); if (!s) return;
      e.target.disabled = true; e.target.textContent = 'Calculando calificaciones…';
      try { await bolGenerar(s, pls.find(p => String(p.id) === main().querySelector('#bpl').value) || null, d); } catch (x) { alert('No se pudieron generar: ' + x.message); }
      e.target.disabled = false; e.target.textContent = 'Generar boletas del grupo'; };
    main().querySelector('#bsub').onchange = async e => { const f = e.target.files[0]; if (!f) return;
      try { const img = await bolImagen(f); bolEditor({nombre: f.name.replace(/\.[^.]+$/, ''), nivel: estBol.nivel, ...img, campos: [], opciones: {escala: '10', minimo: true, orden: 'nombre'}}, () => vAdminBoletas()); }
      catch (x) { alert(x.message); } };
    main().querySelectorAll('[data-bed]').forEach(b => b.onclick = () => bolEditor(JSON.parse(JSON.stringify(pls.find(p => String(p.id) === b.dataset.bed))), () => vAdminBoletas()));
  };
  pinta();
}
// La imagen se reduce (máx. 1700 px de ancho) para que la plantilla pese poco.
function bolImagen(f) {
  return new Promise((ok, mal) => { if (!/^image\//.test(f.type)) return mal(new Error('Sube una imagen (JPG o PNG) de la boleta en blanco. Si la tienes en PDF, toma una captura de la página.'));
    const url = URL.createObjectURL(f), im = new Image();
    im.onload = () => { const k = Math.min(1, 1700 / im.naturalWidth), cv = document.createElement('canvas'); cv.width = Math.round(im.naturalWidth * k); cv.height = Math.round(im.naturalHeight * k);
      const x = cv.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, cv.width, cv.height); x.drawImage(im, 0, 0, cv.width, cv.height); URL.revokeObjectURL(url);
      ok({fondo: cv.toDataURL('image/jpeg', 0.82), ancho: cv.width, alto: cv.height}); };
    im.onerror = () => mal(new Error('No se pudo abrir esa imagen.')); im.src = url; });
}
async function bolGenerar(salon, pl, d) {
  const op = {escala: '10', minimo: true, orden: 'nombre', ...(pl?.opciones || {})};
  const notas = await window.notasBoleta(salon.grupos, estBol.enCurso);
  const alumnos = [...salon.alumnos].map(id => d.P[id]).filter(Boolean).sort((a, b) => a.nombre.localeCompare(b.nombre));
  const tutorDe = id => { const t = d.tutores.find(t => t.alumno_id === id); return t ? d.P[t.padre_id]?.nombre || '' : ''; };
  const director = d.personas.find(p => p.rol === 'admin' && p.cargo === 'director' && p.estado === 'activo')?.nombre || '';
  const e0 = bolEscuela();
  const paginas = alumnos.map(a => bolPagina(pl || {}, bolDatos(a, salon, notas, op, {...e0, director, tutor: tutorDe(a.id)}), op, false));
  document.querySelector('.hoja-acc-fondo')?.remove();
  const fondo = document.createElement('div'); fondo.className = 'hoja-acc-fondo';
  fondo.innerHTML = `<div class="hoja-acc" style="max-width:900px"><div class="no-imprimir fila" style="gap:8px;flex-wrap:wrap;background:#fff;border-radius:14px;padding:12px 14px">
    <b style="font-size:14px">${alumnos.length} boletas · ${esc(salon.nombre)}</b>
    <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center">${pl?.fondo ? '<label style="font-size:13px;display:flex;flex-direction:row;gap:6px;align-items:center;font-weight:400"><input type="checkbox" id="bsinf" style="width:auto"> Sin la imagen de fondo (para imprimir sobre la hoja oficial)</label>' : ''}<button class="btn" id="bimp">Imprimir</button><button class="btn sec" id="bcer">Cerrar</button></div></div>
    <div class="bol-hojas">${paginas.join('')}</div></div>`;
  document.body.appendChild(fondo);
  fondo.querySelector('#bimp').onclick = () => print();
  fondo.querySelector('#bcer').onclick = () => fondo.remove();
  fondo.querySelector('#bsinf')?.addEventListener('change', e => fondo.querySelector('.bol-hojas').classList.toggle('sin-fondo', e.target.checked));
}

// ---------- Editor de plantilla ----------
function bolEditor(pl, alCerrar) {
  document.querySelector('.bol-editor')?.remove();
  const ed = document.createElement('div'); ed.className = 'bol-editor'; document.body.appendChild(ed);
  pl.opciones = {escala: '10', minimo: true, orden: 'nombre', ...(pl.opciones || {})}; pl.campos ??= [];
  let sel = -1, cambios = !pl.id;
  const muestra = {filas: ['Español', 'Matemáticas', 'Inglés', 'Ciencias', 'Historia', 'Geografía', 'Formación Cívica y Ética', 'Artes', 'Educación Física'].map((m, i) => ({materia: m, n: {periodos: [85 + i % 3 * 5, 90, 78 + i], final: 86 + i % 4 * 3, F: i % 3}})), prom: 87, aprobado: true, valores: BOL_MUESTRA};
  const nuevo = (tipo, clave) => tipo === 'tabla' ? {tipo, x: 8, y: 30, w: 55, h: 35, n: 9, tam: 1.3, cols: ['materia', 'p1', 'p2', 'p3', 'final'], pesos: {materia: 3}, materias: []}
    : {tipo, clave, x: 10, y: 6 + (pl.campos.length * 5) % 70, w: tipo === 'marca' ? 4 : clave === 'nombre_completo' ? 45 : 22, tam: 1.5, alin: tipo === 'marca' ? 'center' : 'left', texto: ''};
  const hoja = () => ed.querySelector('.bol-pag');
  const pintaHoja = () => { ed.querySelector('.bol-lienzo').innerHTML = bolPagina(pl, muestra, pl.opciones, true); hoja().querySelectorAll('.bol-campo').forEach(el => el.classList.toggle('sel', +el.dataset.i === sel)); };
  const nomCampo = c => c.tipo === 'tabla' ? 'Tabla de calificaciones' : c.tipo === 'texto' ? 'Texto fijo' : c.tipo === 'marca' ? BOL_MARCAS[c.clave] : BOL_DATOS[c.clave];
  const pintaPanel = () => {
    const c = pl.campos[sel];
    ed.querySelector('.bol-panel').innerHTML = `
      <div class="fila"><b style="font-size:16px">Plantilla</b><div style="display:flex;gap:6px"><button class="btn mini" id="eg">Guardar</button><button class="btn sec mini" id="ec">Cerrar</button></div></div>
      <label>Nombre<input id="enom" value="${esc(pl.nombre || '')}"></label>
      <label>Nivel<select id="eniv"><option value="">Todos</option>${Object.entries(NIVELES).map(([k, t]) => `<option value="${k}" ${pl.nivel === k ? 'selected' : ''}>${t}</option>`).join('')}</select></label>
      <label>Calificaciones<select id="eesc"><option value="10" ${pl.opciones.escala !== '100' ? 'selected' : ''}>De 5 a 10, con un decimal (SEP)</option><option value="10e" ${pl.opciones.enteros ? 'selected' : ''}>De 5 a 10, enteros</option><option value="100" ${pl.opciones.escala === '100' ? 'selected' : ''}>De 0 a 100</option></select></label>
      <label>Los nombres están escritos<select id="eord"><option value="nombre">Nombre y después apellidos</option><option value="apellido" ${pl.opciones.orden === 'apellido' ? 'selected' : ''}>Apellidos y después nombre</option></select></label>
      <div class="sep"></div>
      <label>Agregar a la hoja<select id="eadd"><option value="">Elige un dato…</option><optgroup label="Alumno y escuela">${Object.entries(BOL_DATOS).map(([k, t]) => `<option value="dato:${k}">${t}</option>`).join('')}</optgroup>
        <optgroup label="Calificaciones"><option value="tabla:">Tabla de calificaciones (materias y periodos)</option>${Object.entries(BOL_MARCAS).map(([k, t]) => `<option value="marca:${k}">${t}</option>`).join('')}</optgroup><optgroup label="Otro"><option value="texto:">Texto fijo</option></optgroup></select></label>
      ${c ? `<div class="sep"></div><div class="fila"><b>${esc(nomCampo(c))}</b><button class="btn sec mini" id="edel">Quitar</button></div>
        ${c.tipo === 'texto' ? `<label>Texto<input id="etx" value="${esc(c.texto || '')}"></label>` : ''}
        <label>Tamaño de letra<input type="range" id="etam" min="0.6" max="4" step="0.1" value="${c.tam}"></label>
        ${c.tipo !== 'tabla' ? `<label>Ancho<input type="range" id="ew" min="2" max="90" step="1" value="${c.w}"></label><label>Alineación<select id="eal">${[['left', 'Izquierda'], ['center', 'Centro'], ['right', 'Derecha']].map(([k, t]) => `<option value="${k}" ${c.alin === k ? 'selected' : ''}>${t}</option>`).join('')}</select></label>` : `
        <label>Renglones<input type="number" id="en" min="1" max="30" value="${c.n || 8}"></label>
        <div><small style="color:var(--gris);font-weight:600">Columnas, de izquierda a derecha (el número es su ancho)</small>${Object.entries(BOL_COLS).map(([k, t]) => `<div class="fila" style="gap:6px"><label style="flex-direction:row;align-items:center;gap:6px;font-weight:400"><input type="checkbox" data-col="${k}" ${(c.cols || []).includes(k) ? 'checked' : ''} style="width:auto">${t}</label><input type="number" data-peso="${k}" min="0.5" max="8" step="0.5" value="${c.pesos?.[k] || (k === 'materia' ? 3 : 1)}" style="width:64px"></div>`).join('')}</div>
        <label>Materias impresas en la hoja, una por renglón (si tu boleta ya las trae; si no, déjalo vacío)<textarea id="emat" rows="5">${esc((c.materias || []).join('\n'))}</textarea></label>`}` : '<p style="font-size:13px;color:var(--gris);margin:0">Toca un dato en la hoja para moverlo o cambiar su tamaño.</p>'}
      ${pl.id ? '<div class="sep"></div><button class="btn sec mini" id="eborrar" style="color:var(--mal)">Borrar esta plantilla</button>' : ''}`;
    const P = q => ed.querySelector(q), cambia = (fn, panel) => e => { fn(e); cambios = true; pintaHoja(); if (panel) pintaPanel(); };
    P('#enom').oninput = e => { pl.nombre = e.target.value; cambios = true; };
    P('#eniv').onchange = e => { pl.nivel = e.target.value || null; cambios = true; };
    P('#eesc').onchange = cambia(e => { const v = e.target.value; pl.opciones.escala = v === '100' ? '100' : '10'; pl.opciones.enteros = v === '10e'; });
    P('#eord').onchange = e => { pl.opciones.orden = e.target.value; cambios = true; };
    P('#eadd').onchange = cambia(e => { const [t, k] = e.target.value.split(':'); if (!t) return; pl.campos.push(nuevo(t, k)); sel = pl.campos.length - 1; }, true);
    if (c) {
      P('#edel').onclick = cambia(() => { pl.campos.splice(sel, 1); sel = -1; }, true);
      P('#etam').oninput = cambia(e => c.tam = +e.target.value);
      P('#ew')?.addEventListener('input', cambia(e => c.w = +e.target.value));
      P('#eal')?.addEventListener('change', cambia(e => c.alin = e.target.value));
      P('#etx')?.addEventListener('input', cambia(e => c.texto = e.target.value));
      P('#en')?.addEventListener('input', cambia(e => c.n = Math.max(1, Math.min(30, +e.target.value || 1))));
      ed.querySelectorAll('[data-col]').forEach(x => x.onchange = cambia(() => { c.cols = Object.keys(BOL_COLS).filter(k => ed.querySelector(`[data-col="${k}"]`).checked); }));
      ed.querySelectorAll('[data-peso]').forEach(x => x.oninput = cambia(() => { c.pesos = {...c.pesos, [x.dataset.peso]: +x.value}; }));
      P('#emat')?.addEventListener('input', cambia(e => c.materias = e.target.value.split('\n').map(s => s.trim())));
    }
    P('#eg').onclick = async e => { e.target.disabled = true;
      const fila = {nombre: (pl.nombre || 'Boleta').trim(), nivel: pl.nivel || null, fondo: pl.fondo, ancho: pl.ancho, alto: pl.alto, campos: pl.campos, opciones: pl.opciones, actualizada_en: new Date().toISOString()};
      try { if (pl.id) await db().actualizar('plantillas_boleta', fila, {id: pl.id}); else { const [r] = await db().insertar('plantillas_boleta', [{...fila, creada_por: C.yo.id}]); pl.id = r.id; }
        cambios = false; e.target.textContent = 'Guardada'; setTimeout(() => { if (e.target.isConnected) { e.target.textContent = 'Guardar'; e.target.disabled = false; } }, 1200); pintaPanel(); }
      catch (x) { alert('No se pudo guardar: ' + x.message); e.target.disabled = false; } };
    P('#ec').onclick = () => { if (cambios && !confirm('Hay cambios sin guardar. ¿Cerrar de todos modos?')) return; ed.remove(); alCerrar?.(); };
    P('#eborrar')?.addEventListener('click', async () => { if (!confirm('¿Borrar la plantilla «' + pl.nombre + '»?')) return; try { await db().borrar('plantillas_boleta', {id: pl.id}); ed.remove(); alCerrar?.(); } catch (x) { alert('No se pudo borrar: ' + x.message); } });
  };
  ed.innerHTML = `<div class="bol-lienzo"></div><div class="bol-panel"></div>`;
  pintaHoja(); pintaPanel();
  // Mover y estirar con el dedo o el ratón
  let arr = null;
  ed.querySelector('.bol-lienzo').addEventListener('pointerdown', e => {
    const el = e.target.closest('.bol-campo'); if (!el) { if (sel !== -1) { sel = -1; pintaHoja(); pintaPanel(); } return; }
    e.preventDefault(); const i = +el.dataset.i, c = pl.campos[i], r = hoja().getBoundingClientRect();
    if (sel !== i) { sel = i; pintaPanel(); hoja().querySelectorAll('.bol-campo').forEach(x => x.classList.toggle('sel', +x.dataset.i === sel)); }
    arr = {c, el: hoja().querySelector(`.bol-campo[data-i="${i}"]`), r, x0: e.clientX, y0: e.clientY, c0: {...c}, estira: e.target.classList.contains('asa')};
    ed.querySelector('.bol-lienzo').setPointerCapture(e.pointerId);
  });
  ed.querySelector('.bol-lienzo').addEventListener('pointermove', e => { if (!arr) return;
    const dx = (e.clientX - arr.x0) / arr.r.width * 100, dy = (e.clientY - arr.y0) / arr.r.height * 100, c = arr.c, r2 = v => Math.round(v * 10) / 10;
    if (arr.estira) { c.w = r2(Math.max(5, arr.c0.w + dx)); c.h = r2(Math.max(3, arr.c0.h + dy)); arr.el.style.width = c.w + '%'; arr.el.style.height = c.h + '%'; }
    else { c.x = r2(Math.min(99, Math.max(0, arr.c0.x + dx))); c.y = r2(Math.min(99, Math.max(0, arr.c0.y + dy))); arr.el.style.left = c.x + '%'; arr.el.style.top = c.y + '%'; }
    cambios = true; });
  const suelta = () => { arr = null; };
  ed.querySelector('.bol-lienzo').addEventListener('pointerup', suelta);
  ed.querySelector('.bol-lienzo').addEventListener('pointercancel', suelta);
  // Flechas del teclado: ajuste fino
  ed.tabIndex = -1; ed.focus();
  ed.addEventListener('keydown', e => { const c = pl.campos[sel]; if (!c || /INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName)) return;
    const k = {ArrowLeft: [-0.2, 0], ArrowRight: [0.2, 0], ArrowUp: [0, -0.2], ArrowDown: [0, 0.2]}[e.key]; if (!k) return;
    e.preventDefault(); c.x = Math.round((c.x + k[0]) * 10) / 10; c.y = Math.round((c.y + k[1]) * 10) / 10; cambios = true; pintaHoja(); });
}
