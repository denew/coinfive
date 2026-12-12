import 'token_item.dart';

enum GuardrailPreset {
  conservative,
  balanced,
  longTail,
}

extension GuardrailPresetInfo on GuardrailPreset {
  String get label {
    switch (this) {
      case GuardrailPreset.conservative:
        return 'Conservative';
      case GuardrailPreset.balanced:
        return 'Balanced';
      case GuardrailPreset.longTail:
        return 'Long-Tail';
    }
  }

  String get subtitle {
    switch (this) {
      case GuardrailPreset.conservative:
        return 'Deep pools · established tokens · 1% cap';
      case GuardrailPreset.balanced:
        return 'Sensible defaults for daily Solana checks';
      case GuardrailPreset.longTail:
        return 'Relaxed for fresh pools & higher swings';
    }
  }
}

enum PresetMatchState {
  exact,
  overridden,
  inactive,
}

/// The user's personal "5 Guardrails" — deterministic, on-device pre-flight
/// checks & fixed-fractional position sizing (no automated execution).
class GuardrailsConfig {
  const GuardrailsConfig({
    this.minLiquidityUsd = 25000,
    this.liquidityEnabled = true,
    this.minPoolAgeHours = 24,
    this.poolAgeEnabled = true,
    this.maxAbsChange24hPct = 50,
    this.volatilityEnabled = true,
    this.minSafetyScore = 60,
    this.safetyEnabled = true,
    this.maxRiskPct = 2,
    this.budgetUsd = 500,
    this.riskDialEnabled = true,
    this.activePreset = GuardrailPreset.balanced,
  });

  /// 5-step dials for each guardrail.
  static const List<double> liquiditySteps = [
    10000,
    25000,
    50000,
    100000,
    250000,
  ];
  static const List<int> poolAgeHourSteps = [1, 6, 24, 168, 720];
  static const List<double> maxSwingSteps = [15, 30, 50, 75, 100];
  static const List<double> safetyScoreSteps = [30, 45, 60, 75, 85];
  static const List<int> riskPctSteps = [1, 2, 3, 4, 5];
  static const List<double> budgetPresets = [100, 250, 500, 1000, 2500];

  final double minLiquidityUsd;
  final bool liquidityEnabled;

  final int minPoolAgeHours;
  final bool poolAgeEnabled;

  final double maxAbsChange24hPct;
  final bool volatilityEnabled;

  final double minSafetyScore;
  final bool safetyEnabled;

  /// Fixed-fractional risk dial (1% to 5% of play budget per trade).
  final int maxRiskPct;
  final double budgetUsd;
  final bool riskDialEnabled;

  /// The last Quick Preset chosen by the user (persisted so overrides can show
  /// a muted tint of that preset's colour).
  final GuardrailPreset? activePreset;

  double get maxPositionUsd => (budgetUsd * maxRiskPct) / 100.0;

  int get enabledCount =>
      (liquidityEnabled ? 1 : 0) +
      (poolAgeEnabled ? 1 : 0) +
      (volatilityEnabled ? 1 : 0) +
      (safetyEnabled ? 1 : 0) +
      (riskDialEnabled ? 1 : 0);

  static const GuardrailsConfig conservative = GuardrailsConfig(
    minLiquidityUsd: 250000,
    minPoolAgeHours: 720,
    maxAbsChange24hPct: 30,
    minSafetyScore: 75,
    maxRiskPct: 1,
    budgetUsd: 500,
    activePreset: GuardrailPreset.conservative,
  );

  static const GuardrailsConfig balanced = GuardrailsConfig(
    minLiquidityUsd: 25000,
    minPoolAgeHours: 24,
    maxAbsChange24hPct: 50,
    minSafetyScore: 60,
    maxRiskPct: 2,
    budgetUsd: 500,
    activePreset: GuardrailPreset.balanced,
  );

  static const GuardrailsConfig longTail = GuardrailsConfig(
    minLiquidityUsd: 10000,
    minPoolAgeHours: 1,
    maxAbsChange24hPct: 100,
    minSafetyScore: 30,
    maxRiskPct: 3,
    budgetUsd: 500,
    activePreset: GuardrailPreset.longTail,
  );

  static GuardrailsConfig forPreset(GuardrailPreset preset, {double? budget}) {
    final base = switch (preset) {
      GuardrailPreset.conservative => conservative,
      GuardrailPreset.balanced => balanced,
      GuardrailPreset.longTail => longTail,
    };
    return budget != null ? base.copyWith(budgetUsd: budget) : base;
  }

  /// True when all 5 guardrail rules & toggles match [preset] exactly
  /// (play budget is user-specific and does not count as an override).
  bool matchesPreset(GuardrailPreset preset) {
    final ref = forPreset(preset);
    return minLiquidityUsd == ref.minLiquidityUsd &&
        liquidityEnabled == ref.liquidityEnabled &&
        minPoolAgeHours == ref.minPoolAgeHours &&
        poolAgeEnabled == ref.poolAgeEnabled &&
        maxAbsChange24hPct == ref.maxAbsChange24hPct &&
        volatilityEnabled == ref.volatilityEnabled &&
        minSafetyScore == ref.minSafetyScore &&
        safetyEnabled == ref.safetyEnabled &&
        maxRiskPct == ref.maxRiskPct &&
        riskDialEnabled == ref.riskDialEnabled;
  }

  /// Returns the preset whose defaults match this config exactly, if any.
  GuardrailPreset? get exactMatchingPreset {
    for (final preset in GuardrailPreset.values) {
      if (matchesPreset(preset)) return preset;
    }
    return null;
  }

  /// Visual state for a Quick Preset button: exact match, overridden from this
  /// preset, or inactive.
  PresetMatchState presetState(GuardrailPreset preset) {
    final exact = exactMatchingPreset;
    if (exact != null) {
      return exact == preset
          ? PresetMatchState.exact
          : PresetMatchState.inactive;
    }
    if (activePreset == preset) {
      return PresetMatchState.overridden;
    }
    return PresetMatchState.inactive;
  }

  bool get isCustomised => exactMatchingPreset == null;

  GuardrailsConfig copyWith({
    double? minLiquidityUsd,
    bool? liquidityEnabled,
    int? minPoolAgeHours,
    bool? poolAgeEnabled,
    double? maxAbsChange24hPct,
    bool? volatilityEnabled,
    double? minSafetyScore,
    bool? safetyEnabled,
    int? maxRiskPct,
    double? budgetUsd,
    bool? riskDialEnabled,
    GuardrailPreset? activePreset,
  }) {
    return GuardrailsConfig(
      minLiquidityUsd: minLiquidityUsd ?? this.minLiquidityUsd,
      liquidityEnabled: liquidityEnabled ?? this.liquidityEnabled,
      minPoolAgeHours: minPoolAgeHours ?? this.minPoolAgeHours,
      poolAgeEnabled: poolAgeEnabled ?? this.poolAgeEnabled,
      maxAbsChange24hPct: maxAbsChange24hPct ?? this.maxAbsChange24hPct,
      volatilityEnabled: volatilityEnabled ?? this.volatilityEnabled,
      minSafetyScore: minSafetyScore ?? this.minSafetyScore,
      safetyEnabled: safetyEnabled ?? this.safetyEnabled,
      maxRiskPct: maxRiskPct ?? this.maxRiskPct,
      budgetUsd: budgetUsd ?? this.budgetUsd,
      riskDialEnabled: riskDialEnabled ?? this.riskDialEnabled,
      activePreset: activePreset ?? this.activePreset,
    );
  }

  Map<String, dynamic> toJson() => {
        'minLiquidityUsd': minLiquidityUsd,
        'liquidityEnabled': liquidityEnabled,
        'minPoolAgeHours': minPoolAgeHours,
        'poolAgeEnabled': poolAgeEnabled,
        'maxAbsChange24hPct': maxAbsChange24hPct,
        'volatilityEnabled': volatilityEnabled,
        'minSafetyScore': minSafetyScore,
        'safetyEnabled': safetyEnabled,
        'maxRiskPct': maxRiskPct,
        'budgetUsd': budgetUsd,
        'riskDialEnabled': riskDialEnabled,
        'activePreset': activePreset?.name,
      };

  factory GuardrailsConfig.fromJson(Map<String, dynamic> json) {
    final presetName = json['activePreset'] as String?;
    GuardrailPreset? parsedPreset;
    if (presetName != null) {
      for (final p in GuardrailPreset.values) {
        if (p.name == presetName) {
          parsedPreset = p;
          break;
        }
      }
    }
    final cfg = GuardrailsConfig(
      minLiquidityUsd: (json['minLiquidityUsd'] as num?)?.toDouble() ?? 25000,
      liquidityEnabled: json['liquidityEnabled'] as bool? ?? true,
      minPoolAgeHours: (json['minPoolAgeHours'] as num?)?.toInt() ?? 24,
      poolAgeEnabled: json['poolAgeEnabled'] as bool? ?? true,
      maxAbsChange24hPct:
          (json['maxAbsChange24hPct'] as num?)?.toDouble() ?? 50,
      volatilityEnabled: json['volatilityEnabled'] as bool? ?? true,
      minSafetyScore: (json['minSafetyScore'] as num?)?.toDouble() ?? 60,
      safetyEnabled: json['safetyEnabled'] as bool? ?? true,
      maxRiskPct: ((json['maxRiskPct'] as num?)?.toInt() ?? 2).clamp(1, 5),
      budgetUsd: (json['budgetUsd'] as num?)?.toDouble() ?? 500,
      riskDialEnabled: json['riskDialEnabled'] as bool? ?? true,
      activePreset: parsedPreset,
    );
    return cfg.activePreset != null
        ? cfg
        : cfg.copyWith(
            activePreset: cfg.exactMatchingPreset ?? GuardrailPreset.balanced,
          );
  }

  static String formatAgeHours(int hours) {
    if (hours < 24) return '${hours}h';
    final days = hours ~/ 24;
    return '${days}d';
  }

  GuardrailEvaluation evaluate(TokenItem token) {
    final checks = <GuardrailCheckItem>[];

    // 1. Min Liquidity
    final liqPass = token.liquidityUsd >= minLiquidityUsd;
    checks.add(
      GuardrailCheckItem(
        id: 'liquidity',
        title: 'Min Liquidity',
        enabled: liquidityEnabled,
        passed: liqPass,
        actualLabel: TokenItem.formatCompactUsd(token.liquidityUsd),
        thresholdLabel: '≥ ${TokenItem.formatCompactUsd(minLiquidityUsd)}',
      ),
    );

    // 2. Min Pool Age
    final ageHours = token.effectivePoolAgeHours;
    final agePass = ageHours == null ? true : ageHours >= minPoolAgeHours;
    checks.add(
      GuardrailCheckItem(
        id: 'age',
        title: 'Min Pool Age',
        enabled: poolAgeEnabled,
        passed: agePass,
        actualLabel: ageHours == null ? token.poolAgeLabel : formatAgeHours(ageHours),
        thresholdLabel: '≥ ${formatAgeHours(minPoolAgeHours)}',
      ),
    );

    // 3. Max 24h Swing
    final absSwing = token.change24hPct.abs();
    final swingPass = absSwing <= maxAbsChange24hPct;
    checks.add(
      GuardrailCheckItem(
        id: 'volatility',
        title: 'Max 24h Swing',
        enabled: volatilityEnabled,
        passed: swingPass,
        actualLabel: '${absSwing.toStringAsFixed(1)}%',
        thresholdLabel: '≤ ${maxAbsChange24hPct.toStringAsFixed(0)}%',
      ),
    );

    // 4. Min Safety Score
    final safety = token.radar.safety.round();
    final safetyPass = token.radar.safety >= minSafetyScore;
    checks.add(
      GuardrailCheckItem(
        id: 'safety',
        title: 'Min Safety Score',
        enabled: safetyEnabled,
        passed: safetyPass,
        actualLabel: '$safety/100',
        thresholdLabel: '≥ ${minSafetyScore.round()}/100',
      ),
    );

    // 5. Fixed-Fractional Size vs Pool Depth (keeps position <= 1% of pool liquidity)
    final posUsd = maxPositionUsd;
    final maxSafePoolImpact = token.liquidityUsd * 0.01;
    final sizePass = posUsd <= maxSafePoolImpact;
    checks.add(
      GuardrailCheckItem(
        id: 'risk_cap',
        title: 'Size Cap ($maxRiskPct% risk)',
        enabled: riskDialEnabled,
        passed: sizePass,
        actualLabel: '\$${posUsd.toStringAsFixed(posUsd < 10 ? 2 : 0)} max',
        thresholdLabel: '<1% pool depth',
      ),
    );

    return GuardrailEvaluation(
      checks: checks,
      maxPositionUsd: posUsd,
      maxRiskPct: maxRiskPct,
      budgetUsd: budgetUsd,
    );
  }
}

class GuardrailCheckItem {
  const GuardrailCheckItem({
    required this.id,
    required this.title,
    required this.enabled,
    required this.passed,
    required this.actualLabel,
    required this.thresholdLabel,
  });

  final String id;
  final String title;
  final bool enabled;
  final bool passed;
  final String actualLabel;
  final String thresholdLabel;
}

class GuardrailEvaluation {
  const GuardrailEvaluation({
    required this.checks,
    required this.maxPositionUsd,
    required this.maxRiskPct,
    required this.budgetUsd,
  });

  final List<GuardrailCheckItem> checks;
  final double maxPositionUsd;
  final int maxRiskPct;
  final double budgetUsd;

  List<GuardrailCheckItem> get activeChecks =>
      checks.where((c) => c.enabled).toList();

  int get activeCount => activeChecks.length;

  int get passedCount => activeChecks.where((c) => c.passed).length;

  bool get allPassed => activeCount > 0 && passedCount == activeCount;

  /// Severity tier for badge colouring: 0 = pass, 1 = caution, 2 = fail.
  int get severity {
    if (activeCount == 0) return 0;
    final missed = activeCount - passedCount;
    if (missed == 0) return 0;
    if (missed == 1) return 1;
    return 2;
  }
}
