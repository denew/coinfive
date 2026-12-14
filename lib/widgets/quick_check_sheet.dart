import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/guardrails.dart';
import '../models/investment_entry.dart';
import '../models/token_item.dart';
import '../screens/guardrails_screen.dart';
import '../screens/help_screen.dart';
import '../services/rugcheck_service.dart';
import '../services/solana_wallet_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'coingecko_attribution.dart';
import 'system_message_card.dart';
import 'token_avatar.dart';

class QuickCheckSheet extends StatefulWidget {
  const QuickCheckSheet({
    super.key,
    required this.token,
    required this.appState,
  });

  final TokenItem token;
  final AppState appState;

  static Future<void> show(
    BuildContext context, {
    required TokenItem token,
    required AppState appState,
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
        builder: (_, _) => QuickCheckSheet(token: token, appState: appState),
      ),
    );
  }

  @override
  State<QuickCheckSheet> createState() => _QuickCheckSheetState();
}

class _QuickCheckSheetState extends State<QuickCheckSheet> {
  /// When null, the pentagon shows all 5 dimensions.
  /// When set, the pentagon morphs to show that dimension across [t, t-1, t-2, t-3, t-4].
  RadarDimension? _selectedDimension;
  late RadarPeriod _selectedPeriod;
  bool _guardrailsExpanded = false;
  RugCheckSummary? _rugCheck;
  bool _loadingRugCheck = true;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = widget.token.defaultPeriod;
    _loadRugCheck();
  }

  Future<void> _loadRugCheck() async {
    if (!widget.token.isSolana) {
      if (mounted) {
        setState(() => _loadingRugCheck = false);
      }
      return;
    }
    final res = await RugCheckService.fetchSummary(widget.token.mintAddress);
    if (!mounted) return;
    setState(() {
      _rugCheck = res;
      _loadingRugCheck = false;
    });
  }

  Future<void> _openGeckoTerminal(BuildContext context, TokenItem token) async {
    final uri = Uri.parse(
      'https://www.geckoterminal.com/${token.network}/tokens/${token.mintAddress}',
    );
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied GeckoTerminal link: $uri')),
        );
      }
    }
  }

  void _cyclePeriod() {
    final available = widget.token.availablePeriods;
    if (available.length <= 1) return;
    final idx = available.indexOf(_selectedPeriod);
    setState(() {
      _selectedPeriod = available[(idx + 1) % available.length];
    });
  }

  void _toggleDimension(RadarDimension dim) {
    setState(() {
      _selectedDimension = _selectedDimension == dim ? null : dim;
    });
  }

  void _openHelpFor(BuildContext context, RadarDimension dim) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HelpScreen(initialDimension: dim),
      ),
    );
  }

  void _openGuardrails(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GuardrailsScreen(appState: widget.appState),
      ),
    );
  }

  void _openSwapHandoff(
    BuildContext context,
    TokenItem token,
    GuardrailEvaluation evaluation,
  ) {
    final p = context.palette;
    final swapUrl = SolanaWalletService.jupiterSwapUri(token.mintAddress);
    final missed = evaluation.activeChecks.where((c) => !c.passed).toList();
    final suggestedUsd =
        evaluation.maxPositionUsd > 0 ? evaluation.maxPositionUsd : 5.0;
    final amountController = TextEditingController(
      text: suggestedUsd.toStringAsFixed(suggestedUsd < 10 ? 2 : 0),
    );
    double tradeUsd = suggestedUsd;
    String payCurrency =
        token.mintAddress == SolanaWalletService.solMint ? 'USDC' : 'SOL';
    bool connectingWallet = false;
    bool executingSwap = false;
    bool logTrade = !widget.appState.isWalletConnected;
    String? walletError;
    String? swapError;

    String fmtUsdAmount(double v) =>
        '\$${v.toStringAsFixed(v < 10 ? 2 : 0)}';

    final quickPresets = <double>[
      suggestedUsd,
      for (final preset in const [10.0, 25.0, 50.0, 100.0])
        if ((preset - suggestedUsd).abs() > 0.01) preset,
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final connected = widget.appState.isWalletConnected;
          final posLabel =
              '${fmtUsdAmount(suggestedUsd)} (${evaluation.maxRiskPct}% risk cap)';
          final exceedsGuardrail =
              evaluation.maxPositionUsd > 0 &&
              tradeUsd > evaluation.maxPositionUsd + 0.009;

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 26,
            ),
            child: SingleChildScrollView(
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
                Row(
                  children: [
                    Icon(Icons.swap_horiz_rounded, color: p.accent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pre-Swap Check · ${token.symbol}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      token.formattedPrice,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Guardrails pre-flight summary
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: missed.isEmpty
                          ? p.positive.withValues(alpha: 0.45)
                          : p.warning.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            missed.isEmpty
                                ? Icons.verified_user_outlined
                                : Icons.warning_amber_rounded,
                            size: 16,
                            color: missed.isEmpty ? p.positive : p.warning,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            missed.isEmpty
                                ? 'All ${evaluation.activeCount} active guardrails passed'
                                : '${missed.length} guardrail${missed.length == 1 ? '' : 's'} flagged',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: missed.isEmpty ? p.positive : p.warning,
                            ),
                          ),
                        ],
                      ),
                      if (missed.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        for (final item in missed)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '• ${item.title}: ${item.actualLabel} (target ${item.thresholdLabel})',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Suggested max size: $posLabel',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Trade size override (pre-filled with guardrail suggestion)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: exceedsGuardrail
                          ? p.warning.withValues(alpha: 0.6)
                          : p.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Swap Size (USD)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          SizedBox(
                            width: 112,
                            child: TextField(
                              controller: amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textAlign: TextAlign.right,
                              style: SystemMessageCard.monoStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary,
                              ),
                              onChanged: (val) {
                                final parsed = double.tryParse(val.trim());
                                if (parsed != null && parsed > 0) {
                                  setSheetState(() => tradeUsd = parsed);
                                }
                              },
                              decoration: InputDecoration(
                                prefixText: '\$ ',
                                prefixStyle: SystemMessageCard.monoStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: p.accent,
                                ),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                filled: true,
                                fillColor: p.surface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(9),
                                  borderSide: BorderSide(color: p.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(9),
                                  borderSide: BorderSide(color: p.border),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < quickPresets.length; i++)
                            Builder(
                              builder: (context) {
                                final amt = quickPresets[i];
                                final isSuggested = i == 0;
                                final selected = (tradeUsd - amt).abs() < 0.01;
                                return ChoiceChip(
                                  selected: selected,
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  label: Text(
                                    isSuggested
                                        ? 'Suggested (${fmtUsdAmount(amt)})'
                                        : fmtUsdAmount(amt),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? p.onAccent
                                          : p.textPrimary,
                                    ),
                                  ),
                                  selectedColor: p.accent,
                                  backgroundColor: p.surface,
                                  side: BorderSide(
                                    color: selected ? p.accent : p.border,
                                  ),
                                  onSelected: (_) {
                                    setSheetState(() {
                                      tradeUsd = amt;
                                      amountController.text = amt
                                          .toStringAsFixed(amt < 10 ? 2 : 0);
                                    });
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'Pay with',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.textSecondary,
                            ),
                          ),
                          const Spacer(),
                          for (final sym in const ['SOL', 'USDC']) ...[
                            if (sym == 'USDC') const SizedBox(width: 6),
                            Builder(
                              builder: (context) {
                                final disabled =
                                    (sym == 'SOL' &&
                                        token.mintAddress ==
                                            SolanaWalletService.solMint) ||
                                    (sym == 'USDC' &&
                                        token.mintAddress ==
                                            SolanaWalletService.usdcMint);
                                final selected = payCurrency == sym;
                                return ChoiceChip(
                                  selected: selected,
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  label: Text(
                                    sym,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: disabled
                                          ? p.textMuted
                                          : (selected
                                              ? p.onAccent
                                              : p.textPrimary),
                                    ),
                                  ),
                                  selectedColor: p.accent,
                                  backgroundColor: p.surface,
                                  side: BorderSide(
                                    color: selected ? p.accent : p.border,
                                  ),
                                  onSelected: disabled
                                      ? null
                                      : (_) => setSheetState(() {
                                            payCurrency = sym;
                                            swapError = null;
                                          }),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                      if (exceedsGuardrail) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Above your ${evaluation.maxRiskPct}% guardrail cap (${fmtUsdAmount(suggestedUsd)}) — DYOR.',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.warning,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Connected Seeker Wallet status / quick connect
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                        color: connected ? p.accent : p.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          connected
                              ? 'Wallet: ${widget.appState.shortWalletAddress}'
                              : 'No Seeker wallet connected yet',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: connected ? p.textPrimary : p.textSecondary,
                          ),
                        ),
                      ),
                      if (!connected)
                        TextButton(
                          onPressed: connectingWallet
                              ? null
                              : () async {
                                  setSheetState(() {
                                    connectingWallet = true;
                                    walletError = null;
                                  });
                                  try {
                                    final res = await SolanaWalletService
                                        .connectViaMwa();
                                    await widget.appState.connectWallet(
                                      res.address,
                                      authToken: res.authToken,
                                      label: res.accountLabel,
                                    );
                                    if (ctx.mounted) {
                                      setSheetState(
                                        () => connectingWallet = false,
                                      );
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setSheetState(() {
                                        connectingWallet = false;
                                        walletError = e
                                            .toString()
                                            .replaceFirst('Bad state: ', '');
                                      });
                                    }
                                  }
                                },
                          child: Text(
                            connectingWallet ? 'Connecting…' : 'Connect MWA',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (walletError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    walletError!,
                    style: TextStyle(fontSize: 11, color: p.negative),
                  ),
                ],
                if (swapError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    swapError!,
                    style: TextStyle(fontSize: 11.5, color: p.negative),
                  ),
                ],

                if (!connected) ...[
                  const SizedBox(height: 10),
                  // Optional 1-tap trade logging when using external jup.ag
                  InkWell(
                    onTap: () => setSheetState(() => logTrade = !logTrade),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: Checkbox(
                              value: logTrade,
                              activeColor: p.accent,
                              onChanged: (v) =>
                                  setSheetState(() => logTrade = v ?? false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Log ${fmtUsdAmount(tradeUsd)} entry in My Last 5 Investments',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                if (connected && SolanaWalletService.isMwaSupported) ...[
                  FilledButton.icon(
                    onPressed: executingSwap
                        ? null
                        : () async {
                            final payer = widget.appState.walletAddress!;
                            final usd =
                                tradeUsd > 0 ? tradeUsd : suggestedUsd;
                            setSheetState(() {
                              executingSwap = true;
                              swapError = null;
                            });
                            try {
                              final prepared = await widget.appState.api
                                  .prepareJupiterSwap(
                                payer: payer,
                                outputMint: token.mintAddress,
                                payCurrency: payCurrency,
                                amountUsd: usd,
                              );
                              final txBytes = base64Decode(prepared.txBase64);
                              final sent = await SolanaWalletService
                                  .signAndSendTransaction(
                                txBytes: txBytes,
                                authToken: widget.appState.walletAuthToken,
                              );
                              await widget.appState.connectWallet(
                                sent.address,
                                authToken: sent.authToken,
                                label: widget.appState.walletLabel,
                              );
                              await widget.appState.addInvestment(
                                InvestmentEntry(
                                  id: '${DateTime.now().millisecondsSinceEpoch}_${token.symbol}',
                                  symbol: token.symbol,
                                  name: token.name,
                                  mintAddress: token.mintAddress,
                                  entryPriceUsd: token.priceUsd > 0
                                      ? token.priceUsd
                                      : 0.0001,
                                  currentPriceUsd: token.priceUsd > 0
                                      ? token.priceUsd
                                      : 0.0001,
                                  amountUsd: usd,
                                  timestamp: DateTime.now(),
                                  imageUrl: token.imageUrl,
                                  walletAddress: sent.address,
                                  soldSymbol: prepared.payCurrency,
                                  soldAmount: prepared.payAmount,
                                  isAutoSynced: true,
                                ),
                              );
                              // Refresh snapshot after confirmation so it won't double-log later.
                              Future<void>.delayed(
                                const Duration(seconds: 3),
                                () => widget.appState.captureWalletSnapshot(),
                              );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                final shortSig = sent.signature.length > 12
                                    ? '${sent.signature.substring(0, 6)}…${sent.signature.substring(sent.signature.length - 4)}'
                                    : sent.signature;
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Swapped ${fmtUsdAmount(usd)} ($payCurrency) → ${token.symbol} · Tx $shortSig',
                                      ),
                                    ),
                                  );
                                }
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  executingSwap = false;
                                  swapError = e
                                      .toString()
                                      .replaceFirst('Bad state: ', '');
                                });
                              }
                            }
                          },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: executingSwap
                        ? SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.onAccent,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, size: 19),
                    label: Text(
                      executingSwap
                          ? 'Preparing & Signing Swap…'
                          : 'Swap ${fmtUsdAmount(tradeUsd)} ($payCurrency) via Seeker MWA',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: token.mintAddress),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Mint address copied'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.textPrimary,
                            side: BorderSide(color: p.border),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copy Mint'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await widget.appState
                                .captureWalletSnapshot()
                                .timeout(
                                  const Duration(seconds: 4),
                                  onTimeout: () => false,
                                );
                            widget.appState.markPendingSwapReturn();
                            final opened =
                                await SolanaWalletService.openJupiterSwap(
                              token.mintAddress,
                            );
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              if (!opened) {
                                await Clipboard.setData(
                                  ClipboardData(text: swapUrl.toString()),
                                );
                              }
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.textSecondary,
                            side: BorderSide(color: p.border),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Open jup.ag'),
                        ),
                      ),
                    ],
                  ),
                ] else
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: token.mintAddress),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Mint address copied'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.textPrimary,
                          side: BorderSide(color: p.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 17),
                        label: const Text('Mint'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            if (logTrade && token.priceUsd > 0) {
                              await widget.appState.addInvestment(
                                InvestmentEntry(
                                  id: '${DateTime.now().millisecondsSinceEpoch}_${token.symbol}',
                                  symbol: token.symbol,
                                  name: token.name,
                                  mintAddress: token.mintAddress,
                                  entryPriceUsd: token.priceUsd,
                                  currentPriceUsd: token.priceUsd,
                                  amountUsd:
                                      tradeUsd > 0 ? tradeUsd : suggestedUsd,
                                  timestamp: DateTime.now(),
                                  imageUrl: token.imageUrl,
                                  walletAddress: widget.appState.walletAddress,
                                ),
                              );
                            }
                            final opened =
                                await SolanaWalletService.openJupiterSwap(
                              token.mintAddress,
                            );
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              if (!opened) {
                                await Clipboard.setData(
                                  ClipboardData(text: swapUrl.toString()),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Copied Jupiter swap link: $swapUrl',
                                      ),
                                    ),
                                  );
                                }
                              }
                            }
                          },
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text('Swap ${token.symbol} on Jupiter'),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Text(
                  'You review & sign the transaction in your own wallet. CoinFive never executes trades automatically (NFA / DYOR).',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: p.textMuted),
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final token = widget.token;
    final watched = widget.appState.isWatched(token.mintAddress);
    final positive = token.change24hPct >= 0;
    final guardrailEval = widget.appState.guardrails.evaluate(token);

    final morphed = _selectedDimension != null;
    final availablePeriods = token.availablePeriods;
    final activePeriod = availablePeriods.contains(_selectedPeriod)
        ? _selectedPeriod
        : token.defaultPeriod;
    final chartColor = morphed ? p.violet : p.accent;
    final periodScores = token.radarForPeriod(activePeriod);
    final chartValues = morphed
        ? token.historyFor(_selectedDimension!, period: activePeriod)
        : periodScores.values;
    final chartLabels = morphed ? activePeriod.axisLabels : RadarScores.labels;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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

            // Header: logo, full symbol, price, 24h %
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                TokenAvatar(
                  symbol: token.symbol,
                  imageUrl: token.imageUrl,
                  size: 42,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        token.symbol,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (!token.isSolana)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: p.violet.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: p.violet.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                token.networkLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: p.violet,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: p.surfaceHigh,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              '${token.dexName} · ${token.poolAgeLabel}',
                              style: TextStyle(
                                fontSize: 11,
                                color: p.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      token.formattedPrice,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      token.formattedChange,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: positive ? p.positive : p.negative,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Full Solana mint address in narrow Iosevka Charon Mono (no truncation)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: token.mintAddress));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Mint address copied'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          token.mintAddress,
                          style: SystemMessageCard.monoStyle(
                            fontSize: 11.5,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.copy_rounded, size: 13, color: p.textMuted),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Interactive 5-Spoke Pentagon Radar Card
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: morphed
                      ? p.violet.withValues(alpha: 0.45)
                      : p.border,
                ),
              ),
              child: Column(
                children: [
                  // Radar mode header bar
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: chartColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          morphed
                              ? '${_selectedDimension!.label.toUpperCase()} · 5-PERIOD MORPH'
                              : '5-AXIS OVERVIEW',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: morphed ? p.violet : p.textSecondary,
                          ),
                        ),
                      ),
                      if (morphed)
                        InkWell(
                          onTap: () =>
                              setState(() => _selectedDimension = null),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.surfaceHigh,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              '← All 5',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 215,
                    child: RadarChart(
                      duration: const Duration(milliseconds: 360),
                      curve: Curves.easeOutCubic,
                      RadarChartData(
                        radarShape: RadarShape.polygon,
                        tickCount: 4,
                        ticksTextStyle: const TextStyle(
                          color: Colors.transparent,
                          fontSize: 8,
                        ),
                        tickBorderData: BorderSide(
                          color: p.border,
                          width: 0.8,
                        ),
                        gridBorderData: BorderSide(
                          color: p.border,
                          width: 1,
                        ),
                        radarBorderData: BorderSide(
                          color: p.border,
                          width: 1.2,
                        ),
                        titlePositionPercentageOffset: 0.16,
                        titleTextStyle: TextStyle(
                          color: morphed ? p.violet : p.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                        getTitle: (index, angle) => RadarChartTitle(
                          text: chartLabels[index],
                        ),
                        dataSets: [
                          RadarDataSet(
                            fillColor: chartColor.withValues(alpha: 0.22),
                            borderColor: chartColor,
                            borderWidth: 2.2,
                            entryRadius: 3.5,
                            dataEntries: chartValues
                                .map((v) => RadarEntry(value: v))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Bottom-left period toggle (cycles available Hour/Day/Week/Month)
                  Row(
                    children: [
                      InkWell(
                        onTap: availablePeriods.length > 1
                            ? _cyclePeriod
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: chartColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: chartColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 12,
                                color: chartColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                activePeriod.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: chartColor,
                                ),
                              ),
                              if (availablePeriods.length > 1) ...[
                                const SizedBox(width: 3),
                                Icon(
                                  Icons.sync_rounded,
                                  size: 11,
                                  color: chartColor.withValues(alpha: 0.8),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          availablePeriods.length > 1
                              ? availablePeriods.map((e) => e.label).join(' · ')
                              : 'Fresh pool · Hour only',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Prompt placed directly above the interactive dimension pills
            Text(
              morphed
                  ? 'TAP AGAIN TO RETURN TO ALL 5'
                  : 'TAP A DIMENSION',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
                color: morphed ? p.violet : p.textMuted,
              ),
            ),
            const SizedBox(height: 8),

            // 5 tappable dimension pills (inspect + morph + help)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final dim in RadarDimension.values)
                  _DimensionChip(
                    label: dim.label,
                    score: periodScores.valueFor(dim).round(),
                    selected: _selectedDimension == dim,
                    onTap: () => _toggleDimension(dim),
                  ),
              ],
            ),

            // Animated Dimension Detail & Help card when a dimension is tapped
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _selectedDimension == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.violet.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.violet.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${_selectedDimension!.label} · Why it\'s here',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => _openHelpFor(
                                    context,
                                    _selectedDimension!,
                                  ),
                                  icon: Icon(
                                    Icons.help_outline_rounded,
                                    size: 15,
                                    color: p.violet,
                                  ),
                                  label: Text(
                                    'Help',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: p.violet,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              token.breakdownFor(_selectedDimension!),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textPrimary,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Pentagon morphed to: ${activePeriod.unitDescription}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),

            const SizedBox(height: 14),

            // 3 compact factual metrics
            Row(
              children: [
                _StatPill(
                  label: 'Liquidity',
                  value: TokenItem.formatCompactUsd(token.liquidityUsd),
                ),
                const SizedBox(width: 8),
                _StatPill(
                  label: '24h Volume',
                  value: TokenItem.formatCompactUsd(token.volume24hUsd),
                ),
                const SizedBox(width: 8),
                _StatPill(
                  label: '5-Axis Avg',
                  value: '${token.radar.average.round()}/100',
                  highlight: true,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Collapsible 5 Guardrails + Signals card (collapsed by default)
            _GuardrailsCard(
              evaluation: guardrailEval,
              signals: token.signals,
              expanded: _guardrailsExpanded,
              onToggleExpand: () =>
                  setState(() => _guardrailsExpanded = !_guardrailsExpanded),
              onEdit: () => _openGuardrails(context),
            ),

            if (token.isSolana) ...[
              const SizedBox(height: 14),
              // Live RugCheck (free) + Grok/xAI Coming Soon overlay card
              _OverlaysCard(
                loading: _loadingRugCheck,
                rugCheck: _rugCheck,
              ),
            ],

            const SizedBox(height: 18),

            // Actionable buttons: Watch + Swap (Solana) / GeckoTerminal (EVM)
            Row(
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
                      padding: const EdgeInsets.symmetric(vertical: 14),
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
                    label: Text(watched ? 'Watching' : 'Watch (5 max)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: token.isSolana
                      ? FilledButton.icon(
                          onPressed: () =>
                              _openSwapHandoff(context, token, guardrailEval),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 19),
                          label: const Text('Swap'),
                        )
                      : FilledButton.icon(
                          onPressed: () => _openGeckoTerminal(context, token),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text(token.networkLabel),
                        ),
                ),
              ],
            ),

            const SizedBox(height: 14),
            const Center(child: CoinGeckoAttribution(compact: true)),
            const SizedBox(height: 4),
            Text(
              'Informational only (NFA / DYOR)',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: p.textMuted),
            ),
          ],
        );
      },
    );
  }
}

class _DimensionChip extends StatelessWidget {
  const _DimensionChip({
    required this.label,
    required this.score,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int score;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p.violet : p.bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? p.violet : p.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : p.textPrimary,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$score',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: selected
                    ? Colors.white.withValues(alpha: 0.9)
                    : p.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: p.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight ? p.accent.withValues(alpha: 0.45) : p.border,
          ),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: highlight ? p.accent : p.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuardrailsCard extends StatelessWidget {
  const _GuardrailsCard({
    required this.evaluation,
    required this.signals,
    required this.expanded,
    required this.onToggleExpand,
    required this.onEdit,
  });

  final GuardrailEvaluation evaluation;
  final List<String> signals;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final statusColor = switch (evaluation.severity) {
      0 => p.positive,
      1 => p.warning,
      _ => p.negative,
    };
    final active = evaluation.activeChecks;

    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: evaluation.activeCount == 0
              ? p.border
              : statusColor.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggleExpand,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 16,
                    color:
                        evaluation.activeCount == 0 ? p.textMuted : statusColor,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      evaluation.activeCount == 0
                          ? '5 GUARDRAILS · ALL PAUSED'
                          : '5 GUARDRAILS · ${evaluation.passedCount}/${evaluation.activeCount} PASSED',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: evaluation.activeCount == 0
                            ? p.textMuted
                            : statusColor,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onEdit,
                    child: Text(
                      'Edit',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: p.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: !expanded
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (active.isEmpty) ...[
                          Text(
                            'Enable any of your 5 Guardrails to see instant pass/fail checks here.',
                            style: TextStyle(
                              fontSize: 12,
                              color: p.textSecondary,
                            ),
                          ),
                        ] else ...[
                          for (final item in active)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    item.passed
                                        ? Icons.check_circle_rounded
                                        : Icons.warning_amber_rounded,
                                    size: 15,
                                    color:
                                        item.passed ? p.positive : p.warning,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    item.actualLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: item.passed
                                          ? p.textPrimary
                                          : p.warning,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '(${item.thresholdLabel})',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Max size (${evaluation.maxRiskPct}% of \$${evaluation.budgetUsd.toStringAsFixed(0)})',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.textSecondary,
                                ),
                              ),
                              Text(
                                '\$${evaluation.maxPositionUsd.toStringAsFixed(evaluation.maxPositionUsd < 10 ? 2 : 0)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: evaluation.severity == 2
                                      ? p.negative
                                      : p.accent,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (signals.isNotEmpty) ...[
                          const Divider(height: 18),
                          Text(
                            'SIGNALS',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: p.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final signal in signals)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.surfaceHigh,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Text(
                                    signal,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OverlaysCard extends StatelessWidget {
  const _OverlaysCard({
    required this.loading,
    required this.rugCheck,
  });

  final bool loading;
  final RugCheckSummary? rugCheck;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    Color verdictColor = p.textMuted;
    if (rugCheck != null) {
      verdictColor = switch (rugCheck!.verdict) {
        'GOOD' => p.positive,
        'CAUTION' => p.warning,
        _ => p.negative,
      };
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.violet.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.violet.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 17, color: p.violet),
              const SizedBox(width: 8),
              Text(
                'RUGCHECK',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              if (loading)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: p.violet,
                  ),
                )
              else if (rugCheck != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: verdictColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${rugCheck!.verdict} · ${rugCheck!.scoreNormalised ?? rugCheck!.score}',
                    style: SystemMessageCard.monoStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: verdictColor,
                    ),
                  ),
                )
              else
                Text(
                  'Unavailable',
                  style: TextStyle(fontSize: 11, color: p.textMuted),
                ),
            ],
          ),
          if (!loading && rugCheck != null) ...[
            const SizedBox(height: 8),
            if (rugCheck!.risks.isEmpty)
              Text(
                'No active RugCheck risk flags reported for this mint.',
                style: TextStyle(fontSize: 11.5, color: p.positive),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in rugCheck!.risks.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.bg,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: r.level.toLowerCase() == 'danger'
                              ? p.negative.withValues(alpha: 0.5)
                              : p.warning.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        r.value != null && r.value!.isNotEmpty
                            ? '${r.name} (${r.value})'
                            : r.name,
                        style: TextStyle(
                          fontSize: 11,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.auto_awesome_outlined, size: 13, color: p.textMuted),
              const SizedBox(width: 6),
              Text(
                'Grok / xAI live sentiment (BYOK) — Coming Soon',
                style: TextStyle(
                  fontSize: 11,
                  color: p.textMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
