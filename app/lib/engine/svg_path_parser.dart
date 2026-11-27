import 'dart:ui' as ui;

/// Gemini 2.5 Flash tarafından üretilen SVG `<path d="...">` eğrilerini (M, L, H, V, C, S, Q, T, Z)
/// 1000x875 sanal tuvalden hedef `Size` boyutuna ölçekleyerek saf `ui.Path` nesnesine çevirir.
class SvgPathParser {
  static const double virtualW = 1000.0;
  static const double virtualH = 875.0;

  static final RegExp _tokenReg = RegExp(
    r'([MmLlHhVvCcSsQqTtAaZz])|([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)',
  );

  static ui.Path parse(String d, ui.Size targetSize) {
    final path = ui.Path();
    if (d.isEmpty || targetSize.width <= 0 || targetSize.height <= 0) {
      return path;
    }

    final sx = targetSize.width / virtualW;
    final sy = targetSize.height / virtualH;

    final tokens = _tokenReg.allMatches(d).map((m) => m.group(0)!).toList();
    int i = 0;
    String cmd = '';

    double cx = 0, cy = 0;
    double startX = 0, startY = 0;
    double lastCtrlX = 0, lastCtrlY = 0;
    String prevCmd = '';

    bool hasMoreNumbers() {
      if (i >= tokens.length) return false;
      final c = tokens[i].codeUnitAt(0);
      final isLetter = (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
      return !isLetter;
    }

    double nextNum() {
      if (i >= tokens.length) return 0.0;
      return double.tryParse(tokens[i++]) ?? 0.0;
    }

    while (i < tokens.length) {
      final tok = tokens[i];
      final code = tok.codeUnitAt(0);
      final isLetter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
      if (isLetter) {
        cmd = tok;
        i++;
      } else if (cmd.isEmpty) {
        i++;
        continue;
      }

      switch (cmd) {
        case 'M':
          cx = nextNum();
          cy = nextNum();
          startX = cx;
          startY = cy;
          path.moveTo(cx * sx, cy * sy);
          cmd = 'L';
          break;

        case 'm':
          cx += nextNum();
          cy += nextNum();
          startX = cx;
          startY = cy;
          path.moveTo(cx * sx, cy * sy);
          cmd = 'l';
          break;

        case 'L':
          cx = nextNum();
          cy = nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'l':
          cx += nextNum();
          cy += nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'H':
          cx = nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'h':
          cx += nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'V':
          cy = nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'v':
          cy += nextNum();
          path.lineTo(cx * sx, cy * sy);
          break;

        case 'C':
          final x1 = nextNum(), y1 = nextNum();
          final x2 = nextNum(), y2 = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCtrlX = x2;
          lastCtrlY = y2;
          path.cubicTo(x1 * sx, y1 * sy, x2 * sx, y2 * sy, cx * sx, cy * sy);
          break;

        case 'c':
          final x1 = cx + nextNum(), y1 = cy + nextNum();
          final x2 = cx + nextNum(), y2 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          lastCtrlX = x2;
          lastCtrlY = y2;
          path.cubicTo(x1 * sx, y1 * sy, x2 * sx, y2 * sy, cx * sx, cy * sy);
          break;

        case 'S':
          final x1 = (prevCmd == 'C' || prevCmd == 'c' || prevCmd == 'S' || prevCmd == 's')
              ? (2 * cx - lastCtrlX)
              : cx;
          final y1 = (prevCmd == 'C' || prevCmd == 'c' || prevCmd == 'S' || prevCmd == 's')
              ? (2 * cy - lastCtrlY)
              : cy;
          final x2 = nextNum(), y2 = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCtrlX = x2;
          lastCtrlY = y2;
          path.cubicTo(x1 * sx, y1 * sy, x2 * sx, y2 * sy, cx * sx, cy * sy);
          break;

        case 's':
          final x1 = (prevCmd == 'C' || prevCmd == 'c' || prevCmd == 'S' || prevCmd == 's')
              ? (2 * cx - lastCtrlX)
              : cx;
          final y1 = (prevCmd == 'C' || prevCmd == 'c' || prevCmd == 'S' || prevCmd == 's')
              ? (2 * cy - lastCtrlY)
              : cy;
          final x2 = cx + nextNum(), y2 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          lastCtrlX = x2;
          lastCtrlY = y2;
          path.cubicTo(x1 * sx, y1 * sy, x2 * sx, y2 * sy, cx * sx, cy * sy);
          break;

        case 'Q':
          final x1 = nextNum(), y1 = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCtrlX = x1;
          lastCtrlY = y1;
          path.quadraticBezierTo(x1 * sx, y1 * sy, cx * sx, cy * sy);
          break;

        case 'q':
          final x1 = cx + nextNum(), y1 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          lastCtrlX = x1;
          lastCtrlY = y1;
          path.quadraticBezierTo(x1 * sx, y1 * sy, cx * sx, cy * sy);
          break;

        case 'T':
          final x1 = (prevCmd == 'Q' || prevCmd == 'q' || prevCmd == 'T' || prevCmd == 't')
              ? (2 * cx - lastCtrlX)
              : cx;
          final y1 = (prevCmd == 'Q' || prevCmd == 'q' || prevCmd == 'T' || prevCmd == 't')
              ? (2 * cy - lastCtrlY)
              : cy;
          cx = nextNum();
          cy = nextNum();
          lastCtrlX = x1;
          lastCtrlY = y1;
          path.quadraticBezierTo(x1 * sx, y1 * sy, cx * sx, cy * sy);
          break;

        case 't':
          final x1 = (prevCmd == 'Q' || prevCmd == 'q' || prevCmd == 'T' || prevCmd == 't')
              ? (2 * cx - lastCtrlX)
              : cx;
          final y1 = (prevCmd == 'Q' || prevCmd == 'q' || prevCmd == 'T' || prevCmd == 't')
              ? (2 * cy - lastCtrlY)
              : cy;
          cx += nextNum();
          cy += nextNum();
          lastCtrlX = x1;
          lastCtrlY = y1;
          path.quadraticBezierTo(x1 * sx, y1 * sy, cx * sx, cy * sy);
          break;

        case 'A':
        case 'a':
          final isRel = cmd == 'a';
          final rx = nextNum().abs() * sx;
          final ry = nextNum().abs() * sy;
          final xAxisRot = nextNum() * 3.1415926535 / 180.0;
          final largeArc = nextNum() != 0;
          final sweep = nextNum() != 0;
          final nx = isRel ? cx + nextNum() : nextNum();
          final ny = isRel ? cy + nextNum() : nextNum();
          cx = nx;
          cy = ny;
          path.arcToPoint(
            ui.Offset(cx * sx, cy * sy),
            radius: ui.Radius.elliptical(rx > 0 ? rx : 1, ry > 0 ? ry : 1),
            rotation: xAxisRot,
            largeArc: largeArc,
            clockwise: sweep,
          );
          break;

        case 'Z':
        case 'z':
          path.close();
          cx = startX;
          cy = startY;
          if (!hasMoreNumbers()) cmd = '';
          break;

        default:
          i++;
          break;
      }
      prevCmd = cmd;
    }

    return path;
  }
}
