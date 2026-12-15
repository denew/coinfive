import 'package:flutter/material.dart';

import '../models/investment_entry.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/solana_address.dart';
import '../widgets/price_chart_sheet.dart';
import '../widgets/system_message_card.dart';
import '../widgets/token_avatar.dart';

/// "Last 5" Investments & P&L screen with `Investments | Hours | Days | Weeks`
/// pill views and total P&L summary (strictly scoped to trades logged in CoinFive).
class InvestmentsScreen extends StatefulWidget {
  const InvestmentsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends State<InvestmentsScreen> {
  InvestmentViewMode _mode = InvestmentViewMode.investments;
  String? _openingEntryId;

  Future<void> _openInvestmentChart(
    BuildContext context,
    InvestmentEntry entry,
  ) async {
    if (_openingEntryId != null) return;
    if (entry.mintAddress.length < 32) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No valid mint address saved for ${entry.symbol}')),
      );
      return;
    }

    setState(() => _openingEntryId = entry.id);
    try {
      final tok = await widget.appState.api.quickCheck(entry.mintAddress);
      if (tok.isLive && tok.priceUsd > 0) {
        await widget.appState.updateInvestmentPrice(
          entry.mintAddress,
          tok.priceUsd,
          imageUrl: tok.imageUrl,
        );
      }
      if (!context.mounted) return;
      await PriceChartSheet.show(
        context,
        token: tok,
        appState: widget.appState,
        entryPriceUsd: entry.entryPriceUsd,
        investment: entry,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load live chart for ${entry.symbol}')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingEntryId = null);
    }
  }

  Future<void> _confirmRemove(
    BuildContext context,
    InvestmentEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${entry.symbol}?'),
        content: const Text(
          'This removes the entry from your local CoinFive history. It does not affect your wallet balance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Remove',
              style: TextStyle(color: context.palette.negative),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.appState.removeInvestment(entry.id);
    }
  }

  String _fmtUsd(double v, {bool signed = false}) {
    final sign = signed ? (v >= 0 ? '+' : '-') : (v < 0 ? '-' : '');
    final abs = v.abs();
    return '$sign\$${abs.toStringAsFixed(abs >= 100 ? 0 : 2)}';
  }

  String _fmtPrice(double v) {
    if (v >= 100) return '\$${v.toStringAsFixed(2)}';
    if (v >= 1) return '\$${v.toStringAsFixed(3)}';
    if (v >= 0.01) return '\$${v.toStringAsFixed(4)}';
    return '\$${v.toStringAsFixed(6)}';
  }

  String _fmtAge(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _syncWallet(BuildContext context) async {
    final res = await widget.appState.syncWalletTrades();
    if (!context.mounted || res.message.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  Future<void> _openLogTradeSheet(BuildContext context) async {
    final p = context.palette;
    final defaultAmount = widget.appState.guardrails.maxPositionUsd;
    final mintController = TextEditingController();
    final amountController = TextEditingController(
      text: defaultAmount.toStringAsFixed(defaultAmount < 10 ? 2 : 0),
    );
    bool lookingUp = false;
    String? error;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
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
                Text(
                  'Log CoinFive Investment',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Paste a Solana mint (e.g. Broccoli) and USD amount. CoinFive fetches the current CoinGecko price as your entry.',
                  style: TextStyle(fontSize: 12, color: p.textSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: mintController,
                  style: SystemMessageCard.monoStyle(
                    fontSize: 11.5,
                    color: p.textPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Solana token mint address',
                    hintText: 'Full Base58 mint…',
                    filled: true,
                    fillColor: p.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: SystemMessageCard.monoStyle(
                    fontSize: 13,
                    color: p.textPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount invested (USD)',
                    prefixText: '\$ ',
                    filled: true,
                    fillColor: p.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error!,
                    style: TextStyle(fontSize: 11.5, color: p.negative),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: lookingUp
                      ? null
                      : () async {
                          final mint = SolanaAddressParser.extract(
                            mintController.text.trim(),
                          );
                          final amt =
                              double.tryParse(amountController.text.trim());
                          if (mint == null) {
                            setSheetState(
                              () => error = 'Enter a valid Solana mint address',
                            );
                            return;
                          }
                          if (amt == null || amt <= 0) {
                            setSheetState(
                              () => error = 'Enter a positive USD amount',
                            );
                            return;
                          }

                          setSheetState(() {
                            lookingUp = true;
                            error = null;
                          });

                          final tok =
                              await widget.appState.api.quickCheck(mint);
                          await widget.appState.addInvestment(
                            InvestmentEntry(
                              id: '${DateTime.now().millisecondsSinceEpoch}_${tok.symbol}',
                              symbol: tok.symbol,
                              name: tok.name,
                              mintAddress: mint,
                              entryPriceUsd:
                                  tok.priceUsd > 0 ? tok.priceUsd : 0.0001,
                              currentPriceUsd:
                                  tok.priceUsd > 0 ? tok.priceUsd : 0.0001,
                              amountUsd: amt,
                              timestamp: DateTime.now(),
                              imageUrl: tok.imageUrl,
                            ),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                  icon: lookingUp
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.onAccent,
                          ),
                        )
                      : const Icon(Icons.add_rounded, size: 19),
                  label: Text(lookingUp ? 'Fetching live price…' : 'Save Trade'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final p = context.palette;
        final appState = widget.appState;
        final last5 = appState.lastFiveInvestments;
        final pnlPositive = appState.totalPnlUsd >= 0;
        final pnlColor = pnlPositive ? p.positive : p.negative;
        final buckets = _mode == InvestmentViewMode.investments
            ? const <InvestmentPeriodBucket>[]
            : InvestmentPeriodBucket.buildLastFive(appState.investments, _mode);

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Last 5 Investments',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                Text(
                  'App-tracked trades · Live CoinGecko P&L',
                  style: TextStyle(fontSize: 11, color: p.textSecondary),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh live prices',
                onPressed: appState.refreshingInvestments
                    ? null
                    : appState.refreshInvestmentPrices,
                icon: appState.refreshingInvestments
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.accent,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Log investment manually',
                onPressed: () => _openLogTradeSheet(context),
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Total P&L Summary Card
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: appState.investments.isEmpty
                            ? p.border
                            : pnlColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryMetric(
                            label: 'INVESTED',
                            value: _fmtUsd(appState.totalInvestedUsd),
                          ),
                        ),
                        Expanded(
                          child: _SummaryMetric(
                            label: 'VALUE',
                            value: _fmtUsd(appState.totalCurrentValueUsd),
                          ),
                        ),
                        Expanded(
                          child: _SummaryMetric(
                            label: 'TOTAL P&L',
                            value: _fmtUsd(appState.totalPnlUsd, signed: true),
                            subValue:
                                '${pnlPositive ? '+' : ''}${appState.totalPnlPct.toStringAsFixed(1)}%',
                            valueColor: appState.investments.isEmpty
                                ? p.textPrimary
                                : pnlColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Wallet Snapshot Auto-Sync bar
                if (appState.isWalletConnected)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sync_rounded,
                            size: 17,
                            color: p.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Wallet Snapshot · ${appState.shortWalletAddress}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                                Text(
                                  appState.activeWalletSnapshot != null
                                      ? 'Last snapshot ${_fmtAge(appState.activeWalletSnapshot!.capturedAt)} · Diffs swaps automatically'
                                      : 'Tap Sync to save baseline snapshot',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: appState.syncingWalletTrades
                                ? null
                                : () => _syncWallet(context),
                            style: TextButton.styleFrom(
                              foregroundColor: p.accent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                            child: appState.syncingWalletTrades
                                ? SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: p.accent,
                                    ),
                                  )
                                : const Text(
                                    'Sync',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Last 5 pill bar: Investments | Hours | Days | Weeks
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      for (var i = 0;
                          i < InvestmentViewMode.values.length;
                          i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final m = InvestmentViewMode.values[i];
                              final selected = m == _mode;
                              return InkWell(
                                onTap: () => setState(() => _mode = m),
                                borderRadius: BorderRadius.circular(10),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: selected ? p.accent : p.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected ? p.accent : p.border,
                                    ),
                                  ),
                                  child: Text(
                                    m.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: selected
                                          ? p.onAccent
                                          : p.textPrimary,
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
                ),

                // Main list
                Expanded(
                  child: appState.investments.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.show_chart_rounded,
                                  size: 42,
                                  color: p.textMuted,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No CoinFive trades tracked yet',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  appState.isWalletConnected
                                      ? 'Swaps started from CoinFive auto-track via wallet snapshot when you return from Jupiter — or tap Sync Wallet to check for recent buys.'
                                      : 'Connect your Seeker wallet to auto-track swaps on return from Jupiter, or log a trade manually.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                if (appState.isWalletConnected) ...[
                                  FilledButton.icon(
                                    onPressed: appState.syncingWalletTrades
                                        ? null
                                        : () => _syncWallet(context),
                                    icon: const Icon(
                                      Icons.sync_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      appState.syncingWalletTrades
                                          ? 'Syncing Wallet…'
                                          : 'Sync Wallet',
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextButton.icon(
                                    onPressed: () => _openLogTradeSheet(context),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Log manually'),
                                  ),
                                ] else
                                  FilledButton.icon(
                                    onPressed: () => _openLogTradeSheet(context),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Log Manually'),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : _mode == InvestmentViewMode.investments
                          ? ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                              itemCount: last5.length,
                              itemBuilder: (context, idx) {
                                final e = last5[idx];
                                final pos = e.pnlUsd >= 0;
                                final c = pos ? p.positive : p.negative;
                                final isOpening = _openingEntryId == e.id;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Material(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    child: InkWell(
                                      onTap: () =>
                                          _openInvestmentChart(context, e),
                                      onLongPress: () =>
                                          _confirmRemove(context, e),
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Row(
                                          children: [
                                            TokenAvatar(
                                              symbol: e.symbol,
                                              imageUrl: e.imageUrl,
                                              size: 36,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          e.symbol,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 14.5,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color:
                                                                p.textPrimary,
                                                          ),
                                                        ),
                                                      ),
                                                      if (e.isClosed) ...[
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 5,
                                                            vertical: 1,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: p.positive
                                                                .withValues(
                                                              alpha: 0.16,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        5),
                                                          ),
                                                          child: Text(
                                                            'SOLD',
                                                            style: TextStyle(
                                                              fontSize: 9,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: p.positive,
                                                            ),
                                                          ),
                                                        ),
                                                      ] else if (e
                                                          .isAutoSynced) ...[
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 5,
                                                            vertical: 1,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: p.accent
                                                                .withValues(
                                                              alpha: 0.14,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        5),
                                                          ),
                                                          child: Text(
                                                            'AUTO',
                                                            style: TextStyle(
                                                              fontSize: 9,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: p.accent,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${_fmtPrice(e.entryPriceUsd)} → ${_fmtPrice(e.effectivePriceUsd)}',
                                                    style: SystemMessageCard
                                                        .monoStyle(
                                                      fontSize: 11,
                                                      color: p.textSecondary,
                                                    ),
                                                  ),
                                                  if (e.soldSymbol != null ||
                                                      e.shortWallet !=
                                                          null) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      [
                                                        if (e.soldSymbol !=
                                                                null &&
                                                            e.soldAmount !=
                                                                null)
                                                          'Paid ${e.soldAmount! >= 1 ? e.soldAmount!.toStringAsFixed(2) : e.soldAmount!.toStringAsFixed(4)} ${e.soldSymbol}',
                                                        if (e.shortWallet !=
                                                            null)
                                                          e.shortWallet!,
                                                      ].join(' · '),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        color: p.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  _fmtUsd(e.pnlUsd,
                                                      signed: true),
                                                  style: SystemMessageCard
                                                      .monoStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: c,
                                                  ),
                                                ),
                                                Text(
                                                  '${pos ? '+' : ''}${e.pnlPct.toStringAsFixed(1)}% · ${_fmtUsd(e.amountUsd)}',
                                                  style: SystemMessageCard
                                                      .monoStyle(
                                                    fontSize: 10.5,
                                                    color: p.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(width: 8),
                                            if (isOpening)
                                              SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: p.accent,
                                                ),
                                              )
                                            else
                                              Icon(
                                                Icons.chevron_right_rounded,
                                                size: 18,
                                                color: p.textMuted,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                              itemCount: buckets.length,
                              itemBuilder: (context, idx) {
                                final b = buckets[idx];
                                final pos = b.pnlUsd >= 0;
                                final c = b.tradeCount == 0
                                    ? p.textMuted
                                    : (pos ? p.positive : p.negative);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.surface,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: p.border),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                b.label,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                              Text(
                                                '${b.tradeCount} trade${b.tradeCount == 1 ? '' : 's'} · ${_fmtUsd(b.investedUsd)} deployed',
                                                style:
                                                    SystemMessageCard.monoStyle(
                                                  fontSize: 11,
                                                  color: p.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              b.tradeCount == 0
                                                  ? '—'
                                                  : _fmtUsd(
                                                      b.pnlUsd,
                                                      signed: true,
                                                    ),
                                              style:
                                                  SystemMessageCard.monoStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: c,
                                              ),
                                            ),
                                            if (b.tradeCount > 0)
                                              Text(
                                                '${pos ? '+' : ''}${b.pnlPct.toStringAsFixed(1)}%',
                                                style:
                                                    SystemMessageCard.monoStyle(
                                                  fontSize: 10.5,
                                                  color: c,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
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

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.subValue,
    this.valueColor,
  });

  final String label;
  final String value;
  final String? subValue;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: p.textMuted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: SystemMessageCard.monoStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: valueColor ?? p.textPrimary,
          ),
        ),
        if (subValue != null)
          Text(
            subValue!,
            style: SystemMessageCard.monoStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: valueColor ?? p.textSecondary,
            ),
          ),
      ],
    );
  }
}
