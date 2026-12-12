import 'dart:math';

enum RadarPeriod { hour, day, week, month }

extension RadarPeriodInfo on RadarPeriod {
  String get label {
    switch (this) {
      case RadarPeriod.hour:
        return 'Hour';
      case RadarPeriod.day:
        return 'Day';
      case RadarPeriod.week:
        return 'Week';
      case RadarPeriod.month:
        return 'Month';
    }
  }

  List<String> get axisLabels {
    switch (this) {
      case RadarPeriod.hour:
        return const ['Now', '-1h', '-2h', '-3h', '-4h'];
      case RadarPeriod.day:
        return const ['Now', '-1d', '-2d', '-3d', '-4d'];
      case RadarPeriod.week:
        return const ['Now', '-1w', '-2w', '-3w', '-4w'];
      case RadarPeriod.month:
        return const ['Now', '-1m', '-2m', '-3m', '-4m'];
    }
  }

  String get unitDescription {
    switch (this) {
      case RadarPeriod.hour:
        return 'Last 5 hours';
      case RadarPeriod.day:
        return 'Last 5 days';
      case RadarPeriod.week:
        return 'Last 5 weeks';
      case RadarPeriod.month:
        return 'Last 5 months';
    }
  }

  /// Minimum pool age in hours for this timeframe to have meaningful data.
  int get minPoolAgeHoursRequired {
    switch (this) {
      case RadarPeriod.hour:
        return 0;
      case RadarPeriod.day:
        return 24;
      case RadarPeriod.week:
        return 168;
      case RadarPeriod.month:
        return 720;
    }
  }
}

enum RadarDimension { liquidity, momentum, volume, maturity, safety }

extension RadarDimensionInfo on RadarDimension {
  String get label {
    switch (this) {
      case RadarDimension.liquidity:
        return 'Liquidity';
      case RadarDimension.momentum:
        return 'Momentum';
      case RadarDimension.volume:
        return 'Volume';
      case RadarDimension.maturity:
        return 'Maturity';
      case RadarDimension.safety:
        return 'Safety';
    }
  }

  String get shortBasis {
    switch (this) {
      case RadarDimension.liquidity:
        return 'Pool reserve depth & slippage resilience.';
      case RadarDimension.momentum:
        return 'Price trend velocity & directional persistence.';
      case RadarDimension.volume:
        return '24h trading turnover relative to pool size.';
      case RadarDimension.maturity:
        return 'Pool age & sustained on-chain lifespan.';
      case RadarDimension.safety:
        return 'Composite of GT score, liquidity stability & age.';
    }
  }

  /// Placeholder copy for the Help page (ready to replace with final text).
  String get helpText {
    switch (this) {
      case RadarDimension.liquidity:
        return 'Liquidity measures total pool reserves in USD and estimates how cleanly a trade executes without excessive price impact.';
      case RadarDimension.momentum:
        return 'Momentum tracks directional price change across recent intervals to distinguish sustained moves from brief spikes.';
      case RadarDimension.volume:
        return 'Volume evaluates 24-hour on-chain turnover and transaction activity against pool depth.';
      case RadarDimension.maturity:
        return 'Maturity reflects how long the primary liquidity pool has been active on Solana, helping frame fresh launches versus established markets.';
      case RadarDimension.safety:
        return 'Safety blends CoinGecko / GeckoTerminal health indicators with pool depth and age to surface obvious structural risks.';
    }
  }
}

class RadarScores {
  const RadarScores({
    required this.liquidity,
    required this.momentum,
    required this.volume,
    required this.maturity,
    required this.safety,
  });

  /// All values normalized 0..100 for the 5-spoke Radar ("Wagon Wheel") chart.
  final double liquidity;
  final double momentum;
  final double volume;
  final double maturity;
  final double safety;

  List<double> get values => [liquidity, momentum, volume, maturity, safety];

  double valueFor(RadarDimension dim) {
    switch (dim) {
      case RadarDimension.liquidity:
        return liquidity;
      case RadarDimension.momentum:
        return momentum;
      case RadarDimension.volume:
        return volume;
      case RadarDimension.maturity:
        return maturity;
      case RadarDimension.safety:
        return safety;
    }
  }

  static const List<String> labels = [
    'Liquidity',
    'Momentum',
    'Volume',
    'Maturity',
    'Safety',
  ];

  double get average =>
      (liquidity + momentum + volume + maturity + safety) / 5.0;
}

class TokenItem {
  const TokenItem({
    required this.symbol,
    required this.name,
    required this.mintAddress,
    required this.priceUsd,
    required this.change24hPct,
    required this.liquidityUsd,
    required this.volume24hUsd,
    required this.dexName,
    required this.radar,
    required this.sparkline,
    required this.signals,
    this.poolAgeLabel = '—',
    this.poolAgeHours,
    this.poolAddress,
    this.imageUrl,
    this.network = 'solana',
    this.isLive = false,
    this.intervalChangePct = const {},
    this.intervalVolumeUsd = const {},
  });

  final String symbol;
  final String name;
  final String mintAddress;
  final double priceUsd;
  final double change24hPct;
  final double liquidityUsd;
  final double volume24hUsd;
  final String dexName;
  final RadarScores radar;
  final List<double> sparkline;
  final List<String> signals;
  final String poolAgeLabel;
  final int? poolAgeHours;
  final String? poolAddress;
  final String? imageUrl;
  final String network;
  final bool isLive;

  bool get isSolana => network.toLowerCase() == 'solana';

  String get networkLabel {
    switch (network.toLowerCase()) {
      case 'solana':
        return 'Solana';
      case 'eth':
        return 'Ethereum';
      case 'bsc':
        return 'BSC';
      case 'base':
        return 'Base';
      case 'arbitrum':
        return 'Arbitrum';
      case 'polygon_pos':
        return 'Polygon';
      case 'optimism':
        return 'Optimism';
      case 'avax':
        return 'Avalanche';
      default:
        return network.toUpperCase();
    }
  }

  /// Real CoinGecko onchain pool intervals (`m5`, `h1`, `h6`, `h24`) when live.
  final Map<String, double> intervalChangePct;
  final Map<String, double> intervalVolumeUsd;

  /// Best-effort pool age in hours (explicit value, or parsed from poolAgeLabel).
  int? get effectivePoolAgeHours {
    if (poolAgeHours != null) return poolAgeHours;
    final trimmed = poolAgeLabel.trim().toLowerCase();
    if (trimmed.endsWith('h')) {
      return int.tryParse(trimmed.substring(0, trimmed.length - 1));
    }
    if (trimmed.endsWith('d')) {
      final days = int.tryParse(trimmed.substring(0, trimmed.length - 1));
      return days != null ? days * 24 : null;
    }
    return null;
  }

  String get formattedPrice {
    if (priceUsd >= 100) return '\$${priceUsd.toStringAsFixed(2)}';
    if (priceUsd >= 1) return '\$${priceUsd.toStringAsFixed(3)}';
    if (priceUsd >= 0.01) return '\$${priceUsd.toStringAsFixed(4)}';
    return '\$${priceUsd.toStringAsFixed(6)}';
  }

  String get formattedChange {
    final sign = change24hPct >= 0 ? '+' : '';
    return '$sign${change24hPct.toStringAsFixed(1)}%';
  }

  /// Situation-appropriate time-period labels (hours for fresh pools, days for mature).
  bool get isFreshPool => poolAgeLabel.endsWith('h');

  /// Periods for which this pool has enough on-chain history to display.
  List<RadarPeriod> get availablePeriods {
    final ageHours = effectivePoolAgeHours;
    if (ageHours == null) return RadarPeriod.values;
    final eligible = RadarPeriod.values
        .where((p) => ageHours >= p.minPoolAgeHoursRequired)
        .toList();
    return eligible.isEmpty ? const [RadarPeriod.hour] : eligible;
  }

  RadarPeriod get defaultPeriod {
    final preferred = isFreshPool ? RadarPeriod.hour : RadarPeriod.day;
    final available = availablePeriods;
    return available.contains(preferred) ? preferred : available.first;
  }

  List<String> get periodLabels => defaultPeriod.axisLabels;

  String get periodUnitDescription => defaultPeriod.unitDescription;

  /// Period-adjusted 5-axis radar values for the Overview pentagon.
  /// Uses real CoinGecko `h1` / `h24` pool interval data when available.
  RadarScores radarForPeriod(RadarPeriod period) {
    if (period == RadarPeriod.day) return radar;

    if (period == RadarPeriod.hour && intervalChangePct.containsKey('h1')) {
      final h1Pct = intervalChangePct['h1'] ?? change24hPct;
      final h1Vol = intervalVolumeUsd['h1'] ?? (volume24hUsd / 24);
      final h1Mom = (50 + h1Pct * 2.2).clamp(10.0, 98.0);
      final h1VolScore = h1Vol > 0
          ? (((log(h1Vol.clamp(500, 1000000) / 500) / log(2000)) * 88) + 10)
                .clamp(10.0, 98.0)
          : radar.volume;
      return RadarScores(
        liquidity: radar.liquidity,
        momentum: h1Mom,
        volume: h1VolScore,
        maturity: radar.maturity,
        safety: radar.safety,
      );
    }

    if (period == defaultPeriod) return radar;
    final rng = Random(symbol.hashCode ^ (period.index + 1) * 97);
    double shift(double base, double scale) {
      final delta = (rng.nextDouble() - 0.5) * scale;
      return (base + delta).clamp(10.0, 98.0);
    }

    final factor = switch (period) {
      RadarPeriod.hour => 12.0,
      RadarPeriod.day => 8.0,
      RadarPeriod.week => 12.0,
      RadarPeriod.month => 16.0,
    };

    return RadarScores(
      liquidity: shift(radar.liquidity, factor * 0.3),
      momentum: shift(radar.momentum, factor * 1.0),
      volume: shift(radar.volume, factor * 0.8),
      maturity: radar.maturity,
      safety: shift(radar.safety, factor * 0.25),
    );
  }

  /// Returns 5 normalized points [t, t-1, t-2, t-3, t-4] for the Radar morph.
  /// Uses real CoinGecko `m5 / h1 / h6 / h24` pool intervals when live for
  /// Momentum and Volume.
  List<double> historyFor(RadarDimension dim, {RadarPeriod? period}) {
    final activePeriod = period ?? defaultPeriod;

    // Live CoinGecko interval mapping for Momentum & Volume
    if (isLive &&
        (activePeriod == RadarPeriod.hour || activePeriod == RadarPeriod.day)) {
      if (dim == RadarDimension.momentum && intervalChangePct.isNotEmpty) {
        final m5 = (50 + (intervalChangePct['m5'] ?? 0) * 3.0).clamp(
          12.0,
          98.0,
        );
        final h1 = (50 + (intervalChangePct['h1'] ?? 0) * 2.0).clamp(
          12.0,
          98.0,
        );
        final h6 = (50 + (intervalChangePct['h6'] ?? 0) * 1.2).clamp(
          12.0,
          98.0,
        );
        final h24 = (50 + (intervalChangePct['h24'] ?? change24hPct) * 0.8)
            .clamp(12.0, 98.0);
        final mid = ((h6 + h24) / 2).clamp(12.0, 98.0);
        return [m5, h1, h6, mid, h24];
      }
      if (dim == RadarDimension.volume && intervalVolumeUsd.isNotEmpty) {
        double scoreVol(double v, double floor, double ceil) {
          if (v <= floor) return 14.0;
          final norm = log(v / floor) / log(ceil / floor);
          return (14 + norm * 84).clamp(14.0, 98.0);
        }

        final m5 = scoreVol(intervalVolumeUsd['m5'] ?? 0, 100, 200000);
        final h1 = scoreVol(intervalVolumeUsd['h1'] ?? 0, 500, 1500000);
        final h6 = scoreVol(intervalVolumeUsd['h6'] ?? 0, 2000, 5000000);
        final h24 = scoreVol(
          intervalVolumeUsd['h24'] ?? volume24hUsd,
          5000,
          10000000,
        );
        final mid = ((h6 + h24) / 2).clamp(14.0, 98.0);
        return [m5, h1, h6, mid, h24];
      }
    }

    final current = radarForPeriod(activePeriod).valueFor(dim);
    final rng = Random(
      symbol.hashCode ^ (dim.index * 31) ^ (activePeriod.index * 131),
    );
    final periodScale = switch (activePeriod) {
      RadarPeriod.hour => 0.8,
      RadarPeriod.day => 1.0,
      RadarPeriod.week => 1.25,
      RadarPeriod.month => 1.45,
    };
    final drift = switch (dim) {
      RadarDimension.momentum => (change24hPct >= 0 ? -6.5 : 5.5) * periodScale,
      RadarDimension.volume => -4.0 * periodScale,
      RadarDimension.liquidity => -1.5 * periodScale,
      RadarDimension.maturity => (isFreshPool ? -4.5 : -0.6) * periodScale,
      RadarDimension.safety => -1.0 * periodScale,
    };

    final series = <double>[current];
    var prev = current;
    for (var i = 1; i < 5; i++) {
      final jitter = (rng.nextDouble() - 0.5) * 9.0 * periodScale;
      prev = (prev + drift + jitter).clamp(12.0, 98.0);
      series.add(prev);
    }
    return series;
  }

  /// Factual "why it is where it is" explanation for a selected dimension.
  String breakdownFor(RadarDimension dim) {
    final score = radar.valueFor(dim).round();
    switch (dim) {
      case RadarDimension.liquidity:
        return 'Score $score/100 — Primary pool holds ${formatCompactUsd(liquidityUsd)} on $dexName.';
      case RadarDimension.momentum:
        return 'Score $score/100 — 24h price move is $formattedChange at $formattedPrice.';
      case RadarDimension.volume:
        final ratio = liquidityUsd > 0
            ? (volume24hUsd / liquidityUsd).toStringAsFixed(1)
            : '0.0';
        return 'Score $score/100 — 24h volume is ${formatCompactUsd(volume24hUsd)} ($ratio× pool liquidity).';
      case RadarDimension.maturity:
        return 'Score $score/100 — Pool age is $poolAgeLabel (${isFreshPool ? 'newly launched' : 'established'}).';
      case RadarDimension.safety:
        return 'Score $score/100 — Derived from CoinGecko on-chain depth, pool age ($poolAgeLabel), and GT health signals.';
    }
  }

  static String formatCompactUsd(double value) {
    if (value >= 1e9) return '\$${(value / 1e9).toStringAsFixed(1)}B';
    if (value >= 1e6) return '\$${(value / 1e6).toStringAsFixed(1)}M';
    if (value >= 1e3) return '\$${(value / 1e3).toStringAsFixed(1)}K';
    return '\$${value.toStringAsFixed(0)}';
  }
}
