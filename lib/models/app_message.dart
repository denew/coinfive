enum AppMessageKind {
  notepad,
  system,
}

enum MessageSeverity {
  info,
  watch,
  alert,
}

/// Tabular data rendered inside a System Message in narrow monospace font.
class MessageTableData {
  const MessageTableData({
    required this.headers,
    required this.rows,
    this.rightAlignColumns,
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// Optional per-column right-alignment flags. When omitted, columns whose
  /// values look numeric or start with `$` / `+` / `-` auto-align right.
  final List<bool>? rightAlignColumns;

  bool isRightAligned(int colIndex) {
    if (rightAlignColumns != null && colIndex < rightAlignColumns!.length) {
      return rightAlignColumns![colIndex];
    }
    if (colIndex == 0) return false;
    for (final row in rows) {
      if (colIndex >= row.length) continue;
      final cell = row[colIndex].trim();
      if (cell.isEmpty) continue;
      if (cell.startsWith('\$') ||
          cell.startsWith('+') ||
          cell.startsWith('-') ||
          cell.endsWith('%') ||
          RegExp(r'^\d').hasMatch(cell)) {
        return true;
      }
    }
    return false;
  }

  /// Parses a standard Markdown pipe-table block into [MessageTableData].
  /// Returns null if [markdown] does not contain a valid pipe table.
  static MessageTableData? tryParseMarkdown(String markdown) {
    final lines = markdown
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.startsWith('|') && l.endsWith('|'))
        .toList();
    if (lines.length < 2) return null;

    List<String> splitRow(String line) {
      final inner = line.substring(1, line.length - 1);
      return inner.split('|').map((c) => c.trim()).toList();
    }

    final headers = splitRow(lines.first);
    final rows = <List<String>>[];

    for (var i = 1; i < lines.length; i++) {
      final cells = splitRow(lines[i]);
      // Skip markdown separator rows like |---|---|---|
      final isSeparator = cells.every(
        (c) => RegExp(r'^:?-{2,}:?$').hasMatch(c),
      );
      if (isSeparator) continue;
      rows.add(cells);
    }

    if (headers.isEmpty || rows.isEmpty) return null;
    return MessageTableData(headers: headers, rows: rows);
  }

  Map<String, dynamic> toJson() => {
        'headers': headers,
        'rows': rows,
        if (rightAlignColumns != null) 'rightAlignColumns': rightAlignColumns,
      };

  factory MessageTableData.fromJson(Map<String, dynamic> json) {
    final headers = (json['headers'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final rows = (json['rows'] as List<dynamic>? ?? const [])
        .whereType<List<dynamic>>()
        .map((r) => r.map((c) => c.toString()).toList())
        .toList();
    final align = (json['rightAlignColumns'] as List<dynamic>?)
        ?.map((e) => e == true)
        .toList();
    return MessageTableData(
      headers: headers,
      rows: rows,
      rightAlignColumns: align,
    );
  }
}

/// A manual "Notepad" startup announcement or an automated tabular "System"
/// alert. Mirrors the Firestore `notices/{noticeId}` document schema.
class AppMessage {
  const AppMessage({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.startsAt,
    this.expiresAt,
    this.severity = MessageSeverity.info,
    this.showOnceOnStartup = false,
    this.sourceLabel,
    this.table,
  });

  final String id;
  final AppMessageKind kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final MessageSeverity severity;
  final bool showOnceOnStartup;
  final String? sourceLabel;
  final MessageTableData? table;

  bool isActiveAt(DateTime now) {
    if (startsAt != null && now.isBefore(startsAt!)) return false;
    if (expiresAt != null && now.isAfter(expiresAt!)) return false;
    return true;
  }

  /// Extracts either an explicit [table] or a Markdown pipe-table embedded
  /// inside [body].
  MessageTableData? get resolvedTable =>
      table ?? MessageTableData.tryParseMarkdown(body);

  /// Body text with any embedded Markdown pipe-table lines stripped out so
  /// prose and table can render cleanly in separate blocks.
  String get proseBody {
    if (table != null) return body.trim();
    final nonTableLines = body.split('\n').where((l) {
      final t = l.trim();
      return !(t.startsWith('|') && t.endsWith('|'));
    });
    return nonTableLines.join('\n').trim();
  }

  factory AppMessage.fromJson(Map<String, dynamic> json) {
    final kindStr = (json['kind'] as String? ?? 'system').toLowerCase();
    final sevStr = (json['severity'] as String? ?? 'info').toLowerCase();
    DateTime? parseDate(Object? v) =>
        v is String ? DateTime.tryParse(v) : null;

    return AppMessage(
      id: json['id'] as String? ?? '',
      kind: kindStr == 'notepad'
          ? AppMessageKind.notepad
          : AppMessageKind.system,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      createdAt: parseDate(json['createdAt']) ?? DateTime.now(),
      startsAt: parseDate(json['startsAt']),
      expiresAt: parseDate(json['expiresAt']),
      severity: switch (sevStr) {
        'alert' => MessageSeverity.alert,
        'watch' => MessageSeverity.watch,
        _ => MessageSeverity.info,
      },
      showOnceOnStartup: json['showOnceOnStartup'] as bool? ?? false,
      sourceLabel: json['sourceLabel'] as String?,
      table: json['table'] is Map<String, dynamic>
          ? MessageTableData.fromJson(json['table'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (startsAt != null) 'startsAt': startsAt!.toIso8601String(),
        if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
        'severity': severity.name,
        'showOnceOnStartup': showOnceOnStartup,
        if (sourceLabel != null) 'sourceLabel': sourceLabel,
        if (table != null) 'table': table!.toJson(),
      };
}
