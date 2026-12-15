enum InvestmentViewMode {
  investments,
  hours,
  days,
  weeks,
}

extension InvestmentViewModeInfo on InvestmentViewMode {
  String get label {
    switch (this) {
      case InvestmentViewMode.investments:
        return 'Investments';
      case InvestmentViewMode.hours:
        return 'Hours';
      case InvestmentViewMode.days:
        return 'Days';
      case InvestmentViewMode.weeks:
        return 'Weeks';
    }
  }
}

/// A single app-tracked investment entry (logged automatically via wallet
/// snapshot diff or manually in CoinFive).
class InvestmentEntry {
  const InvestmentEntry({
    required this.id,
    required this.symbol,
    required this.name,
    required this.mintAddress,
    required this.entryPriceUsd,
    required this.amountUsd,
    required this.timestamp,
    this.currentPriceUsd,
    this.imageUrl,
    this.walletAddress,
    this.soldSymbol,
    this.soldAmount,
    this.boughtQuantity,
    this.isAutoSynced = false,
    this.exitPriceUsd,
    this.closedAt,
  });

  final String id;
  final String symbol;
  final String name;
  final String mintAddress;
  final double entryPriceUsd;
  final double amountUsd;
  final DateTime timestamp;
  final double? currentPriceUsd;
  final String? imageUrl;
  final String? walletAddress;
  final String? soldSymbol;
  final double? soldAmount;
  final double? boughtQuantity;
  final bool isAutoSynced;
  final double? exitPriceUsd;
  final DateTime? closedAt;

  bool get isClosed => exitPriceUsd != null || closedAt != null;

  double get effectivePriceUsd =>
      exitPriceUsd ?? currentPriceUsd ?? entryPriceUsd;

  double get quantity =>
      boughtQuantity ?? (entryPriceUsd > 0 ? amountUsd / entryPriceUsd : 0);

  double get currentValueUsd => quantity * effectivePriceUsd;

  double get pnlUsd => currentValueUsd - amountUsd;

  double get pnlPct => amountUsd > 0 ? (pnlUsd / amountUsd) * 100 : 0;

  String? get shortWallet {
    final w = walletAddress;
    if (w == null || w.length < 10) return w;
    return '${w.substring(0, 4)}…${w.substring(w.length - 4)}';
  }

  InvestmentEntry copyWith({
    double? currentPriceUsd,
    String? imageUrl,
    double? exitPriceUsd,
    DateTime? closedAt,
  }) {
    return InvestmentEntry(
      id: id,
      symbol: symbol,
      name: name,
      mintAddress: mintAddress,
      entryPriceUsd: entryPriceUsd,
      amountUsd: amountUsd,
      timestamp: timestamp,
      currentPriceUsd: currentPriceUsd ?? this.currentPriceUsd,
      imageUrl: imageUrl ?? this.imageUrl,
      walletAddress: walletAddress,
      soldSymbol: soldSymbol,
      soldAmount: soldAmount,
      boughtQuantity: boughtQuantity,
      isAutoSynced: isAutoSynced,
      exitPriceUsd: exitPriceUsd ?? this.exitPriceUsd,
      closedAt: closedAt ?? this.closedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'name': name,
        'mintAddress': mintAddress,
        'entryPriceUsd': entryPriceUsd,
        'amountUsd': amountUsd,
        'timestamp': timestamp.toIso8601String(),
        if (currentPriceUsd != null) 'currentPriceUsd': currentPriceUsd,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (walletAddress != null) 'walletAddress': walletAddress,
        if (soldSymbol != null) 'soldSymbol': soldSymbol,
        if (soldAmount != null) 'soldAmount': soldAmount,
        if (boughtQuantity != null) 'boughtQuantity': boughtQuantity,
        if (isAutoSynced) 'isAutoSynced': isAutoSynced,
        if (exitPriceUsd != null) 'exitPriceUsd': exitPriceUsd,
        if (closedAt != null) 'closedAt': closedAt!.toIso8601String(),
      };

  factory InvestmentEntry.fromJson(Map<String, dynamic> json) {
    return InvestmentEntry(
      id: json['id'] as String? ?? '',
      symbol: json['symbol'] as String? ?? 'TOKEN',
      name: json['name'] as String? ?? 'Token',
      mintAddress: json['mintAddress'] as String? ?? '',
      entryPriceUsd: (json['entryPriceUsd'] as num?)?.toDouble() ?? 0,
      amountUsd: (json['amountUsd'] as num?)?.toDouble() ?? 0,
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now(),
      currentPriceUsd: (json['currentPriceUsd'] as num?)?.toDouble(),
      imageUrl: json['imageUrl'] as String?,
      walletAddress: json['walletAddress'] as String?,
      soldSymbol: json['soldSymbol'] as String?,
      soldAmount: (json['soldAmount'] as num?)?.toDouble(),
      boughtQuantity: (json['boughtQuantity'] as num?)?.toDouble(),
      isAutoSynced: json['isAutoSynced'] == true,
      exitPriceUsd: (json['exitPriceUsd'] as num?)?.toDouble(),
      closedAt: json['closedAt'] != null
          ? DateTime.tryParse(json['closedAt'].toString())
          : null,
    );
  }
}

/// Point-in-time `{mint -> uiAmount}` snapshot for a connected Solana wallet.
class WalletSnapshot {
  const WalletSnapshot({
    required this.walletAddress,
    required this.capturedAt,
    required this.holdings,
  });

  final String walletAddress;
  final DateTime capturedAt;
  final Map<String, double> holdings;

  Map<String, dynamic> toJson() => {
        'walletAddress': walletAddress,
        'capturedAt': capturedAt.toIso8601String(),
        'holdings': holdings,
      };

  factory WalletSnapshot.fromJson(Map<String, dynamic> json) {
    final raw = json['holdings'] as Map<String, dynamic>? ?? const {};
    final parsed = <String, double>{};
    for (final entry in raw.entries) {
      final v = (entry.value as num?)?.toDouble();
      if (v != null && v > 0) parsed[entry.key] = v;
    }
    return WalletSnapshot(
      walletAddress: json['walletAddress'] as String? ?? '',
      capturedAt: DateTime.tryParse(json['capturedAt']?.toString() ?? '') ??
          DateTime.now(),
      holdings: parsed,
    );
  }
}

class WalletSyncResult {
  const WalletSyncResult({
    required this.ok,
    required this.newTrades,
    required this.message,
  });

  final bool ok;
  final int newTrades;
  final String message;
}

class InvestmentPeriodBucket {
  const InvestmentPeriodBucket({
    required this.label,
    required this.tradeCount,
    required this.investedUsd,
    required this.pnlUsd,
  });

  final String label;
  final int tradeCount;
  final double investedUsd;
  final double pnlUsd;

  double get pnlPct => investedUsd > 0 ? (pnlUsd / investedUsd) * 100 : 0;

  /// Aggregates [entries] into the last 5 rolling Hours, Days, or Weeks.
  static List<InvestmentPeriodBucket> buildLastFive(
    List<InvestmentEntry> entries,
    InvestmentViewMode mode, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final Duration span;
    final List<String> labels;

    switch (mode) {
      case InvestmentViewMode.hours:
        span = const Duration(hours: 1);
        labels = const ['Last 1h', '-1h to -2h', '-2h to -3h', '-3h to -4h', '-4h to -5h'];
      case InvestmentViewMode.days:
        span = const Duration(days: 1);
        labels = const ['Today', '-1 day', '-2 days', '-3 days', '-4 days'];
      case InvestmentViewMode.weeks:
        span = const Duration(days: 7);
        labels = const ['This week', '-1 week', '-2 weeks', '-3 weeks', '-4 weeks'];
      case InvestmentViewMode.investments:
        return const [];
    }

    final buckets = <InvestmentPeriodBucket>[];
    for (var i = 0; i < 5; i++) {
      final upper = ref.subtract(span * i);
      final lower = ref.subtract(span * (i + 1));
      var count = 0;
      var invested = 0.0;
      var pnl = 0.0;

      for (final e in entries) {
        final inWindow = !e.timestamp.isAfter(upper) &&
            e.timestamp.isAfter(lower);
        if (inWindow) {
          count++;
          invested += e.amountUsd;
          pnl += e.pnlUsd;
        }
      }

      buckets.add(
        InvestmentPeriodBucket(
          label: labels[i],
          tradeCount: count,
          investedUsd: invested,
          pnlUsd: pnl,
        ),
      );
    }
    return buckets;
  }
}
