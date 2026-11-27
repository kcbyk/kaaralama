import 'dart:ui' as ui;

enum RoomPhase {
  lobby,
  choosingWord,
  drawing,
  turnEnd,
  gameOver;

  static RoomPhase fromServer(String? raw) {
    switch (raw) {
      case 'CHOOSING_WORD':
        return RoomPhase.choosingWord;
      case 'DRAWING':
        return RoomPhase.drawing;
      case 'TURN_END':
        return RoomPhase.turnEnd;
      case 'GAME_OVER':
        return RoomPhase.gameOver;
      default:
        return RoomPhase.lobby;
    }
  }
}

enum DrawTool {
  pen('pen'),
  line('line'),
  circle('circle'),
  rect('rect'),
  fill('fill'),
  erase('erase');

  final String wireName;
  const DrawTool(this.wireName);

  bool get isFreehand => this == DrawTool.pen || this == DrawTool.erase;
  bool get isShape =>
      this == DrawTool.line || this == DrawTool.circle || this == DrawTool.rect;

  static DrawTool fromWire(String? raw) {
    for (final t in DrawTool.values) {
      if (t.wireName == raw) return t;
    }
    return DrawTool.pen;
  }
}

class PlayerInfo {
  final String id;
  final String name;
  final int color;
  final int score;
  final int turnScore;
  final bool hasGuessed;
  final bool isReady;
  final bool isBot;
  final bool isHost;
  final bool isDrawer;

  const PlayerInfo({
    required this.id,
    required this.name,
    required this.color,
    required this.score,
    required this.turnScore,
    required this.hasGuessed,
    required this.isReady,
    required this.isBot,
    required this.isHost,
    required this.isDrawer,
  });

  factory PlayerInfo.fromJson(Map<String, dynamic> json) {
    return PlayerInfo(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Oyuncu',
      color: (json['color'] as num?)?.toInt() ?? 0xFFFFCF33,
      score: (json['score'] as num?)?.toInt() ?? 0,
      turnScore: (json['turnScore'] as num?)?.toInt() ?? 0,
      hasGuessed: json['hasGuessed'] == true,
      isReady: json['isReady'] == true,
      isBot: json['isBot'] == true,
      isHost: json['isHost'] == true,
      isDrawer: json['isDrawer'] == true,
    );
  }
}

class WordChoice {
  final String word;
  final int letterCount;

  const WordChoice({
    required this.word,
    required this.letterCount,
  });

  factory WordChoice.fromJson(Map<String, dynamic> json) {
    final w = json['word']?.toString() ?? '';
    return WordChoice(
      word: w,
      letterCount:
          (json['letterCount'] as num?)?.toInt() ?? w.replaceAll(' ', '').length,
    );
  }
}

enum ChatKind { chat, correct, bad }

class ChatMessage {
  final ChatKind kind;
  final String? senderId;
  final String? senderName;
  final int senderColor;
  final String text;
  final bool close;

  const ChatMessage({
    required this.kind,
    this.senderId,
    this.senderName,
    this.senderColor = 0xFF8DB4FF,
    required this.text,
    this.close = false,
  });

  static ChatKind parseKind(String? raw) {
    switch (raw) {
      case 'correct':
        return ChatKind.correct;
      case 'bad':
        return ChatKind.bad;
      default:
        return ChatKind.chat;
    }
  }
}

sealed class CanvasAction {}

class StrokeAction extends CanvasAction {
  final String id;
  final DrawTool tool;
  final int colorValue;
  final double normalizedWidth;
  final List<ui.Offset> points;

  // Her karede yeniden Path hesaplamamak için önbellek (Sıfır takılma / 120 FPS!)
  ui.Path? cachedPath;
  ui.Size? cachedSize;
  int cachedPointCount = 0;

  StrokeAction({
    required this.id,
    required this.tool,
    required this.colorValue,
    required this.normalizedWidth,
    required this.points,
  });

  void invalidatePathCache() {
    cachedPath = null;
    cachedPointCount = 0;
  }
}

class FillAction extends CanvasAction {
  final double x;
  final double y;
  final int colorValue;
  ui.Image? cachedSnapshot;

  FillAction({
    required this.x,
    required this.y,
    required this.colorValue,
    this.cachedSnapshot,
  });
}

class ClearAction extends CanvasAction {}

class AiLayer {
  final String kind; // 'path' | 'ellipse' | 'rect' | 'line'
  final String? d;
  final double cx, cy, rx, ry;
  final double x, y, w, h, r;
  final double x1, y1, x2, y2;
  final int? fillColor;
  final int? strokeColor;
  final double strokeWidth;
  final double opacity;

  ui.Path? cachedPath;
  ui.Size? cachedSize;

  AiLayer({
    required this.kind,
    this.d,
    this.cx = 0,
    this.cy = 0,
    this.rx = 0,
    this.ry = 0,
    this.x = 0,
    this.y = 0,
    this.w = 0,
    this.h = 0,
    this.r = 0,
    this.x1 = 0,
    this.y1 = 0,
    this.x2 = 0,
    this.y2 = 0,
    this.fillColor,
    this.strokeColor,
    this.strokeWidth = 7.0,
    this.opacity = 1.0,
  });

  static int? _parseHexColor(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'none' || s.toLowerCase() == 'transparent') {
      return null;
    }
    final hex = s.startsWith('#') ? s.substring(1) : s;
    if (hex.length == 6) {
      final rgb = int.tryParse(hex, radix: 16);
      return rgb != null ? (0xFF000000 | rgb) : null;
    }
    if (hex.length == 3) {
      final r = hex[0], g = hex[1], b = hex[2];
      final rgb = int.tryParse('$r$r$g$g$b$b', radix: 16);
      return rgb != null ? (0xFF000000 | rgb) : null;
    }
    if (hex.length == 8) {
      return int.tryParse(hex, radix: 16);
    }
    return null;
  }

  factory AiLayer.fromJson(Map<String, dynamic> json) {
    return AiLayer(
      kind: json['kind']?.toString() ?? 'path',
      d: json['d']?.toString(),
      cx: (json['cx'] as num?)?.toDouble() ?? 0,
      cy: (json['cy'] as num?)?.toDouble() ?? 0,
      rx: (json['rx'] as num?)?.toDouble() ?? 0,
      ry: (json['ry'] as num?)?.toDouble() ?? 0,
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      w: (json['w'] as num?)?.toDouble() ?? 0,
      h: (json['h'] as num?)?.toDouble() ?? 0,
      r: (json['r'] as num?)?.toDouble() ?? 0,
      x1: (json['x1'] as num?)?.toDouble() ?? 0,
      y1: (json['y1'] as num?)?.toDouble() ?? 0,
      x2: (json['x2'] as num?)?.toDouble() ?? 0,
      y2: (json['y2'] as num?)?.toDouble() ?? 0,
      fillColor: _parseHexColor(json['fill']),
      strokeColor: _parseHexColor(json['stroke']),
      strokeWidth: ((json['strokeWidth'] as num?)?.toDouble() ?? 7.0).clamp(1.0, 40.0),
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.05, 1.0),
    );
  }
}

class AiDrawingAction extends CanvasAction {
  final String id;
  final List<AiLayer> layers;
  int visibleCount;

  AiDrawingAction({
    required this.id,
    required this.layers,
    int? visibleCount,
  }) : visibleCount = visibleCount ?? layers.length;
}
