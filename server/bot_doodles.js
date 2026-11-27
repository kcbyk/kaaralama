// Bot çizer olduğunda gerçekçi çizim akışı üreten hafif vektör şablonları
function circlePoints(cx, cy, r, steps = 28) {
  const pts = [];
  for (let i = 0; i <= steps; i++) {
    const a = (i / steps) * Math.PI * 2;
    pts.push(+(cx + Math.cos(a) * r).toFixed(4), +(cy + Math.sin(a) * r).toFixed(4));
  }
  return pts;
}

function linePoints(x1, y1, x2, y2, steps = 10) {
  const pts = [];
  for (let i = 0; i <= steps; i++) {
    const t = i / steps;
    pts.push(+(x1 + (x2 - x1) * t).toFixed(4), +(y1 + (y2 - y1) * t).toFixed(4));
  }
  return pts;
}

const BOT_DOODLES = {
  'Kedi': [
    { c: 0xFF1E293B, w: 0.008, pts: circlePoints(0.5, 0.54, 0.18) },
    { c: 0xFF1E293B, w: 0.008, pts: [...linePoints(0.35, 0.42, 0.32, 0.25, 6), ...linePoints(0.32, 0.25, 0.44, 0.36, 6)] },
    { c: 0xFF1E293B, w: 0.008, pts: [...linePoints(0.65, 0.42, 0.68, 0.25, 6), ...linePoints(0.68, 0.25, 0.56, 0.36, 6)] },
    { c: 0xFF10B981, w: 0.012, pts: circlePoints(0.43, 0.50, 0.02, 10) },
    { c: 0xFF10B981, w: 0.012, pts: circlePoints(0.57, 0.50, 0.02, 10) },
    { c: 0xFFF43F5E, w: 0.010, pts: circlePoints(0.50, 0.56, 0.015, 8) },
    { c: 0xFF1E293B, w: 0.005, pts: linePoints(0.24, 0.53, 0.38, 0.55, 5) },
    { c: 0xFF1E293B, w: 0.005, pts: linePoints(0.24, 0.59, 0.38, 0.58, 5) },
    { c: 0xFF1E293B, w: 0.005, pts: linePoints(0.62, 0.55, 0.76, 0.53, 5) },
    { c: 0xFF1E293B, w: 0.005, pts: linePoints(0.62, 0.58, 0.76, 0.59, 5) },
  ],
  'Pizza': [
    { c: 0xFFF59E0B, w: 0.012, pts: [...linePoints(0.5, 0.22, 0.28, 0.76, 12), ...linePoints(0.28, 0.76, 0.72, 0.76, 12), ...linePoints(0.72, 0.76, 0.5, 0.22, 12)] },
    { c: 0xFFD97706, w: 0.018, pts: linePoints(0.27, 0.77, 0.73, 0.77, 12) },
    { c: 0xFFEF4444, w: 0.022, pts: circlePoints(0.48, 0.46, 0.025, 12) },
    { c: 0xFFEF4444, w: 0.022, pts: circlePoints(0.41, 0.63, 0.025, 12) },
    { c: 0xFFEF4444, w: 0.022, pts: circlePoints(0.58, 0.62, 0.025, 12) },
  ],
  'Gözlük': [
    { c: 0xFF1E293B, w: 0.010, pts: circlePoints(0.35, 0.52, 0.12, 24) },
    { c: 0xFF1E293B, w: 0.010, pts: circlePoints(0.65, 0.52, 0.12, 24) },
    { c: 0xFF1E293B, w: 0.010, pts: linePoints(0.47, 0.50, 0.53, 0.50, 5) },
    { c: 0xFF1E293B, w: 0.008, pts: linePoints(0.23, 0.50, 0.14, 0.43, 6) },
    { c: 0xFF1E293B, w: 0.008, pts: linePoints(0.77, 0.50, 0.86, 0.43, 6) },
  ],
  'Roket': [
    { c: 0xFF3B82F6, w: 0.010, pts: [...linePoints(0.5, 0.18, 0.39, 0.42, 8), ...linePoints(0.39, 0.42, 0.39, 0.68, 8), ...linePoints(0.39, 0.68, 0.61, 0.68, 8), ...linePoints(0.61, 0.68, 0.61, 0.42, 8), ...linePoints(0.61, 0.42, 0.5, 0.18, 8)] },
    { c: 0xFFEF4444, w: 0.010, pts: [...linePoints(0.39, 0.58, 0.29, 0.73, 6), ...linePoints(0.29, 0.73, 0.39, 0.68, 6)] },
    { c: 0xFFEF4444, w: 0.010, pts: [...linePoints(0.61, 0.58, 0.71, 0.73, 6), ...linePoints(0.71, 0.73, 0.61, 0.68, 6)] },
    { c: 0xFF38BDF8, w: 0.012, pts: circlePoints(0.5, 0.46, 0.05, 16) },
    { c: 0xFFF97316, w: 0.012, pts: [...linePoints(0.44, 0.69, 0.5, 0.86, 6), ...linePoints(0.5, 0.86, 0.56, 0.69, 6)] },
  ],
  'Balık': [
    { c: 0xFF0EA5E9, w: 0.010, pts: circlePoints(0.46, 0.5, 0.16, 24) },
    { c: 0xFF0EA5E9, w: 0.010, pts: [...linePoints(0.62, 0.5, 0.78, 0.36, 8), ...linePoints(0.78, 0.36, 0.78, 0.64, 8), ...linePoints(0.78, 0.64, 0.62, 0.5, 8)] },
    { c: 0xFF1E293B, w: 0.014, pts: circlePoints(0.37, 0.47, 0.018, 10) },
  ],
};

function getBotStrokesForWord(word) {
  if (BOT_DOODLES[word]) return BOT_DOODLES[word];
  // Genel sembolik çizim (soru işareti + yıldız çerçeve)
  return [
    { c: 0xFF6366F1, w: 0.010, pts: circlePoints(0.5, 0.5, 0.22, 28) },
    { c: 0xFFF59E0B, w: 0.010, pts: linePoints(0.38, 0.56, 0.62, 0.56, 10) },
    { c: 0xFF10B981, w: 0.012, pts: circlePoints(0.44, 0.44, 0.025, 12) },
    { c: 0xFF10B981, w: 0.012, pts: circlePoints(0.56, 0.44, 0.025, 12) },
  ];
}

const BOT_SUPPORTED_WORDS = Object.keys(BOT_DOODLES);

module.exports = {
  getBotStrokesForWord,
  BOT_SUPPORTED_WORDS,
};
