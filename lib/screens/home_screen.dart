import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/guardrails.dart';
import '../models/token_item.dart';
import '../screens/messages_screen.dart';
import '../screens/scan_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/coingecko_attribution.dart';
import '../widgets/notepad_dialog.dart';
import '../widgets/price_chart_sheet.dart';
import '../widgets/quick_check_sheet.dart';
import '../widgets/token_avatar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.appState,
    required this.onOpenLensSelector,
    required this.onOpenSplash,
  });

  final AppState appState;
  final VoidCallback onOpenLensSelector;
  final VoidCallback onOpenSplash;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _shownStartupNote = false;

  @override
  void initState() {
    super.initState();
    widget.appState.addListener(_onAppStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowStartupNote();
    });
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onAppStateChanged);
    super.dispose();
  }

  void _onAppStateChanged() {
    if (!mounted || _shownStartupNote) return;
    if (widget.appState.messagesLoaded &&
        widget.appState.pendingStartupNote != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowStartupNote();
      });
    }
  }

  void _maybeShowStartupNote() {
    if (!mounted || _shownStartupNote) return;
    if (!widget.appState.messagesLoaded) return;
    final note = widget.appState.pendingStartupNote;
    if (note == null) {
      _shownStartupNote = true;
      return;
    }
    _shownStartupNote = true;
    // Mark seen immediately so the note is guaranteed to auto-show only once
    // even if the user closes the app while the dialog is open.
    widget.appState.markMessageSeen(note.id);
    NotepadDialog.show(
      context,
      message: note,
      onDismiss: () => widget.appState.markMessageSeen(note.id),
      onDismissForever: () => widget.appState.dismissMessage(note.id),
    );
  }

  void _openScanner(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScanScreen(appState: widget.appState),
      ),
    );
  }

  void _openMessages(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessagesScreen(appState: widget.appState),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final appState = widget.appState;
    final lenses = appState.activeLenses;
    final current = appState.currentLens;
    final feed = appState.feedFor(current.id);
    final items = feed?.items ?? const <TokenItem>[];
    final unreadCount = appState.unreadMessageCount;

    return Scaffold(
      drawer: AppDrawer(
        appState: appState,
        onOpenLensSelector: widget.onOpenLensSelector,
        onOpenQuickCheck: () => _openScanner(context),
        onOpenSplash: widget.onOpenSplash,
      ),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              current.title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
            Text(
              feed == null
                  ? 'Loading…'
                  : (feed.isLive
                      ? 'Top ${items.length} · Live CoinGecko'
                      : 'Top ${items.length} · Preview Mode'),
              style: TextStyle(
                fontSize: 11,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notes & System Alerts',
            onPressed: () => _openMessages(context),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_none_rounded),
                if (unreadCount > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: p.negative,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$unreadCount',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Scan & Quick Check (QR / Paste)',
            icon: Icon(
              Icons.qr_code_scanner_rounded,
              color: p.accent,
            ),
            onPressed: () => _openScanner(context),
          ),
          _AnimatedRefreshButton(
            isLoading: appState.loadingFeed,
            onPressed: () => appState.refreshLens(current, force: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 5-Lens switcher pills (long-press & drag to reorder)
            SizedBox(
              height: 46,
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                buildDefaultDragHandles: true,
                proxyDecorator: (child, index, animation) {
                  return Material(
                    color: Colors.transparent,
                    child: ScaleTransition(
                      scale: animation.drive(
                        Tween<double>(begin: 1.0, end: 1.06),
                      ),
                      child: child,
                    ),
                  );
                },
                onReorderItem: appState.reorderLenses,
                itemCount: lenses.length,
                itemBuilder: (context, idx) {
                  final lens = lenses[idx];
                  final active = idx == appState.activeLensIndex;
                  return Padding(
                    key: ValueKey('lens_pill_${lens.id}'),
                    padding: EdgeInsets.only(
                      right: idx == lenses.length - 1 ? 0 : 8,
                    ),
                    child: ChoiceChip(
                      selected: active,
                      showCheckmark: false,
                      avatar: Icon(
                        lens.icon,
                        size: 16,
                        color: active ? p.onAccent : p.textSecondary,
                      ),
                      label: Text(lens.shortLabel),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: active ? p.onAccent : p.textPrimary,
                      ),
                      selectedColor: p.accent,
                      backgroundColor: p.surface,
                      side: BorderSide(
                        color: active ? p.accent : p.border,
                      ),
                      onSelected: (_) => appState.setActiveLensIndex(idx),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 6),

            // Main 5-card list
            Expanded(
              child: appState.loadingFeed && items.isEmpty
                  ? Center(
                      child: CircularProgressIndicator(color: p.accent),
                    )
                  : items.isEmpty
                      ? _EmptyWatchlistState(
                          onOpenQuickCheck: () => _openScanner(context),
                        )
                      : RefreshIndicator(
                          color: p.accent,
                          onRefresh: () =>
                              appState.refreshLens(current, force: true),
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                            itemCount: items.length,
                            itemBuilder: (context, idx) {
                              final token = items[idx];
                              final eval = appState.guardrails.evaluate(token);
                              return _TokenCard(
                                rank: idx + 1,
                                token: token,
                                guardrailEval: eval,
                                onTapDetails: () => QuickCheckSheet.show(
                                  context,
                                  token: token,
                                  appState: appState,
                                ),
                                onTapPriceChart: () => PriceChartSheet.show(
                                  context,
                                  token: token,
                                  appState: appState,
                                ),
                              );
                            },
                          ),
                        ),
            ),

            // Attribution + NFA footer
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(child: CoinGeckoAttribution(compact: true)),
                  const SizedBox(width: 8),
                  Text(
                    feed?.note != null ? 'Offline Preview' : 'NFA · DYOR',
                    style: TextStyle(
                      fontSize: 11,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedRefreshButton extends StatefulWidget {
  const _AnimatedRefreshButton({
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLoading;
  final VoidCallback onPressed;

  @override
  State<_AnimatedRefreshButton> createState() => _AnimatedRefreshButtonState();
}

class _AnimatedRefreshButtonState extends State<_AnimatedRefreshButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    if (widget.isLoading) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedRefreshButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLoading && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isLoading && oldWidget.isLoading) {
      _controller.animateTo(1.0, curve: Curves.easeOut).whenComplete(() {
        if (mounted && !widget.isLoading) {
          _controller.reset();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (!_controller.isAnimating) {
      _controller.forward(from: 0).whenComplete(() {
        if (mounted && !widget.isLoading) {
          _controller.reset();
        }
      });
    }
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Refresh',
      onPressed: _handleTap,
      icon: RotationTransition(
        turns: _controller,
        child: const Icon(Icons.refresh_rounded),
      ),
    );
  }
}

class _TokenCard extends StatelessWidget {
  const _TokenCard({
    required this.rank,
    required this.token,
    required this.guardrailEval,
    required this.onTapDetails,
    required this.onTapPriceChart,
  });

  final int rank;
  final TokenItem token;
  final GuardrailEvaluation guardrailEval;
  final VoidCallback onTapDetails;
  final VoidCallback onTapPriceChart;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final positive = token.change24hPct >= 0;
    final trendColor = positive ? p.positive : p.negative;
    final shieldColor = switch (guardrailEval.severity) {
      0 => p.positive,
      1 => p.warning,
      _ => p.negative,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left (static) half: Rank, avatar, symbol, guardrail badge, DEX/Liq -> Quick Check
              Expanded(
                child: InkWell(
                  onTap: onTapDetails,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: rank == 1
                                ? p.accent.withValues(alpha: 0.16)
                                : p.surfaceHigh,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '$rank',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: rank == 1 ? p.accent : p.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        TokenAvatar(
                          symbol: token.symbol,
                          imageUrl: token.imageUrl,
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      token.symbol,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (guardrailEval.activeCount > 0) ...[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            shieldColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.shield_outlined,
                                            size: 10,
                                            color: shieldColor,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${guardrailEval.passedCount}/${guardrailEval.activeCount}',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: shieldColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${token.dexName} · Liq ${TokenItem.formatCompactUsd(token.liquidityUsd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.textSecondary,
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

              // Subtle vertical divider between static left and expandable right
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 10,
                endIndent: 10,
                color: p.border.withValues(alpha: 0.7),
              ),

              // Right (expandable) half: Sparkline + Price + 24h % -> wide Price Chart popup
              InkWell(
                onTap: onTapPriceChart,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 46,
                        height: 26,
                        child: LineChart(
                          LineChartData(
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineTouchData: const LineTouchData(enabled: false),
                            lineBarsData: [
                              LineChartBarData(
                                isCurved: false,
                                color: trendColor,
                                barWidth: 1.8,
                                dotData: const FlDotData(show: false),
                                spots: [
                                  for (var i = 0;
                                      i < token.sparkline.length;
                                      i++)
                                    FlSpot(i.toDouble(), token.sparkline[i]),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                token.formattedPrice,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: p.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                Icons.open_in_full_rounded,
                                size: 10,
                                color: p.textMuted,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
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
                              token.formattedChange,
                              style: TextStyle(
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyWatchlistState extends StatelessWidget {
  const _EmptyWatchlistState({required this.onOpenQuickCheck});

  final VoidCallback onOpenQuickCheck;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bookmark_border_rounded,
              size: 44,
              color: p.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Your 5 Watchlist slots are empty',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tap any token in your lenses or run a Quick Check to pin up to 5 tokens here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onOpenQuickCheck,
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
              label: const Text('Quick Check a Token'),
            ),
          ],
        ),
      ),
    );
  }
}
