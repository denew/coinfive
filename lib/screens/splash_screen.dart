import 'package:flutter/material.dart';

import '../models/lens.dart';
import '../models/token_item.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/coinfive_logo.dart';
import '../widgets/coingecko_attribution.dart';
import '../widgets/token_avatar.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.appState,
    required this.onContinue,
    required this.onOpenLensSelector,
    required this.onOpenQuickCheck,
  });

  final AppState appState;
  final Future<void> Function(bool dontShowAgain) onContinue;
  final VoidCallback onOpenLensSelector;
  final VoidCallback onOpenQuickCheck;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _dontShowAgain = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final trendingFeed = widget.appState.feedFor('trending');
      if (trendingFeed == null) {
        final trendingLens = findLensById('trending');
        if (trendingLens != null) {
          widget.appState.refreshLens(trendingLens, force: false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final trendingFeed = widget.appState.feedFor('trending') ??
        widget.appState.feedFor(widget.appState.currentLens.id);
    final topToken = (trendingFeed != null && trendingFeed.items.isNotEmpty)
        ? trendingFeed.items.first
        : null;

    return Scaffold(
      drawer: AppDrawer(
        appState: widget.appState,
        onOpenLensSelector: widget.onOpenLensSelector,
        onOpenQuickCheck: widget.onOpenQuickCheck,
        onOpenSplash: () {},
      ),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.border),
                ),
                child: const CoinGeckoAttribution(compact: true),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 28).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(flex: 2),
                    const Center(
                      child: CoinFiveLogo(
                        size: 112,
                        animate: true,
                        replayOnTap: true,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'CoinFive',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.0,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Five tokens. Zero noise',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        color: p.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _LivePulseCard(
                      token: topToken,
                      isLive: trendingFeed?.isLive ?? false,
                    ),
                    const Spacer(flex: 3),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          setState(() => _dontShowAgain = !_dontShowAgain),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: Checkbox(
                                value: _dontShowAgain,
                                activeColor: p.accent,
                                checkColor: p.onAccent,
                                onChanged: (v) =>
                                    setState(() => _dontShowAgain = v ?? true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Skip this screen next time (recall in menu)',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => widget.onContinue(_dontShowAgain),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.appState.onboardingDone
                                ? 'Open My 5'
                                : 'Pick Your 5 Lenses',
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward_rounded, size: 18),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Not financial advice (NFA) · Do your own research (DYOR)',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: p.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LivePulseCard extends StatelessWidget {
  const _LivePulseCard({required this.token, required this.isLive});

  final TokenItem? token;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = token;
    final positive = (t?.change24hPct ?? 0) >= 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isLive ? p.accent : p.warning,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isLive
                    ? 'SOLANA PULSE · LIVE SNAPSHOT'
                    : 'SOLANA PULSE · CACHED',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (t == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(color: p.accent),
            )
          else
            Row(
              children: [
                TokenAvatar(symbol: t.symbol, imageUrl: t.imageUrl, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#1 Trending · ${t.symbol}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${t.dexName} · Liq ${TokenItem.formatCompactUsd(t.liquidityUsd)}',
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      t.formattedPrice,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      t.formattedChange,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: positive ? p.positive : p.negative,
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
