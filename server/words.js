// Karalama kategori bazlı zengin Türkçe kelime havuzu
const CATEGORY_WORDS = {
  Hayvanlar: [
    'kedi', 'köpek', 'zürafa', 'ahtapot', 'penguen', 'kaplumbağa', 'fil',
    'kelebek', 'aslan', 'balık', 'kurbağa', 'yılan', 'papağan', 'kanguru',
    'timsah', 'kirpi', 'baykuş', 'flamingo', 'yengeç', 'köpekbalığı',
    'sincap', 'yunus', 'deve', 'örümcek', 'arı', 'salyangoz', 'tavşan', 'ayı',
  ],
  Yemekler: [
    'lahmacun', 'baklava', 'pizza', 'simit', 'dondurma', 'hamburger',
    'çorba', 'kebap', 'karpuz', 'makarna', 'börek', 'muz', 'çilek',
    'yumurta', 'peynir', 'avokado', 'kahve', 'suşi', 'patlamış mısır',
    'ananas', 'pasta', 'çay bardağı', 'döner', 'kruvasan', 'elma', 'kiraz',
  ],
  'Bel Altı +18': [
    'kelepçe', 'kırbaç', 'prezervatif', 'striptiz direği', 'iç çamaşırı',
    'sütyen', 'jartiyer', 'tanga', 'jakuzi', 'masaj yağı', 'bekarlığa veda',
    'öpücük izi', 'boyun izi', 'aşk oteli', 'tek gecelik', 'kucak dansı',
    'yasak elma', 'çapkın', 'yatak odası', 'şampanya', 'bornoz', 'duşakabin',
    'mum ışığı', 'göz bandı', 'aşk iksiri', 'göbek dansı', 'ateşli gece',
    'flört', 'ilk gece', 'kaslı vücut', 'kalp kırıklığı', 'gece kulübü',
  ],
  Karışık: [
    'balon', 'uçurtma', 'ev', 'araba', 'güneş', 'şemsiye', 'bisiklet',
    'top', 'gözlük', 'roket', 'ağaç', 'saat', 'anahtar', 'kulaklık',
    'makas', 'gitar', 'teleskop', 'kum saati', 'mıknatıs', 'el feneri',
    'pusula', 'mikrofon', 'ampul', 'paraşüt', 'büyüteç', 'helikopter',
    'denizaltı', 'yelkenli', 'deniz feneri', 'yanardağ', 'gökkuşağı',
    'kardan adam', 'piramit', 'çadır', 'kaktüs', 'hayalet', 'robot', 'korsan',
  ],
};

function normalizeTurkish(text) {
  if (!text) return '';
  return String(text)
    .trim()
    .replace(/İ/g, 'i')
    .replace(/I/g, 'ı')
    .toLowerCase()
    .replace(/ğ/g, 'g')
    .replace(/ü/g, 'u')
    .replace(/ş/g, 's')
    .replace(/ı/g, 'i')
    .replace(/ö/g, 'o')
    .replace(/ç/g, 'c')
    .replace(/\s+/g, ' ');
}

function levenshtein(a, b) {
  if (a === b) return 0;
  if (!a.length) return b.length;
  if (!b.length) return a.length;

  const prev = new Array(b.length + 1);
  const curr = new Array(b.length + 1);
  for (let j = 0; j <= b.length; j++) prev[j] = j;

  for (let i = 1; i <= a.length; i++) {
    curr[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      curr[j] = Math.min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost);
    }
    for (let j = 0; j <= b.length; j++) prev[j] = curr[j];
  }
  return prev[b.length];
}

function checkGuess(guess, targetWord) {
  const normGuess = normalizeTurkish(guess);
  const normTarget = normalizeTurkish(targetWord);
  if (!normGuess || !normTarget) return 'wrong';
  if (normGuess === normTarget) return 'exact';

  const compactGuess = normGuess.replace(/\s+/g, '');
  const compactTarget = normTarget.replace(/\s+/g, '');
  if (compactGuess === compactTarget) return 'exact';

  // Kısa kelimelerde (<=3 harf) yalnızca 1 harf fark yakın sayılsın, >=5 harfte 2 harf fark
  const dist = levenshtein(compactGuess, compactTarget);
  if (compactTarget.length >= 5 && dist <= 2) return 'close';
  if (compactTarget.length >= 3 && dist === 1) return 'close';
  return 'wrong';
}

function containsSecretWord(message, targetWord) {
  const normMsg = normalizeTurkish(message).replace(/\s+/g, '');
  const normTarget = normalizeTurkish(targetWord).replace(/\s+/g, '');
  if (!normTarget || normTarget.length < 2) return false;
  return normMsg.includes(normTarget);
}

function buildWordPool(category, customWords = []) {
  let base;
  if (category === 'Hayvanlar' || category === 'Yemekler' || category === 'Bel Altı +18') {
    base = CATEGORY_WORDS[category];
  } else {
    base = [
      ...CATEGORY_WORDS.Hayvanlar,
      ...CATEGORY_WORDS.Yemekler,
      ...CATEGORY_WORDS.Karışık,
    ];
  }
  const cleanCustom = (Array.isArray(customWords) ? customWords : [])
    .map((w) => String(w || '').trim())
    .filter((w) => w.length >= 2 && w.length <= 28);

  // Özel kelimeler varsa havuza öncelikli olarak dahil et
  return [...new Set([...cleanCustom, ...base])];
}

function pickWordChoices(pool, usedWords = new Set(), count = 3, excludeCurrent = []) {
  const excludeSet = new Set(excludeCurrent);
  let available = pool.filter((w) => !usedWords.has(w) && !excludeSet.has(w));
  if (available.length < count) {
    available = pool.filter((w) => !excludeSet.has(w));
  }
  if (available.length < count) {
    available = [...pool];
  }
  const shuffled = [...available].sort(() => Math.random() - 0.5);
  return shuffled.slice(0, count);
}

function createInitialMask(word) {
  return Array.from(word).map((ch) => (ch === ' ' ? ' ' : '_')).join('');
}

function turkishUpperChar(ch) {
  if (ch === 'i') return 'İ';
  if (ch === 'ı') return 'I';
  if (ch === 'ş') return 'Ş';
  if (ch === 'ğ') return 'Ğ';
  if (ch === 'ü') return 'Ü';
  if (ch === 'ö') return 'Ö';
  if (ch === 'ç') return 'Ç';
  return ch.toUpperCase();
}

function revealOneLetter(word, currentMask) {
  const chars = Array.from(word);
  const maskChars = Array.from(currentMask);
  const hiddenIndices = [];
  for (let i = 0; i < chars.length; i++) {
    if (chars[i] !== ' ' && maskChars[i] === '_') {
      hiddenIndices.push(i);
    }
  }
  const totalLetters = chars.filter((c) => c !== ' ').length;
  const revealedCount = totalLetters - hiddenIndices.length;
  if (hiddenIndices.length <= 1 || revealedCount >= Math.ceil(totalLetters * 0.5)) {
    return currentMask;
  }
  const pickIdx = hiddenIndices[Math.floor(Math.random() * hiddenIndices.length)];
  maskChars[pickIdx] = turkishUpperChar(chars[pickIdx]);
  return maskChars.join('');
}

function countLetters(word) {
  return Array.from(word || '').filter((c) => c !== ' ').length;
}

module.exports = {
  CATEGORY_WORDS,
  normalizeTurkish,
  checkGuess,
  containsSecretWord,
  buildWordPool,
  pickWordChoices,
  createInitialMask,
  revealOneLetter,
  countLetters,
};
