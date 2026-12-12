import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/app_message.dart';
import '../theme/app_theme.dart';

/// Distinct, high-contrast "Market Wire" card for automated System Messages.
///
/// Uses the narrow monospaced font `Iosevka Charon Mono` (Medium) with
/// tabular support so `$` figures and percentage deltas align cleanly on phone
/// screens.
class SystemMessageCard extends StatelessWidget {
  const SystemMessageCard({
    super.key,
    required this.message,
    this.isUnread = false,
    this.onTap,
  });

  final AppMessage message;
  final bool isUnread;
  final VoidCallback? onTap;

  /// Loads `Iosevka Charon Mono` (Medium) via Google Fonts with a safe
  /// monospace fallback for offline/test environments.
  static TextStyle monoStyle({
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w500,
    double? height,
    double? letterSpacing,
  }) {
    try {
      return GoogleFonts.getFont(
        'Iosevka Charon Mono',
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    } catch (_) {
      return TextStyle(
        fontFamily: 'monospace',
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
    final p = context.palette;
    final accent = switch (message.severity) {
      MessageSeverity.alert => p.negative,
      MessageSeverity.watch => p.warning,
      MessageSeverity.info => p.accent,
    };
    final badgeLabel = switch (message.severity) {
      MessageSeverity.alert => 'URGENT',
      MessageSeverity.watch => 'WATCH',
      MessageSeverity.info => 'SYSTEM',
    };
    final table = message.resolvedTable;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isUnread ? accent.withValues(alpha: 0.65) : p.border,
              width: isUnread ? 1.3 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Urgent / Wire accent rail
                Container(width: 4, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header row: severity tag + source + relative time
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                badgeLabel,
                                style: monoStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            if (message.sourceLabel != null) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  message.sourceLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: monoStyle(
                                    fontSize: 10.5,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                            ] else
                              const Spacer(),
                            const SizedBox(width: 6),
                            Text(
                              _relativeTime(message.createdAt),
                              style: monoStyle(
                                fontSize: 10.5,
                                color: p.textMuted,
                              ),
                            ),
                            if (isUnread) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 8),

                        // Title
                        Text(
                          message.title,
                          style: monoStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                            letterSpacing: 0.2,
                          ),
                        ),

                        if (message.proseBody.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            message.proseBody,
                            style: monoStyle(
                              fontSize: 12,
                              color: p.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],

                        if (table != null) ...[
                          const SizedBox(height: 10),
                          _MonospaceTable(table: table),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class _MonospaceTable extends StatelessWidget {
  const _MonospaceTable({required this.table});

  final MessageTableData table;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colCount = table.headers.length;

    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
          horizontalInside: BorderSide(
            color: p.border.withValues(alpha: 0.7),
            width: 0.7,
          ),
        ),
        children: [
          // Header row
          TableRow(
            decoration: BoxDecoration(
              color: p.surfaceHigh.withValues(alpha: 0.75),
            ),
            children: [
              for (var c = 0; c < colCount; c++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    table.headers[c],
                    textAlign: table.isRightAligned(c)
                        ? TextAlign.right
                        : TextAlign.left,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SystemMessageCard.monoStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: p.textMuted,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
            ],
          ),

          // Data rows
          for (final row in table.rows)
            TableRow(
              children: [
                for (var c = 0; c < colCount; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: _TableCellText(
                      value: c < row.length ? row[c] : '—',
                      isFirstCol: c == 0,
                      rightAlign: table.isRightAligned(c),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TableCellText extends StatelessWidget {
  const _TableCellText({
    required this.value,
    required this.isFirstCol,
    required this.rightAlign,
  });

  final String value;
  final bool isFirstCol;
  final bool rightAlign;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Color color = isFirstCol ? p.textPrimary : p.textSecondary;
    if (!isFirstCol) {
      if (value.startsWith('+')) {
        color = p.positive;
      } else if (value.startsWith('-')) {
        color = p.negative;
      } else if (value.startsWith('\$')) {
        color = p.textPrimary;
      }
    }

    return Text(
      value,
      textAlign: rightAlign ? TextAlign.right : TextAlign.left,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: SystemMessageCard.monoStyle(
        fontSize: 11.5,
        fontWeight: isFirstCol ? FontWeight.w700 : FontWeight.w500,
        color: color,
      ),
    );
  }
}
