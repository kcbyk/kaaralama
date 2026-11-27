const http = require('http');
const fs = require('fs');
const path = require('path');
const { WebSocketServer, WebSocket } = require('ws');
const {
  checkGuess,
  containsSecretWord,
  buildWordPool,
  pickWordChoices,
  createInitialMask,
  revealOneLetter,
  countLetters,
} = require('./words');
const { getBotStrokesForWord, BOT_SUPPORTED_WORDS } = require('./bot_doodles');
const { getWordImage, prewarmWords } = require('./images');
const { hasConfiguredApiKey, getPoolStatus, generateAiVectorDrawing } = require('./ai_draw');

const PORT = process.env.PORT || 3001;

const rooms = new Map();
let nextClientId = 1;

const BOT_PROFILES = [
  { name: 'Can', color: 0xFF8DB4FF },
  { name: 'Mert', color: 0xFF7FD1AE },
  { name: 'Zeynep', color: 0xFFFF8A7A },
  { name: 'Deniz', color: 0xFFC9A7FF },
];

function generateRoomCode() {
  const abc = 'ABCDEFGHJKLMNPRSTUVYZ23456789';
  let code = '';
  do {
    code = '';
    for (let i = 0; i < 4; i++) {
      code += abc[Math.floor(Math.random() * abc.length)];
    }
  } while (rooms.has(code));
  return code;
}

function createRoom({
  category = 'Karışık',
  maxRounds = 3,
  drawTime = 80,
  customWords = [],
  maxPlayers = 8,
} = {}) {
  const code = generateRoomCode();
  const validCat = ['Hayvanlar', 'Yemekler', 'Bel Altı +18', 'Karışık'].includes(category)
    ? category
    : 'Karışık';
  const cleanCustom = Array.isArray(customWords)
    ? customWords.map((w) => String(w || '').trim()).filter(Boolean).slice(0, 40)
    : [];

  const room = {
    code,
    category: validCat,
    customWords: cleanCustom,
    wordPool: buildWordPool(validCat, cleanCustom),
    maxPlayers: Math.min(Math.max(Number(maxPlayers) || 8, 2), 16),
    maxRounds: Math.min(Math.max(Number(maxRounds) || 3, 1), 12),
    drawTime: Math.min(Math.max(Number(drawTime) || 80, 30), 240),
    phase: 'LOBBY', // LOBBY | CHOOSING_WORD | DRAWING | TURN_END | GAME_OVER
    round: 1,
    drawerIndex: -1,
    drawerId: null,
    lastDrawerName: '',
    nextDrawerName: '',
    solvedCount: 0,
    hostId: null,
    players: [], // { id, name, color, score, turnScore, hasGuessed, isReady, isBot, ws }
    wordChoices: [],
    secretWord: '',
    wordMask: '',
    timeLeft: 0,
    totalPhaseTime: 0,
    canvasHistory: [],
    activeAction: null,
    usedWords: new Set(),
    timerInterval: null,
    botIntervals: [],
  };
  rooms.set(code, room);
  return room;
}

function serializePlayers(room) {
  return room.players.map((p) => ({
    id: p.id,
    name: p.name,
    color: p.color,
    score: p.score,
    turnScore: p.turnScore,
    hasGuessed: p.hasGuessed,
    isReady: !!p.isReady,
    isBot: !!p.isBot,
    isHost: p.id === room.hostId,
    isDrawer: p.id === room.drawerId,
  }));
}

function peekNextDrawerName(room) {
  if (room.players.length === 0) return '';
  let nextIdx = room.drawerIndex + 1;
  let nextRound = room.round;
  if (nextIdx >= room.players.length) {
    nextIdx = 0;
    nextRound += 1;
  }
  if (nextRound > room.maxRounds) return '';
  return room.players[nextIdx]?.name || '';
}

function buildRoomState(room, forPlayerId = null) {
  const player = room.players.find((p) => p.id === forPlayerId);
  const canSeeFullWord =
    (forPlayerId && forPlayerId === room.drawerId) ||
    (player && player.hasGuessed) ||
    room.phase === 'TURN_END' ||
    room.phase === 'GAME_OVER';

  return {
    type: 'room_state',
    code: room.code,
    category: room.category,
    customWordCount: room.customWords.length,
    phase: room.phase,
    round: room.round,
    maxRounds: room.maxRounds,
    drawTime: room.drawTime,
    drawerId: room.drawerId,
    hostId: room.hostId,
    timeLeft: room.timeLeft,
    totalPhaseTime: room.totalPhaseTime,
    word: canSeeFullWord ? room.secretWord : room.wordMask,
    letterCount: countLetters(room.secretWord),
    lastDrawerName: room.lastDrawerName,
    nextDrawerName: room.nextDrawerName,
    solvedCount: room.solvedCount,
    hasServerAiKey: hasConfiguredApiKey(),
    players: serializePlayers(room),
  };
}

function sendJson(ws, payload) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcastRoom(room, payload, excludeId = null) {
  const raw = JSON.stringify(payload);
  for (const p of room.players) {
    if (!p.isBot && p.id !== excludeId && p.ws && p.ws.readyState === WebSocket.OPEN) {
      p.ws.send(raw);
    }
  }
}

function syncRoomState(room) {
  for (const p of room.players) {
    if (!p.isBot && p.ws) {
      sendJson(p.ws, buildRoomState(room, p.id));
    }
  }
}

function clearRoomTimers(room) {
  if (room.timerInterval) {
    clearInterval(room.timerInterval);
    room.timerInterval = null;
  }
  for (const id of room.botIntervals) {
    clearTimeout(id);
    clearInterval(id);
  }
  room.botIntervals = [];
}

function destroyRoomIfEmpty(room) {
  const realPlayers = room.players.filter((p) => !p.isBot);
  if (realPlayers.length === 0) {
    clearRoomTimers(room);
    rooms.delete(room.code);
    return true;
  }
  return false;
}

// --- OYUN AKIŞI ---

function startGame(room) {
  if (room.players.length < 2) return;
  clearRoomTimers(room);
  room.round = 1;
  room.drawerIndex = -1;
  room.usedWords.clear();
  for (const p of room.players) {
    p.score = 0;
    p.turnScore = 0;
    p.hasGuessed = false;
    p.isReady = false;
  }
  advanceTurn(room);
}

function sendWordChoicesToDrawer(room, drawer) {
  prewarmWords(room.wordChoices);
  if (!drawer || drawer.isBot || !drawer.ws) return;
  sendJson(drawer.ws, {
    type: 'word_choices',
    choices: room.wordChoices.map((w) => ({
      word: w,
      letterCount: countLetters(w),
    })),
  });
}

function advanceTurn(room) {
  clearRoomTimers(room);
  if (destroyRoomIfEmpty(room)) return;

  if (room.players.length < 2) {
    room.phase = 'LOBBY';
    room.drawerId = null;
    room.secretWord = '';
    room.wordMask = '';
    room.canvasHistory = [];
    syncRoomState(room);
    return;
  }

  room.drawerIndex += 1;
  if (room.drawerIndex >= room.players.length) {
    room.drawerIndex = 0;
    room.round += 1;
  }

  if (room.round > room.maxRounds) {
    endGame(room);
    return;
  }

  const drawer = room.players[room.drawerIndex];
  room.drawerId = drawer.id;
  room.canvasHistory = [];
  room.activeAction = null;
  room.secretWord = '';
  room.wordMask = '';
  room.solvedCount = 0;

  for (const p of room.players) {
    p.turnScore = 0;
    p.hasGuessed = false;
    p.isReady = false;
  }

  broadcastRoom(room, { type: 'reset_canvas' });

  if (drawer.isBot) {
    const botPool = room.wordPool.filter(
      (w) =>
        BOT_SUPPORTED_WORDS.some((bw) => bw.toLowerCase() === w.toLowerCase()) &&
        !room.usedWords.has(w)
    );
    room.wordChoices =
      botPool.length >= 1 ? botPool.slice(0, 3) : pickWordChoices(room.wordPool, room.usedWords, 3);
  } else {
    room.wordChoices = pickWordChoices(room.wordPool, room.usedWords, 3);
  }

  room.phase = 'CHOOSING_WORD';
  room.timeLeft = 15;
  room.totalPhaseTime = 15;
  syncRoomState(room);
  sendWordChoicesToDrawer(room, drawer);

  if (drawer.isBot) {
    const t = setTimeout(() => {
      if (room.phase === 'CHOOSING_WORD' && room.drawerId === drawer.id) {
        selectWordAndStartDrawing(room, 0);
      }
    }, 1400);
    room.botIntervals.push(t);
  }

  room.timerInterval = setInterval(() => {
    room.timeLeft -= 1;
    broadcastRoom(room, { type: 'tick', timeLeft: room.timeLeft, wordMask: room.wordMask });
    if (room.timeLeft <= 0) {
      selectWordAndStartDrawing(room, Math.floor(Math.random() * room.wordChoices.length));
    }
  }, 1000);
}

function selectWordAndStartDrawing(room, choiceIndex) {
  if (room.phase !== 'CHOOSING_WORD') return;
  clearRoomTimers(room);

  const chosen = room.wordChoices[choiceIndex] || room.wordChoices[0] || 'balon';
  room.secretWord = chosen;
  room.usedWords.add(chosen);
  room.wordMask = createInitialMask(chosen);
  room.phase = 'DRAWING';
  room.timeLeft = room.drawTime;
  room.totalPhaseTime = room.drawTime;

  // Kademeli harf ipuçları (%72, %46 ve %22 süre kaldığında açılır)
  const hintTime1 = Math.floor(room.drawTime * 0.72);
  const hintTime2 = Math.floor(room.drawTime * 0.46);
  const hintTime3 = Math.floor(room.drawTime * 0.22);

  syncRoomState(room);

  room.timerInterval = setInterval(() => {
    room.timeLeft -= 1;
    if (
      room.timeLeft === hintTime1 ||
      room.timeLeft === hintTime2 ||
      room.timeLeft === hintTime3
    ) {
      const nextMask = revealOneLetter(room.secretWord, room.wordMask);
      if (nextMask !== room.wordMask) {
        room.wordMask = nextMask;
        syncRoomState(room);
      }
    }
    broadcastRoom(room, { type: 'tick', timeLeft: room.timeLeft, wordMask: room.wordMask });
    if (room.timeLeft <= 0) {
      finishTurn(room);
    }
  }, 1000);

  scheduleBotsForDrawingPhase(room);
}

function scheduleBotsForDrawingPhase(room) {
  const drawer = room.players.find((p) => p.id === room.drawerId);
  if (drawer && drawer.isBot) {
    // Kelime baş harfi büyütülmüş eşleşmeyi kontrol et
    const capWord = room.secretWord.charAt(0).toUpperCase() + room.secretWord.slice(1);
    const strokes = getBotStrokesForWord(capWord);
    let delay = 650;
    strokes.forEach((st, idx) => {
      const strokeId = `bot_${Date.now()}_${idx}`;
      const startTimer = setTimeout(() => {
        if (room.phase !== 'DRAWING') return;
        const x0 = st.pts[0];
        const y0 = st.pts[1];
        const actionObj = {
          kind: 'stroke',
          tool: 'pen',
          id: strokeId,
          c: st.c,
          w: st.w,
          pts: [x0, y0],
        };
        room.activeAction = actionObj;
        broadcastRoom(room, {
          type: 's_start',
          tool: 'pen',
          id: strokeId,
          c: st.c,
          w: st.w,
          x: x0,
          y: y0,
        });

        let pIdx = 2;
        const ptInterval = setInterval(() => {
          if (room.phase !== 'DRAWING' || pIdx >= st.pts.length) {
            clearInterval(ptInterval);
            if (room.phase === 'DRAWING' && room.activeAction && room.activeAction.id === strokeId) {
              room.canvasHistory.push(room.activeAction);
              room.activeAction = null;
              broadcastRoom(room, { type: 's_end', id: strokeId });
            }
            return;
          }
          const chunk = st.pts.slice(pIdx, pIdx + 4);
          pIdx += 4;
          actionObj.pts.push(...chunk);
          broadcastRoom(room, { type: 's_pts', id: strokeId, pts: chunk });
        }, 35);
        room.botIntervals.push(ptInterval);
      }, delay);
      room.botIntervals.push(startTimer);
      delay += 600 + st.pts.length * 16;
    });
  }

  const botGuessers = room.players.filter((p) => p.isBot && p.id !== room.drawerId);
  botGuessers.forEach((bot, idx) => {
    const wrongDelay = 4500 + Math.floor(Math.random() * 5500) + idx * 2500;
    const wrongTimer = setTimeout(() => {
      if (room.phase !== 'DRAWING' || bot.hasGuessed || room.canvasHistory.length === 0) return;
      const randomWrong = room.wordPool[Math.floor(Math.random() * room.wordPool.length)];
      if (randomWrong && randomWrong !== room.secretWord) {
        handleChatOrGuess(room, bot, randomWrong);
      }
    }, wrongDelay);
    room.botIntervals.push(wrongTimer);

    const rightDelay = 13000 + Math.floor(Math.random() * 12000) + idx * 4000;
    const rightTimer = setTimeout(() => {
      if (room.phase !== 'DRAWING' || bot.hasGuessed || room.canvasHistory.length === 0) return;
      handleChatOrGuess(room, bot, room.secretWord);
    }, rightDelay);
    room.botIntervals.push(rightTimer);
  });
}

function finishTurn(room) {
  if (room.phase !== 'DRAWING') return;
  clearRoomTimers(room);

  const drawer = room.players.find((p) => p.id === room.drawerId);
  room.lastDrawerName = drawer ? drawer.name : '';
  room.solvedCount = room.players.filter((p) => p.hasGuessed).length;
  room.nextDrawerName = peekNextDrawerName(room);

  // Son turun son çizimi miydi?
  if (!room.nextDrawerName) {
    endGame(room);
    return;
  }

  room.phase = 'TURN_END';
  room.timeLeft = 8;
  room.totalPhaseTime = 8;
  for (const p of room.players) {
    p.isReady = !!p.isBot;
  }

  syncRoomState(room);

  room.timerInterval = setInterval(() => {
    room.timeLeft -= 1;
    broadcastRoom(room, { type: 'tick', timeLeft: room.timeLeft, wordMask: room.secretWord });
    if (room.timeLeft <= 0) {
      advanceTurn(room);
    }
  }, 1000);
}

function endGame(room) {
  clearRoomTimers(room);
  room.phase = 'GAME_OVER';
  room.nextDrawerName = '';
  room.timeLeft = 0;
  room.totalPhaseTime = 1;
  syncRoomState(room);
}

// --- SOHBET VE TAHMİN MOTORU ---

function handleChatOrGuess(room, player, rawText) {
  const text = String(rawText || '').trim().slice(0, 70);
  if (!text || !player) return;

  if (room.phase === 'DRAWING') {
    const isDrawer = player.id === room.drawerId;
    if (isDrawer || player.hasGuessed) {
      if (containsSecretWord(text, room.secretWord)) {
        if (!player.isBot && player.ws) {
          sendJson(player.ws, {
            type: 'chat_msg',
            kind: 'bad',
            text: 'Kelimeyi sohbette yazamazsın!',
          });
        }
        return;
      }
      broadcastRoom(room, {
        type: 'chat_msg',
        kind: 'chat',
        senderId: player.id,
        senderName: player.name,
        senderColor: player.color,
        text,
        close: false,
      });
      return;
    }

    const result = checkGuess(text, room.secretWord);
    if (result === 'exact') {
      player.hasGuessed = true;
      const guessedSoFar = room.players.filter((p) => p.hasGuessed).length;
      const speedRatio = Math.max(0, room.timeLeft / Math.max(1, room.totalPhaseTime));
      const firstBonus = guessedSoFar === 1 ? 40 : guessedSoFar === 2 ? 15 : 0;
      const earned = Math.round(90 + speedRatio * 50 + firstBonus);
      const drawerEarned = 35;

      player.score += earned;
      player.turnScore += earned;

      const drawer = room.players.find((p) => p.id === room.drawerId);
      if (drawer) {
        drawer.score += drawerEarned;
        drawer.turnScore += drawerEarned;
      }

      room.solvedCount = guessedSoFar;

      broadcastRoom(room, {
        type: 'correct_guess',
        playerId: player.id,
        playerName: player.name,
        points: earned,
        players: serializePlayers(room),
      });

      // Bilen kişiye "Doğru bildin! +X", diğerlerine "<Ad> doğru bildi! +X"
      for (const p of room.players) {
        if (!p.isBot && p.ws) {
          sendJson(p.ws, {
            type: 'chat_msg',
            kind: 'correct',
            senderId: player.id,
            senderName: player.name,
            points: earned,
            text:
              p.id === player.id
                ? `Doğru bildin! +${earned}`
                : `${player.name} doğru bildi! +${earned}`,
          });
        }
      }

      if (guessedSoFar === 1 && room.timeLeft > 30) {
        room.timeLeft = 30;
      }

      syncRoomState(room);

      const nonDrawers = room.players.filter((p) => p.id !== room.drawerId);
      if (nonDrawers.length > 0 && nonDrawers.every((p) => p.hasGuessed)) {
        const endDelay = setTimeout(() => finishTurn(room), 1200);
        room.botIntervals.push(endDelay);
      }
      return;
    }

    const isClose = result === 'close';
    for (const p of room.players) {
      if (!p.isBot && p.ws) {
        sendJson(p.ws, {
          type: 'chat_msg',
          kind: 'chat',
          senderId: player.id,
          senderName: player.name,
          senderColor: player.color,
          text,
          // "yakın!" etiketi yalnızca tahmini yapan oyuncuya gösterilir
          close: isClose && p.id === player.id,
        });
      }
    }
    return;
  }

  broadcastRoom(room, {
    type: 'chat_msg',
    kind: 'chat',
    senderId: player.id,
    senderName: player.name,
    senderColor: player.color,
    text,
    close: false,
  });
}

// --- SUNUCU & WEBSOCKET ---

const httpServer = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(
      JSON.stringify({
        ok: true,
        service: 'karalama-server',
        rooms: rooms.size,
        aiPool: getPoolStatus(),
        uptime: Math.round(process.uptime()),
      })
    );
    return;
  }

  if (req.url && req.url.startsWith('/word-image')) {
    const parsedUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    const word = parsedUrl.searchParams.get('w') || '';
    getWordImage(word)
      .then((img) => {
        if (!img || !img.buffer) {
          res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
          res.end('Not found');
          return;
        }
        res.writeHead(200, {
          'Content-Type': img.contentType,
          'Content-Length': img.buffer.length,
          'Cache-Control': 'public, max-age=86400',
        });
        res.end(img.buffer);
      })
      .catch(() => {
        res.writeHead(500);
        res.end();
      });
    return;
  }

  if (req.url && req.url.startsWith('/flutter_service_worker.js')) {
    res.writeHead(200, {
      'Content-Type': 'application/javascript; charset=utf-8',
      'Cache-Control': 'no-store, no-cache, must-revalidate',
    });
    res.end(
      "self.addEventListener('install', () => self.skipWaiting());" +
      "self.addEventListener('activate', () => self.registration.unregister().then(() => self.clients.matchAll()).then(cs => cs.forEach(c => c.navigate(c.url))));"
    );
    return;
  }

  const webBuildDir = path.join(__dirname, '..', 'app', 'build', 'web');
  if (fs.existsSync(webBuildDir)) {
    const cleanUrl = (req.url || '/').split('?')[0];
    const relPath = cleanUrl === '/' ? 'index.html' : cleanUrl.replace(/^\/+/, '');
    const safePath = path.normalize(path.join(webBuildDir, relPath));
    if (
      safePath.startsWith(webBuildDir) &&
      fs.existsSync(safePath) &&
      fs.statSync(safePath).isFile()
    ) {
      const ext = path.extname(safePath).toLowerCase();
      const mimeTypes = {
        '.html': 'text/html; charset=utf-8',
        '.js': 'application/javascript; charset=utf-8',
        '.mjs': 'application/javascript; charset=utf-8',
        '.wasm': 'application/wasm',
        '.json': 'application/json; charset=utf-8',
        '.css': 'text/css; charset=utf-8',
        '.png': 'image/png',
        '.ico': 'image/x-icon',
        '.otf': 'font/otf',
        '.ttf': 'font/ttf',
      };
      res.writeHead(200, {
        'Content-Type': mimeTypes[ext] || 'application/octet-stream',
        'Cache-Control': 'no-store, no-cache, must-revalidate',
      });
      fs.createReadStream(safePath).pipe(res);
      return;
    }
  }

  res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Karalama 120FPS Gerçek Zamanlı Oyun Sunucusu Aktif.');
});

const wss = new WebSocketServer({ server: httpServer });

function removeClientFromRoom(client) {
  const room = client.room;
  if (!room) return;
  client.room = null;

  const wasDrawer = room.drawerId === client.id;
  room.players = room.players.filter((p) => p.id !== client.id);

  if (destroyRoomIfEmpty(room)) return;

  if (room.hostId === client.id) {
    const nextReal = room.players.find((p) => !p.isBot) || room.players[0];
    room.hostId = nextReal ? nextReal.id : null;
  }

  if (room.players.length < 2 && room.phase !== 'LOBBY') {
    clearRoomTimers(room);
    room.phase = 'LOBBY';
    room.drawerId = null;
    room.secretWord = '';
    room.wordMask = '';
    room.canvasHistory = [];
    syncRoomState(room);
    return;
  }

  if (wasDrawer && (room.phase === 'CHOOSING_WORD' || room.phase === 'DRAWING')) {
    room.drawerIndex -= 1;
    advanceTurn(room);
    return;
  }

  syncRoomState(room);
}

function attachClientToRoom(client, room, name, color) {
  removeClientFromRoom(client);
  client.name = String(name || 'Oyuncu').trim().slice(0, 14) || 'Oyuncu';
  client.color = Number(color) || 0xFFFFCF33;
  client.room = room;

  room.players.push({
    id: client.id,
    name: client.name,
    color: client.color,
    score: 0,
    turnScore: 0,
    hasGuessed: false,
    isReady: false,
    isBot: false,
    ws: client.ws,
  });

  if (!room.hostId) {
    room.hostId = client.id;
  }

  sendJson(client.ws, {
    type: 'joined',
    selfId: client.id,
    roomCode: room.code,
  });

  if (room.canvasHistory.length > 0 || room.activeAction) {
    const historyToSend = room.activeAction
      ? [...room.canvasHistory, room.activeAction]
      : room.canvasHistory;
    sendJson(client.ws, {
      type: 'canvas_sync',
      history: historyToSend,
    });
  }

  syncRoomState(room);
}

wss.on('connection', (ws) => {
  const client = {
    id: `p_${nextClientId++}`,
    name: 'Oyuncu',
    color: 0xFFFFCF33,
    ws,
    room: null,
  };

  sendJson(ws, { type: 'welcome', selfId: client.id });

  ws.on('message', (rawBuf) => {
    let msg;
    try {
      msg = JSON.parse(rawBuf.toString());
    } catch (_) {
      return;
    }
    if (!msg || typeof msg.type !== 'string') return;

    switch (msg.type) {
      case 'ping': {
        sendJson(ws, { type: 'pong', t: msg.t });
        break;
      }

      case 'create_room': {
        const s = msg.settings || {};
        const room = createRoom({
          category: s.category || 'Karışık',
          maxRounds: Number(s.maxRounds) || 3,
          drawTime: Number(s.drawTime) || 80,
          customWords: Array.isArray(s.customWords) ? s.customWords : [],
          maxPlayers: Number(s.maxPlayers) || 8,
        });
        attachClientToRoom(client, room, msg.name, msg.color);
        break;
      }

      case 'join_room': {
        const code = String(msg.code || '').trim().toUpperCase();
        const room = rooms.get(code);
        if (!room) {
          sendJson(ws, { type: 'error', message: 'Bu kodla bir oda bulunamadı.' });
          return;
        }
        if (room.players.length >= room.maxPlayers) {
          sendJson(ws, { type: 'error', message: 'Bu oda tamamen dolu.' });
          return;
        }
        attachClientToRoom(client, room, msg.name, msg.color);
        break;
      }

      case 'leave_room': {
        removeClientFromRoom(client);
        break;
      }

      case 'add_bot': {
        const room = client.room;
        if (!room || room.hostId !== client.id) return;
        if (room.players.length >= room.maxPlayers) return;
        const existingBots = room.players.filter((p) => p.isBot).length;
        const prof = BOT_PROFILES[existingBots % BOT_PROFILES.length];
        room.players.push({
          id: `bot_${nextClientId++}`,
          name: prof.name,
          color: prof.color,
          score: 0,
          turnScore: 0,
          hasGuessed: false,
          isReady: true,
          isBot: true,
          ws: null,
        });
        syncRoomState(room);
        break;
      }

      case 'remove_bot': {
        const room = client.room;
        if (!room || room.hostId !== client.id || room.phase !== 'LOBBY') return;
        const botIdx = room.players.findIndex((p) => p.isBot);
        if (botIdx !== -1) {
          room.players.splice(botIdx, 1);
          syncRoomState(room);
        }
        break;
      }

      case 'start_game': {
        const room = client.room;
        if (!room || room.hostId !== client.id) return;
        if (room.phase !== 'LOBBY' && room.phase !== 'GAME_OVER') return;
        if (room.players.length < 2) {
          sendJson(ws, {
            type: 'error',
            message: 'Başlamak için en az 2 oyuncu gerekli (veya Bot ekle).',
          });
          return;
        }
        startGame(room);
        break;
      }

      case 'reroll_words': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'CHOOSING_WORD') return;
        room.wordChoices = pickWordChoices(room.wordPool, room.usedWords, 3, room.wordChoices);
        const drawer = room.players.find((p) => p.id === client.id);
        sendWordChoicesToDrawer(room, drawer);
        break;
      }

      case 'pick_word': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'CHOOSING_WORD') return;
        const idx = Number(msg.index) || 0;
        selectWordAndStartDrawing(room, idx);
        break;
      }

      case 'player_ready': {
        const room = client.room;
        if (!room || room.phase !== 'TURN_END') return;
        const player = room.players.find((p) => p.id === client.id);
        if (player) {
          player.isReady = true;
          syncRoomState(room);
          if (room.players.every((p) => p.isReady)) {
            advanceTurn(room);
          }
        }
        break;
      }

      // --- 6 ÇİZİM ARACI AĞ PAKETLERİ (pen, erase, line, circle, rect, fill) ---
      case 's_start': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        const tool = ['pen', 'erase', 'line', 'circle', 'rect'].includes(msg.tool)
          ? msg.tool
          : 'pen';
        const x = +Number(msg.x || 0).toFixed(4);
        const y = +Number(msg.y || 0).toFixed(4);
        const action = {
          kind: 'stroke',
          tool,
          id: String(msg.id || ''),
          c: Number(msg.c) || 0xFF172340,
          w: Number(msg.w) || 0.012,
          pts: tool === 'pen' || tool === 'erase' ? [x, y] : [x, y, x, y],
        };
        room.activeAction = action;
        broadcastRoom(
          room,
          { type: 's_start', tool, id: action.id, c: action.c, w: action.w, x, y },
          client.id
        );
        break;
      }

      case 's_pts': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        if (!Array.isArray(msg.pts) || msg.pts.length < 2) return;
        if (room.activeAction && room.activeAction.id === msg.id) {
          room.activeAction.pts.push(...msg.pts);
        }
        broadcastRoom(room, { type: 's_pts', id: msg.id, pts: msg.pts }, client.id);
        break;
      }

      case 's_shape': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        const x = +Number(msg.x || 0).toFixed(4);
        const y = +Number(msg.y || 0).toFixed(4);
        if (room.activeAction && room.activeAction.id === msg.id && room.activeAction.pts.length >= 4) {
          room.activeAction.pts[2] = x;
          room.activeAction.pts[3] = y;
        }
        broadcastRoom(room, { type: 's_shape', id: msg.id, x, y }, client.id);
        break;
      }

      case 's_end': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        if (room.activeAction) {
          if (msg.cancel === true) {
            room.activeAction = null;
            broadcastRoom(room, { type: 's_end', id: msg.id, cancel: true }, client.id);
            return;
          }
          room.canvasHistory.push(room.activeAction);
          room.activeAction = null;
        }
        broadcastRoom(room, { type: 's_end', id: msg.id }, client.id);
        break;
      }

      case 'fill': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        const x = +Number(msg.x || 0).toFixed(4);
        const y = +Number(msg.y || 0).toFixed(4);
        const c = Number(msg.c) || 0xFF172340;
        room.canvasHistory.push({ kind: 'fill', x, y, c });
        broadcastRoom(room, { type: 'fill', x, y, c }, client.id);
        break;
      }

      case 'undo': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        if (room.canvasHistory.length > 0) {
          room.canvasHistory.pop();
          broadcastRoom(room, { type: 'undo' }, client.id);
        }
        break;
      }

      case 'clear': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        if (room.canvasHistory.length > 0) {
          room.canvasHistory.push({ kind: 'clear' });
          room.activeAction = null;
          broadcastRoom(room, { type: 'clear' }, client.id);
        }
        break;
      }

      case 'ai_draw': {
        const room = client.room;
        if (!room || room.drawerId !== client.id || room.phase !== 'DRAWING') return;
        const promptText = String(msg.prompt || '').trim();
        const apiKey = String(msg.apiKey || '').trim();

        generateAiVectorDrawing(promptText, apiKey)
          .then((layers) => {
            if (client.room !== room || room.drawerId !== client.id || room.phase !== 'DRAWING') {
              return;
            }
            const actionId = `ai_${Date.now()}`;
            room.canvasHistory.push({
              kind: 'ai',
              id: actionId,
              layers,
            });
            broadcastRoom(room, {
              type: 'ai_draw',
              id: actionId,
              layers,
              hasServerAiKey: hasConfiguredApiKey(),
            });
          })
          .catch((err) => {
            sendJson(client.ws, {
              type: 'ai_error',
              code: err.code || 'AI_ERR',
              message:
                err.code === 'NO_API_KEY'
                  ? 'Gemini API anahtarı gerekli (Bir kez girmen yeterli).'
                  : err.message || 'Çizim üretilemedi.',
            });
          });
        break;
      }

      case 'chat': {
        const room = client.room;
        if (!room) return;
        const player = room.players.find((p) => p.id === client.id);
        handleChatOrGuess(room, player, msg.text);
        break;
      }
    }
  });

  ws.on('close', () => removeClientFromRoom(client));
  ws.on('error', () => removeClientFromRoom(client));
});

httpServer.listen(PORT, '0.0.0.0', () => {
  console.log(`[Karalama Server] ws://0.0.0.0:${PORT} üzerinde çalışıyor.`);
});
