import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/game_models.dart';
import '../theme/app_theme.dart';
import 'canvas_controller.dart';

class SketchCanvas extends StatefulWidget {
  final CanvasController controller;
  final bool canDraw;
  final BorderRadius borderRadius;
  final Widget? topRightBadge;
  final VoidCallback? onCanvasInteracted;
  final void Function(String id, DrawTool tool, int color, double width, double x, double y)?
      onStrokeStart;
  final void Function(String id, List<double> flatPoints)? onStrokePoints;
  final void Function(String id, double x, double y)? onShapeUpdate;
  final void Function(String id, {bool cancel})? onStrokeEnd;
  final void Function(double x, double y, int color)? onFill;

  const SketchCanvas({
    super.key,
    required this.controller,
    required this.canDraw,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.topRightBadge,
    this.onCanvasInteracted,
    this.onStrokeStart,
    this.onStrokePoints,
    this.onShapeUpdate,
    this.onStrokeEnd,
    this.onFill,
  });

  @override
  State<SketchCanvas> createState() => _SketchCanvasState();
}

class _SketchCanvasState extends State<SketchCanvas> {
  int? _activePointerId;
  String? _activeStrokeId;
  DrawTool _activeTool = DrawTool.pen;
  Offset _startNorm = Offset.zero;
  Offset? _lastKnownShapeEnd;
  Offset? _unsentShapeEnd;
  final Set<int> _pressedTouchPointers = {};
  final List<double> _pendingNetPoints = [];
  Timer? _netFlushTimer;
  int _strokeCounter = 0;

  @override
  void dispose() {
    _netFlushTimer?.cancel();
    super.dispose();
  }

  /// Çizen ve tahmin eden ekranlarının yükseklikleri farklı olsa bile çizimin basıklaşmaması için
  /// sabit sanal en-boy oranını (640:560) kutu ortasına oturtur (`preserveAspectRatio`).
  static Rect computeViewport(Size boxSize) {
    const double targetAspect = CanvasController.fillBufWidth / CanvasController.fillBufHeight;
    if (boxSize.width <= 0 || boxSize.height <= 0) return Offset.zero & boxSize;
    final boxAspect = boxSize.width / boxSize.height;
    if (boxAspect > targetAspect) {
      final w = boxSize.height * targetAspect;
      return Rect.fromLTWH((boxSize.width - w) * 0.5, 0, w, boxSize.height);
    } else {
      final h = boxSize.width / targetAspect;
      return Rect.fromLTWH(0, (boxSize.height - h) * 0.5, boxSize.width, h);
    }
  }

  Offset _normalize(Offset localPos, Size boxSize) {
    final vp = computeViewport(boxSize);
    if (vp.width <= 0 || vp.height <= 0) return Offset.zero;
    return Offset(
      ((localPos.dx - vp.left) / vp.width).clamp(0.0, 1.0),
      ((localPos.dy - vp.top) / vp.height).clamp(0.0, 1.0),
    );
  }

  void _handlePointerDown(PointerDownEvent event, Size size) {
    widget.onCanvasInteracted?.call();
    if (!widget.canDraw) return;

    if (event.kind == ui.PointerDeviceKind.mouse && event.buttons != 1) {
      return;
    }

    if (event.kind == ui.PointerDeviceKind.touch) {
      _pressedTouchPointers.add(event.pointer);
      if (_activePointerId != null && _pressedTouchPointers.contains(_activePointerId)) {
        return;
      }
    }

    if (_activePointerId != null) {
      _finishActiveStroke(size);
    }

    final norm = _normalize(event.localPosition, size);
    final tool = widget.controller.selectedTool.value;
    final color = widget.controller.selectedColor.value;

    if (tool == DrawTool.fill) {
      HapticFeedback.selectionClick();
      widget.controller.applyFill(x: norm.dx, y: norm.dy, colorValue: color);
      widget.onFill?.call(norm.dx, norm.dy, color);
      return;
    }

    _activePointerId = event.pointer;
    _activeTool = tool;
    _startNorm = norm;
    _lastKnownShapeEnd = norm;
    _unsentShapeEnd = null;

    final strokeId = 's_${DateTime.now().microsecondsSinceEpoch}_${_strokeCounter++}';
    _activeStrokeId = strokeId;

    final width = tool == DrawTool.erase
        ? (widget.controller.selectedWidth.value * 2.2).clamp(0.01, 0.12)
        : widget.controller.selectedWidth.value;

    widget.controller.startStroke(
      id: strokeId,
      tool: tool,
      colorValue: color,
      normalizedWidth: width,
      normalizedPoint: norm,
    );

    widget.onStrokeStart?.call(
      strokeId,
      tool,
      color,
      width,
      double.parse(norm.dx.toStringAsFixed(4)),
      double.parse(norm.dy.toStringAsFixed(4)),
    );

    _pendingNetPoints.clear();
    _netFlushTimer?.cancel();
    _netFlushTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      _flushPendingNetworkUpdates();
    });
  }

  void _handlePointerMove(PointerMoveEvent event, Size size) {
    if (!widget.canDraw) return;
    if (_activePointerId != event.pointer || _activeStrokeId == null) return;

    if (event.kind == ui.PointerDeviceKind.mouse && event.buttons == 0) {
      _finishActiveStroke(size);
      return;
    }

    final norm = _normalize(event.localPosition, size);
    if (_activeTool.isShape) {
      _lastKnownShapeEnd = norm;
      _unsentShapeEnd = norm;
      widget.controller.updateShapeEndpoint(_activeStrokeId!, norm);
    } else {
      widget.controller.appendStrokePoints(_activeStrokeId!, [norm]);
      _pendingNetPoints.add(double.parse(norm.dx.toStringAsFixed(4)));
      _pendingNetPoints.add(double.parse(norm.dy.toStringAsFixed(4)));
    }
  }

  void _handlePointerUpOrCancel(int pointer, Size size) {
    _pressedTouchPointers.remove(pointer);
    if (_activePointerId != pointer) return;
    _finishActiveStroke(size);
  }

  void _finishActiveStroke(Size size) {
    // ÖNCE son şekil noktasını al, SONRA ağ kuyruğunu boşalt! (Şekil silinme hatası giderildi)
    final finalShapeEnd = _lastKnownShapeEnd ?? _startNorm;

    _netFlushTimer?.cancel();
    _flushPendingNetworkUpdates();

    final finishedId = _activeStrokeId;
    final tool = _activeTool;

    _activePointerId = null;
    _activeStrokeId = null;
    _lastKnownShapeEnd = null;
    _unsentShapeEnd = null;

    if (finishedId != null) {
      if (tool.isShape) {
        final pxDist = Offset(
          (finalShapeEnd.dx - _startNorm.dx) * size.width,
          (finalShapeEnd.dy - _startNorm.dy) * size.height,
        ).distance;
        if (pxDist < 2.5) {
          widget.controller.endStroke(finishedId, cancel: true);
          widget.onStrokeEnd?.call(finishedId, cancel: true);
          return;
        }
      }
      widget.controller.endStroke(finishedId);
      widget.onStrokeEnd?.call(finishedId);
    }
  }

  void _flushPendingNetworkUpdates() {
    final strokeId = _activeStrokeId;
    if (strokeId == null) return;

    if (_activeTool.isShape) {
      final pt = _unsentShapeEnd;
      if (pt != null) {
        _unsentShapeEnd = null;
        widget.onShapeUpdate?.call(
          strokeId,
          double.parse(pt.dx.toStringAsFixed(4)),
          double.parse(pt.dy.toStringAsFixed(4)),
        );
      }
      return;
    }

    if (_pendingNetPoints.isEmpty) return;
    final payload = List<double>.from(_pendingNetPoints);
    _pendingNetPoints.clear();
    widget.onStrokePoints?.call(strokeId, payload);
  }

  @override
  Widget build(BuildContext context) {
    final innerRadius = BorderRadius.only(
      topLeft: Radius.circular((widget.borderRadius.topLeft.x - 2).clamp(0, 40)),
      topRight: Radius.circular((widget.borderRadius.topRight.x - 2).clamp(0, 40)),
      bottomLeft: Radius.circular((widget.borderRadius.bottomLeft.x - 2).clamp(0, 40)),
      bottomRight: Radius.circular((widget.borderRadius.bottomRight.x - 2).clamp(0, 40)),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: widget.borderRadius,
        border: Border.all(color: AppTheme.ink, width: 2),
      ),
      child: ClipRRect(
        borderRadius: innerRadius,
        clipBehavior: Clip.hardEdge,
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _handlePointerDown(e, canvasSize),
                  onPointerMove: (e) => _handlePointerMove(e, canvasSize),
                  onPointerUp: (e) => _handlePointerUpOrCancel(e.pointer, canvasSize),
                  onPointerCancel: (e) => _handlePointerUpOrCancel(e.pointer, canvasSize),
                  child: RepaintBoundary(
                    // Widget rebuild yapmadan doğrudan RenderCustomPaint katmanını boyar!
                    child: CustomPaint(
                      size: canvasSize,
                      isComplex: true,
                      willChange: true,
                      painter: SketchCanvasPainter(controller: widget.controller),
                    ),
                  ),
                );
              },
            ),
            if (widget.topRightBadge != null)
              Positioned(
                right: 10,
                top: 10,
                child: IgnorePointer(child: widget.topRightBadge!),
              ),
          ],
        ),
      ),
    );
  }
}

class SketchCanvasPainter extends CustomPainter {
  final CanvasController controller;

  SketchCanvasPainter({required this.controller}) : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final vp = _SketchCanvasState.computeViewport(size);
    canvas.save();
    canvas.translate(vp.left, vp.top);
    CanvasController.paintActionList(
      canvas,
      vp.size,
      controller.history,
      controller.history.length,
      controller.activeStroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SketchCanvasPainter oldDelegate) {
    return oldDelegate.controller != controller;
  }
}
