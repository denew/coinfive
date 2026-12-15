import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/investment_entry.dart';
import '../models/token_item.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'coingecko_attribution.dart';
import 'quick_check_sheet.dart';
import 'swap_handoff_sheet.dart';
import 'system_message_card.dart';
import 'token_avatar.dart';

/// Focused, wider Price Chart popup opened from any Home token card or
/// Investments entry, with `Hour | Day | Week | Month` period pills and
/// direct Watch / Swap actions.
class PriceChartSheet extends StatefulWidget {
  const PriceChartSheet({
    super.key,
    required this.token,
    required this.appState,
    this.entryPriceUsd,
    this.investment,
  });

  final TokenItem token;
  final AppState appState;
  final double? entryPriceUsd;
  final InvestmentEntry? investment;

  static Future<void> show(
    BuildContext context, {
    required TokenItem token,
    required AppState appState,
    double? entryPriceUsd,
    InvestmentEntry? investment,
  }) {
    final p = context.palette;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => ListenableBuilder(
        listenable: appState,
        builder: (_, _) => PriceChartSheet(
          token: token,
          appState: appState,
          entryPriceUsd: entryPriceUsd,
          investment: investment,
        ),
      ),
    );
  }

  @override
  State<PriceChartSheet> createState() => _PriceChartSheetState();
}

class _PriceChartSheetState extends State<PriceChartSheet> {
  late RadarPeriod _period;
  final Map<RadarPeriod, PriceSeriesResult> _cache = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _period = widget.token.defaultPeriod;
    _load(_period);
  }

  Future<void> _load(RadarPeriod period) async {
    if (_cache.containsKey(period)) {
      setState(() {
        _period = period;
        _loading = false;
      });
      return;
    }

    setState(() {
      _period = period;
      _loading = true;
    });

    final result = await widget.appState.api.fetchPriceHistory(
      token: widget.token,
      period: period,
    );
    if (!mounted) return;
    setState(() {
      _cache[period] = result;
      _loading = false;
    });
  }

  String _formatUsd(double v) {
    if (v >= 1000) return '\$${v.toStringAsFixed(2)}';
    if (v >= 1) return '\$${v.toStringAsFixed(3)}';
    if (v >= 0.01) return '\$${v.toStringAsFixed(4)}';
    return '\$${v.toStringAsFixed(6)}';
  }

  /// Compact axis label for the right-side Y-axis price scale.
  String _formatAxisUsd(double v) {
    if (v >= 10000) return '\$${(v / 1000).toStringAsFixed(1)}k';
    if (v >= 1000) return '\$${v.toStringAsFixed(0)}';
    if (v >= 10) return '\$${v.toStringAsFixed(2)}';
    if (v >= 1) return '\$${v.toStringAsFixed(3)}';
    if (v >= 0.01) return '\$${v.toStringAsFixed(4)}';
    return '\$${v.toStringAsFixed(6)}';
  }

  String _formatTimeLabel(DateTime dt) {
    if (_period == RadarPeriod.hour || _period == RadarPeriod.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    return '${dt.day}/${dt.month}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final token = widget.token;
    final available = token.availablePeriods;
    final series = _cache[_period];
    final pts = series?.points ?? const <PricePoint>[];
    final pct = series != null ? series.changePct : token.change24hPct;
    final positive = pct >= 0;
    final trendColor = positive ? p.positive : p.negative;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 46,
              height: 4.5,
              decoration: BoxDecoration(
                color: p.textMuted.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header: Token + Live Price + Period Change
          Row(
            children: [
              TokenAvatar(
                symbol: token.symbol,
                imageUrl: token.imageUrl,
                size: 38,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      token.symbol,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      '${token.dexName} · ${series?.isLive == true ? 'Live OHLCV' : 'Price Curve'}',
                      style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    token.formattedPrice,
                    style: SystemMessageCard.monoStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: trendColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${positive ? '+' : ''}${pct.toStringAsFixed(1)}% (${_period.label})',
                      style: SystemMessageCard.monoStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: trendColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Wide interactive LineChart with crisp trace + Y/X scales
          Container(
            height: 230,
            padding: const EdgeInsets.fromLTRB(12, 14, 10, 8),
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: _loading || pts.length < 2
                ? Center(
                    child: CircularProgressIndicator(color: p.accent),
                  )
                : Builder(
                    builder: (context) {
                      final rawSpan = (series!.high - series.low).abs();
                      final pad = rawSpan > 0
                          ? rawSpan * 0.08
                          : (series.high.abs() * 0.02).clamp(0.000001, 1.0);
                      final minY = (series.low - pad).clamp(0.0, double.infinity);
                      final maxY = series.high + pad;
                      final yInterval =
                          ((maxY - minY) / 3).clamp(0.0000001, double.infinity);
                      final maxX = (pts.length - 1).toDouble();
                      final midIdx = pts.length ~/ 2;

                      final entryY = widget.entryPriceUsd;
                      final showEntryLine = entryY != null &&
                          entryY > 0 &&
                          entryY >= minY &&
                          entryY <= maxY;

                      return LineChart(
                        LineChartData(
                          minX: 0,
                          maxX: maxX,
                          minY: minY,
                          maxY: maxY,
                          extraLinesData: showEntryLine
                              ? ExtraLinesData(
                                  horizontalLines: [
                                    HorizontalLine(
                                      y: entryY,
                                      color: p.accent.withValues(alpha: 0.85),
                                      strokeWidth: 1.2,
                                      dashArray: const [5, 4],
                                      label: HorizontalLineLabel(
                                        show: true,
                                        alignment: Alignment.topLeft,
                                        padding: const EdgeInsets.only(
                                          left: 4,
                                          bottom: 2,
                                        ),
                                        style: SystemMessageCard.monoStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: p.accent,
                                        ),
                                        labelResolver: (_) =>
                                            'Entry ${_formatUsd(entryY)}',
                                      ),
                                    ),
                                  ],
                                )
                              : const ExtraLinesData(),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: yInterval,
                            getDrawingHorizontalLine: (_) => FlLine(
                              color: p.border.withValues(alpha: 0.65),
                              strokeWidth: 0.8,
                              dashArray: const [4, 4],
                            ),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 58,
                                interval: yInterval,
                                getTitlesWidget: (value, meta) {
                                  // Avoid clipped edge labels at exact min/max bounds
                                  if ((value - minY).abs() < yInterval * 0.15 ||
                                      (value - maxY).abs() < yInterval * 0.15) {
                                    return const SizedBox.shrink();
                                  }
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 6,
                                    child: Text(
                                      _formatAxisUsd(value),
                                      style: SystemMessageCard.monoStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 22,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  final idx = value.round();
                                  if (idx != 0 &&
                                      idx != midIdx &&
                                      idx != pts.length - 1) {
                                    return const SizedBox.shrink();
                                  }
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 6,
                                    child: Text(
                                      _formatTimeLabel(pts[idx].timestamp),
                                      style: SystemMessageCard.monoStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          lineTouchData: LineTouchData(
                            handleBuiltInTouches: true,
                            touchTooltipData: LineTouchTooltipData(
                              getTooltipColor: (_) => p.surfaceHigh,
                              getTooltipItems: (spots) => spots.map((spot) {
                                final idx =
                                    spot.x.round().clamp(0, pts.length - 1);
                                final pt = pts[idx];
                                return LineTooltipItem(
                                  '${_formatUsd(pt.priceUsd)}\n${_formatTimeLabel(pt.timestamp)}',
                                  SystemMessageCard.monoStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          lineBarsData: [
                            LineChartBarData(
                              isCurved: false,
                              isStrokeCapRound: false,
                              isStrokeJoinRound: false,
                              color: trendColor,
                              barWidth: 2.0,
                              dotData: const FlDotData(show: false),
                              belowBarData: BarAreaData(
                                show: true,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    trendColor.withValues(alpha: 0.22),
                                    trendColor.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                              spots: [
                                for (var i = 0; i < pts.length; i++)
                                  FlSpot(i.toDouble(), pts[i].priceUsd),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          const SizedBox(height: 12),

          // Hour | Day | Week | Month period pills
          Row(
            children: [
              for (var i = 0; i < RadarPeriod.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final period = RadarPeriod.values[i];
                      final enabled = available.contains(period);
                      final selected = period == _period;
                      return InkWell(
                        onTap: enabled ? () => _load(period) : null,
                        borderRadius: BorderRadius.circular(10),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? p.accent
                                : (enabled ? p.bg : p.bg.withValues(alpha: 0.4)),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? p.accent : p.border,
                            ),
                          ),
                          child: Text(
                            period.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? p.onAccent
                                  : (enabled
                                      ? p.textPrimary
                                      : p.textMuted.withValues(alpha: 0.5)),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),

          if (series != null && pts.length >= 2) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MiniRangeBox(
                    label: '${_period.label} Low',
                    value: _formatUsd(series.low),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniRangeBox(
                    label: '${_period.label} High',
                    value: _formatUsd(series.high),
                  ),
                ),
              ],
            ),
          ],

          if (widget.entryPriceUsd != null && widget.entryPriceUsd! > 0) ...[
            const SizedBox(height: 8),
            _MiniRangeBox(
              label: 'Your Entry',
              value: _formatUsd(widget.entryPriceUsd!),
              accentValue: true,
            ),
          ],

          const SizedBox(height: 14),
          Builder(
            builder: (context) {
              final watched = widget.appState.isWatched(token.mintAddress);
              final openInvestment =
                  widget.investment != null && !widget.investment!.isClosed;
              return Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final err = await widget.appState.toggleWatch(token);
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err)),
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: watched ? p.accent : p.textPrimary,
                        side: BorderSide(
                          color: watched ? p.accent : p.border,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: Icon(
                        watched
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 18,
                      ),
                      label: Text(watched ? 'Watching' : 'Watch'),
                    ),
                  ),
                  if (token.isSolana) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          final navCtx = Navigator.of(context).context;
                          Navigator.pop(context);
                          SwapHandoffSheet.show(
                            navCtx,
                            token: token,
                            appState: widget.appState,
                            initialSide: openInvestment
                                ? SwapSide.sell
                                : SwapSide.buy,
                            investment: widget.investment,
                          );
                        },
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 19),
                        label: Text(openInvestment ? 'Sell / Buy' : 'Swap'),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              final navCtx = Navigator.of(context).context;
              Navigator.pop(context);
              QuickCheckSheet.show(
                navCtx,
                token: token,
                appState: widget.appState,
              );
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: p.textSecondary,
              side: BorderSide(color: p.border),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.pentagon_outlined, size: 17),
            label: const Text('Full 5-Axis Quick Check'),
          ),
          const SizedBox(height: 10),
          const Center(child: CoinGeckoAttribution(compact: true)),
        ],
      ),
    );
  }
}

class _MiniRangeBox extends StatelessWidget {
  const _MiniRangeBox({
    required this.label,
    required this.value,
    this.accentValue = false,
  });

  final String label;
  final String value;
  final bool accentValue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accentValue ? p.accent.withValues(alpha: 0.45) : p.border,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: p.textMuted)),
          Text(
            value,
            style: SystemMessageCard.monoStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accentValue ? p.accent : p.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
