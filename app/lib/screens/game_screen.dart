import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/sketch_canvas.dart';
import '../models/game_models.dart';
import '../state/game_client.dart';
import '../theme/app_theme.dart';
import '../widgets/drawing_toolbar.dart';
import '../widgets/karalama_ui.dart';
import '../widgets/players_strip.dart';

class GameScreen extends StatefulWidget {
  final GameClient client;

  const GameScreen({super.key, required this.client});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _paletteOpen = false;

  Future<void> _confirmAndLeave() async {
    final phase = widget.client.phase;
    if (phase == RoomPhase.lobby || phase == RoomPhase.gameOver) {
      widget.client.leaveRoom();
      return;
    }

    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: KaralamaCard(
            pop: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Odadan çıkmak istiyor musun?',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Devam eden oyundan ayrılacaksın.',
                  style: TextStyle(fontSize: 14, color: AppTheme.inkSoft),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: KaralamaButton(
                        height: 48,
                        onTap: () => Navigator.pop(ctx, false),
                        child: const Text('Kal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: KaralamaButton(
                        primary: true,
                        height: 48,
                        onTap: () => Navigator.pop(ctx, true),
                        child: const Text('Çık'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (shouldLeave == true) {
      widget.client.leaveRoom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    switch (client.phase) {
      case RoomPhase.lobby:
        return _WaitRoomSection(client: client, onLeave: _confirmAndLeave);

      case RoomPhase.choosingWord:
        return _PickWordSection(client: client, onLeave: _confirmAndLeave);

      case RoomPhase.drawing:
        if (client.isDrawer) {
          return _DrawSection(
            client: client,
            paletteOpen: _paletteOpen,
            onPaletteToggle: (v) => setState(() => _paletteOpen = v),
            onLeave: _confirmAndLeave,
          );
        }
        return _GuessSection(client: client, onLeave: _confirmAndLeave);

      case RoomPhase.turnEnd:
      case RoomPhase.gameOver:
        return _ResultsSection(client: client);
    }
  }
}

// ============================================================================
// 4. BEKLEME EKRANI (#wait)
// ============================================================================

class _WaitRoomSection extends StatefulWidget {
  final GameClient client;
  final VoidCallback onLeave;

  const _WaitRoomSection({required this.client, required this.onLeave});

  @override
  State<_WaitRoomSection> createState() => _WaitRoomSectionState();
}

class _WaitRoomSectionState extends State<_WaitRoomSection> {
  bool _copied = false;

  Future<void> _copyRoomCode() async {
    final code = (widget.client.roomCode ?? '').trim();
    if (code.isEmpty) return;

    HapticFeedback.selectionClick();
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } catch (_) {}

    if (!mounted) return;
    setState(() => _copied = true);
    widget.client.showToast('Oda kodu kopyalandı: $code');
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final hasBots = client.players.any((p) => p.isBot);
    return GridPaperBackground(
      showGrid: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                KaralamaIconBtn(
                  tooltip: 'Odadan çık',
                  onTap: widget.onLeave,
                  icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Oda hazır',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Oda Kodu Kartı (Tıklanınca da doğrudan 4 haneli kodu kopyalar!)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _copyRoomCode,
              child: KaralamaCard(
                pop: true,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _copied ? 'Kopyalandı ✓' : 'Oda kodu (kopyalamak için dokun)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _copied ? AppTheme.ok : AppTheme.inkSoft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: SelectableText(
                        client.roomCode ?? '----',
                        onTap: _copyRoomCode,
                        style: const TextStyle(
                          fontSize: 60,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 10,
                          height: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${client.category} · ${client.maxRounds} tur · ${client.drawTime} sn',
                      style: const TextStyle(fontSize: 14, color: AppTheme.inkSoft),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Canlı Durum Satırı (.waiting)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.greenDot,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  client.players.length < 2
                      ? 'Arkadaşın katılmayı bekliyor…'
                      : '${client.players.length} oyuncu odada hazır!',
                  style: const TextStyle(fontSize: 15, color: AppTheme.inkSoft),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Katılan Oyuncu Rozetleri + Tek Kişi Deneme İçin Bot Düğmesi
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ...client.players.map((p) {
                  return Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                    decoration: BoxDecoration(
                      color: p.id == client.selfId ? AppTheme.mePillBg : AppTheme.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppTheme.ink, width: 2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        KaralamaAvatar(
                          name: p.name,
                          colorValue: p.color,
                          size: 28,
                          fontSize: 13,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          p.name,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }),
                if (client.isHost)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      client.addBot();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppTheme.paper,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppTheme.dashedBorder, width: 2),
                      ),
                      child: const Text(
                        '+ Bot ekle',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkSoft,
                        ),
                      ),
                    ),
                  ),
                if (client.isHost && hasBots)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      client.removeBot();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppTheme.redBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppTheme.redDark, width: 2),
                      ),
                      child: const Text(
                        'Bot çıkar',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.redText,
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            const Spacer(),
            KaralamaButton(
              big: true,
              backgroundColor: _copied ? AppTheme.okBg : AppTheme.white,
              onTap: _copyRoomCode,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 20,
                    color: _copied ? AppTheme.ok : AppTheme.ink,
                  ),
                  const SizedBox(width: 8),
                  Text(_copied ? 'Kod kopyalandı ✓' : 'Kodu kopyala'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (client.isHost)
              KaralamaButton(
                primary: true,
                big: true,
                onTap: client.players.length >= 2 ? client.startGame : null,
                child: const Text('Başla'),
              )
            else
              Container(
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.ink, width: 2),
                ),
                child: const Text(
                  'Oda sahibinin başlatması bekleniyor…',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.inkSoft),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 5. KELİME SEÇME EKRANI (#pickWord)
// ============================================================================

class _PickWordSection extends StatelessWidget {
  final GameClient client;
  final VoidCallback onLeave;

  const _PickWordSection({required this.client, required this.onLeave});

  @override
  Widget build(BuildContext context) {
    final drawer = client.currentDrawer;
    return GridPaperBackground(
      showGrid: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                KaralamaIconBtn(
                  tooltip: 'Odadan çık',
                  onTap: onLeave,
                  icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    client.isDrawer ? 'Sıra sende!' : 'Kelime seçiliyor',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                KaralamaTimer(
                  timeLeft: client.timeLeft,
                  totalTime: client.totalPhaseTime,
                ),
              ],
            ),
            if (client.isDrawer) ...[
              const SizedBox(height: 18),
              const Text(
                'Ne çizeceksin?',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
              ),
              const SizedBox(height: 8),
              Text(
                '${client.category} · Birini seç, arkadaşın bilmeye çalışacak.',
                style: const TextStyle(fontSize: 15, color: AppTheme.inkSoft),
              ),
              const SizedBox(height: 16),
              ...List.generate(client.wordChoices.length, (idx) {
                final c = client.wordChoices[idx];
                final imgUrl = client.wordImageUrl(c.word);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => client.pickWord(idx),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 84),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.ink, width: 2),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  AppTheme.turkishCapitalize(c.word),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${c.letterCount} harf',
                                  style: const TextStyle(fontSize: 13, color: AppTheme.inkSoft),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          WordPhotoThumb(
                            word: c.word,
                            imageUrl: imgUrl,
                            size: 64,
                            radius: 12,
                            pop: true,
                            showZoomBadge: true,
                            onTap: () => showWordPhotoDialog(
                              context,
                              word: c.word,
                              imageUrl: imgUrl,
                              onSelectWord: () => client.pickWord(idx),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 4),
              KaralamaButton(
                onTap: client.rerollWords,
                child: const Text('Başka kelimeler'),
              ),
              const Spacer(),
            ] else ...[
              const Spacer(),
              KaralamaCard(
                pop: true,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                child: Column(
                  children: [
                    if (drawer != null)
                      KaralamaAvatar(
                        name: drawer.name,
                        colorValue: drawer.color,
                        size: 64,
                        fontSize: 26,
                      ),
                    const SizedBox(height: 14),
                    Text(
                      '${drawer?.name ?? 'Çizer'} kelime seçiyor…',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Birazdan çizim başlayacak, hazır ol!',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.5, color: AppTheme.inkSoft),
                    ),
                  ],
                ),
              ),
              const Spacer(),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 6. ÇİZEN EKRANI (#draw)
// ============================================================================

class _DrawSection extends StatelessWidget {
  final GameClient client;
  final bool paletteOpen;
  final ValueChanged<bool> onPaletteToggle;
  final VoidCallback onLeave;

  const _DrawSection({
    required this.client,
    required this.paletteOpen,
    required this.onPaletteToggle,
    required this.onLeave,
  });

  @override
  Widget build(BuildContext context) {
    final collapsed = client.playersStripCollapsed;

    return GridPaperBackground(
      showGrid: false,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Üst Bar (.topbar)
                Row(
                  children: [
                    KaralamaIconBtn(
                      tooltip: 'Odadan çık',
                      onTap: onLeave,
                      icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showWordPhotoDialog(
                          context,
                          word: client.displayWord,
                          imageUrl: client.wordImageUrl(client.displayWord),
                        ),
                        child: KaralamaCard(
                          pop: true,
                          radius: 14,
                          shadowOffset: const Offset(3, 3),
                          backgroundColor: AppTheme.marker,
                          padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Sen çiziyorsun',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                    Text(
                                      AppTheme.turkishCapitalize(client.displayWord),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 23,
                                        fontWeight: FontWeight.w800,
                                        height: 1.1,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              WordPhotoThumb(
                                word: client.displayWord,
                                imageUrl: client.wordImageUrl(client.displayWord),
                                size: 42,
                                radius: 10,
                                showZoomBadge: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    KaralamaTimer(
                      timeLeft: client.timeLeft,
                      totalTime: client.totalPhaseTime,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (!collapsed) ...[
                  PlayersStrip(
                    players: client.players,
                    selfId: client.selfId,
                    collapsed: false,
                    onToggle: client.togglePlayersStrip,
                  ),
                  const SizedBox(height: 10),
                ],

                // Çizim Tahtası (.card.board + Tur Rozeti + Gizli Oyuncu İkonu)
                Expanded(
                  child: Stack(
                    children: [
                      SketchCanvas(
                        controller: client.canvas,
                        canDraw: true,
                        onCanvasInteracted: () {
                          if (paletteOpen) onPaletteToggle(false);
                        },
                        onStrokeStart: client.sendStrokeStart,
                        onStrokePoints: client.sendStrokePoints,
                        onShapeUpdate: client.sendShapeUpdate,
                        onStrokeEnd: client.sendStrokeEnd,
                        onFill: client.sendFill,
                        topRightBadge: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.paper,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Tur ${client.round} / ${client.maxRounds}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkSoft,
                            ),
                          ),
                        ),
                      ),
                      if (collapsed)
                        Positioned(
                          left: 8,
                          top: 8,
                          child: PlayersStrip(
                            players: client.players,
                            selfId: client.selfId,
                            collapsed: true,
                            onToggle: client.togglePlayersStrip,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Çizim Araçları (.card.tools + AI ile Çizdir)
                DrawingToolbar(
                  controller: client.canvas,
                  paletteOpen: paletteOpen,
                  onPaletteToggle: onPaletteToggle,
                  onUndo: client.undoCanvas,
                  onClear: client.clearCanvas,
                  isAiGenerating: client.isAiGenerating,
                  onOpenAiDraw: () {
                    if (paletteOpen) onPaletteToggle(false);
                    showAiDrawPromptDialog(
                      context,
                      secretWord: client.displayWord,
                      needsApiKey: !client.hasServerAiKey && client.cachedAiApiKey.isEmpty,
                      onSubmit: (prompt, key) => client.requestAiDraw(prompt, apiKey: key),
                    );
                  },
                ),
                const SizedBox(height: 6),

                // Alt Canlı Tahmin Akışı (.feed — son 2 tahmin)
                SizedBox(
                  height: 42,
                  child: ValueListenableBuilder<List<ChatMessage>>(
                    valueListenable: client.messages,
                    builder: (context, msgs, _) {
                      final recent = msgs.length <= 2 ? msgs : msgs.sublist(msgs.length - 2);
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: recent.map((m) {
                          if (m.kind == ChatKind.correct) {
                            return Text(
                              m.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.ok,
                              ),
                            );
                          }
                          return RichText(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              style: const TextStyle(
                                fontFamily: 'BricolageGrotesque',
                                fontSize: 14,
                                color: AppTheme.ink,
                              ),
                              children: [
                                TextSpan(
                                  text: '${m.senderName ?? 'Oyuncu'}: ',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                TextSpan(
                                  text: m.text,
                                  style: const TextStyle(color: AppTheme.inkSoft),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // EN ÜST KATMAN (Z-INDEX TOP): Oyuncu barı ve tüm kutuların ÜSTÜNDE açılan renk paleti!
          if (paletteOpen) ...[
            Positioned.fill(
              bottom: 265,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => onPaletteToggle(false),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 268,
              child: ColorPalettePopover(
                controller: client.canvas,
                onClose: () => onPaletteToggle(false),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// 7. TAHMİN EKRANI (#guess)
// ============================================================================

class _GuessSection extends StatefulWidget {
  final GameClient client;
  final VoidCallback onLeave;

  const _GuessSection({required this.client, required this.onLeave});

  @override
  State<_GuessSection> createState() => _GuessSectionState();
}

class _GuessSectionState extends State<_GuessSection>
    with SingleTickerProviderStateMixin {
  final TextEditingController _guessCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();

  bool _isTyping = false;
  bool _hasUnreadBelow = false;
  int _lastSeenCount = 0;

  late final AnimationController _shakeCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _focusNode.addListener(_onFocusChange);
    _scrollCtrl.addListener(_onScroll);
    widget.client.messages.addListener(_onMessagesChanged);
    widget.client.wrongGuessShakeTick.addListener(_triggerShake);
  }

  @override
  void dispose() {
    widget.client.messages.removeListener(_onMessagesChanged);
    widget.client.wrongGuessShakeTick.removeListener(_triggerShake);
    _focusNode.removeListener(_onFocusChange);
    _scrollCtrl.removeListener(_onScroll);
    _shakeCtrl.dispose();
    _guessCtrl.dispose();
    _focusNode.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _triggerShake() {
    if (mounted) _shakeCtrl.forward(from: 0);
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() => _isTyping = _focusNode.hasFocus);
    if (_focusNode.hasFocus) {
      Future.delayed(const Duration(milliseconds: 220), _scrollToBottom);
    }
  }

  bool get _isNearBottom {
    if (!_scrollCtrl.hasClients) return true;
    final pos = _scrollCtrl.position;
    return (pos.maxScrollExtent - pos.pixels) < 60;
  }

  void _onScroll() {
    if (_isNearBottom && _hasUnreadBelow) {
      setState(() => _hasUnreadBelow = false);
    }
  }

  void _onMessagesChanged() {
    final msgs = widget.client.messages.value;
    if (msgs.length == _lastSeenCount) return;
    final lastIsMine = msgs.isNotEmpty && msgs.last.senderId == widget.client.selfId;
    _lastSeenCount = msgs.length;

    if (_isNearBottom || lastIsMine) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } else if (mounted) {
      setState(() => _hasUnreadBelow = true);
    }
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
    if (_hasUnreadBelow && mounted) {
      setState(() => _hasUnreadBelow = false);
    }
  }

  void _submit() {
    final text = _guessCtrl.text.trim();
    if (text.isEmpty) return;
    widget.client.sendChatOrGuess(text);
    _guessCtrl.clear();
    _focusNode.requestFocus();
  }

  String _buildWordMetaLabel(String drawerName, String rawWord, int totalLetters) {
    final parts = rawWord.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length > 1) {
      final breakdown = parts.map((p) => p.length).join(' + ');
      return '$drawerName çiziyor · ${parts.length} kelime ($breakdown = $totalLetters harf)';
    }
    return '$drawerName çiziyor · $totalLetters harf';
  }

  Widget _buildHintSlotsWidget(String rawWord, bool solved) {
    if (rawWord.isEmpty) return const SizedBox(height: 26);
    if (solved) {
      return Text(
        AppTheme.turkishCapitalize(rawWord).toUpperCase(),
        style: const TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w800,
          height: 1.15,
          letterSpacing: 1.5,
          color: AppTheme.ok,
        ),
      );
    }

    final words = rawWord.split(' ').where((w) => w.isNotEmpty).toList();
    final slotWidgets = <Widget>[];

    for (int wIdx = 0; wIdx < words.length; wIdx++) {
      final chars = words[wIdx].split('');
      for (int cIdx = 0; cIdx < chars.length; cIdx++) {
        final ch = chars[cIdx];
        final isHidden = ch == '_';
        slotWidgets.add(
          Container(
            width: 18,
            height: 26,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: isHidden ? Colors.transparent : AppTheme.mePillBg,
              borderRadius: isHidden
                  ? null
                  : const BorderRadius.vertical(top: Radius.circular(5)),
              border: const Border(
                bottom: BorderSide(color: AppTheme.ink, width: 2.6),
              ),
            ),
            alignment: Alignment.center,
            child: isHidden
                ? null
                : Text(
                    ch.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                      color: AppTheme.ink,
                    ),
                  ),
          ),
        );
      }

      // Çok kelimeli ifadelerde kelimeler arasına belirgin ayırıcı nokta koy!
      if (wIdx < words.length - 1) {
        slotWidgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppTheme.orange,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: slotWidgets,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final drawerName = client.currentDrawer?.name ?? 'Arkadaşın';
    final solved = client.hasSelfGuessed;

    return GridPaperBackground(
      showGrid: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Üst Bar (.topbar)
            Row(
              children: [
                KaralamaIconBtn(
                  tooltip: 'Odadan çık',
                  onTap: widget.onLeave,
                  icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: KaralamaCard(
                    radius: 14,
                    backgroundColor: solved ? AppTheme.okBg : AppTheme.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _buildWordMetaLabel(drawerName, client.displayWord, client.letterCount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkSoft,
                          ),
                        ),
                        _buildHintSlotsWidget(client.displayWord, solved),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                KaralamaTimer(
                  timeLeft: client.timeLeft,
                  totalTime: client.totalPhaseTime,
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (!client.playersStripCollapsed) ...[
              PlayersStrip(
                players: client.players,
                selfId: client.selfId,
                collapsed: false,
                onToggle: client.togglePlayersStrip,
              ),
              const SizedBox(height: 10),
            ],

            // Birleşik Tuval (.view) + Sohbet (.chat) Kartı (Yazı yazarken YUKARI BÜYÜMEZ, sabit kalır!)
            Expanded(
              child: Column(
                children: [
                  // Üst Kısım: Canlı İzleme Tuvali (.view)
                  Expanded(
                    flex: 50,
                    child: Stack(
                      children: [
                        SketchCanvas(
                          controller: client.canvas,
                          canDraw: false,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        if (client.playersStripCollapsed)
                          Positioned(
                            left: 8,
                            top: 8,
                            child: PlayersStrip(
                              players: client.players,
                              selfId: client.selfId,
                              collapsed: true,
                              onToggle: client.togglePlayersStrip,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Alt Kısım: Sohbet Balonları & Tahmin Formu (.chat)
                  Expanded(
                    flex: 50,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: AppTheme.white,
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
                        border: Border(
                          left: BorderSide(color: AppTheme.ink, width: 2),
                          right: BorderSide(color: AppTheme.ink, width: 2),
                          bottom: BorderSide(color: AppTheme.ink, width: 2),
                        ),
                      ),
                      child: Stack(
                        children: [
                          Column(
                            children: [
                              Expanded(
                                child: ValueListenableBuilder<List<ChatMessage>>(
                                  valueListenable: client.messages,
                                  builder: (context, msgs, _) {
                                    return ListView.builder(
                                      controller: _scrollCtrl,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 10),
                                      itemCount: msgs.length,
                                      itemBuilder: (context, idx) {
                                        final m = msgs[idx];
                                        final prev = idx > 0 ? msgs[idx - 1] : null;
                                        final sameSender = prev != null &&
                                            prev.kind == ChatKind.chat &&
                                            m.kind == ChatKind.chat &&
                                            prev.senderId != null &&
                                            prev.senderId == m.senderId;
                                        return _GuessChatBubble(
                                          msg: m,
                                          isMine: m.senderId == client.selfId,
                                          sameAsPrevious: sameSender,
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),

                              // Tahmin Gönderme Çubuğu (.send + .shake animasyonu)
                              AnimatedBuilder(
                                animation: _shakeCtrl,
                                builder: (context, child) {
                                  final dx = math.sin(_shakeCtrl.value * math.pi * 4) *
                                      5.0 *
                                      (1.0 - _shakeCtrl.value);
                                  return Transform.translate(
                                    offset: Offset(dx, 0),
                                    child: child,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      top: BorderSide(color: AppTheme.paper, width: 2),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: _isTyping && !solved
                                                ? AppTheme.white
                                                : AppTheme.paper,
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: _isTyping && !solved
                                                  ? AppTheme.ink
                                                  : AppTheme.paper,
                                              width: 2,
                                            ),
                                          ),
                                          padding: const EdgeInsets.symmetric(horizontal: 14),
                                          alignment: Alignment.center,
                                          child: TextField(
                                            controller: _guessCtrl,
                                            focusNode: _focusNode,
                                            enabled: !solved,
                                            textInputAction: TextInputAction.send,
                                            onSubmitted: (_) => _submit(),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              color: AppTheme.ink,
                                            ),
                                            decoration: InputDecoration.collapsed(
                                              hintText: solved
                                                  ? 'Bildin! Diğerleri bekleniyor'
                                                  : 'Tahminini yaz…',
                                              hintStyle: const TextStyle(color: AppTheme.muted),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: solved ? null : _submit,
                                        child: Opacity(
                                          opacity: solved ? 0.55 : 1.0,
                                          child: Container(
                                            width: 52,
                                            height: 52,
                                            decoration: BoxDecoration(
                                              color: AppTheme.marker,
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(color: AppTheme.ink, width: 2),
                                            ),
                                            alignment: Alignment.center,
                                            child: CustomPaint(
                                              size: const Size(22, 22),
                                              painter: const _SendPlanePainter(),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Yukarı kaydırıldığında "Yeni mesajlar ↓" hapı (.newmsg)
                          if (_hasUnreadBelow)
                            Positioned(
                              bottom: 72,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: GestureDetector(
                                  onTap: _scrollToBottom,
                                  child: Container(
                                    height: 32,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: AppTheme.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: AppTheme.ink, width: 2),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Text(
                                      'Yeni mesajlar ↓',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuessChatBubble extends StatelessWidget {
  final ChatMessage msg;
  final bool isMine;
  final bool sameAsPrevious;

  const _GuessChatBubble({
    required this.msg,
    required this.isMine,
    required this.sameAsPrevious,
  });

  @override
  Widget build(BuildContext context) {
    if (msg.kind == ChatKind.correct || msg.kind == ChatKind.bad) {
      final isBad = msg.kind == ChatKind.bad;
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: isBad ? AppTheme.redBg : AppTheme.okBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            msg.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isBad ? AppTheme.redText : AppTheme.ok,
            ),
          ),
        ),
      );
    }

    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
      decoration: BoxDecoration(
        color: isMine ? AppTheme.marker : AppTheme.paper,
        border: isMine ? Border.all(color: AppTheme.ink, width: 2) : null,
        borderRadius: isMine
            ? const BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(4),
              )
            : const BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(4),
                bottomRight: Radius.circular(14),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMine && !sameAsPrevious)
            Text(
              msg.senderName ?? 'Oyuncu',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.2),
            ),
          Text(
            msg.text,
            style: const TextStyle(fontSize: 15, height: 1.3),
          ),
        ],
      ),
    );

    final closePill = msg.close
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.closeBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              'yakın!',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.closeText,
              ),
            ),
          )
        : null;

    return Padding(
      padding: EdgeInsets.only(top: sameAsPrevious ? 2 : 6),
      child: Row(
        mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            Opacity(
              opacity: sameAsPrevious ? 0.0 : 1.0,
              child: KaralamaAvatar(
                name: msg.senderName ?? '?',
                colorValue: msg.senderColor,
                size: 28,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (isMine && closePill != null) ...[
            closePill,
            const SizedBox(width: 6),
          ],
          Flexible(child: bubble),
          if (!isMine && closePill != null) ...[
            const SizedBox(width: 6),
            closePill,
          ],
        ],
      ),
    );
  }
}

class _SendPlanePainter extends CustomPainter {
  const _SendPlanePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);
    final path = Path()
      ..moveTo(4, 12)
      ..lineTo(20, 4)
      ..lineTo(14, 20)
      ..lineTo(11, 13)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// 8. TUR SONU VE PODYUM EKRANI (#results)
// ============================================================================

class _ResultsSection extends StatelessWidget {
  final GameClient client;

  const _ResultsSection({required this.client});

  @override
  Widget build(BuildContext context) {
    final sorted = List<PlayerInfo>.from(client.players)
      ..sort((a, b) => b.score.compareTo(a.score));

    // Podyum sırası: 2 veya 3+ oyuncuda [2., 1., (varsa 3.)], tek oyuncuda [1.] (index.html çökme hatası giderildi!)
    final podiumOrder = <(PlayerInfo, int, double, double, bool)>[];
    if (sorted.length >= 2) {
      podiumOrder.add((sorted[1], 2, 96.0, 52.0, false));
    }
    if (sorted.isNotEmpty) {
      podiumOrder.add((sorted[0], 1, 130.0, 62.0, true));
    }
    if (sorted.length >= 3) {
      podiumOrder.add((sorted[2], 3, 76.0, 48.0, false));
    }

    final isGameOver = client.phase == RoomPhase.gameOver;
    final turnArt = client.canvas.lastTurnImage;

    return GridPaperBackground(
      showGrid: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Kelime ve Çizim Küçük Resmi (.reveal + -4deg eğimli .thumb)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Transform.rotate(
                    angle: -4 * math.pi / 180,
                    child: KaralamaCard(
                      pop: true,
                      radius: 16,
                      shadowOffset: const Offset(3, 3),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 84,
                          height: 84,
                          child: client.canvas.hasStrokes
                              ? CustomPaint(
                                  painter: SketchCanvasPainter(controller: client.canvas),
                                )
                              : (turnArt != null
                                  ? RawImage(image: turnArt, fit: BoxFit.contain)
                                  : const Icon(Icons.brush_rounded, size: 34, color: AppTheme.inkSoft)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Kelime şuydu',
                          style: TextStyle(fontSize: 14, color: AppTheme.inkSoft),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            AppTheme.turkishCapitalize(client.displayWord),
                            style: const TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              height: 1.0,
                              letterSpacing: -1.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Çizen: ${client.lastDrawerName} · ${client.solvedCount > 0 ? 'bilindi' : 'bilinemedi'}',
                          style: const TextStyle(fontSize: 14, color: AppTheme.inkSoft),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // Büyüyen Podyum Sütunları (.podium)
            SizedBox(
              height: 220,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: podiumOrder.map((entry) {
                  final (p, rank, barH, avSize, isFirst) = entry;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          KaralamaAvatar(
                            name: p.name,
                            colorValue: p.color,
                            size: avSize,
                            fontSize: isFirst ? 22 : 18,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: barH),
                            duration: const Duration(milliseconds: 520),
                            curve: Curves.elasticOut,
                            builder: (context, h, _) {
                              return Container(
                                height: h.clamp(48.0, 160.0),
                                width: double.infinity,
                                padding: const EdgeInsets.only(top: 8),
                                decoration: BoxDecoration(
                                  color: isFirst ? AppTheme.marker : AppTheme.white,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(14),
                                    bottom: Radius.circular(4),
                                  ),
                                  border: Border.all(color: AppTheme.ink, width: 2),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.topCenter,
                                  child: Column(
                                    children: [
                                      Text(
                                        '$rank',
                                        style: const TextStyle(
                                          fontSize: 30,
                                          fontWeight: FontWeight.w800,
                                          height: 1.0,
                                        ),
                                      ),
                                      Text(
                                        '${p.score}',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            // 4 ve üzeri oyuncu varsa alt sıralama listesi (.rank)
            if (sorted.length > 3) ...[
              const SizedBox(height: 12),
              Expanded(
                child: KaralamaCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: ListView.builder(
                    itemCount: sorted.length - 3,
                    itemBuilder: (context, idx) {
                      final p = sorted[idx + 3];
                      final rank = idx + 4;
                      return Container(
                        height: 46,
                        decoration: BoxDecoration(
                          border: idx < sorted.length - 4
                              ? const Border(bottom: BorderSide(color: AppTheme.paper, width: 2))
                              : null,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                '$rank',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.inkSoft,
                                ),
                              ),
                            ),
                            KaralamaAvatar(name: p.name, colorValue: p.color, size: 30, fontSize: 13),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                p.name,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text(
                              '${p.score}',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ] else
              const Spacer(),

            // Sonraki Tura Kalan Süre Çubuğu (.next)
            if (!isGameOver) ...[
              ValueListenableBuilder<int>(
                valueListenable: client.timeLeft,
                builder: (context, sec, _) {
                  final total = math.max(1, client.totalPhaseTime.value);
                  final ratio = (sec / total).clamp(0.0, 1.0);
                  return Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Sıradaki çizen: ${client.nextDrawerName}',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '$sec sn',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 10,
                          color: AppTheme.grid,
                          alignment: Alignment.centerLeft,
                          child: AnimatedFractionallySizedBox(
                            duration: const Duration(milliseconds: 900),
                            widthFactor: ratio,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppTheme.blue,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
            ] else ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  sorted.isNotEmpty
                      ? 'Oyun bitti! Kazanan: ${sorted.first.name} 🏆'
                      : 'Oyun tamamlandı!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],

            // Alt İkili Butonlar (.two -> Odadan çık & Hazırım / Tekrar oyna)
            Row(
              children: [
                Expanded(
                  child: KaralamaButton(
                    onTap: client.leaveRoom,
                    child: const Text('Odadan çık'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: isGameOver
                      ? KaralamaButton(
                          primary: true,
                          onTap: client.isHost ? client.startGame : null,
                          child: Text(client.isHost ? 'Tekrar oyna' : 'Bekleniyor…'),
                        )
                      : KaralamaButton(
                          primary: true,
                          onTap: client.isSelfReady ? null : client.markReady,
                          child: Text(client.isSelfReady ? 'Hazırım ✓' : 'Hazırım'),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
