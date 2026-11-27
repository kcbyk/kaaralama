import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/game_models.dart';
import 'svg_path_parser.dart';

/// Ultra Akıcı 120 FPS Çizim Motoru:
/// - Çizim esnasında hiçbir WebGL `toImage` takılması yapmaz; her `StrokeAction` kendi `ui.Path`
///   nesnesini önbellekte tutar ve `CustomPainter` doğrudan GPU üzerinden pürüzsüzce çizer.
/// - Daire aracı `Rect.fromPoints` üzerinde `drawOval` kullanarak her yöne hem tam daire hem de
///   perspektif elips çizilmesini sağlar.
/// - Kare aracı `Rect.fromPoints` ile sol-üst, sağ-üst, sol-alt, sağ-alt tüm yönlere eksiksiz çizilir.
class CanvasController extends ChangeNotifier {
  static const int fillBufWidth = 640;
  static const int fillBufHeight = 560;

  final List<CanvasAction> _history = [];
  StrokeAction? _activeStroke;
  ui.Image? _lastTurnImage;
  Timer? _aiAnimTimer;
  bool _isDisposed = false;
  int _fillGeneration = 0;

  final ValueNotifier<DrawTool> selectedTool = ValueNotifier<DrawTool>(DrawTool.pen);
  final ValueNotifier<int> selectedColor = ValueNotifier<int>(0xFFE5484D);
  final ValueNotifier<double> selectedWidth = ValueNotifier<double>(0.022);

  List<CanvasAction> get history => _history;
  StrokeAction? get activeStroke => _activeStroke;
  ui.Image? get lastTurnImage => _lastTurnImage;
  bool get hasStrokes => _history.isNotEmpty || _activeStroke != null;

  void startStroke({
    required String id,
    required DrawTool tool,
    required int colorValue,
    required double normalizedWidth,
    required Offset normalizedPoint,
  }) {
    if (_activeStroke != null) {
      endStroke(_activeStroke!.id);
    }
    final pt = _clampOffset(normalizedPoint);
    _activeStroke = StrokeAction(
      id: id,
      tool: tool,
      colorValue: tool == DrawTool.erase ? 0xFFFFFFFF : colorValue,
      normalizedWidth: normalizedWidth,
      points: tool.isShape ? [pt, pt] : [pt],
    );
    _safeNotify();
  }

  void appendStrokePoints(String id, List<Offset> points) {
    final active = _activeStroke;
    if (active == null || active.id != id || points.isEmpty) return;

    if (active.tool.isShape) {
      active.points[1] = _clampOffset(points.last);
      active.invalidatePathCache();
      _safeNotify();
      return;
    }

    bool added = false;
    for (final pt in points) {
      final clamped = _clampOffset(pt);
      if (active.points.isNotEmpty) {
        final last = active.points.last;
        final dx = clamped.dx - last.dx;
        final dy = clamped.dy - last.dy;
        if ((dx * dx + dy * dy) < 0.0000002) continue;
      }
      active.points.add(clamped);
      added = true;
    }
    if (added) {
      _safeNotify();
    }
  }

  void updateShapeEndpoint(String id, Offset endPoint) {
    final active = _activeStroke;
    if (active == null || active.id != id || active.points.length < 2) return;
    active.points[1] = _clampOffset(endPoint);
    active.invalidatePathCache();
    _safeNotify();
  }

  void endStroke(String? id, {bool cancel = false}) {
    final active = _activeStroke;
    if (active == null) return;
    if (id != null && active.id != id) return;

    _activeStroke = null;
    if (cancel) {
      _safeNotify();
      return;
    }

    active.invalidatePathCache();
    _history.add(active);
    _safeNotify();
  }

  Future<void> applyFill({
    required double x,
    required double y,
    required int colorValue,
  }) async {
    if (_activeStroke != null) {
      endStroke(_activeStroke!.id);
    }

    final nx = x.clamp(0.0, 0.9999);
    final ny = y.clamp(0.0, 0.9999);
    final gen = ++_fillGeneration;

    final currentImg = await _rasterizeHistoryUpTo(_history.length);
    if (_isDisposed || gen != _fillGeneration) {
      currentImg.dispose();
      return;
    }

    final byteData = await currentImg.toByteData(format: ui.ImageByteFormat.rawRgba);
    currentImg.dispose();
    if (byteData == null || _isDisposed || gen != _fillGeneration) return;

    final pixels = Uint8List.fromList(byteData.buffer.asUint8List());
    final startX = (nx * fillBufWidth).floor().clamp(0, fillBufWidth - 1);
    final startY = (ny * fillBufHeight).floor().clamp(0, fillBufHeight - 1);

    final changed = _scanlineFloodFill(
      pixels: pixels,
      width: fillBufWidth,
      height: fillBufHeight,
      startX: startX,
      startY: startY,
      fillColorValue: colorValue,
    );

    if (!changed) return;

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      fillBufWidth,
      fillBufHeight,
      ui.PixelFormat.rgba8888,
      (ui.Image img) => completer.complete(img),
    );
    final filledImg = await completer.future;
    if (_isDisposed || gen != _fillGeneration) {
      filledImg.dispose();
      return;
    }

    _history.add(
      FillAction(
        x: nx,
        y: ny,
        colorValue: colorValue,
        cachedSnapshot: filledImg,
      ),
    );
    _safeNotify();
  }

  bool undo() {
    if (_activeStroke != null) {
      _activeStroke = null;
      _safeNotify();
      return true;
    }
    if (_history.isEmpty) return false;

    _fillGeneration++;
    final removed = _history.removeLast();
    if (removed is FillAction) {
      _disposeLater(removed.cachedSnapshot);
    }
    _safeNotify();
    return true;
  }

  bool clearUndoable() {
    if (_history.isEmpty && _activeStroke == null) return false;
    _fillGeneration++;
    _activeStroke = null;
    _history.add(ClearAction());
    _safeNotify();
    return true;
  }

  Future<void> snapshotTurnArt() async {
    final prev = _lastTurnImage;
    if (_history.isEmpty) {
      _lastTurnImage = null;
      _disposeLater(prev);
      return;
    }
    final img = await _rasterizeHistoryUpTo(_history.length);
    if (_isDisposed) {
      img.dispose();
      return;
    }
    _lastTurnImage = img;
    _disposeLater(prev);
    _safeNotify();
  }

  void resetAll() {
    _fillGeneration++;
    _activeStroke = null;
    for (final item in _history) {
      if (item is FillAction) {
        _disposeLater(item.cachedSnapshot);
      }
    }
    _history.clear();
    _safeNotify();
  }

  Future<void> syncHistoryFromServer(List<dynamic> rawHistory) async {
    resetAll();
    for (final item in rawHistory) {
      if (item is! Map) continue;
      final kind = item['kind']?.toString();
      if (kind == 'clear') {
        clearUndoable();
      } else if (kind == 'stroke') {
        final rawPts = item['pts'];
        if (rawPts is! List || rawPts.length < 2) continue;
        final pts = <Offset>[];
        for (int i = 0; i + 1 < rawPts.length; i += 2) {
          pts.add(
            _clampOffset(
              Offset(
                (rawPts[i] as num).toDouble(),
                (rawPts[i + 1] as num).toDouble(),
              ),
            ),
          );
        }
        final tool = DrawTool.fromWire(item['tool']?.toString());
        _history.add(
          StrokeAction(
            id: item['id']?.toString() ?? '',
            tool: tool,
            colorValue: tool == DrawTool.erase
                ? 0xFFFFFFFF
                : ((item['c'] as num?)?.toInt() ?? 0xFF172340),
            normalizedWidth: (item['w'] as num?)?.toDouble() ?? 0.022,
            points: pts,
          ),
        );
      } else if (kind == 'fill') {
        await applyFill(
          x: (item['x'] as num?)?.toDouble() ?? 0.5,
          y: (item['y'] as num?)?.toDouble() ?? 0.5,
          colorValue: (item['c'] as num?)?.toInt() ?? 0xFF172340,
        );
      } else if (kind == 'ai') {
        final rawLayers = item['layers'];
        if (rawLayers is List && rawLayers.isNotEmpty) {
          final parsed = rawLayers
              .whereType<Map>()
              .map((m) => AiLayer.fromJson(Map<String, dynamic>.from(m)))
              .toList();
          _history.add(
            AiDrawingAction(
              id: item['id']?.toString() ?? '',
              layers: parsed,
              visibleCount: parsed.length,
            ),
          );
        }
      }
    }
    _safeNotify();
  }

  /// Gemini 2.5 Flash tarafından üretilen katmanları tuvalde canlı sanatçı animasyonuyla çizer!
  void playAiDrawingAnimated(String id, List<dynamic> rawLayers) {
    final parsed = rawLayers
        .whereType<Map>()
        .map((m) => AiLayer.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    if (parsed.isEmpty) return;

    _aiAnimTimer?.cancel();
    final action = AiDrawingAction(
      id: id,
      layers: parsed,
      visibleCount: 1,
    );
    _history.add(action);
    _safeNotify();

    _aiAnimTimer = Timer.periodic(const Duration(milliseconds: 28), (timer) {
      if (_isDisposed || !_history.contains(action)) {
        timer.cancel();
        return;
      }
      if (action.visibleCount >= action.layers.length) {
        timer.cancel();
        return;
      }
      action.visibleCount++;
      _safeNotify();
    });
  }

  Future<ui.Image> _rasterizeHistoryUpTo(int endIdx) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(fillBufWidth.toDouble(), fillBufHeight.toDouble());
    paintActionList(canvas, size, _history, endIdx, null);
    final picture = recorder.endRecording();
    final img = await picture.toImage(fillBufWidth, fillBufHeight);
    picture.dispose();
    return img;
  }

  /// En son ClearAction veya FillAction kontrol noktasından başlayarak yalnızca görünür katmanı çizer.
  static void paintActionList(
    Canvas canvas,
    Size size,
    List<CanvasAction> history,
    int historyEnd,
    StrokeAction? active,
  ) {
    final dstRect = Offset.zero & size;
    canvas.drawRect(dstRect, _whiteBgPaint);

    int startIdx = 0;
    ui.Image? baseFillImg;
    final limit = historyEnd.clamp(0, history.length);

    for (int i = limit - 1; i >= 0; i--) {
      final act = history[i];
      if (act is ClearAction) {
        startIdx = i + 1;
        baseFillImg = null;
        break;
      }
      if (act is FillAction && act.cachedSnapshot != null) {
        startIdx = i + 1;
        baseFillImg = act.cachedSnapshot;
        break;
      }
    }

    if (baseFillImg != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        baseFillImg.width.toDouble(),
        baseFillImg.height.toDouble(),
      );
      canvas.drawImageRect(baseFillImg, src, dstRect, _fillImgPaint);
    }

    for (int i = startIdx; i < limit; i++) {
      final act = history[i];
      if (act is StrokeAction) {
        drawStrokeOrShape(canvas, size, act, useCache: true);
      } else if (act is AiDrawingAction) {
        drawAiAction(canvas, size, act);
      }
    }

    if (active != null) {
      drawStrokeOrShape(canvas, size, active, useCache: false);
    }
  }

  static final Paint _whiteBgPaint = Paint()..color = Colors.white;
  static final Paint _fillImgPaint = Paint()..filterQuality = FilterQuality.low;

  static void drawStrokeOrShape(
    Canvas canvas,
    Size size,
    StrokeAction stroke, {
    bool useCache = true,
  }) {
    final pts = stroke.points;
    if (pts.isEmpty) return;

    final strokePx = (stroke.normalizedWidth * size.width).clamp(1.5, 80.0);
    final paint = Paint()
      ..color = Color(stroke.colorValue)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokePx;

    // 1. DÜZ ÇİZGİ (Her yöne)
    if (stroke.tool == DrawTool.line && pts.length >= 2) {
      final p0 = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
      final p1 = Offset(pts[1].dx * size.width, pts[1].dy * size.height);
      canvas.drawLine(p0, p1, paint);
      return;
    }

    // 2. DAİRE & PERSPEKTİF ELİPS (Her yöne sürüklenebilir, perspektif oval + tam daire destekli!)
    if (stroke.tool == DrawTool.circle && pts.length >= 2) {
      final p0 = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
      final p1 = Offset(pts[1].dx * size.width, pts[1].dy * size.height);
      final rect = Rect.fromPoints(p0, p1);
      if (rect.width > 1.0 || rect.height > 1.0) {
        canvas.drawOval(rect, paint);
      }
      return;
    }

    // 3. KARE / DİKDÖRTGEN (Sol-üst, sağ-üst, sol-alt, sağ-alt tüm 4 yöne eksiksiz çizilir!)
    if (stroke.tool == DrawTool.rect && pts.length >= 2) {
      final p0 = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
      final p1 = Offset(pts[1].dx * size.width, pts[1].dy * size.height);
      final rect = Rect.fromPoints(p0, p1);
      if (rect.width > 1.0 || rect.height > 1.0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          paint,
        );
      }
      return;
    }

    // 4. SERBEST KALEM & SİLGİ (Önbellekli Path ile sıfır hesaplama maliyeti)
    double totalLenSq = 0;
    for (int i = 1; i < pts.length; i++) {
      final dx = (pts[i].dx - pts[i - 1].dx) * size.width;
      final dy = (pts[i].dy - pts[i - 1].dy) * size.height;
      totalLenSq += dx * dx + dy * dy;
      if (totalLenSq >= 1.0) break;
    }

    if (pts.length == 1 || totalLenSq < 1.0) {
      final p0 = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
      canvas.drawCircle(
        p0,
        strokePx * 0.5,
        Paint()
          ..color = Color(stroke.colorValue)
          ..isAntiAlias = true
          ..style = PaintingStyle.fill,
      );
      return;
    }

    if (useCache &&
        stroke.cachedPath != null &&
        stroke.cachedSize == size &&
        stroke.cachedPointCount == pts.length) {
      canvas.drawPath(stroke.cachedPath!, paint);
      return;
    }

    final path = Path();
    final first = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
    path.moveTo(first.dx, first.dy);

    if (pts.length == 2) {
      final second = Offset(pts[1].dx * size.width, pts[1].dy * size.height);
      path.lineTo(second.dx, second.dy);
    } else {
      for (int i = 1; i < pts.length - 1; i++) {
        final curr = Offset(pts[i].dx * size.width, pts[i].dy * size.height);
        final next = Offset(pts[i + 1].dx * size.width, pts[i + 1].dy * size.height);
        final mid = Offset((curr.dx + next.dx) * 0.5, (curr.dy + next.dy) * 0.5);
        path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
      }
      final last = Offset(pts.last.dx * size.width, pts.last.dy * size.height);
      path.lineTo(last.dx, last.dy);
    }

    if (useCache) {
      stroke.cachedPath = path;
      stroke.cachedSize = size;
      stroke.cachedPointCount = pts.length;
    }

    canvas.drawPath(path, paint);
  }

  static bool _scanlineFloodFill({
    required Uint8List pixels,
    required int width,
    required int height,
    required int startX,
    required int startY,
    required int fillColorValue,
  }) {
    final fillR = (fillColorValue >> 16) & 0xFF;
    final fillG = (fillColorValue >> 8) & 0xFF;
    final fillB = fillColorValue & 0xFF;

    final startIdx = (startY * width + startX) * 4;
    final targetR = pixels[startIdx];
    final targetG = pixels[startIdx + 1];
    final targetB = pixels[startIdx + 2];

    if ((targetR - fillR).abs() + (targetG - fillG).abs() + (targetB - fillB).abs() < 12) {
      return false;
    }

    bool near(int pIdx) {
      final i = pIdx * 4;
      return (pixels[i] - targetR).abs() +
              (pixels[i + 1] - targetG).abs() +
              (pixels[i + 2] - targetB).abs() <
          90;
    }

    void setPixel(int pIdx) {
      final i = pIdx * 4;
      pixels[i] = fillR;
      pixels[i + 1] = fillG;
      pixels[i + 2] = fillB;
      pixels[i + 3] = 255;
    }

    final seen = Uint8List(width * height);
    final stack = Int32List(width * height);
    int sp = 0;

    final seed = startY * width + startX;
    stack[sp++] = seed;

    while (sp > 0) {
      final curr = stack[--sp];
      final y = curr ~/ width;
      int x = curr % width;

      while (x >= 0 && seen[y * width + x] == 0 && near(y * width + x)) {
        x--;
      }
      x++;
      bool up = false;
      bool dn = false;

      while (x < width && seen[y * width + x] == 0 && near(y * width + x)) {
        final k = y * width + x;
        seen[k] = 1;
        setPixel(k);

        if (y > 0) {
          final u = seen[k - width] == 0 && near(k - width);
          if (u && !up) {
            stack[sp++] = k - width;
          } else if (!u && seen[k - width] == 0) {
            setPixel(k - width);
          }
          up = u;
        }
        if (y < height - 1) {
          final v = seen[k + width] == 0 && near(k + width);
          if (v && !dn) {
            stack[sp++] = k + width;
          } else if (!v && seen[k + width] == 0) {
            setPixel(k + width);
          }
          dn = v;
        }
        x++;
      }
    }

    return true;
  }

  void _disposeLater(ui.Image? img) {
    if (img == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      img.dispose();
    });
  }

  Offset _clampOffset(Offset pt) {
    return Offset(pt.dx.clamp(0.0, 1.0), pt.dy.clamp(0.0, 1.0));
  }

  void _safeNotify() {
    if (!_isDisposed) notifyListeners();
  }

  static void drawAiAction(Canvas canvas, Size size, AiDrawingAction action) {
    if (size.width <= 0 || size.height <= 0) return;
    final sx = size.width / SvgPathParser.virtualW;
    final sy = size.height / SvgPathParser.virtualH;
    final scaleAvg = (sx + sy) * 0.5;

    final end = action.visibleCount.clamp(0, action.layers.length);
    for (int i = 0; i < end; i++) {
      final layer = action.layers[i];

      if (layer.kind == 'line') {
        if (layer.strokeColor == null) continue;
        final c = Color(layer.strokeColor!).withValues(alpha: layer.opacity);
        canvas.drawLine(
          Offset(layer.x1 * sx, layer.y1 * sy),
          Offset(layer.x2 * sx, layer.y2 * sy),
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true
            ..strokeWidth = (layer.strokeWidth * scaleAvg).clamp(1.2, 48.0),
        );
        continue;
      }

      Path shapePath;
      if (layer.cachedPath != null && layer.cachedSize == size) {
        shapePath = layer.cachedPath!;
      } else {
        switch (layer.kind) {
          case 'ellipse':
            final rx = (layer.rx > 0 ? layer.rx : layer.r) * sx;
            final ry = (layer.ry > 0 ? layer.ry : layer.r) * sy;
            shapePath = Path()
              ..addOval(
                Rect.fromCenter(
                  center: Offset(layer.cx * sx, layer.cy * sy),
                  width: rx * 2,
                  height: ry * 2,
                ),
              );
            break;

          case 'rect':
            final rect = Rect.fromLTWH(
              layer.x * sx,
              layer.y * sy,
              layer.w * sx,
              layer.h * sy,
            );
            shapePath = Path()
              ..addRRect(
                RRect.fromRectAndRadius(rect, Radius.circular(layer.r * scaleAvg)),
              );
            break;

          default:
            shapePath = SvgPathParser.parse(layer.d ?? '', size);
            break;
        }
        layer.cachedPath = shapePath;
        layer.cachedSize = size;
      }

      if (layer.fillColor != null) {
        canvas.drawPath(
          shapePath,
          Paint()
            ..color = Color(layer.fillColor!).withValues(alpha: layer.opacity)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      }

      if (layer.strokeColor != null && layer.strokeWidth > 0) {
        canvas.drawPath(
          shapePath,
          Paint()
            ..color = Color(layer.strokeColor!).withValues(alpha: layer.opacity)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true
            ..strokeWidth = (layer.strokeWidth * scaleAvg).clamp(1.2, 48.0),
        );
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _aiAnimTimer?.cancel();
    for (final item in _history) {
      if (item is FillAction) {
        item.cachedSnapshot?.dispose();
      }
    }
    _lastTurnImage?.dispose();
    selectedTool.dispose();
    selectedColor.dispose();
    selectedWidth.dispose();
    super.dispose();
  }
}
