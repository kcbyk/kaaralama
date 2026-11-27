import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/canvas_controller.dart';
import '../models/game_models.dart';
import '../theme/app_theme.dart';
import 'karalama_ui.dart';

class DrawingToolbar extends StatelessWidget {
  final CanvasController controller;
  final bool paletteOpen;
  final ValueChanged<bool> onPaletteToggle;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onOpenAiDraw;
  final ValueListenable<bool> isAiGenerating;

  const DrawingToolbar({
    super.key,
    required this.controller,
    required this.paletteOpen,
    required this.onPaletteToggle,
    required this.onUndo,
    required this.onClear,
    required this.onOpenAiDraw,
    required this.isAiGenerating,
  });

  static const List<(double, double, String)> _sizes = [
    (0.0105, 8.0, 'İnce'),
    (0.0220, 14.0, 'Orta'),
    (0.0460, 22.0, 'Kalın'),
  ];

  static const SweepGradient rainbowGradient = SweepGradient(
    colors: [
      Color(0xFFE5484D),
      Color(0xFFFFCF33),
      Color(0xFF3DBE7A),
      Color(0xFF22D3EE),
      Color(0xFF2F6FEB),
      Color(0xFF9B6BFF),
      Color(0xFFEC4899),
      Color(0xFFE5484D),
    ],
  );

  void _selectColor(int colorVal) {
    HapticFeedback.selectionClick();
    controller.selectedColor.value = colorVal;
    if (controller.selectedTool.value == DrawTool.erase) {
      controller.selectedTool.value = DrawTool.pen;
    }
    if (paletteOpen) {
      onPaletteToggle(false);
    }
  }

  /// Gerçek 2D Renk Karesi (Doygunluk x Parlaklık) + Gökkuşağı Ton Çubuğu + Hex Kodu
  static Future<void> openDetailedColorDialog(
    BuildContext context,
    CanvasController controller,
    VoidCallback onPaletteClose,
  ) async {
    onPaletteClose();

    final initialColor = Color(controller.selectedColor.value);
    HSVColor initialHsv = HSVColor.fromColor(initialColor);
    // Beyaz/siyah seçiliyse ton çubuğunun anında renk vermesi için başlangıç doygunluğunu hazır tut
    if (initialHsv.saturation < 0.05 && initialHsv.value > 0.95) {
      initialHsv = const HSVColor.fromAHSV(1.0, 0.0, 0.85, 0.95);
    }

    final picked = await showDialog<Color>(
      context: context,
      builder: (ctx) => _DetailedColorPickerDialog(initialHsv: initialHsv),
    );

    if (picked != null) {
      HapticFeedback.selectionClick();
      controller.selectedColor.value = picked.toARGB32();
      if (controller.selectedTool.value == DrawTool.erase) {
        controller.selectedTool.value = DrawTool.pen;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return KaralamaCard(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Satır: 7 Hızlı Renk + Gökkuşağı "Tüm Renkler" Düğmesi
          ValueListenableBuilder<int>(
            valueListenable: controller.selectedColor,
            builder: (context, activeColor, _) {
              final isQuick = AppTheme.quickColors.any((q) => q.$1 == activeColor);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ...AppTheme.quickColors.map((pair) {
                    final cVal = pair.$1;
                    return _ColorSwatchBtn(
                      color: Color(cVal),
                      selected: activeColor == cVal,
                      onTap: () => _selectColor(cVal),
                    );
                  }),
                  _ColorSwatchBtn(
                    color: isQuick ? null : Color(activeColor),
                    gradient: isQuick ? rainbowGradient : null,
                    selected: !isQuick || paletteOpen,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onPaletteToggle(!paletteOpen);
                    },
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),

          // 2. Satır: 6 Çizim Aracı (pen, line, circle, rect, fill, erase)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppTheme.paper,
              borderRadius: BorderRadius.circular(12),
            ),
            child: ValueListenableBuilder<DrawTool>(
              valueListenable: controller.selectedTool,
              builder: (context, activeTool, _) {
                return Row(
                  children: DrawTool.values.map((tool) {
                    final selected = activeTool == tool;
                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.selectedTool.value = tool;
                          if (paletteOpen) onPaletteToggle(false);
                        },
                        child: Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: selected ? AppTheme.marker : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: selected
                                ? Border.all(color: AppTheme.ink, width: 2)
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: CustomPaint(
                            size: const Size(22, 22),
                            painter: _ToolIconPainter(tool: tool),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // 3. Satır: Kalınlık Seçici + Geri Al + Tuvali Temizle
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTheme.paper,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ValueListenableBuilder<double>(
                  valueListenable: controller.selectedWidth,
                  builder: (context, activeW, _) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: _sizes.map((s) {
                        final selected = (activeW - s.$1).abs() < 0.002;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            controller.selectedWidth.value = s.$1;
                          },
                          child: Container(
                            width: 44,
                            height: 40,
                            decoration: BoxDecoration(
                              color: selected ? AppTheme.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: s.$2,
                              height: s.$2,
                              decoration: const BoxDecoration(
                                color: AppTheme.ink,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ),
              const Spacer(),
              KaralamaIconBtn(
                onTap: onUndo,
                icon: CustomPaint(
                  size: const Size(20, 20),
                  painter: const _UndoIconPainter(),
                ),
              ),
              const SizedBox(width: 8),
              KaralamaIconBtn(
                onTap: onClear,
                icon: CustomPaint(
                  size: const Size(20, 20),
                  painter: const _TrashIconPainter(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 4. Satır: Gemini 2.5 Flash Yapay Zeka ile Çizdir Butonu
          ValueListenableBuilder<bool>(
            valueListenable: isAiGenerating,
            builder: (context, generating, _) {
              return KaralamaButton(
                height: 42,
                backgroundColor: const Color(0xFFC9A7FF),
                onTap: generating ? null : onOpenAiDraw,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (generating) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.3,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Gemini 2.5 çiziyor…',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      ),
                    ] else ...[
                      const Icon(Icons.auto_awesome_rounded, size: 19, color: AppTheme.ink),
                      const SizedBox(width: 7),
                      const Text(
                        'Yapay Zeka ile Çizdir',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Gemini 2.5 Flash ile istediğin şeyi yazıp tuvale kaliteli çizdirme penceresi
Future<void> showAiDrawPromptDialog(
  BuildContext context, {
  required String secretWord,
  required bool needsApiKey,
  required void Function(String prompt, String? apiKey) onSubmit,
}) async {
  final promptCtrl = TextEditingController();
  final keyCtrl = TextEditingController();
  String? errText;

  await showDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submitNow() {
            final p = promptCtrl.text.trim();
            if (p.isEmpty) {
              setDialogState(() => errText = 'Lütfen çizilecek bir şey yaz.');
              return;
            }
            if (needsApiKey && keyCtrl.text.trim().length < 12) {
              setDialogState(
                () => errText = 'İlk kullanım için Gemini API anahtarını gir (bir kez kaydedilir).',
              );
              return;
            }
            Navigator.pop(ctx);
            onSubmit(p, keyCtrl.text.trim().isEmpty ? null : keyCtrl.text.trim());
          }

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: KaralamaCard(
                pop: true,
                padding: const EdgeInsets.all(18),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFFC9A7FF),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: AppTheme.ink, width: 2),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 20,
                              color: AppTheme.ink,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Yapay Zeka ile Çizdir',
                                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  'Gemini 2.5 Flash • Katmanlı vektör çizim',
                                  style: TextStyle(fontSize: 12, color: AppTheme.inkSoft),
                                ),
                              ],
                            ),
                          ),
                          KaralamaIconBtn(
                            size: 36,
                            onTap: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded, size: 19, color: AppTheme.ink),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.ink, width: 2),
                        ),
                        child: TextField(
                          controller: promptCtrl,
                          autofocus: true,
                          maxLines: 2,
                          minLines: 1,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => submitNow(),
                          onChanged: (_) {
                            if (errText != null) setDialogState(() => errText = null);
                          },
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                          decoration: const InputDecoration.collapsed(
                            hintText: 'Ne çizilsin? (Örn: şapkalı sevimli kedi, roket…)',
                            hintStyle: TextStyle(color: AppTheme.muted, fontWeight: FontWeight.w400),
                          ),
                        ),
                      ),
                      if (secretWord.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setDialogState(() {
                                promptCtrl.text = secretWord;
                                errText = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.mePillBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppTheme.ink, width: 1.6),
                              ),
                              child: Text(
                                '💡 Hızlı doldur: "${AppTheme.turkishCapitalize(secretWord)}"',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (needsApiKey) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Gemini API Anahtarı (Bir kez girilir, yerel kaydedilir)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkSoft,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.paper,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.ink, width: 1.8),
                          ),
                          alignment: Alignment.center,
                          child: TextField(
                            controller: keyCtrl,
                            obscureText: true,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            decoration: const InputDecoration.collapsed(
                              hintText: 'AIzaSy... (aistudio.google.com/apikey)',
                              hintStyle: TextStyle(color: AppTheme.muted, fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                      if (errText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          errText!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.redText,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      KaralamaButton(
                        primary: true,
                        height: 50,
                        onTap: submitNow,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.brush_rounded, size: 20, color: AppTheme.ink),
                            SizedBox(width: 8),
                            Text('Tuvale Çizdir'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Tuvalin üzerine açılan ve arka tuvale tıklama sızdırmayan 24 renk + Detaylı Renk Seçici kutusu
class ColorPalettePopover extends StatelessWidget {
  final CanvasController controller;
  final VoidCallback onClose;

  const ColorPalettePopover({
    super.key,
    required this.controller,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    // Listener opaque sayesinde palet içindeki hiçbir dokunuş arkadaki tuvale geçmez!
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {},
      child: KaralamaCard(
        pop: true,
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: ValueListenableBuilder<int>(
          valueListenable: controller.selectedColor,
          builder: (context, activeColor, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GridView.count(
                  crossAxisCount: 8,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: AppTheme.fullPalette.map((cVal) {
                    return Center(
                      child: _ColorSwatchBtn(
                        color: Color(cVal),
                        selected: activeColor == cVal,
                        size: 32,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.selectedColor.value = cVal;
                          if (controller.selectedTool.value == DrawTool.erase) {
                            controller.selectedTool.value = DrawTool.pen;
                          }
                          onClose();
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                KaralamaButton(
                  height: 44,
                  backgroundColor: AppTheme.paper,
                  onTap: () => DrawingToolbar.openDetailedColorDialog(
                    context,
                    controller,
                    onClose,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: DrawingToolbar.rainbowGradient,
                          border: Border.all(color: AppTheme.ink, width: 1.8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Detaylı Özel Renk Seç…',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ColorSwatchBtn extends StatelessWidget {
  final Color? color;
  final Gradient? gradient;
  final bool selected;
  final double size;
  final VoidCallback onTap;

  const _ColorSwatchBtn({
    this.color,
    this.gradient,
    required this.selected,
    this.size = 36,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            gradient: gradient,
            border: Border.all(
              color: selected ? AppTheme.ink : AppTheme.ink,
              width: selected ? 3.0 : 2.0,
            ),
            boxShadow: selected
                ? const [
                    BoxShadow(color: AppTheme.white, spreadRadius: 2, blurRadius: 0),
                    BoxShadow(color: AppTheme.ink, spreadRadius: 4, blurRadius: 0),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// GERÇEK 2 BOYUTLU DETAYLI RENK SEÇİCİ DİYALOĞU (2D Renk Karesi + Ton Çubuğu)
// ============================================================================

class _DetailedColorPickerDialog extends StatefulWidget {
  final HSVColor initialHsv;

  const _DetailedColorPickerDialog({required this.initialHsv});

  @override
  State<_DetailedColorPickerDialog> createState() => _DetailedColorPickerDialogState();
}

class _DetailedColorPickerDialogState extends State<_DetailedColorPickerDialog> {
  late double _hue;
  late double _sat;
  late double _val;
  late final TextEditingController _hexCtrl;

  @override
  void initState() {
    super.initState();
    _hue = widget.initialHsv.hue;
    _sat = widget.initialHsv.saturation;
    _val = widget.initialHsv.value;
    _hexCtrl = TextEditingController(text: _toHex(_currentColor));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  Color get _currentColor => HSVColor.fromAHSV(1.0, _hue, _sat, _val).toColor();

  String _toHex(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  void _updateFromSquare(Offset localPos, Size size) {
    setState(() {
      _sat = (localPos.dx / size.width).clamp(0.0, 1.0);
      _val = (1.0 - (localPos.dy / size.height)).clamp(0.0, 1.0);
      _hexCtrl.text = _toHex(_currentColor);
    });
  }

  void _updateHue(double localX, double width) {
    setState(() {
      _hue = ((localX / width).clamp(0.0, 1.0)) * 360.0;
      if (_sat < 0.06 && _val > 0.94) {
        _sat = 0.85;
      }
      _hexCtrl.text = _toHex(_currentColor);
    });
  }

  void _onHexSubmitted(String raw) {
    final clean = raw.trim().replaceAll('#', '');
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) {
        final hsv = HSVColor.fromColor(Color(parsed));
        setState(() {
          _hue = hsv.hue;
          _sat = hsv.saturation;
          _val = hsv.value;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _currentColor;
    final pureHueColor = HSVColor.fromAHSV(1.0, _hue, 1.0, 1.0).toColor();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 350),
        child: KaralamaCard(
          pop: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Üst Önizleme + Hex Kodu
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.ink, width: 2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Özel renk seç',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    height: 38,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.paper,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.ink, width: 1.8),
                      ),
                      alignment: Alignment.center,
                      child: TextField(
                        controller: _hexCtrl,
                        textAlign: TextAlign.center,
                        maxLength: 7,
                        onChanged: _onHexSubmitted,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                        decoration: const InputDecoration(
                          counterText: '',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2D Doygunluk & Parlaklık Karesi (Sürükleyerek İstenilen Tonu Seçme)
              SizedBox(
                height: 185,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final sqSize = Size(constraints.maxWidth, constraints.maxHeight);
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) => _updateFromSquare(e.localPosition, sqSize),
                      onPointerMove: (e) => _updateFromSquare(e.localPosition, sqSize),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.ink, width: 2),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [Colors.white, pureHueColor],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                                ),
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [Colors.transparent, Colors.black],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ),
                                ),
                              ),
                              Positioned(
                                left: (_sat * sqSize.width - 11).clamp(0.0, sqSize.width - 22),
                                top: ((1.0 - _val) * sqSize.height - 11)
                                    .clamp(0.0, sqSize.height - 22),
                                child: IgnorePointer(
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 3),
                                      boxShadow: const [
                                        BoxShadow(color: AppTheme.ink, spreadRadius: 1.5),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Gökkuşağı Renk Tonu Çubuğu (Hue Bar)
              SizedBox(
                height: 30,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final barW = constraints.maxWidth;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) => _updateHue(e.localPosition.dx, barW),
                      onPointerMove: (e) => _updateHue(e.localPosition.dx, barW),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppTheme.ink, width: 2),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFF0000),
                              Color(0xFFFFFF00),
                              Color(0xFF00FF00),
                              Color(0xFF00FFFF),
                              Color(0xFF0000FF),
                              Color(0xFFFF00FF),
                              Color(0xFFFF0000),
                            ],
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            Positioned(
                              left: ((_hue / 360.0) * (barW - 24)).clamp(0.0, barW - 24),
                              child: IgnorePointer(
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: pureHueColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2.5),
                                    boxShadow: const [
                                      BoxShadow(color: AppTheme.ink, spreadRadius: 1.5),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),

              // Alt Onay Butonları
              Row(
                children: [
                  Expanded(
                    child: KaralamaButton(
                      height: 48,
                      onTap: () => Navigator.pop(context),
                      child: const Text('Vazgeç'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: KaralamaButton(
                      primary: true,
                      height: 48,
                      onTap: () => Navigator.pop(context, color),
                      child: const Text('Rengi Seç'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolIconPainter extends CustomPainter {
  final DrawTool tool;

  const _ToolIconPainter({required this.tool});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);

    final paint = Paint()
      ..color = AppTheme.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (tool) {
      case DrawTool.pen:
        final p = Path()
          ..moveTo(4, 20)
          ..lineTo(8, 19)
          ..lineTo(19, 8)
          ..lineTo(16, 5)
          ..lineTo(5, 16)
          ..close();
        canvas.drawPath(p, paint);
        canvas.drawLine(const Offset(14, 6), const Offset(17, 9), paint);
        break;

      case DrawTool.line:
        canvas.drawLine(const Offset(5, 19), const Offset(19, 5), paint);
        break;

      case DrawTool.circle:
        canvas.drawOval(const Rect.fromLTWH(3.5, 5.5, 17, 13), paint);
        break;

      case DrawTool.rect:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 5, 16, 14),
            const Radius.circular(2),
          ),
          paint,
        );
        break;

      case DrawTool.fill:
        final diamond = Path()
          ..moveTo(4, 12)
          ..lineTo(11, 5)
          ..lineTo(19, 13)
          ..lineTo(12, 20)
          ..close();
        canvas.drawPath(diamond, paint);
        final drop = Path()
          ..moveTo(20, 16)
          ..cubicTo(21.4, 17.8, 22, 18.8, 22, 19.6)
          ..arcToPoint(const Offset(18, 19.6),
              radius: const Radius.circular(2), clockwise: true)
          ..cubicTo(18, 18.8, 18.6, 17.8, 20, 16);
        canvas.drawPath(drop, paint);
        break;

      case DrawTool.erase:
        canvas.drawLine(const Offset(8, 20), const Offset(20, 20), paint);
        final er = Path()
          ..moveTo(4, 15)
          ..lineTo(13, 6)
          ..lineTo(19, 12)
          ..lineTo(12, 19)
          ..lineTo(8, 19)
          ..close();
        canvas.drawPath(er, paint);
        break;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToolIconPainter oldDelegate) =>
      oldDelegate.tool != tool;
}

class _UndoIconPainter extends CustomPainter {
  const _UndoIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);
    final paint = Paint()
      ..color = AppTheme.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final arrow = Path()
      ..moveTo(9, 14)
      ..lineTo(4, 9)
      ..lineTo(9, 4);
    canvas.drawPath(arrow, paint);

    final curve = Path()
      ..moveTo(4, 9)
      ..lineTo(14, 9)
      ..arcToPoint(const Offset(14, 21),
          radius: const Radius.circular(6), clockwise: true)
      ..lineTo(11, 21);
    canvas.drawPath(curve, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrashIconPainter extends CustomPainter {
  const _TrashIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);
    final paint = Paint()
      ..color = AppTheme.redDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(const Offset(4, 7), const Offset(20, 7), paint);
    final lid = Path()
      ..moveTo(9, 7)
      ..lineTo(9, 4)
      ..lineTo(15, 4)
      ..lineTo(15, 7);
    canvas.drawPath(lid, paint);
    final body = Path()
      ..moveTo(6, 7)
      ..lineTo(7, 20)
      ..lineTo(17, 20)
      ..lineTo(18, 7);
    canvas.drawPath(body, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
