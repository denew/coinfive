import 'dart:ui';

/// Lightweight, zero-dependency SVG `d` path parser supporting
/// M/m, L/l, H/h, V/v, C/c, S/s, Q/q, T/t, Z/z and scientific notation.
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = _tokenize(d);
  var i = 0;

  double cx = 0;
  double cy = 0;
  double startX = 0;
  double startY = 0;
  double lastCtrlX = 0;
  double lastCtrlY = 0;
  String lastCmd = '';
  String cmd = '';

  bool hasNumber() => i < tokens.length && !_isCommand(tokens[i]);
  double nextNum() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    if (_isCommand(tokens[i])) {
      cmd = tokens[i++];
    } else if (cmd.isEmpty) {
      break;
    }

    switch (cmd) {
      case 'M':
        cx = nextNum();
        cy = nextNum();
        startX = cx;
        startY = cy;
        path.moveTo(cx, cy);
        lastCmd = 'M';
        cmd = 'L'; // Subsequent coordinate pairs are implicit LineTo
      case 'm':
        cx += nextNum();
        cy += nextNum();
        startX = cx;
        startY = cy;
        path.moveTo(cx, cy);
        lastCmd = 'm';
        cmd = 'l';
      case 'L':
        cx = nextNum();
        cy = nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'L';
      case 'l':
        cx += nextNum();
        cy += nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'l';
      case 'H':
        cx = nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'H';
      case 'h':
        cx += nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'h';
      case 'V':
        cy = nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'V';
      case 'v':
        cy += nextNum();
        path.lineTo(cx, cy);
        lastCmd = 'v';
      case 'C':
        final x1 = nextNum();
        final y1 = nextNum();
        final x2 = nextNum();
        final y2 = nextNum();
        final x = nextNum();
        final y = nextNum();
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastCtrlX = x2;
        lastCtrlY = y2;
        cx = x;
        cy = y;
        lastCmd = 'C';
      case 'c':
        final x1 = cx + nextNum();
        final y1 = cy + nextNum();
        final x2 = cx + nextNum();
        final y2 = cy + nextNum();
        final x = cx + nextNum();
        final y = cy + nextNum();
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastCtrlX = x2;
        lastCtrlY = y2;
        cx = x;
        cy = y;
        lastCmd = 'c';
      case 'S':
        final x1 = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cx - lastCtrlX
            : cx;
        final y1 = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cy - lastCtrlY
            : cy;
        final x2 = nextNum();
        final y2 = nextNum();
        final x = nextNum();
        final y = nextNum();
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastCtrlX = x2;
        lastCtrlY = y2;
        cx = x;
        cy = y;
        lastCmd = 'S';
      case 's':
        final x1 = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cx - lastCtrlX
            : cx;
        final y1 = (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * cy - lastCtrlY
            : cy;
        final x2 = cx + nextNum();
        final y2 = cy + nextNum();
        final x = cx + nextNum();
        final y = cy + nextNum();
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastCtrlX = x2;
        lastCtrlY = y2;
        cx = x;
        cy = y;
        lastCmd = 's';
      case 'Q':
        final x1 = nextNum();
        final y1 = nextNum();
        final x = nextNum();
        final y = nextNum();
        path.quadraticBezierTo(x1, y1, x, y);
        lastCtrlX = x1;
        lastCtrlY = y1;
        cx = x;
        cy = y;
        lastCmd = 'Q';
      case 'q':
        final x1 = cx + nextNum();
        final y1 = cy + nextNum();
        final x = cx + nextNum();
        final y = cy + nextNum();
        path.quadraticBezierTo(x1, y1, x, y);
        lastCtrlX = x1;
        lastCtrlY = y1;
        cx = x;
        cy = y;
        lastCmd = 'q';
      case 'T':
        final x1 = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * cx - lastCtrlX
            : cx;
        final y1 = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * cy - lastCtrlY
            : cy;
        final x = nextNum();
        final y = nextNum();
        path.quadraticBezierTo(x1, y1, x, y);
        lastCtrlX = x1;
        lastCtrlY = y1;
        cx = x;
        cy = y;
        lastCmd = 'T';
      case 't':
        final x1 = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * cx - lastCtrlX
            : cx;
        final y1 = (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * cy - lastCtrlY
            : cy;
        final x = cx + nextNum();
        final y = cy + nextNum();
        path.quadraticBezierTo(x1, y1, x, y);
        lastCtrlX = x1;
        lastCtrlY = y1;
        cx = x;
        cy = y;
        lastCmd = 't';
      case 'Z':
      case 'z':
        path.close();
        cx = startX;
        cy = startY;
        lastCmd = cmd;
        if (!hasNumber()) {
          cmd = '';
        }
      default:
        // Unsupported command; stop safely
        return path;
    }
  }

  return path;
}

final RegExp _tokenRegex = RegExp(
  r'([MmLlHhVvCcSsQqTtZz])|([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)',
);

List<String> _tokenize(String d) {
  return _tokenRegex.allMatches(d).map((m) => m.group(0)!).toList();
}

bool _isCommand(String token) {
  if (token.length != 1) return false;
  final c = token.codeUnitAt(0);
  return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
}
