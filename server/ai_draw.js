const fs = require('fs');
const path = require('path');
const os = require('os');
const { getWordImage } = require('./images');

const FAST_PLANNER_MODEL = 'gemini-3.1-flash-lite';
const CUSTOM_SVG_MODEL = 'gemini-3-flash-preview';
const FALLBACK_SVG_MODEL = 'gemini-2.5-flash';

let keyPool = []; // [{ key, cooldownUntil, dead, uses, fails }]
let roundRobinCursor = 0;
let poolLoaded = false;

// OpenMoji SVG önbelleği (hex -> rawSvgString | null)
const openMojiSvgCache = new Map();

function splitRawKeys(raw) {
  if (!raw) return [];
  return String(raw)
    .split(/[\s,;]+/)
    .map((s) => s.trim().replace(/^["']|["']$/g, ''))
    .filter((s) => s.length >= 12);
}

function parseKeysFromEnvFile(filePath) {
  const found = [];
  try {
    if (!fs.existsSync(filePath)) return found;
    const content = fs.readFileSync(filePath, 'utf8');
    for (const rawLine of content.split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#')) continue;
      const eq = line.indexOf('=');
      if (eq === -1) continue;
      const k = line.slice(0, eq).trim();
      const v = line.slice(eq + 1).trim();
      if (
        k === 'GEMINI_API_KEYS' ||
        k === 'GEMINI_API_KEY' ||
        k === 'GOOGLE_API_KEYS' ||
        k === 'GOOGLE_API_KEY'
      ) {
        found.push(...splitRawKeys(v));
      }
    }
  } catch (_) {}
  return found;
}

function ensurePoolLoaded() {
  if (poolLoaded && keyPool.length > 0) return;
  poolLoaded = true;

  const allKeys = [
    ...splitRawKeys(process.env.GEMINI_API_KEYS),
    ...splitRawKeys(process.env.GEMINI_API_KEY),
    ...splitRawKeys(process.env.GOOGLE_API_KEYS),
    ...splitRawKeys(process.env.GOOGLE_API_KEY),
  ];

  const envFiles = [
    path.join(__dirname, '.env'),
    path.join(__dirname, '..', '.env'),
    path.join(os.homedir(), '.env'),
  ];
  for (const fp of envFiles) {
    allKeys.push(...parseKeysFromEnvFile(fp));
  }

  const existingSet = new Set(keyPool.map((item) => item.key));
  for (const k of allKeys) {
    if (!existingSet.has(k)) {
      existingSet.add(k);
      keyPool.push({ key: k, cooldownUntil: 0, dead: false, uses: 0, fails: 0 });
    }
  }
}

function addAndPersistKeys(rawInput) {
  ensurePoolLoaded();
  const incoming = splitRawKeys(rawInput);
  if (incoming.length === 0) return;

  const existingSet = new Set(keyPool.map((item) => item.key));
  let added = false;
  for (const k of incoming) {
    if (!existingSet.has(k)) {
      existingSet.add(k);
      keyPool.push({ key: k, cooldownUntil: 0, dead: false, uses: 0, fails: 0 });
      added = true;
    }
  }

  if (added) {
    try {
      const envPath = path.join(__dirname, '.env');
      const joined = keyPool.map((x) => x.key).join(',');
      fs.writeFileSync(envPath, `GEMINI_API_KEYS=${joined}\n`, 'utf8');
    } catch (_) {}
  }
}

function hasConfiguredApiKey() {
  ensurePoolLoaded();
  return keyPool.some((k) => !k.dead);
}

function getPoolStatus() {
  ensurePoolLoaded();
  const now = Date.now();
  return {
    total: keyPool.length,
    healthy: keyPool.filter((k) => !k.dead && k.cooldownUntil <= now).length,
    coolingDown: keyPool.filter((k) => !k.dead && k.cooldownUntil > now).length,
    dead: keyPool.filter((k) => k.dead).length,
  };
}

function pickNextKeyEntry(triedSet) {
  ensurePoolLoaded();
  const now = Date.now();
  const n = keyPool.length;
  if (n === 0) return null;

  for (let offset = 0; offset < n; offset++) {
    const idx = (roundRobinCursor + offset) % n;
    const entry = keyPool[idx];
    if (!entry.dead && entry.cooldownUntil <= now && !triedSet.has(entry.key)) {
      roundRobinCursor = (idx + 1) % n;
      return entry;
    }
  }

  const coolingCandidates = keyPool
    .filter((e) => !e.dead && !triedSet.has(e.key))
    .sort((a, b) => a.cooldownUntil - b.cooldownUntil);
  return coolingCandidates.length > 0 ? coolingCandidates[0] : null;
}

// --- TAM STANDART UYUMLU SVG PATH TARAYICI VE DÖNÜŞTÜRÜCÜ (A/a YAY BAYRAKLARI DAHİL!) ---

function transformSvgPathD(d, scaleX, scaleY, offsetX, offsetY) {
  const s = String(d || '');
  const len = s.length;
  let pos = 0;
  let cmd = '';
  let curX = 0,
    curY = 0;
  let subStartX = 0,
    subStartY = 0;
  let isFirstMove = true;
  const out = [];

  function skipWsAndComma() {
    while (pos < len) {
      const c = s.charCodeAt(pos);
      if (c === 32 || c === 9 || c === 10 || c === 13 || c === 44) pos++;
      else break;
    }
  }

  function isCmdChar(c) {
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
  }

  function readNumber() {
    skipWsAndComma();
    if (pos >= len) return 0;
    const sub = s.slice(pos);
    const m = sub.match(/^[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/);
    if (!m) {
      pos++;
      return 0;
    }
    pos += m[0].length;
    return Number(m[0]);
  }

  function readArcFlag() {
    skipWsAndComma();
    if (pos >= len) return 0;
    const ch = s[pos];
    if (ch === '0' || ch === '1') {
      pos += 1;
      return ch === '1' ? 1 : 0;
    }
    return readNumber() ? 1 : 0;
  }

  const tx = (x) => +(x * scaleX + offsetX).toFixed(2);
  const ty = (y) => +(y * scaleY + offsetY).toFixed(2);
  const sx = (x) => +Math.abs(x * scaleX).toFixed(2);
  const sy = (y) => +Math.abs(y * scaleY).toFixed(2);

  // Tüm göreli ve örtük SVG komutlarını %100 kesin mutlak (M, L, C, S, Q, T, A, Z) koordinatlara çevirir!
  while (pos < len) {
    skipWsAndComma();
    if (pos >= len) break;

    const code = s.charCodeAt(pos);
    if (isCmdChar(code) && s[pos] !== 'e' && s[pos] !== 'E') {
      cmd = s[pos++];
      if (cmd === 'Z' || cmd === 'z') {
        out.push('Z');
        curX = subStartX;
        curY = subStartY;
        cmd = '';
        continue;
      }
    } else if (!cmd) {
      pos++;
      continue;
    }

    switch (cmd) {
      case 'M': {
        curX = readNumber();
        curY = readNumber();
        subStartX = curX;
        subStartY = curY;
        isFirstMove = false;
        out.push('M', tx(curX), ty(curY));
        cmd = 'L';
        break;
      }
      case 'm': {
        const nx = readNumber();
        const ny = readNumber();
        if (isFirstMove) {
          curX = nx;
          curY = ny;
          isFirstMove = false;
        } else {
          curX += nx;
          curY += ny;
        }
        subStartX = curX;
        subStartY = curY;
        out.push('M', tx(curX), ty(curY));
        cmd = 'l';
        break;
      }
      case 'L': {
        curX = readNumber();
        curY = readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'l': {
        curX += readNumber();
        curY += readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'H': {
        curX = readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'h': {
        curX += readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'V': {
        curY = readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'v': {
        curY += readNumber();
        out.push('L', tx(curX), ty(curY));
        break;
      }
      case 'C': {
        const x1 = readNumber(),
          y1 = readNumber();
        const x2 = readNumber(),
          y2 = readNumber();
        curX = readNumber();
        curY = readNumber();
        out.push('C', tx(x1), ty(y1), tx(x2), ty(y2), tx(curX), ty(curY));
        break;
      }
      case 'c': {
        const x1 = curX + readNumber(),
          y1 = curY + readNumber();
        const x2 = curX + readNumber(),
          y2 = curY + readNumber();
        curX += readNumber();
        curY += readNumber();
        out.push('C', tx(x1), ty(y1), tx(x2), ty(y2), tx(curX), ty(curY));
        break;
      }
      case 'S': {
        const x2 = readNumber(),
          y2 = readNumber();
        curX = readNumber();
        curY = readNumber();
        out.push('S', tx(x2), ty(y2), tx(curX), ty(curY));
        break;
      }
      case 's': {
        const x2 = curX + readNumber(),
          y2 = curY + readNumber();
        curX += readNumber();
        curY += readNumber();
        out.push('S', tx(x2), ty(y2), tx(curX), ty(curY));
        break;
      }
      case 'Q': {
        const x1 = readNumber(),
          y1 = readNumber();
        curX = readNumber();
        curY = readNumber();
        out.push('Q', tx(x1), ty(y1), tx(curX), ty(curY));
        break;
      }
      case 'q': {
        const x1 = curX + readNumber(),
          y1 = curY + readNumber();
        curX += readNumber();
        curY += readNumber();
        out.push('Q', tx(x1), ty(y1), tx(curX), ty(curY));
        break;
      }
      case 'T': {
        curX = readNumber();
        curY = readNumber();
        out.push('T', tx(curX), ty(curY));
        break;
      }
      case 't': {
        curX += readNumber();
        curY += readNumber();
        out.push('T', tx(curX), ty(curY));
        break;
      }
      case 'A': {
        const rx = sx(readNumber());
        const ry = sy(readNumber());
        const rot = +readNumber().toFixed(2);
        const laf = readArcFlag();
        const sf = readArcFlag();
        curX = readNumber();
        curY = readNumber();
        out.push('A', rx, ry, rot, laf, sf, tx(curX), ty(curY));
        break;
      }
      case 'a': {
        const rx = sx(readNumber());
        const ry = sy(readNumber());
        const rot = +readNumber().toFixed(2);
        const laf = readArcFlag();
        const sf = readArcFlag();
        curX += readNumber();
        curY += readNumber();
        out.push('A', rx, ry, rot, laf, sf, tx(curX), ty(curY));
        break;
      }
      default:
        pos++;
        break;
    }
  }

  return out.join(' ');
}

const NAMED_COLORS = {
  black: '#172340',
  '#000': '#172340',
  '#000000': '#172340',
  white: '#FFFFFF',
  red: '#E5484D',
  orange: '#FF9A3C',
  yellow: '#FFCF33',
  green: '#3DBE7A',
  blue: '#2F6FEB',
  purple: '#9B6BFF',
  pink: '#FF8A7A',
  brown: '#8A5A3C',
  gray: '#6B7280',
  grey: '#6B7280',
};

function cleanColor(val, fallback = 'none') {
  if (!val) return fallback;
  const s = String(val).trim();
  if (!s || s === 'none' || s === 'transparent' || s.startsWith('url(')) return 'none';
  const lower = s.toLowerCase();
  if (NAMED_COLORS[lower]) return NAMED_COLORS[lower];
  if (s.startsWith('#')) return s;
  const rgbMatch = lower.match(/rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/);
  if (rgbMatch) {
    const hex = [rgbMatch[1], rgbMatch[2], rgbMatch[3]]
      .map((n) => Math.min(255, parseInt(n, 10)).toString(16).padLeft(2, '0'))
      .join('');
    return `#${hex}`;
  }
  return fallback;
}

function parseAttrs(attrStr) {
  const attrs = {};
  const reg = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/g;
  let m;
  while ((m = reg.exec(attrStr)) !== null) {
    attrs[m[1]] = m[2] !== undefined ? m[2] : m[3];
  }
  if (attrs.style) {
    for (const part of attrs.style.split(';')) {
      const idx = part.indexOf(':');
      if (idx !== -1) {
        const sk = part.slice(0, idx).trim();
        const sv = part.slice(idx + 1).trim();
        if (sk && sv && attrs[sk] === undefined) attrs[sk] = sv;
      }
    }
  }
  return attrs;
}

function pointsToPathD(pointsStr, close) {
  const nums = (String(pointsStr || '').match(/[-+]?(?:\d+\.?\d*|\.\d+)/g) || []).map(Number);
  if (nums.length < 4) return '';
  let d = `M ${nums[0]} ${nums[1]}`;
  for (let i = 2; i + 1 < nums.length; i += 2) {
    d += ` L ${nums[i]} ${nums[i + 1]}`;
  }
  if (close) d += ' Z';
  return d;
}

/**
 * Verilen SVG metnini hedef kutu (boxCx, boxCy, boxSize) içine orantılı yerleştirerek
 * Karalama vektör katmanlarına çevirir.
 */
function parseSvgIntoBox(svgText, { boxCx = 500, boxCy = 438, boxW = 820, boxH = 740 } = {}) {
  const start = svgText.indexOf('<svg');
  const end = svgText.lastIndexOf('</svg>');
  if (start === -1 || end === -1) return [];

  // <g id="grid"> veya görünmez katmanları çıkar
  let rawSvg = svgText
    .slice(start, end + 6)
    .replace(/<g[^>]*id=["'](?:grid|hair|skin-shadow)["'][^>]*>[\s\S]*?<\/g>/gi, '');

  let vx = 0,
    vy = 0,
    vw = 1000,
    vh = 875;
  const vbMatch = rawSvg.match(/viewBox\s*=\s*["']([^"']+)["']/i);
  if (vbMatch) {
    const parts = vbMatch[1].trim().split(/[\s,]+/).map(Number);
    if (parts.length === 4 && parts[2] > 0 && parts[3] > 0) {
      [vx, vy, vw, vh] = parts;
    }
  }

  const scale = Math.min(boxW / vw, boxH / vh);
  const offsetX = boxCx - (vw * scale) * 0.5 - vx * scale;
  const offsetY = boxCy - (vh * scale) * 0.5 - vy * scale;
  const mapX = (x) => +(x * scale + offsetX).toFixed(2);
  const mapY = (y) => +(y * scale + offsetY).toFixed(2);

  const layers = [];
  const tagReg = /<(path|circle|ellipse|rect|line|polygon|polyline)\b([^>]*?)\/?>/gi;
  let match;

  while ((match = tagReg.exec(rawSvg)) !== null) {
    const tag = match[1].toLowerCase();
    const a = parseAttrs(match[2]);
    if (a.display === 'none' || a.visibility === 'hidden') continue;

    // Tam tuvali kaplayan gökyüzü/arka plan kutularını atla
    if (tag === 'rect') {
      const rw = Number(a.width || 0);
      const rh = Number(a.height || 0);
      if (rw >= vw * 0.88 && rh >= vh * 0.45) continue;
    }

    const fill = cleanColor(a.fill, tag === 'line' || tag === 'polyline' ? 'none' : '#172340');
    const stroke = cleanColor(a.stroke, 'none');
    const rawSw = Number(a['stroke-width'] || 0);
    const strokeWidth = stroke === 'none' ? 0 : Math.max(2.5, (rawSw || 2) * scale * 0.85);
    const opacity = Math.min(1, Math.max(0.08, Number(a.opacity || a['fill-opacity'] || 1)));

    if (tag === 'circle') {
      const r = Number(a.r || 0) * scale;
      if (r <= 0.4) continue;
      layers.push({
        kind: 'ellipse',
        cx: mapX(Number(a.cx || 0)),
        cy: mapY(Number(a.cy || 0)),
        rx: +r.toFixed(2),
        ry: +r.toFixed(2),
        fill,
        stroke,
        strokeWidth,
        opacity,
      });
    } else if (tag === 'ellipse') {
      const rx = Number(a.rx || 0) * scale;
      const ry = Number(a.ry || 0) * scale;
      if (rx <= 0.4 || ry <= 0.4) continue;
      layers.push({
        kind: 'ellipse',
        cx: mapX(Number(a.cx || 0)),
        cy: mapY(Number(a.cy || 0)),
        rx: +rx.toFixed(2),
        ry: +ry.toFixed(2),
        fill,
        stroke,
        strokeWidth,
        opacity,
      });
    } else if (tag === 'rect') {
      const rw = Number(a.width || 0) * scale;
      const rh = Number(a.height || 0) * scale;
      if (rw <= 0.8 || rh <= 0.8) continue;
      layers.push({
        kind: 'rect',
        x: mapX(Number(a.x || 0)),
        y: mapY(Number(a.y || 0)),
        w: +rw.toFixed(2),
        h: +rh.toFixed(2),
        r: +(Number(a.rx || a.ry || 0) * scale).toFixed(2),
        fill,
        stroke,
        strokeWidth,
        opacity,
      });
    } else if (tag === 'line') {
      layers.push({
        kind: 'line',
        x1: mapX(Number(a.x1 || 0)),
        y1: mapY(Number(a.y1 || 0)),
        x2: mapX(Number(a.x2 || 0)),
        y2: mapY(Number(a.y2 || 0)),
        fill: 'none',
        stroke: stroke === 'none' ? '#172340' : stroke,
        strokeWidth: Math.max(3, strokeWidth),
        opacity,
      });
    } else if (tag === 'polygon' || tag === 'polyline') {
      const rawD = pointsToPathD(a.points, tag === 'polygon');
      if (!rawD) continue;
      layers.push({
        kind: 'path',
        d: transformSvgPathD(rawD, scale, scale, offsetX, offsetY),
        fill,
        stroke,
        strokeWidth,
        opacity,
      });
    } else if (tag === 'path' && a.d) {
      layers.push({
        kind: 'path',
        d: transformSvgPathD(a.d, scale, scale, offsetX, offsetY),
        fill,
        stroke,
        strokeWidth,
        opacity,
      });
    }
  }

  return layers;
}

// --- OPENMOJI EL ÇİZİMİ VEKTÖR KÜTÜPHANESİ İNDİRİCİ ---

function emojiCharToHexCandidates(emojiStr) {
  const cps = [];
  for (const ch of Array.from(String(emojiStr || '').trim())) {
    const cp = ch.codePointAt(0);
    if (cp) cps.push(cp.toString(16).toUpperCase());
  }
  if (cps.length === 0) return [];
  const full = cps.join('-');
  const noFe0f = cps.filter((h) => h !== 'FE0F').join('-');
  const firstOnly = cps[0];
  return [...new Set([full, noFe0f, firstOnly].filter(Boolean))];
}

async function fetchOpenMojiSvg(emojiOrHex) {
  const candidates = /^[0-9A-Fa-f-]+$/.test(String(emojiOrHex || '').trim())
    ? [
        String(emojiOrHex).trim().toUpperCase(),
        String(emojiOrHex).trim().toUpperCase().replace(/-FE0F/g, ''),
      ]
    : emojiCharToHexCandidates(emojiOrHex);

  for (const hex of candidates) {
    if (!hex) continue;
    if (openMojiSvgCache.has(hex)) {
      const cached = openMojiSvgCache.get(hex);
      if (cached) return cached;
      continue;
    }

    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 3200);
    try {
      const url = `https://cdn.jsdelivr.net/npm/openmoji@15.0.0/color/svg/${hex}.svg`;
      const res = await fetch(url, { signal: ctrl.signal });
      if (res.ok) {
        const text = await res.text();
        if (text.includes('<svg')) {
          openMojiSvgCache.set(hex, text);
          return text;
        }
      }
      openMojiSvgCache.set(hex, null);
    } catch (_) {
    } finally {
      clearTimeout(t);
    }
  }
  return null;
}

// --- 1. KATMAN: 1.5 SANİYELİK HIZLI GEMINI SAHNE PLANLAYICI (OPENMOJI KOMPOZİTÖRÜ) ---

const SCENE_PLANNER_PROMPT = `You are a lightning-fast visual scene composer for a Gartic/Pictionary drawing game on a 1000x875 canvas.
Given a Turkish prompt, check if it can be accurately represented by 1 to 4 standard Unicode emojis placed on the canvas (single object OR composite scene, e.g. "şapkalı kedi" = cat face + top hat on top; "denizde yelkenli" = ocean wave + sailboat + sun; "kanguru" = 🦘; "roket" = 🚀).

Return ONLY valid JSON:
{
  "canComposeWithEmoji": true,
  "items": [
    { "emoji": "🦘", "cx": 500, "cy": 440, "size": 680 }
  ]
}

RULES:
- Set "canComposeWithEmoji": true whenever 1-4 standard Unicode emojis clearly depict the prompt!
- For a single main subject, place 1 item at cx: 500, cy: 440, size: 680.
- For composite prompts (e.g. "kral tacı takan kedi", "güneşli kumsalda palmiye"), order items back-to-front with accurate (cx, cy, size) so hats sit on heads, boats sit on waves, etc.!
- Set "canComposeWithEmoji": false ONLY for culturally specific or abstract things that have NO matching emoji (e.g. "lahmacun", "semaver", "peri bacası").`;

async function planFastEmojiScene(cleanPrompt, triedKeys) {
  for (let attempt = 0; attempt < 2; attempt++) {
    const entry = pickNextKeyEntry(triedKeys);
    if (!entry) break;
    triedKeys.add(entry.key);

    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 4200);
    try {
      entry.uses += 1;
      const url = `https://generativelanguage.googleapis.com/v1beta/models/${FAST_PLANNER_MODEL}:generateContent?key=${encodeURIComponent(
        entry.key
      )}`;
      const res = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: SCENE_PLANNER_PROMPT }] },
          contents: [{ role: 'user', parts: [{ text: cleanPrompt }] }],
          generationConfig: {
            temperature: 0.2,
            responseMimeType: 'application/json',
          },
        }),
        signal: ctrl.signal,
      });
      const data = await res.json().catch(() => null);
      if (!res.ok) {
        if (res.status === 429 || res.status === 503) entry.cooldownUntil = Date.now() + 30000;
        continue;
      }
      const parts = data?.candidates?.[0]?.content?.parts || [];
      const txt = (parts.find((p) => p.text && !p.thought) || parts[0])?.text || '';
      const parsed = JSON.parse(txt);
      if (parsed && parsed.canComposeWithEmoji && Array.isArray(parsed.items) && parsed.items.length > 0) {
        const composedLayers = [];
        const svgResults = await Promise.all(
          parsed.items.slice(0, 5).map(async (it) => {
            const svg = await fetchOpenMojiSvg(it.emoji);
            return { svg, it };
          })
        );

        for (const { svg, it } of svgResults) {
          if (!svg) continue;
          const sz = Math.min(820, Math.max(120, Number(it.size) || 640));
          const cx = Math.min(900, Math.max(100, Number(it.cx) || 500));
          const cy = Math.min(790, Math.max(90, Number(it.cy) || 440));
          composedLayers.push(
            ...parseSvgIntoBox(svg, { boxCx: cx, boxCy: cy, boxW: sz, boxH: sz })
          );
        }

        if (composedLayers.length >= 3) {
          return composedLayers.slice(0, 120);
        }
      }
      break;
    } catch (_) {
    } finally {
      clearTimeout(timer);
    }
  }
  return null;
}

// --- 2. KATMAN (YEDEK): EMOJİSİ OLMAYAN ÖZEL KÜLTÜREL KONULAR İÇİN REFERANS FOTOĞRAFLI SVG ---

const CUSTOM_SVG_SYSTEM_PROMPT = `You are a 2D cartoon SVG illustrator for a Pictionary game.
Output ONLY a clean <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 875">...</svg> of the Turkish subject.
1. NO background sky or grass rectangles! Leave background empty.
2. Draw iconic, unmistakable shapes with <path> (M, L, C, Q, Z only), <circle>, <ellipse>, <rect>, <polygon>, <line>.
3. Vibrant cartoon fill colors + bold dark ink outlines (stroke="#172340" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"), centered at (500, 440). NO <text>.`;

async function generateCustomSvgFallback(cleanPrompt, triedKeys) {
  let refImg = null;
  try {
    refImg = await Promise.race([
      getWordImage(cleanPrompt),
      new Promise((r) => setTimeout(() => r(null), 400)),
    ]);
  } catch (_) {}

  const e1 = pickNextKeyEntry(triedKeys) || keyPool[0];
  if (!e1) throw new Error('API anahtarı bulunamadı.');
  triedKeys.add(e1.key);
  const e2 = pickNextKeyEntry(triedKeys);
  if (e2) triedKeys.add(e2.key);

  const raceAbort = new AbortController();

  const runOne = async (entry, modelId, delayMs) => {
    if (delayMs > 0) {
      await new Promise((r) => setTimeout(r, delayMs));
      if (raceAbort.signal.aborted) throw new Error('Aborted');
    }
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 13000);
    raceAbort.signal.addEventListener('abort', () => ctrl.abort(), { once: true });

    try {
      const userParts = [];
      if (refImg && refImg.buffer) {
        userParts.push({
          inlineData: {
            mimeType: refImg.contentType || 'image/jpeg',
            data: refImg.buffer.toString('base64'),
          },
        });
      }
      userParts.push({
        text: `Draw a clean, unmistakable 2D cartoon <svg viewBox="0 0 1000 875"> of "${cleanPrompt}" isolated on empty background. Output ONLY <svg>...</svg>.`,
      });

      const url = `https://generativelanguage.googleapis.com/v1beta/models/${modelId}:generateContent?key=${encodeURIComponent(
        entry.key
      )}`;
      const res = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: CUSTOM_SVG_SYSTEM_PROMPT }] },
          contents: [{ role: 'user', parts: userParts }],
          generationConfig: {
            temperature: 0.35,
            thinkingConfig: { thinkingBudget: 180 },
          },
        }),
        signal: ctrl.signal,
      });
      const data = await res.json().catch(() => null);
      if (!res.ok) throw new Error(data?.error?.message || `HTTP ${res.status}`);
      const parts = data?.candidates?.[0]?.content?.parts || [];
      const svgRaw = (parts.find((p) => p.text && !p.thought) || parts[0])?.text || '';
      const layers = parseSvgIntoBox(svgRaw, { boxCx: 500, boxCy: 440, boxW: 840, boxH: 760 });
      if (layers.length < 3) throw new Error('Yetersiz SVG katmanı');
      raceAbort.abort();
      return layers.slice(0, 95);
    } finally {
      clearTimeout(timer);
    }
  };

  const racers = [runOne(e1, CUSTOM_SVG_MODEL, 0)];
  if (e2) racers.push(runOne(e2, FALLBACK_SVG_MODEL, 800));
  return await Promise.any(racers);
}

async function generateAiVectorDrawing(promptText, clientApiKey = '') {
  if (clientApiKey && String(clientApiKey).trim().length >= 12) {
    addAndPersistKeys(clientApiKey);
  } else {
    ensurePoolLoaded();
  }

  if (!hasConfiguredApiKey()) {
    const err = new Error('NO_API_KEY');
    err.code = 'NO_API_KEY';
    throw err;
  }

  const cleanPrompt = String(promptText || '').trim().slice(0, 200);
  if (!cleanPrompt) {
    throw new Error('Lütfen çizilecek bir şey yazın.');
  }

  const triedKeys = new Set();

  // 1. Önce 1.5 saniyede profesyonel el çizimi OpenMoji vektör sahnesini dene!
  const fastLayers = await planFastEmojiScene(cleanPrompt, triedKeys);
  if (fastLayers && fastLayers.length >= 3) {
    return fastLayers;
  }

  // 2. Özel kültürel/soyut konularda (ör: lahmacun, semaver) referans fotoğraflı özel SVG üret!
  return await generateCustomSvgFallback(cleanPrompt, triedKeys);
}

module.exports = {
  hasConfiguredApiKey,
  getPoolStatus,
  addAndPersistKeys,
  generateAiVectorDrawing,
};
