import 'package:flutter/material.dart';

class AppTheme {
  // index.html :root birebir renk değişkenleri
  static const Color paper = Color(0xFFEEF2F8);
  static const Color grid = Color(0xFFD9E1EE);
  static const Color ink = Color(0xFF172340);
  static const Color inkSoft = Color(0xFF4A5878);
  static const Color muted = Color(0xFF56627F);
  static const Color marker = Color(0xFFFFCF33);
  static const Color red = Color(0xFFE5484D);
  static const Color redDark = Color(0xFFC93338);
  static const Color redBg = Color(0xFFFDE8E8);
  static const Color redText = Color(0xFFB42328);
  static const Color blue = Color(0xFF2F6FEB);
  static const Color orange = Color(0xFFFF9A3C);
  static const Color ok = Color(0xFF1F7A45);
  static const Color okBg = Color(0xFFE4F5EC);
  static const Color greenDot = Color(0xFF3DBE7A);
  static const Color mePillBg = Color(0xFFFFF6D6);
  static const Color closeBg = Color(0xFFFFF1C7);
  static const Color closeText = Color(0xFF7A5600);
  static const Color dashedBorder = Color(0xFF7C89A6);
  static const Color white = Color(0xFFFFFFFF);

  // Avatar renkleri (AV_COLORS in index.html)
  static const List<(int, String)> avatarColors = [
    (0xFFFFCF33, 'Sarı'),
    (0xFFFF8A7A, 'Mercan'),
    (0xFF7FD1AE, 'Nane'),
    (0xFF8DB4FF, 'Mavi'),
    (0xFFC9A7FF, 'Lila'),
    (0xFFFFFFFF, 'Beyaz'),
  ];

  // Hızlı 7 renk (QUICK in index.html)
  static const List<(int, String)> quickColors = [
    (0xFF172340, 'Lacivert'),
    (0xFFE5484D, 'Kırmızı'),
    (0xFFFF9A3C, 'Turuncu'),
    (0xFFFFCF33, 'Sarı'),
    (0xFF3DBE7A, 'Yeşil'),
    (0xFF2F6FEB, 'Mavi'),
    (0xFF9B6BFF, 'Mor'),
  ];

  // 24 renk açılır paleti (PALETTE in index.html)
  static const List<int> fullPalette = [
    0xFF111827,
    0xFF6B7280,
    0xFFD1D5DB,
    0xFFFFFFFF,
    0xFF8A5A3C,
    0xFF7F1D1D,
    0xFFE5484D,
    0xFFFF8A7A,
    0xFFFFB3C1,
    0xFFEC4899,
    0xFFC2410C,
    0xFFFF9A3C,
    0xFFFFCF33,
    0xFFFDE68A,
    0xFFA3E635,
    0xFF3DBE7A,
    0xFF0F766E,
    0xFF22D3EE,
    0xFF8DB4FF,
    0xFF2F6FEB,
    0xFF1E3A8A,
    0xFF9B6BFF,
    0xFF6D28D9,
    0xFFC9A7FF,
  ];

  // Kategori renkleri (CAT_COLOR in index.html)
  static Color categoryColor(String cat) {
    switch (cat) {
      case 'Hayvanlar':
        return const Color(0xFF7FD1AE);
      case 'Yemekler':
        return const Color(0xFFFF8A7A);
      case 'Bel Altı +18':
        return const Color(0xFFC9A7FF);
      default:
        return marker;
    }
  }

  static String turkishInitial(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final ch = trimmed[0];
    if (ch == 'i') return 'İ';
    if (ch == 'ı') return 'I';
    return ch.toUpperCase();
  }

  static String turkishCapitalize(String word) {
    if (word.isEmpty) return '';
    return turkishInitial(word) + word.substring(1);
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'BricolageGrotesque',
      scaffoldBackgroundColor: paper,
      colorScheme: ColorScheme.fromSeed(
        seedColor: marker,
        primary: ink,
        surface: white,
        brightness: Brightness.light,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
  }
}
