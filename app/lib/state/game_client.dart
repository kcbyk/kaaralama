import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../engine/canvas_controller.dart';
import '../models/game_models.dart';

enum SubView { lobby, join, createRoom }

class GameClient extends ChangeNotifier {
  final CanvasController canvas = CanvasController();

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;
  Timer? _toastTimer;

  String serverUrl = _defaultServerUrl();
  bool isConnecting = false;
  bool isConnected = false;

  // Lobi alt görünümü (lobby | join | createRoom)
  SubView subView = SubView.lobby;

  String selfId = '';
  String playerName = 'Elif';
  int avatarColor = 0xFFFFCF33;

  String? roomCode;
  String category = 'Karışık';
  int customWordCount = 0;
  RoomPhase phase = RoomPhase.lobby;
  int round = 1;
  int maxRounds = 3;
  int drawTime = 80;
  String? drawerId;
  String? hostId;
  String displayWord = '';
  int letterCount = 0;
  String lastDrawerName = '';
  String nextDrawerName = '';
  int solvedCount = 0;
  bool hasServerAiKey = false;
  String cachedAiApiKey = '';

  // Oyuncu şeridi gizle/göster durumu (.pstrip.off)
  bool playersStripCollapsed = false;

  List<PlayerInfo> players = const [];
  List<WordChoice> wordChoices = const [];

  final ValueNotifier<int> timeLeft = ValueNotifier<int>(0);
  final ValueNotifier<int> totalPhaseTime = ValueNotifier<int>(1);
  final ValueNotifier<List<ChatMessage>> messages = ValueNotifier<List<ChatMessage>>(const []);
  final ValueNotifier<String?> toastMessage = ValueNotifier<String?>(null);
  final ValueNotifier<int> wrongGuessShakeTick = ValueNotifier<int>(0);
  final ValueNotifier<bool> isAiGenerating = ValueNotifier<bool>(false);

  GameClient() {
    _loadSavedProfile();
  }

  bool get isInRoom => roomCode != null && roomCode!.isNotEmpty;
  bool get isDrawer => selfId.isNotEmpty && selfId == drawerId;
  bool get isHost => selfId.isNotEmpty && selfId == hostId;

  bool get hasSelfGuessed {
    for (final p in players) {
      if (p.id == selfId) return p.hasGuessed;
    }
    return false;
  }

  bool get isSelfReady {
    for (final p in players) {
      if (p.id == selfId) return p.isReady;
    }
    return false;
  }

  PlayerInfo? get currentDrawer {
    for (final p in players) {
      if (p.id == drawerId) return p;
    }
    return null;
  }

  static const String _envServerUrl = String.fromEnvironment('SERVER_URL');

  static String _defaultServerUrl() {
    if (_envServerUrl.isNotEmpty) {
      return _envServerUrl;
    }
    if (kIsWeb) {
      final host = Uri.base.host.isEmpty ? 'localhost' : Uri.base.host;
      return 'ws://$host:3001';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'ws://10.0.2.2:3001';
    }
    return 'ws://localhost:3001';
  }

  /// Sunucu üzerinden CORS sorunsuz ve önbellekli gerçek kelime fotoğrafı adresi üretir.
  String wordImageUrl(String word) {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return '';
    String httpBase = serverUrl;
    if (httpBase.startsWith('wss://')) {
      httpBase = 'https://${httpBase.substring(6)}';
    } else if (httpBase.startsWith('ws://')) {
      httpBase = 'http://${httpBase.substring(5)}';
    } else if (!httpBase.startsWith('http')) {
      httpBase = 'http://$httpBase';
    }
    if (httpBase.endsWith('/')) {
      httpBase = httpBase.substring(0, httpBase.length - 1);
    }
    return '$httpBase/word-image?w=${Uri.encodeQueryComponent(trimmed)}';
  }

  Future<void> _loadSavedProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedName = prefs.getString('karalama_nick');
      final savedColor = prefs.getInt('karalama_color');
      final savedAiKey = prefs.getString('karalama_ai_key');
      if (savedAiKey != null && savedAiKey.isNotEmpty) {
        cachedAiApiKey = savedAiKey;
      }
      bool changed = false;
      if (savedName != null && savedName.trim().isNotEmpty) {
        playerName = savedName.trim();
        changed = true;
      }
      if (savedColor != null) {
        avatarColor = savedColor;
        changed = true;
      }
      if (changed) notifyListeners();
    } catch (_) {}
  }

  Future<void> saveProfile({String? name, int? color}) async {
    if (name != null) {
      playerName = name.trim().isEmpty ? 'Oyuncu' : name.trim();
    }
    if (color != null) {
      avatarColor = color;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('karalama_nick', playerName);
      await prefs.setInt('karalama_color', avatarColor);
    } catch (_) {}
  }

  void showToast(String text) {
    _toastTimer?.cancel();
    toastMessage.value = text;
    _toastTimer = Timer(const Duration(milliseconds: 1700), () {
      toastMessage.value = null;
    });
  }

  void goSubView(SubView target) {
    if (subView == target) return;
    subView = target;
    notifyListeners();
  }

  void togglePlayersStrip() {
    playersStripCollapsed = !playersStripCollapsed;
    notifyListeners();
  }

  void updateServerUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty || trimmed == serverUrl) return;
    serverUrl = trimmed.startsWith('ws://') || trimmed.startsWith('wss://')
        ? trimmed
        : 'ws://$trimmed';
    disconnect();
    showToast('Sunucu adresi güncellendi');
  }

  Future<bool> connect() async {
    if (isConnected && _channel != null) return true;
    if (isConnecting) return false;

    isConnecting = true;
    notifyListeners();

    try {
      final uri = Uri.parse(serverUrl);
      final ch = WebSocketChannel.connect(uri);
      await ch.ready.timeout(const Duration(seconds: 4));

      _channel = ch;
      isConnected = true;
      isConnecting = false;

      _sub = ch.stream.listen(
        _onServerData,
        onDone: _handleDisconnected,
        onError: (_) {
          showToast('Sunucu bağlantısı kesildi');
          _handleDisconnected();
        },
      );

      _startPingLoop();
      notifyListeners();
      return true;
    } catch (_) {
      isConnecting = false;
      isConnected = false;
      showToast('Sunucuya bağlanılamadı ($serverUrl)');
      notifyListeners();
      return false;
    }
  }

  void disconnect() {
    _pingTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
    _handleDisconnected();
  }

  void _handleDisconnected() {
    _pingTimer?.cancel();
    isConnected = false;
    isConnecting = false;
    roomCode = null;
    phase = RoomPhase.lobby;
    players = const [];
    wordChoices = const [];
    messages.value = const [];
    canvas.resetAll();
    notifyListeners();
  }

  void _startPingLoop() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      _send({'type': 'ping', 't': DateTime.now().millisecondsSinceEpoch});
    });
  }

  void _send(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null || !isConnected) return;
    ch.sink.add(jsonEncode(payload));
  }

  // --- ODA VE OYUN İŞLEMLERİ ---

  Future<void> createRoom({
    required String categoryName,
    required int rounds,
    required int turnSeconds,
    required List<String> customWords,
  }) async {
    final ok = await connect();
    if (!ok) return;
    _send({
      'type': 'create_room',
      'name': playerName,
      'color': avatarColor,
      'settings': {
        'category': categoryName,
        'maxRounds': rounds,
        'drawTime': turnSeconds,
        'customWords': customWords,
      },
    });
  }

  Future<bool> joinRoomByCode(String code) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.length < 4) return false;
    final ok = await connect();
    if (!ok) return false;
    _send({
      'type': 'join_room',
      'code': cleanCode,
      'name': playerName,
      'color': avatarColor,
    });
    return true;
  }

  void leaveRoom() {
    _send({'type': 'leave_room'});
    roomCode = null;
    phase = RoomPhase.lobby;
    subView = SubView.lobby;
    players = const [];
    wordChoices = const [];
    messages.value = const [];
    canvas.resetAll();
    notifyListeners();
  }

  void addBot() => _send({'type': 'add_bot'});
  void removeBot() => _send({'type': 'remove_bot'});
  void startGame() => _send({'type': 'start_game'});
  void rerollWords() => _send({'type': 'reroll_words'});

  void pickWord(int index) {
    HapticFeedback.lightImpact();
    _send({'type': 'pick_word', 'index': index});
  }

  void markReady() {
    HapticFeedback.selectionClick();
    _send({'type': 'player_ready'});
  }

  void sendChatOrGuess(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _send({'type': 'chat', 'text': trimmed});
  }

  // --- ÇİZİM AĞ KOMUTLARI ---

  void sendStrokeStart(
      String id, DrawTool tool, int color, double width, double x, double y) {
    _send({
      'type': 's_start',
      'tool': tool.wireName,
      'id': id,
      'c': color,
      'w': width,
      'x': x,
      'y': y,
    });
  }

  void sendStrokePoints(String id, List<double> flatPoints) {
    _send({
      'type': 's_pts',
      'id': id,
      'pts': flatPoints,
    });
  }

  void sendShapeUpdate(String id, double x, double y) {
    _send({
      'type': 's_shape',
      'id': id,
      'x': x,
      'y': y,
    });
  }

  void sendStrokeEnd(String id, {bool cancel = false}) {
    _send({
      'type': 's_end',
      'id': id,
      if (cancel) 'cancel': true,
    });
  }

  void sendFill(double x, double y, int color) {
    _send({'type': 'fill', 'x': x, 'y': y, 'c': color});
  }

  void undoCanvas() {
    if (!isDrawer || phase != RoomPhase.drawing) return;
    final didUndo = canvas.undo();
    if (!didUndo) {
      showToast('Geri alınacak çizgi yok');
      return;
    }
    HapticFeedback.selectionClick();
    _send({'type': 'undo'});
  }

  void clearCanvas() {
    if (!isDrawer || phase != RoomPhase.drawing) return;
    final didClear = canvas.clearUndoable();
    if (!didClear) return;
    HapticFeedback.mediumImpact();
    showToast('Tuval temizlendi');
    _send({'type': 'clear'});
  }

  Future<void> requestAiDraw(String prompt, {String? apiKey}) async {
    if (!isDrawer || phase != RoomPhase.drawing) return;
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) return;

    final keyToUse = (apiKey != null && apiKey.trim().isNotEmpty)
        ? apiKey.trim()
        : cachedAiApiKey;

    if (apiKey != null && apiKey.trim().isNotEmpty) {
      cachedAiApiKey = apiKey.trim();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('karalama_ai_key', cachedAiApiKey);
      } catch (_) {}
    }

    isAiGenerating.value = true;
    _send({
      'type': 'ai_draw',
      'prompt': cleanPrompt,
      if (keyToUse.isNotEmpty) 'apiKey': keyToUse,
    });
  }

  // --- SUNUCU MESAJLARI ---

  void _onServerData(dynamic rawData) {
    if (rawData is! String) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(rawData) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    final type = msg['type']?.toString();
    switch (type) {
      case 'welcome':
        selfId = msg['selfId']?.toString() ?? selfId;
        break;

      case 'joined':
        selfId = msg['selfId']?.toString() ?? selfId;
        roomCode = msg['roomCode']?.toString();
        subView = SubView.lobby;
        messages.value = const [];
        canvas.resetAll();
        notifyListeners();
        break;

      case 'error':
        showToast(msg['message']?.toString() ?? 'Bir hata oluştu');
        notifyListeners();
        break;

      case 'room_state':
        final prevPhase = phase;
        final nextPhase = RoomPhase.fromServer(msg['phase']?.toString());

        // Tur biterken çizimin küçük resmini sonuç ekranı için sakla
        if (prevPhase == RoomPhase.drawing &&
            (nextPhase == RoomPhase.turnEnd || nextPhase == RoomPhase.gameOver)) {
          canvas.snapshotTurnArt();
        }
        if (prevPhase != nextPhase && nextPhase == RoomPhase.drawing) {
          messages.value = const [];
        }

        roomCode = msg['code']?.toString() ?? roomCode;
        category = msg['category']?.toString() ?? category;
        customWordCount = (msg['customWordCount'] as num?)?.toInt() ?? 0;
        phase = nextPhase;
        round = (msg['round'] as num?)?.toInt() ?? 1;
        maxRounds = (msg['maxRounds'] as num?)?.toInt() ?? 3;
        drawTime = (msg['drawTime'] as num?)?.toInt() ?? 80;
        drawerId = msg['drawerId']?.toString();
        hostId = msg['hostId']?.toString();
        displayWord = msg['word']?.toString() ?? '';
        letterCount = (msg['letterCount'] as num?)?.toInt() ?? 0;
        lastDrawerName = msg['lastDrawerName']?.toString() ?? '';
        nextDrawerName = msg['nextDrawerName']?.toString() ?? '';
        solvedCount = (msg['solvedCount'] as num?)?.toInt() ?? 0;
        hasServerAiKey = msg['hasServerAiKey'] == true;
        if (phase != RoomPhase.drawing) {
          isAiGenerating.value = false;
        }

        totalPhaseTime.value = ((msg['totalPhaseTime'] as num?)?.toInt() ?? 1).clamp(1, 300);
        timeLeft.value = (msg['timeLeft'] as num?)?.toInt() ?? 0;

        final rawPlayers = msg['players'];
        if (rawPlayers is List) {
          players = rawPlayers
              .whereType<Map>()
              .map((m) => PlayerInfo.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        }
        notifyListeners();
        break;

      case 'tick':
        timeLeft.value = (msg['timeLeft'] as num?)?.toInt() ?? 0;
        final mask = msg['wordMask']?.toString();
        if (!isDrawer &&
            !hasSelfGuessed &&
            phase == RoomPhase.drawing &&
            mask != null &&
            mask != displayWord) {
          displayWord = mask;
          notifyListeners();
        }
        break;

      case 'word_choices':
        final raw = msg['choices'];
        if (raw is List) {
          wordChoices = raw
              .whereType<Map>()
              .map((m) => WordChoice.fromJson(Map<String, dynamic>.from(m)))
              .toList();
          HapticFeedback.selectionClick();
          notifyListeners();
        }
        break;

      case 'reset_canvas':
        canvas.resetAll();
        break;

      case 's_start':
        canvas.startStroke(
          id: msg['id']?.toString() ?? '',
          tool: DrawTool.fromWire(msg['tool']?.toString()),
          colorValue: (msg['c'] as num?)?.toInt() ?? 0xFF172340,
          normalizedWidth: (msg['w'] as num?)?.toDouble() ?? 0.0235,
          normalizedPoint: Offset(
            (msg['x'] as num?)?.toDouble() ?? 0.0,
            (msg['y'] as num?)?.toDouble() ?? 0.0,
          ),
        );
        break;

      case 's_pts':
        final rawPts = msg['pts'];
        if (rawPts is List && rawPts.length >= 2) {
          final offsets = <Offset>[];
          for (int i = 0; i + 1 < rawPts.length; i += 2) {
            offsets.add(
              Offset(
                (rawPts[i] as num).toDouble(),
                (rawPts[i + 1] as num).toDouble(),
              ),
            );
          }
          canvas.appendStrokePoints(msg['id']?.toString() ?? '', offsets);
        }
        break;

      case 's_shape':
        canvas.updateShapeEndpoint(
          msg['id']?.toString() ?? '',
          Offset(
            (msg['x'] as num?)?.toDouble() ?? 0.0,
            (msg['y'] as num?)?.toDouble() ?? 0.0,
          ),
        );
        break;

      case 's_end':
        canvas.endStroke(
          msg['id']?.toString(),
          cancel: msg['cancel'] == true,
        );
        break;

      case 'fill':
        canvas.applyFill(
          x: (msg['x'] as num?)?.toDouble() ?? 0.5,
          y: (msg['y'] as num?)?.toDouble() ?? 0.5,
          colorValue: (msg['c'] as num?)?.toInt() ?? 0xFF172340,
        );
        break;

      case 'undo':
        canvas.undo();
        break;

      case 'clear':
        canvas.clearUndoable();
        break;

      case 'ai_draw':
        isAiGenerating.value = false;
        if (msg['hasServerAiKey'] == true) {
          hasServerAiKey = true;
        }
        final rawLayers = msg['layers'];
        if (rawLayers is List && rawLayers.isNotEmpty) {
          HapticFeedback.mediumImpact();
          canvas.playAiDrawingAnimated(
            msg['id']?.toString() ?? 'ai',
            rawLayers,
          );
        }
        break;

      case 'ai_error':
        isAiGenerating.value = false;
        if (msg['code'] == 'INVALID_API_KEY') {
          hasServerAiKey = false;
          cachedAiApiKey = '';
        }
        showToast(msg['message']?.toString() ?? 'AI çizimi yapılamadı');
        notifyListeners();
        break;

      case 'canvas_sync':
        final hist = msg['history'];
        if (hist is List) {
          canvas.syncHistoryFromServer(hist);
        }
        break;

      case 'correct_guess':
        final pid = msg['playerId']?.toString();
        if (pid == selfId) {
          HapticFeedback.heavyImpact();
        } else {
          HapticFeedback.lightImpact();
        }
        final rawPlayers = msg['players'];
        if (rawPlayers is List) {
          players = rawPlayers
              .whereType<Map>()
              .map((m) => PlayerInfo.fromJson(Map<String, dynamic>.from(m)))
              .toList();
          notifyListeners();
        }
        break;

      case 'chat_msg':
        final kind = ChatMessage.parseKind(msg['kind']?.toString());
        final senderId = msg['senderId']?.toString();
        if (kind == ChatKind.chat && senderId == selfId) {
          wrongGuessShakeTick.value += 1;
          HapticFeedback.selectionClick();
        }
        final chatMsg = ChatMessage(
          kind: kind,
          senderId: senderId,
          senderName: msg['senderName']?.toString(),
          senderColor: (msg['senderColor'] as num?)?.toInt() ?? 0xFF8DB4FF,
          text: msg['text']?.toString() ?? '',
          close: msg['close'] == true,
        );
        final updated = List<ChatMessage>.from(messages.value)..add(chatMsg);
        if (updated.length > 60) {
          updated.removeRange(0, updated.length - 60);
        }
        messages.value = updated;
        break;
    }
  }

  @override
  void dispose() {
    _pingTimer?.cancel();
    _toastTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    canvas.dispose();
    timeLeft.dispose();
    totalPhaseTime.dispose();
    messages.dispose();
    toastMessage.dispose();
    wrongGuessShakeTick.dispose();
    isAiGenerating.dispose();
    super.dispose();
  }
}
