// Türkçe kelimeler (ve özel kelimeler) için ücretsiz Wikipedia / Wikimedia gerçek fotoğraf çözücü + RAM önbelleği

const USER_AGENT = 'KaralamaGame/1.0 (Local Multiplayer Drawing Game; Node.js)';

// Anlam ayrımı (disambiguation) sayfasına düşebilecek kelimeler için kesin Wikipedia başlık eşleşmeleri
const WIKI_OVERRIDES = {
  'balon': 'Oyuncak balon',
  'top': 'Futbol topu',
  'pasta': 'Pasta',
  'çay bardağı': 'İnce belli bardak',
  'patlamış mısır': 'Patlamış mısır',
  'el feneri': 'El feneri',
  'kum saati': 'Kum saati',
  'deniz feneri': 'Deniz feneri',
  'kardan adam': 'Kardan adam',
  'gökkuşağı': 'Gökkuşağı',
  'yanardağ': 'Yanardağ',
  'denizaltı': 'Denizaltı',
  'yelkenli': 'Yelkenli',
  'büyüteç': 'Büyüteç',
  'paraşüt': 'Paraşüt',
  'ampul': 'Ampul',
  'mikrofon': 'Mikrofon',
  'pusula': 'Pusula',
  'mıknatıs': 'Mıknatıs',
  'teleskop': 'Teleskop',
  'gitar': 'Gitar',
  'makas': 'Makas',
  'kulaklık': 'Kulaklık',
  'anahtar': 'Anahtar (kilit)',
  'saat': 'Kol saati',
  'ağaç': 'Ağaç',
  'roket': 'Roket',
  'gözlük': 'Gözlük',
  'bisiklet': 'Bisiklet',
  'şemsiye': 'Şemsiye',
  'güneş': 'Güneş',
  'araba': 'Otomobil',
  'ev': 'Ev',
  'uçurtma': 'Uçurtma',
  'hayalet': 'Hayalet',
  'robot': 'Robot',
  'korsan': 'Korsanlık',
  'piramit': 'Mısır piramitleri',
  'çadır': 'Çadır',
  'kaktüs': 'Kaktüs',
  'ay': 'Ay',
  'ayı': 'Bozayı',
  'aslan': 'Aslan',
  'balık': 'Balık',
  'yılan': 'Yılan',
  'kurbağa': 'Kurbağa',
  'papağan': 'Papağan',
  'köpekbalığı': 'Köpek balığı',
  'börek': 'Su böreği',
  'kebap': 'Adana kebabı',
  'çorba': 'Mercimek çorbası',
  'döner': 'Döner',
  'kelepçe': 'Kelepçe',
  'jakuzi': 'Jakuzi',
  'şampanya': 'Şampanya',
  'bornoz': 'Bornoz',
  'mum ışığı': 'Mum',
  'göz bandı': 'Uyku maskesi',
  'gece kulübü': 'Gece kulübü',
  'kalp kırıklığı': 'Kırık kalp',
};

// Wikipedia'dan uygunsuz görsel gelmemesi için güvenli yedek ikonda kalacak +18 kelimeler
const SKIP_WIKI_PHOTO = new Set([
  'prezervatif', 'striptiz direği', 'iç çamaşırı', 'sütyen', 'jartiyer', 'tanga',
  'aşk oteli', 'tek gecelik', 'kucak dansı', 'ateşli gece', 'ilk gece', 'kaslı vücut',
  'boyun izi', 'öpücük izi', 'kırbaç', 'masaj yağı', 'bekarlığa veda', 'göbek dansı',
]);

// wordKey -> { buffer: Buffer, contentType: string } | null
const imageCache = new Map();
// Aynı anda aynı kelime istenirse tek istek atmak için in-flight Map
const inflight = new Map();

function normalizeKey(word) {
  return String(word || '').trim().toLocaleLowerCase('tr');
}

function capitalizeTr(str) {
  if (!str) return '';
  const first = str[0];
  const up = first === 'i' ? 'İ' : first === 'ı' ? 'I' : first.toUpperCase();
  return up + str.slice(1);
}

async function fetchJson(url) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 4500);
  try {
    const res = await fetch(url, {
      headers: {
        'User-Agent': USER_AGENT,
        'Accept': 'application/json',
      },
      signal: ctrl.signal,
    });
    if (!res.ok) return null;
    return await res.json();
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function fetchImageBuffer(imgUrl) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 5000);
  try {
    const res = await fetch(imgUrl, {
      headers: { 'User-Agent': USER_AGENT },
      signal: ctrl.signal,
    });
    if (!res.ok) return null;
    const contentType = res.headers.get('content-type') || 'image/jpeg';
    const arrBuf = await res.arrayBuffer();
    return {
      buffer: Buffer.from(arrBuf),
      contentType,
    };
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function resolveThumbUrlFromWikipedia(rawWord) {
  const key = normalizeKey(rawWord);
  if (SKIP_WIKI_PHOTO.has(key)) return null;
  const queryTitle = WIKI_OVERRIDES[key] || capitalizeTr(rawWord.trim());

  // 1. Adım: Doğrudan Türkçe Wikipedia Sayfa Özeti (En hızlı ve en doğru görsel)
  const summaryUrl = `https://tr.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(
    queryTitle.replace(/ /g, '_')
  )}`;
  const summary = await fetchJson(summaryUrl);
  if (summary && summary.type !== 'disambiguation' && summary.thumbnail && summary.thumbnail.source) {
    return summary.thumbnail.source;
  }

  // 2. Adım: Türkçe Wikipedia Arama + PageImages (Özel kelimeler ve anlam ayrımı sayfaları için)
  const searchUrl =
    `https://tr.wikipedia.org/w/api.php?action=query&generator=search` +
    `&gsrsearch=${encodeURIComponent(queryTitle)}&gsrlimit=5` +
    `&prop=pageimages&piprop=thumbnail&pithumbsize=320&format=json`;
  const searchData = await fetchJson(searchUrl);
  if (searchData && searchData.query && searchData.query.pages) {
    const pages = Object.values(searchData.query.pages).sort(
      (a, b) => (a.index || 99) - (b.index || 99)
    );
    for (const p of pages) {
      if (p.thumbnail && p.thumbnail.source) {
        return p.thumbnail.source;
      }
    }
  }

  // 3. Adım: Wikimedia Commons doğrudan görsel araması (Yedek)
  const commonsUrl =
    `https://commons.wikimedia.org/w/api.php?action=query&generator=search` +
    `&gsrnamespace=6&gsrsearch=${encodeURIComponent(queryTitle)}&gsrlimit=3` +
    `&prop=imageinfo&iiprop=url&iiurlwidth=320&format=json`;
  const commonsData = await fetchJson(commonsUrl);
  if (commonsData && commonsData.query && commonsData.query.pages) {
    for (const p of Object.values(commonsData.query.pages)) {
      const info = p.imageinfo && p.imageinfo[0];
      if (info && info.thumburl) {
        return info.thumburl;
      }
    }
  }

  return null;
}

async function getWordImage(word) {
  const key = normalizeKey(word);
  if (!key) return null;

  if (imageCache.has(key)) {
    return imageCache.get(key);
  }
  if (inflight.has(key)) {
    return inflight.get(key);
  }

  const promise = (async () => {
    try {
      const thumbUrl = await resolveThumbUrlFromWikipedia(word);
      if (!thumbUrl) {
        imageCache.set(key, null);
        return null;
      }
      const img = await fetchImageBuffer(thumbUrl);
      if (imageCache.size > 350) {
        const oldestKey = imageCache.keys().next().value;
        imageCache.delete(oldestKey);
      }
      imageCache.set(key, img);
      return img;
    } finally {
      inflight.delete(key);
    }
  })();

  inflight.set(key, promise);
  return promise;
}

function prewarmWords(words) {
  if (!Array.isArray(words)) return;
  for (const w of words) {
    getWordImage(w).catch(() => {});
  }
}

module.exports = {
  getWordImage,
  prewarmWords,
};
