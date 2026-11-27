import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/game_client.dart';
import '../theme/app_theme.dart';
import '../widgets/karalama_ui.dart';

class HomeScreen extends StatelessWidget {
  final GameClient client;

  const HomeScreen({super.key, required this.client});

  @override
  Widget build(BuildContext context) {
    switch (client.subView) {
      case SubView.join:
        return _JoinRoomSection(client: client);
      case SubView.createRoom:
        return _CreateRoomWizardSection(client: client);
      case SubView.lobby:
        return _LobbySection(client: client);
    }
  }
}

// ============================================================================
// 1. LOBİ GİRİŞ EKRANI (#lobby)
// ============================================================================

class _LobbySection extends StatefulWidget {
  final GameClient client;

  const _LobbySection({required this.client});

  @override
  State<_LobbySection> createState() => _LobbySectionState();
}

class _LobbySectionState extends State<_LobbySection> {
  late final TextEditingController _nickCtrl;
  final FocusNode _nickFocus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _nickCtrl = TextEditingController(text: widget.client.playerName == '' ? '' : widget.client.playerName);
    _nickFocus.addListener(() {
      if (mounted) setState(() => _focused = _nickFocus.hasFocus);
    });
  }

  @override
  void didUpdateWidget(covariant _LobbySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_nickFocus.hasFocus && _nickCtrl.text != widget.client.playerName) {
      _nickCtrl.text = widget.client.playerName;
    }
  }

  @override
  void dispose() {
    _nickCtrl.dispose();
    _nickFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    return GridPaperBackground(
      showGrid: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KaralamaBrand(),
            const SizedBox(height: 18),

            // Profil Kartı (.card.pop.profile)
            KaralamaCard(
              pop: true,
              radius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      KaralamaAvatar(
                        name: client.playerName,
                        colorValue: client.avatarColor,
                        size: 64,
                        fontSize: 26,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Takma adın',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.inkSoft,
                              ),
                            ),
                            const SizedBox(height: 4),
                            CustomPaint(
                              painter: DashedUnderlinePainter(
                                color: _focused ? AppTheme.ink : AppTheme.dashedBorder,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: TextField(
                                  controller: _nickCtrl,
                                  focusNode: _nickFocus,
                                  maxLength: 14,
                                  onChanged: (v) => client.saveProfile(name: v),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.ink,
                                  ),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    counterText: '',
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(vertical: 2),
                                    hintText: 'İsim giriniz',
                                    hintStyle: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w400,
                                      color: Color(0xFFBBBBCC),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 6 Avatar Renk Seçeneği (.swatches)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: AppTheme.avatarColors.map((pair) {
                      final colorVal = pair.$1;
                      final selected = client.avatarColor == colorVal;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          client.saveProfile(color: colorVal);
                        },
                        child: Tooltip(
                          message: pair.$2,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Color(colorVal),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected ? AppTheme.ink : AppTheme.dashedBorder,
                                width: selected ? 3 : 2,
                              ),
                              boxShadow: selected
                                  ? const [
                                      BoxShadow(color: AppTheme.white, spreadRadius: 3),
                                      BoxShadow(color: AppTheme.ink, spreadRadius: 5),
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Oda kur & Kodla katıl butonları
            KaralamaButton(
              primary: true,
              big: true,
              onTap: () => client.goSubView(SubView.createRoom),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 26, color: AppTheme.ink),
                  SizedBox(width: 8),
                  Text('Oda kur'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            KaralamaButton(
              big: true,
              onTap: () => client.goSubView(SubView.join),
              child: const Text('Kodla katıl'),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 2. KODLA KATIL EKRANI (#join)
// ============================================================================

class _JoinRoomSection extends StatefulWidget {
  final GameClient client;

  const _JoinRoomSection({required this.client});

  @override
  State<_JoinRoomSection> createState() => _JoinRoomSectionState();
}

class _JoinRoomSectionState extends State<_JoinRoomSection> {
  final TextEditingController _codeCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _hasError = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => _focused = _focusNode.hasFocus);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _doJoin() async {
    final clean = _codeCtrl.text.trim().toUpperCase();
    if (clean.length < 4) {
      setState(() => _hasError = true);
      _focusNode.requestFocus();
      return;
    }
    await widget.client.joinRoomByCode(clean);
  }

  @override
  Widget build(BuildContext context) {
    return GridPaperBackground(
      showGrid: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                KaralamaIconBtn(
                  tooltip: 'Geri',
                  onTap: () => widget.client.goSubView(SubView.lobby),
                  icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Kodla katıl',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Arkadaşının gönderdiği 4 harfli kodu yaz.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 12),
            Container(
              height: 76,
              decoration: BoxDecoration(
                color: _hasError ? AppTheme.redBg : AppTheme.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _hasError ? AppTheme.redDark : AppTheme.ink,
                  width: 2,
                ),
                boxShadow: _focused && !_hasError
                    ? const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))]
                    : null,
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _codeCtrl,
                focusNode: _focusNode,
                textAlign: TextAlign.center,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  _RoomCodeSmartFormatter(),
                ],
                onChanged: (_) {
                  if (_hasError) setState(() => _hasError = false);
                },
                onSubmitted: (_) => _doJoin(),
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 8,
                  color: AppTheme.ink,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  hintText: 'ABCD',
                  hintStyle: TextStyle(
                    color: AppTheme.muted,
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.center,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  final raw = (data?.text ?? '').trim().toUpperCase();
                  final cleaned = raw.replaceAll(RegExp(r'[^A-Z0-9]'), '');
                  if (cleaned.isNotEmpty) {
                    final extracted = cleaned.length > 4
                        ? cleaned.substring(cleaned.length - 4)
                        : cleaned;
                    setState(() {
                      _codeCtrl.text = extracted;
                      _hasError = false;
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppTheme.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppTheme.ink, width: 2),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.content_paste_rounded, size: 16, color: AppTheme.ink),
                      SizedBox(width: 6),
                      Text(
                        'Panodan yapıştır',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_hasError) ...[
              const SizedBox(height: 8),
              const Text(
                'Kod 4 karakter olmalı.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.redText,
                ),
              ),
            ],
            const Spacer(),
            KaralamaButton(
              primary: true,
              big: true,
              onTap: widget.client.isConnecting ? null : _doJoin,
              child: Text(widget.client.isConnecting ? 'Bağlanıyor…' : 'Katıl'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomCodeSmartFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final clean = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final trimmed = clean.length > 4 ? clean.substring(clean.length - 4) : clean;
    return TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
  }
}

// ============================================================================
// 3. ADIM ADIM ODA KUR SİHİRBAZI (#createRoom)
// ============================================================================

class _CreateRoomWizardSection extends StatefulWidget {
  final GameClient client;

  const _CreateRoomWizardSection({required this.client});

  @override
  State<_CreateRoomWizardSection> createState() => _CreateRoomWizardSectionState();
}

class _CreateRoomWizardSectionState extends State<_CreateRoomWizardSection> {
  static const List<(String, String, Color, IconData)> _categories = [
    ('Hayvanlar', 'Kedi, zürafa, ahtapot', Color(0xFF7FD1AE), Icons.pets_rounded),
    ('Yemekler', 'Lahmacun, baklava', Color(0xFFFF8A7A), Icons.restaurant_rounded),
    ('Bel Altı +18', 'Cesur & muzip +18', Color(0xFFC9A7FF), Icons.whatshot_rounded),
    ('Karışık', 'Her şeyden biraz', Color(0xFFFFCF33), Icons.shuffle_rounded),
  ];

  static const List<(int, String)> _roundOpts = [
    (2, 'Kısa oyun'),
    (3, 'Normal'),
    (5, 'Uzun oyun'),
    (8, 'Maraton'),
  ];

  static const List<(int, String, String)> _timeOpts = [
    (60, 'Hızlı', 'Çabuk düşünenler için'),
    (80, 'Normal', 'Çoğu oyun bunu seçer'),
    (120, 'Rahat', 'Detaylı çizimler için'),
    (180, 'Sanatçı', 'Acele yok'),
  ];

  int _step = 0; // 0: cat, 1: rounds, 2: time, 3: words, 4: sum
  bool _returnToSum = false;
  Timer? _autoNextTimer;

  String? _cat;
  int? _rounds;
  int? _time;
  List<String> _customWords = [];
  final TextEditingController _wordsCtrl = TextEditingController();

  @override
  void dispose() {
    _autoNextTimer?.cancel();
    _wordsCtrl.dispose();
    super.dispose();
  }

  bool get _isStepValid {
    if (_step == 0) return _cat != null;
    if (_step == 1) return _rounds != null;
    if (_step == 2) return _time != null;
    return true;
  }

  void _showStep(int nextStep, int dir) {
    _autoNextTimer?.cancel();
    setState(() {
      _step = nextStep;
    });
  }

  void _scheduleAutoNext() {
    _autoNextTimer?.cancel();
    final capturedStep = _step;
    _autoNextTimer = Timer(const Duration(milliseconds: 80), () {
      if (mounted && _step == capturedStep && _step < 4) {
        _next();
      }
    });
  }

  void _next() {
    if (!_isStepValid) {
      widget.client.showToast('Devam etmek için bir seçim yap');
      return;
    }
    if (_step == 4) {
      widget.client.createRoom(
        categoryName: _cat ?? 'Karışık',
        rounds: _rounds ?? 3,
        turnSeconds: _time ?? 80,
        customWords: _customWords,
      );
      return;
    }
    if (_returnToSum) {
      _returnToSum = false;
      _showStep(4, 1);
      return;
    }
    _showStep(_step + 1, 1);
  }

  void _back() {
    _returnToSum = false;
    if (_step == 0) {
      widget.client.goSubView(SubView.lobby);
    } else {
      _showStep(_step - 1, -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showSkip = _step == 3 && _customWords.isEmpty;

    return GridPaperBackground(
      showGrid: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Üst Bar: Geri + İlerleme Çubukları + Vazgeç (X)
            Row(
              children: [
                KaralamaIconBtn(
                  tooltip: 'Geri',
                  onTap: _back,
                  icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppTheme.ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Oda kur',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            _step == 4 ? 'Özet' : '${_step + 1} / 4',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: List.generate(4, (i) {
                          final active = i <= _step;
                          return Expanded(
                            child: Container(
                              height: 6,
                              margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                              decoration: BoxDecoration(
                                color: active ? AppTheme.ink : AppTheme.grid,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                KaralamaIconBtn(
                  tooltip: 'Vazgeç',
                  onTap: () => widget.client.goSubView(SubView.lobby),
                  icon: const Icon(Icons.close_rounded, size: 22, color: AppTheme.ink),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Adım İçeriği (Sıfır gecikmeli akıcı geçiş)
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(_step),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                child: _buildCurrentStep(),
              ),
            ),

            // Alt Butonlar (.wiz-foot)
            Row(
              children: [
                if (showSkip) ...[
                  SizedBox(
                    width: 96,
                    child: KaralamaButton(
                      height: 60,
                      onTap: () {
                        _wordsCtrl.clear();
                        setState(() => _customWords = []);
                        _next();
                      },
                      child: const Text('Atla'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: KaralamaButton(
                    primary: true,
                    big: true,
                    onTap: _isStepValid && !widget.client.isConnecting ? _next : null,
                    child: Text(_step == 4 ? 'Odayı kur' : 'Devam'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ne çizilsin?',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'Kelimeler bu kategoriden gelecek.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.38,
              children: _categories.map((c) {
                final selected = _cat == c.$1;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _cat = c.$1);
                    _scheduleAutoNext();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    decoration: BoxDecoration(
                      color: selected ? AppTheme.marker : AppTheme.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.ink, width: 2),
                      boxShadow: selected
                          ? const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))]
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: c.$3,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: AppTheme.ink, width: 2),
                              ),
                              child: Icon(c.$4, color: AppTheme.ink, size: 21),
                            ),
                            if (c.$1.contains('+18'))
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppTheme.red,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: AppTheme.ink, width: 1.6),
                                ),
                                child: const Text(
                                  '+18',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              c.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected ? AppTheme.ink : AppTheme.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        );

      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Kaç tur oynansın?',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'Her turda herkes bir kez çizer.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: _roundOpts.map((r) {
                final selected = _rounds == r.$1;
                return _WizardTile(
                  selected: selected,
                  onTap: () {
                    setState(() => _rounds = r.$1);
                    _scheduleAutoNext();
                  },
                  leading: Text(
                    '${r.$1}',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.0),
                  ),
                  title: 'tur',
                  subtitle: r.$2,
                );
              }).toList(),
            ),
          ],
        );

      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Çizmek için ne kadar süre olsun?',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'Süre bitince tur kapanır.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.72,
              children: _timeOpts.map((t) {
                final selected = _time == t.$1;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _time = t.$1);
                    _scheduleAutoNext();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: selected ? AppTheme.marker : AppTheme.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.ink, width: 2),
                      boxShadow: selected
                          ? const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))]
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${t.$1}',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Text(
                              'sn',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: selected ? AppTheme.ink : AppTheme.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        );

      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Kendi kelimelerin var mı?',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'İstersen ekle, istemezsen bu adımı atla.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 16),
            Container(
              height: 130,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.ink, width: 2),
              ),
              child: TextField(
                controller: _wordsCtrl,
                maxLines: null,
                expands: true,
                onChanged: (val) {
                  setState(() {
                    _customWords = val
                        .split(',')
                        .map((w) => w.trim())
                        .where((w) => w.isNotEmpty)
                        .toList();
                  });
                },
                style: const TextStyle(fontSize: 16, height: 1.4),
                decoration: const InputDecoration.collapsed(
                  hintText: 'Virgülle ayır: kedi, dondurma, uçak',
                  hintStyle: TextStyle(color: AppTheme.muted),
                ),
              ),
            ),
            if (_customWords.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _customWords.take(20).map((w) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppTheme.ink, width: 2),
                    ),
                    child: Text(
                      w,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        );

      default:
        final summaryRows = [
          (0, 'Kategori', _cat ?? 'Karışık'),
          (1, 'Tur', '${_rounds ?? 3} tur'),
          (2, 'Çizim süresi', '${_time ?? 80} sn'),
          (
            3,
            'Kendi kelimelerin',
            _customWords.isNotEmpty ? '${_customWords.length} kelime' : 'Yok',
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Her şey hazır!',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'Bir şeyi değiştirmek istersen üstüne dokun.',
              style: TextStyle(fontSize: 15, color: AppTheme.inkSoft),
            ),
            const SizedBox(height: 16),
            KaralamaCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: List.generate(summaryRows.length, (idx) {
                  final row = summaryRows[idx];
                  final isLast = idx == summaryRows.length - 1;
                  return InkWell(
                    onTap: () {
                      _returnToSum = true;
                      _showStep(row.$1, -1);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      decoration: BoxDecoration(
                        border: isLast
                            ? null
                            : const Border(bottom: BorderSide(color: AppTheme.paper, width: 2)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.$2,
                              style: const TextStyle(fontSize: 14, color: AppTheme.inkSoft),
                            ),
                          ),
                          Text(
                            row.$3,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right_rounded, color: AppTheme.inkSoft, size: 22),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        );
    }
  }
}

class _WizardTile extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String subtitle;

  const _WizardTile({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppTheme.marker : AppTheme.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.ink, width: 2),
          boxShadow: selected
              ? const [BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))]
              : null,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: selected ? AppTheme.ink : AppTheme.inkSoft,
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
