import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/app_message.dart';

/// Manual "Notepad" startup announcement dialog.
///
/// Uses `assets/notepad.png` as the perforated top header strip and extends
/// seamlessly onto matching off-white ruled paper so any message length fits
/// naturally without distortion or rotation.
class NotepadDialog extends StatelessWidget {
  const NotepadDialog({
    super.key,
    required this.message,
    this.onDismiss,
    this.onDismissForever,
  });

  final AppMessage message;
  final VoidCallback? onDismiss;
  final VoidCallback? onDismissForever;

  /// Matches the `#F2F2F2` paper tone of `assets/notepad.png`.
  static const Color paperColor = Color(0xFFF2F2F2);
  static const Color inkColor = Color(0xFF1E293B);
  static const Color inkMuted = Color(0xFF64748B);
  static const Color ruleLineColor = Color(0xFFD8DEE6);

  static Future<void> show(
    BuildContext context, {
    required AppMessage message,
    VoidCallback? onDismiss,
    VoidCallback? onDismissForever,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => NotepadDialog(
        message: message,
        onDismiss: () {
          Navigator.of(ctx).pop();
          onDismiss?.call();
        },
        onDismissForever: onDismissForever == null
            ? null
            : () {
                Navigator.of(ctx).pop();
                onDismissForever();
              },
      ),
    );
  }

  static TextStyle notepadFont({
    required double fontSize,
    FontWeight fontWeight = FontWeight.w700,
    Color color = inkColor,
    double? height,
    double? letterSpacing,
  }) {
    try {
      return GoogleFonts.waitingForTheSunrise(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    } catch (_) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.74;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.36),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Torn / spiral-punched header strip from assets/notepad.png
              Image.asset(
                'assets/notepad.png',
                fit: BoxFit.fitWidth,
                width: double.infinity,
                filterQuality: FilterQuality.medium,
              ),

              // Seamlessly extended ruled paper body
              Flexible(
                child: Container(
                  decoration: const BoxDecoration(
                    color: paperColor,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(10),
                      bottomRight: Radius.circular(10),
                    ),
                  ),
                  child: CustomPaint(
                    painter: _RuledPaperPainter(lineColor: ruleLineColor),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(22, 8, 22, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (message.sourceLabel != null) ...[
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        message.sourceLabel!.toUpperCase(),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.9,
                                          color: inkMuted,
                                        ),
                                      ),
                                      Text(
                                        _formatDate(message.createdAt),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Text(
                                  message.title,
                                  style: notepadFont(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: inkColor,
                                    height: 1.15,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  message.proseBody,
                                  style: notepadFont(
                                    fontSize: 21,
                                    color: inkColor,
                                    height: 1.38,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Pinned dismiss bar so "Dismiss" and "Got it" are always reachable
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 6, 22, 16),
                          child: Row(
                            mainAxisAlignment: onDismissForever != null
                                ? MainAxisAlignment.spaceBetween
                                : MainAxisAlignment.end,
                            children: [
                              if (onDismissForever != null)
                                TextButton.icon(
                                  onPressed: onDismissForever,
                                  style: TextButton.styleFrom(
                                    foregroundColor: inkMuted,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                  ),
                                  icon: const Icon(Icons.close_rounded, size: 17),
                                  label: const Text(
                                    'Dismiss',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              FilledButton.icon(
                                onPressed: onDismiss ??
                                    () => Navigator.of(context).pop(),
                                style: FilledButton.styleFrom(
                                  backgroundColor: inkColor,
                                  foregroundColor: paperColor,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.check_rounded, size: 17),
                                label: const Text(
                                  'Got it',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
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
  }

  static String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]}';
  }
}

class _RuledPaperPainter extends CustomPainter {
  const _RuledPaperPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;

    const spacing = 29.0;
    for (var y = spacing; y < size.height - 12; y += spacing) {
      canvas.drawLine(Offset(14, y), Offset(size.width - 14, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RuledPaperPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}
