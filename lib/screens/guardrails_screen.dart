import 'package:flutter/material.dart';

import '../models/guardrails.dart';
import '../models/token_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

class GuardrailsScreen extends StatelessWidget {
  const GuardrailsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final p = context.palette;
        final cfg = appState.guardrails;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My 5 Guardrails',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                Text(
                  '${cfg.enabledCount}/5 active · On-device pre-flight checks',
                  style: TextStyle(fontSize: 11, color: p.textSecondary),
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Fixed Quick Presets header (always pinned while cards scroll)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  decoration: BoxDecoration(
                    color: p.bg,
                    border: Border(
                      bottom: BorderSide(color: p.border),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'QUICK PRESETS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: p.textMuted,
                            ),
                          ),
                          if (cfg.isCustomised) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Overridden',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var i = 0;
                              i < GuardrailPreset.values.length;
                              i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _PresetButton(
                                preset: GuardrailPreset.values[i],
                                state: cfg.presetState(
                                  GuardrailPreset.values[i],
                                ),
                                onTap: () => appState.updateGuardrails(
                                  GuardrailsConfig.forPreset(
                                    GuardrailPreset.values[i],
                                    budget: cfg.budgetUsd,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Scrollable guardrail cards below
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      // Intro banner
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              color: p.accent,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Set your own comfort thresholds once. Every Top 5 card and Quick Check is scored against your 5 guardrails so you can decide calmly without auto-trading.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                // 1. Min Liquidity
                _GuardrailCard(
                  index: 1,
                  title: 'Min Pool Liquidity',
                  subtitle: 'Flags thin pools with higher slippage risk.',
                  enabled: cfg.liquidityEnabled,
                  onToggle: (v) => appState.updateGuardrails(
                    cfg.copyWith(liquidityEnabled: v),
                  ),
                  child: _StepSelector<double>(
                    options: GuardrailsConfig.liquiditySteps,
                    selected: cfg.minLiquidityUsd,
                    enabled: cfg.liquidityEnabled,
                    labelBuilder: (v) => TokenItem.formatCompactUsd(v),
                    onSelected: (v) => appState.updateGuardrails(
                      cfg.copyWith(minLiquidityUsd: v),
                    ),
                  ),
                ),

                // 2. Min Pool Age
                _GuardrailCard(
                  index: 2,
                  title: 'Min Pool Age',
                  subtitle: 'Separates ultra-fresh launches from seasoned pools.',
                  enabled: cfg.poolAgeEnabled,
                  onToggle: (v) => appState.updateGuardrails(
                    cfg.copyWith(poolAgeEnabled: v),
                  ),
                  child: _StepSelector<int>(
                    options: GuardrailsConfig.poolAgeHourSteps,
                    selected: cfg.minPoolAgeHours,
                    enabled: cfg.poolAgeEnabled,
                    labelBuilder: GuardrailsConfig.formatAgeHours,
                    onSelected: (v) => appState.updateGuardrails(
                      cfg.copyWith(minPoolAgeHours: v),
                    ),
                  ),
                ),

                // 3. Max 24h Swing
                _GuardrailCard(
                  index: 3,
                  title: 'Max 24h Price Swing',
                  subtitle: 'Warns when a token has already moved past your cap.',
                  enabled: cfg.volatilityEnabled,
                  onToggle: (v) => appState.updateGuardrails(
                    cfg.copyWith(volatilityEnabled: v),
                  ),
                  child: _StepSelector<double>(
                    options: GuardrailsConfig.maxSwingSteps,
                    selected: cfg.maxAbsChange24hPct,
                    enabled: cfg.volatilityEnabled,
                    labelBuilder: (v) => '±${v.toStringAsFixed(0)}%',
                    onSelected: (v) => appState.updateGuardrails(
                      cfg.copyWith(maxAbsChange24hPct: v),
                    ),
                  ),
                ),

                // 4. Min Safety Score
                _GuardrailCard(
                  index: 4,
                  title: 'Min Safety Axis Score',
                  subtitle: 'Minimum CoinGecko / GT composite safety rating.',
                  enabled: cfg.safetyEnabled,
                  onToggle: (v) => appState.updateGuardrails(
                    cfg.copyWith(safetyEnabled: v),
                  ),
                  child: _StepSelector<double>(
                    options: GuardrailsConfig.safetyScoreSteps,
                    selected: cfg.minSafetyScore,
                    enabled: cfg.safetyEnabled,
                    labelBuilder: (v) => '${v.round()}+',
                    onSelected: (v) => appState.updateGuardrails(
                      cfg.copyWith(minSafetyScore: v),
                    ),
                  ),
                ),

                // 5. Fixed-Fractional Risk Dial (1% - 5%)
                _GuardrailCard(
                  index: 5,
                  title: 'Fixed-Fractional Risk Dial',
                  subtitle:
                      'Max % of your play budget per trade (checks pool depth too).',
                  enabled: cfg.riskDialEnabled,
                  onToggle: (v) => appState.updateGuardrails(
                    cfg.copyWith(riskDialEnabled: v),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StepSelector<int>(
                        options: GuardrailsConfig.riskPctSteps,
                        selected: cfg.maxRiskPct,
                        enabled: cfg.riskDialEnabled,
                        labelBuilder: (v) => '$v%',
                        colorBuilder: (v) {
                          if (v <= 2) return p.positive;
                          if (v == 3) return p.warning;
                          return p.negative;
                        },
                        onSelected: (v) => appState.updateGuardrails(
                          cfg.copyWith(maxRiskPct: v),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Play Budget (USD)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _StepSelector<double>(
                        options: GuardrailsConfig.budgetPresets,
                        selected: cfg.budgetUsd,
                        enabled: cfg.riskDialEnabled,
                        labelBuilder: (v) => v >= 1000
                            ? '\$${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}K'
                            : '\$${v.toStringAsFixed(0)}',
                        onSelected: (v) => appState.updateGuardrails(
                          cfg.copyWith(budgetUsd: v),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: p.bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Max suggested position',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                            Text(
                              '\$${cfg.maxPositionUsd.toStringAsFixed(cfg.maxPositionUsd < 10 ? 2 : 0)} (${cfg.maxRiskPct}%)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: cfg.maxRiskPct >= 4
                                    ? p.negative
                                    : (cfg.maxRiskPct == 3
                                        ? p.warning
                                        : p.accent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 6),
                Text(
                  'Guardrails are informational aids only — never automated execution or financial advice (NFA / DYOR).',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: p.textMuted),
                ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PresetButton extends StatelessWidget {
  const _PresetButton({
    required this.preset,
    required this.state,
    required this.onTap,
  });

  final GuardrailPreset preset;
  final PresetMatchState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    final Color bgColor;
    final Color borderColor;
    final Color titleColor;
    final Color subColor;
    final double borderWidth;

    switch (state) {
      case PresetMatchState.exact:
        bgColor = p.accent;
        borderColor = p.accent;
        titleColor = p.onAccent;
        subColor = p.onAccent.withValues(alpha: 0.82);
        borderWidth = 1.5;
      case PresetMatchState.overridden:
        bgColor = p.accent.withValues(alpha: 0.24);
        borderColor = p.accent.withValues(alpha: 0.65);
        titleColor = p.textPrimary;
        subColor = p.accent;
        borderWidth = 1.3;
      case PresetMatchState.inactive:
        bgColor = p.surface;
        borderColor = p.border;
        titleColor = p.textPrimary;
        subColor = p.textMuted;
        borderWidth = 1;
    }

    final defaultSub = preset == GuardrailPreset.conservative
        ? 'Strict'
        : (preset == GuardrailPreset.balanced ? 'Default' : 'Wide');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Column(
          children: [
            Text(
              preset.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              state == PresetMatchState.overridden ? 'Modified' : defaultSub,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: state == PresetMatchState.overridden
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: subColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuardrailCard extends StatelessWidget {
  const _GuardrailCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onToggle,
    required this.child,
  });

  final int index;
  final String title;
  final String subtitle;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1.0 : 0.58,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: enabled ? p.border : p.border.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: enabled
                          ? p.accent.withValues(alpha: 0.16)
                          : p.surfaceHigh,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '$index',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: enabled ? p.accent : p.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: enabled,
                    activeThumbColor: p.accent,
                    onChanged: onToggle,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _StepSelector<T> extends StatelessWidget {
  const _StepSelector({
    required this.options,
    required this.selected,
    required this.enabled,
    required this.labelBuilder,
    required this.onSelected,
    this.colorBuilder,
  });

  final List<T> options;
  final T selected;
  final bool enabled;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;
  final Color Function(T)? colorBuilder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Builder(
              builder: (context) {
                final opt = options[i];
                final isSelected = opt == selected;
                final activeColor =
                    colorBuilder != null ? colorBuilder!(opt) : p.accent;
                return InkWell(
                  onTap: enabled ? () => onSelected(opt) : null,
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? activeColor.withValues(alpha: 0.18)
                          : p.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? activeColor : p.border,
                        width: isSelected ? 1.4 : 1,
                      ),
                    ),
                    child: Text(
                      labelBuilder(opt),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected ? activeColor : p.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
