// =====================================================================
// miescuela.com · Generador de códigos QR (sin librerías externas)
// Modo byte, corrección de errores nivel M, versiones 1 a 10, elige la mejor máscara.
// Uso: QR.svg('https://...', {px: 4}) → texto <svg>
// =====================================================================
(function () {
'use strict';
// Tablas para nivel M (versiones 1–10): [palabras de corrección por bloque, bloques grupo 1, datos por bloque g1, bloques g2, datos por bloque g2]
const M = [null, [10,1,16,0,0], [16,1,28,0,0], [26,1,44,0,0], [18,2,32,0,0], [24,2,43,0,0], [16,4,27,0,0], [18,4,31,0,0], [22,2,38,2,39], [22,3,36,2,37], [26,4,43,1,44]];
const ALIN = [null, [], [6,18], [6,22], [6,26], [6,30], [6,34], [6,22,38], [6,24,42], [6,26,46], [6,28,50]];
// Aritmética de Galois GF(256) para Reed-Solomon
const EXP = new Array(512), LOG = new Array(256);
for (let i = 0, x = 1; i < 255; i++) { EXP[i] = x; LOG[x] = i; x <<= 1; if (x & 256) x ^= 0x11d; }
for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
const mul = (a, b) => a && b ? EXP[LOG[a] + LOG[b]] : 0;
function generador(n) { let g = [1]; for (let i = 0; i < n; i++) { const h = new Array(g.length + 1).fill(0); for (let j = 0; j < g.length; j++) { h[j] ^= g[j]; h[j + 1] ^= mul(g[j], EXP[i]); } g = h; } return g; }
function rs(datos, n) { const g = generador(n), r = datos.concat(new Array(n).fill(0));
  for (let i = 0; i < datos.length; i++) { const c = r[i]; if (c) for (let j = 0; j < g.length; j++) r[i + j] ^= mul(g[j], c); }
  return r.slice(datos.length); }

function codificar(texto) {
  const bytes = Array.from(new TextEncoder().encode(texto));
  let v = 1; for (; v <= 10; v++) { const t = M[v], cap = t[1] * t[2] + t[3] * t[4]; if (4 + (v < 10 ? 8 : 16) + bytes.length * 8 <= cap * 8) break; }
  if (v > 10) throw new Error('Texto demasiado largo para el código QR');
  const [ecn, b1, d1, b2, d2] = M[v], cap = b1 * d1 + b2 * d2;
  // Flujo de bits: modo byte (0100), longitud, datos, terminador y relleno
  const bits = []; const pon = (val, n) => { for (let i = n - 1; i >= 0; i--) bits.push((val >>> i) & 1); };
  pon(4, 4); pon(bytes.length, v < 10 ? 8 : 16); bytes.forEach(b => pon(b, 8));
  pon(0, Math.min(4, cap * 8 - bits.length)); while (bits.length % 8) bits.push(0);
  const datos = []; for (let i = 0; i < bits.length; i += 8) datos.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  for (let k = 0; datos.length < cap; k++) datos.push(k % 2 ? 0x11 : 0xec);
  // Bloques con su corrección, intercalados
  const bloques = []; let p = 0;
  for (let i = 0; i < b1 + b2; i++) { const n = i < b1 ? d1 : d2; const d = datos.slice(p, p + n); p += n; bloques.push({d, e: rs(d, ecn)}); }
  const final = [];
  for (let i = 0; i < Math.max(d1, d2); i++) bloques.forEach(b => { if (i < b.d.length) final.push(b.d[i]); });
  for (let i = 0; i < ecn; i++) bloques.forEach(b => final.push(b.e[i]));
  // Matriz
  const n = 17 + 4 * v, m = Array.from({length: n}, () => new Array(n).fill(null)), fija = Array.from({length: n}, () => new Array(n).fill(false));
  const set = (r, c, val) => { m[r][c] = val; fija[r][c] = true; };
  const buscador = (r, c) => { for (let i = -1; i <= 7; i++) for (let j = -1; j <= 7; j++) { const y = r + i, x = c + j; if (y < 0 || x < 0 || y >= n || x >= n) continue;
    set(y, x, (i >= 0 && i <= 6 && (j === 0 || j === 6)) || (j >= 0 && j <= 6 && (i === 0 || i === 6)) || (i >= 2 && i <= 4 && j >= 2 && j <= 4)); } };
  buscador(0, 0); buscador(0, n - 7); buscador(n - 7, 0);
  for (let i = 8; i < n - 8; i++) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0); }
  const al = ALIN[v]; for (const r of al) for (const c of al) { if ((r === 6 && c === 6) || (r === 6 && c === al.at(-1)) || (r === al.at(-1) && c === 6)) continue;
    for (let i = -2; i <= 2; i++) for (let j = -2; j <= 2; j++) set(r + i, c + j, Math.max(Math.abs(i), Math.abs(j)) !== 1); }
  set(n - 8, 8, true);   // módulo oscuro
  for (let i = 0; i < 9; i++) { if (!fija[8][i]) set(8, i, false); if (!fija[i][8]) set(i, 8, false); }   // reservar formato
  for (let i = 0; i < 8; i++) { set(8, n - 1 - i, false); set(n - 1 - i, 8, false); }
  if (v >= 7) { let rv = v; for (let i = 0; i < 12; i++) rv = (rv << 1) ^ ((rv >>> 11) * 0x1f25); const vb = (v << 12) | rv; for (let i = 0; i < 18; i++) { const b = ((vb >> i) & 1) === 1, a = Math.floor(i / 3), c = n - 11 + i % 3; set(a, c, b); set(c, a, b); } }
  // Colocar datos en zigzag
  const flujo = []; final.forEach(b => { for (let i = 7; i >= 0; i--) flujo.push((b >> i) & 1); });
  let k = 0;
  for (let c = n - 1; c >= 1; c -= 2) { if (c === 6) c = 5;
    for (let t = 0; t < n; t++) { const sube = ((n - 1 - c) >> 1) % 2 === 0; const r = sube ? n - 1 - t : t;
      for (let d = 0; d < 2; d++) { const x = c - d; if (!fija[r][x]) { m[r][x] = k < flujo.length ? flujo[k] === 1 : false; k++; } } } }
  // Máscaras: se elige la de menor penalización
  const MASK = [(r, c) => (r + c) % 2 === 0, r => r % 2 === 0, (r, c) => c % 3 === 0, (r, c) => (r + c) % 3 === 0, (r, c) => (Math.floor(r / 2) + Math.floor(c / 3)) % 2 === 0,
    (r, c) => (r * c) % 2 + (r * c) % 3 === 0, (r, c) => ((r * c) % 2 + (r * c) % 3) % 2 === 0, (r, c) => ((r + c) % 2 + (r * c) % 3) % 2 === 0];
  const conFormato = (q, mk) => { let rem = mk; for (let i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537);   // nivel M = 00
    const f = ((mk << 10) | rem) ^ 0x5412, b = i => ((f >>> i) & 1) === 1;
    for (let i = 0; i <= 5; i++) q[i][8] = b(i); q[7][8] = b(6); q[8][8] = b(7); q[8][7] = b(8); for (let i = 9; i < 15; i++) q[8][14 - i] = b(i);
    for (let i = 0; i < 8; i++) q[8][n - 1 - i] = b(i); for (let i = 8; i < 15; i++) q[n - 15 + i][8] = b(i); q[n - 8][8] = true; };
  const penal = q => { let p = 0;
    for (let r = 0; r < n; r++) for (const fila of [q[r], q.map(x => x[r])]) { let run = 1; for (let i = 1; i <= n; i++) { if (i < n && fila[i] === fila[i - 1]) run++; else { if (run >= 5) p += run - 2; run = 1; } }
      const s = fila.map(x => x ? 1 : 0).join(''); p += 40 * ((s.match(/(?=10111010000|00001011101)/g) || []).length); }
    for (let r = 0; r < n - 1; r++) for (let c = 0; c < n - 1; c++) { const x = q[r][c]; if (x === q[r][c + 1] && x === q[r + 1][c] && x === q[r + 1][c + 1]) p += 3; }
    const osc = q.flat().filter(Boolean).length; p += Math.floor(Math.abs(osc * 20 - n * n * 10) / (n * n)) * 10; return p; };
  let mejor = null;
  for (let mk = 0; mk < 8; mk++) { const q = m.map((fila, r) => fila.map((x, c) => fija[r][c] ? x : x !== MASK[mk](r, c))); conFormato(q, mk); const pe = penal(q); if (!mejor || pe < mejor.pe) mejor = {q, pe}; }
  return mejor.q;
}
function svg(texto, o = {}) {
  const q = codificar(texto), n = q.length, b = 4, px = o.px || 4, t = (n + b * 2) * px;
  let d = ''; q.forEach((fila, r) => fila.forEach((x, c) => { if (x) d += `M${(c + b) * px} ${(r + b) * px}h${px}v${px}h-${px}z`; }));
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${o.tam || t}" height="${o.tam || t}" viewBox="0 0 ${t} ${t}" shape-rendering="crispEdges" role="img" aria-label="Código QR"><rect width="${t}" height="${t}" fill="#fff"/><path d="${d}" fill="#000"/></svg>`;
}
window.QR = {codificar, svg};
})();
