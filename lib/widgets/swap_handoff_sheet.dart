import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/guardrails.dart';
import '../models/investment_entry.dart';
import '../models/token_item.dart';
import '../services/solana_wallet_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'system_message_card.dart';

enum SwapSide { buy, sell }

/// Unified Buy / Sell swap handoff bottom sheet supporting native Seeker MWA
/// execution (via Jupiter Swap API v1) as well as external `jup.ag` deep links.
class SwapHandoffSheet extends StatefulWidget {
  const SwapHandoffSheet({
    super.key,
    required this.token,
    required this.appState,
    this.initialSide = SwapSide.buy,
    this.investment,
  });

  final TokenItem token;
  final AppState appState;
  final SwapSide initialSide;
  final InvestmentEntry? investment;

  static Future<void> show(
    BuildContext context, {
    required TokenItem token,
    required AppState appState,
    SwapSide initialSide = SwapSide.buy,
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
      builder: (_) => SwapHandoffSheet(
        token: token,
        appState: appState,
        initialSide: initialSide,
        investment: investment,
      ),
    );
  }

  @override
  State<SwapHandoffSheet> createState() => _SwapHandoffSheetState();
}

class _SwapHandoffSheetState extends State<SwapHandoffSheet> {
  late SwapSide _side;
  late GuardrailEvaluation _evaluation;
  late double _suggestedUsd;
  late TextEditingController _amountController;
  late double _tradeUsd;
  late String _currency; // payCurrency (buy) or receiveCurrency (sell)
  double _sellPct = 100;

  bool _connectingWallet = false;
  bool _executingSwap = false;
  bool _logTrade = false;
  bool _loadingBalance = false;
  double? _walletTokenBalance;
  String? _walletError;
  String? _swapError;

  @override
  void initState() {
    super.initState();
    _side = widget.initialSide;
    _evaluation = widget.appState.guardrails.evaluate(widget.token);
    _suggestedUsd =
        _evaluation.maxPositionUsd > 0 ? _evaluation.maxPositionUsd : 5.0;
    _tradeUsd = _suggestedUsd;
    _amountController = TextEditingController(
      text: _suggestedUsd.toStringAsFixed(_suggestedUsd < 10 ? 2 : 0),
    );
    _currency =
        widget.token.mintAddress == SolanaWalletService.solMint ? 'USDC' : 'SOL';
    _logTrade = !widget.appState.isWalletConnected;

    if (widget.appState.isWalletConnected && _side == SwapSide.sell) {
      _loadWalletTokenBalance();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String _fmtUsdAmount(double v) => '\$${v.toStringAsFixed(v < 10 ? 2 : 0)}';

  String _fmtTokenQty(double v) {
    if (v >= 1_000_000) return '${(v / 1_000_000).toStringAsFixed(2)}M';
    if (v >= 10_000) return '${(v / 1_000).toStringAsFixed(2)}k';
    if (v >= 100) return v.toStringAsFixed(2);
    if (v >= 1) return v.toStringAsFixed(4);
    return v.toStringAsFixed(6);
  }

  Future<void> _loadWalletTokenBalance() async {
    final wallet = widget.appState.walletAddress;
    if (wallet == null || wallet.isEmpty) return;
    setState(() => _loadingBalance = true);
    try {
      final holdings = await widget.appState.api.fetchWalletHoldings(wallet);
      if (!mounted) return;
      setState(() {
        _walletTokenBalance = holdings?[widget.token.mintAddress] ?? 0.0;
        _loadingBalance = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBalance = false);
    }
  }

  void _setSide(SwapSide next) {
    if (_side == next) return;
    setState(() {
      _side = next;
      _swapError = null;
    });
    if (next == SwapSide.sell &&
        widget.appState.isWalletConnected &&
        _walletTokenBalance == null &&
        !_loadingBalance) {
      _loadWalletTokenBalance();
    }
  }

  Uri _externalJupiterUri() {
    if (_side == SwapSide.sell) {
      return SolanaWalletService.jupiterSellUri(
        widget.token.mintAddress,
        receiveCurrency: _currency,
      );
    }
    return SolanaWalletService.jupiterSwapUri(widget.token.mintAddress);
  }

  Future<bool> _openExternalJupiter() {
    if (_side == SwapSide.sell) {
      return SolanaWalletService.openJupiterSell(
        widget.token.mintAddress,
        receiveCurrency: _currency,
      );
    }
    return SolanaWalletService.openJupiterSwap(widget.token.mintAddress);
  }

  Future<void> _executeMwaBuy(BuildContext sheetCtx) async {
    final token = widget.token;
    final payer = widget.appState.walletAddress!;
    final usd = _tradeUsd > 0 ? _tradeUsd : _suggestedUsd;

    setState(() {
      _executingSwap = true;
      _swapError = null;
    });

    try {
      final prepared = await widget.appState.api.prepareJupiterSwap(
        payer: payer,
        outputMint: token.mintAddress,
        payCurrency: _currency,
        amountUsd: usd,
      );
      final txBytes = base64Decode(prepared.txBase64);
      final sent = await SolanaWalletService.signAndSendTransaction(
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
          entryPriceUsd: token.priceUsd > 0 ? token.priceUsd : 0.0001,
          currentPriceUsd: token.priceUsd > 0 ? token.priceUsd : 0.0001,
          amountUsd: usd,
          timestamp: DateTime.now(),
          imageUrl: token.imageUrl,
          walletAddress: sent.address,
          soldSymbol: prepared.payCurrency,
          soldAmount: prepared.payAmount,
          isAutoSynced: true,
        ),
      );
      Future<void>.delayed(
        const Duration(seconds: 3),
        () => widget.appState.captureWalletSnapshot(),
      );
      if (sheetCtx.mounted) {
        final messenger = ScaffoldMessenger.maybeOf(sheetCtx);
        Navigator.pop(sheetCtx);
        final shortSig = sent.signature.length > 12
            ? '${sent.signature.substring(0, 6)}…${sent.signature.substring(sent.signature.length - 4)}'
            : sent.signature;
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Swapped ${_fmtUsdAmount(usd)} ($_currency) → ${token.symbol} · Tx $shortSig',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _executingSwap = false;
          _swapError = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  Future<void> _executeMwaSell(BuildContext sheetCtx) async {
    final token = widget.token;
    final payer = widget.appState.walletAddress!;

    setState(() {
      _executingSwap = true;
      _swapError = null;
    });

    try {
      final prepared = await widget.appState.api.prepareJupiterSellSwap(
        payer: payer,
        inputMint: token.mintAddress,
        receiveCurrency: _currency,
        sellPct: _sellPct,
      );
      final txBytes = base64Decode(prepared.txBase64);
      final sent = await SolanaWalletService.signAndSendTransaction(
        txBytes: txBytes,
        authToken: widget.appState.walletAuthToken,
      );
      await widget.appState.connectWallet(
        sent.address,
        authToken: sent.authToken,
        label: widget.appState.walletLabel,
      );

      // Lock in realized exit price when selling 100% of the position.
      if (_sellPct >= 100) {
        final exitPrice = token.priceUsd > 0
            ? token.priceUsd
            : (prepared.payAmount > 0 && prepared.amountUsd > 0
                ? prepared.amountUsd / prepared.payAmount
                : 0.0);
        if (exitPrice > 0) {
          await widget.appState.closeInvestment(
            id: widget.investment?.id,
            mintAddress: token.mintAddress,
            exitPriceUsd: exitPrice,
          );
        }
      }

      Future<void>.delayed(
        const Duration(seconds: 3),
        () => widget.appState.captureWalletSnapshot(),
      );

      if (sheetCtx.mounted) {
        final messenger = ScaffoldMessenger.maybeOf(sheetCtx);
        Navigator.pop(sheetCtx);
        final shortSig = sent.signature.length > 12
            ? '${sent.signature.substring(0, 6)}…${sent.signature.substring(sent.signature.length - 4)}'
            : sent.signature;
        final recvAmt = prepared.receiveAmount;
        final recvText = recvAmt != null && recvAmt > 0
            ? ' → ${recvAmt.toStringAsFixed(_currency == 'USDC' ? 2 : 4)} $_currency'
            : ' → $_currency';
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Sold ${_sellPct.round()}% ${token.symbol}$recvText · Tx $shortSig',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _executingSwap = false;
          _swapError = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final token = widget.token;
    final connected = widget.appState.isWalletConnected;
    final isSell = _side == SwapSide.sell;
    final missed = _evaluation.activeChecks.where((c) => !c.passed).toList();
    final posLabel =
        '${_fmtUsdAmount(_suggestedUsd)} (${_evaluation.maxRiskPct}% risk cap)';
    final exceedsGuardrail = _evaluation.maxPositionUsd > 0 &&
        _tradeUsd > _evaluation.maxPositionUsd + 0.009;

    final quickPresets = <double>[
      _suggestedUsd,
      for (final preset in const [10.0, 25.0, 50.0, 100.0])
        if ((preset - _suggestedUsd).abs() > 0.01) preset,
    ];

    final sellBal = _walletTokenBalance;
    final sellQty = sellBal != null ? sellBal * (_sellPct / 100.0) : null;
    final sellEstUsd =
        sellQty != null && token.priceUsd > 0 ? sellQty * token.priceUsd : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 26,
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
                    '${isSell ? 'Sell' : 'Buy'} · ${token.symbol}',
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

            // Buy / Sell segmented toggle
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _executingSwap ? null : () => _setSide(SwapSide.buy),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: !isSell ? p.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Buy ${token.symbol}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: !isSell ? p.onAccent : p.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: InkWell(
                      onTap:
                          _executingSwap ? null : () => _setSide(SwapSide.sell),
                      borderRadius: BorderRadius.circular(9),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSell ? p.positive : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Sell ${token.symbol}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: isSell ? p.onAccent : p.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (!isSell) ...[
              // Guardrails pre-flight summary (Buy only)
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
                              ? 'All ${_evaluation.activeCount} active guardrails passed'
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

              // Buy size card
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
                            controller: _amountController,
                            keyboardType: const TextInputType.numberWithOptions(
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
                                setState(() => _tradeUsd = parsed);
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
                              final selected = (_tradeUsd - amt).abs() < 0.01;
                              return ChoiceChip(
                                selected: selected,
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                label: Text(
                                  isSuggested
                                      ? 'Suggested (${_fmtUsdAmount(amt)})'
                                      : _fmtUsdAmount(amt),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        selected ? p.onAccent : p.textPrimary,
                                  ),
                                ),
                                selectedColor: p.accent,
                                backgroundColor: p.surface,
                                side: BorderSide(
                                  color: selected ? p.accent : p.border,
                                ),
                                onSelected: (_) {
                                  setState(() {
                                    _tradeUsd = amt;
                                    _amountController.text = amt
                                        .toStringAsFixed(amt < 10 ? 2 : 0);
                                  });
                                },
                              );
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildCurrencyRow(p, label: 'Pay with'),
                    if (exceedsGuardrail) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Above your ${_evaluation.maxRiskPct}% guardrail cap (${_fmtUsdAmount(_suggestedUsd)}) — DYOR.',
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
            ] else ...[
              // Sell Amount & Balance Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Wallet Balance',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        if (!connected)
                          Text(
                            'Connect wallet to view',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.textMuted,
                            ),
                          )
                        else if (_loadingBalance)
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                sellBal != null && sellBal > 0
                                    ? '${_fmtTokenQty(sellBal)} ${token.symbol}'
                                    : '0 ${token.symbol}',
                                style: SystemMessageCard.monoStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: sellBal != null && sellBal > 0
                                      ? p.textPrimary
                                      : p.textMuted,
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                onTap: _loadWalletTokenBalance,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.refresh_rounded,
                                    size: 15,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final pct in const [25.0, 50.0, 75.0, 100.0]) ...[
                          if (pct != 25.0) const SizedBox(width: 6),
                          Expanded(
                            child: InkWell(
                              onTap: () => setState(() {
                                _sellPct = pct;
                                _swapError = null;
                              }),
                              borderRadius: BorderRadius.circular(9),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _sellPct == pct
                                      ? p.positive
                                      : p.surface,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: _sellPct == pct
                                        ? p.positive
                                        : p.border,
                                  ),
                                ),
                                child: Text(
                                  pct == 100.0 ? '100%' : '${pct.round()}%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: _sellPct == pct
                                        ? p.onAccent
                                        : p.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (sellQty != null && sellQty > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Selling ${_fmtTokenQty(sellQty)} ${token.symbol}${sellEstUsd != null ? ' (≈ ${_fmtUsdAmount(sellEstUsd)})' : ''}',
                        style: SystemMessageCard.monoStyle(
                          fontSize: 11.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _buildCurrencyRow(p, label: 'Receive'),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Connected Seeker Wallet status / quick connect
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                      onPressed: _connectingWallet
                          ? null
                          : () async {
                              setState(() {
                                _connectingWallet = true;
                                _walletError = null;
                              });
                              try {
                                final res =
                                    await SolanaWalletService.connectViaMwa();
                                await widget.appState.connectWallet(
                                  res.address,
                                  authToken: res.authToken,
                                  label: res.accountLabel,
                                );
                                if (mounted) {
                                  setState(() => _connectingWallet = false);
                                  if (_side == SwapSide.sell) {
                                    _loadWalletTokenBalance();
                                  }
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() {
                                    _connectingWallet = false;
                                    _walletError = e
                                        .toString()
                                        .replaceFirst('Bad state: ', '');
                                  });
                                }
                              }
                            },
                      child: Text(
                        _connectingWallet ? 'Connecting…' : 'Connect MWA',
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

            if (_walletError != null) ...[
              const SizedBox(height: 6),
              Text(
                _walletError!,
                style: TextStyle(fontSize: 11, color: p.negative),
              ),
            ],
            if (_swapError != null) ...[
              const SizedBox(height: 6),
              Text(
                _swapError!,
                style: TextStyle(fontSize: 11.5, color: p.negative),
              ),
            ],

            if (!connected && !isSell) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () => setState(() => _logTrade = !_logTrade),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _logTrade,
                          activeColor: p.accent,
                          onChanged: (v) =>
                              setState(() => _logTrade = v ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Log ${_fmtUsdAmount(_tradeUsd)} entry in My Last 5 Investments',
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
                onPressed: _executingSwap
                    ? null
                    : () => isSell
                        ? _executeMwaSell(context)
                        : _executeMwaBuy(context),
                style: FilledButton.styleFrom(
                  backgroundColor: isSell ? p.positive : null,
                  foregroundColor: isSell ? p.onAccent : null,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _executingSwap
                    ? SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.onAccent,
                        ),
                      )
                    : Icon(
                        isSell ? Icons.sell_rounded : Icons.bolt_rounded,
                        size: 19,
                      ),
                label: Text(
                  _executingSwap
                      ? 'Preparing & Signing Swap…'
                      : (isSell
                          ? 'Sell ${_sellPct.round()}% ${token.symbol} → $_currency via MWA'
                          : 'Swap ${_fmtUsdAmount(_tradeUsd)} ($_currency) via Seeker MWA'),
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
                        await widget.appState.captureWalletSnapshot().timeout(
                              const Duration(seconds: 4),
                              onTimeout: () => false,
                            );
                        widget.appState.markPendingSwapReturn();
                        final uri = _externalJupiterUri();
                        final opened = await _openExternalJupiter();
                        if (context.mounted) {
                          Navigator.pop(context);
                          if (!opened) {
                            await Clipboard.setData(
                              ClipboardData(text: uri.toString()),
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
                        if (!isSell && _logTrade && token.priceUsd > 0) {
                          await widget.appState.addInvestment(
                            InvestmentEntry(
                              id: '${DateTime.now().millisecondsSinceEpoch}_${token.symbol}',
                              symbol: token.symbol,
                              name: token.name,
                              mintAddress: token.mintAddress,
                              entryPriceUsd: token.priceUsd,
                              currentPriceUsd: token.priceUsd,
                              amountUsd:
                                  _tradeUsd > 0 ? _tradeUsd : _suggestedUsd,
                              timestamp: DateTime.now(),
                              imageUrl: token.imageUrl,
                              walletAddress: widget.appState.walletAddress,
                            ),
                          );
                        }
                        final uri = _externalJupiterUri();
                        final opened = await _openExternalJupiter();
                        if (context.mounted) {
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          Navigator.pop(context);
                          if (!opened) {
                            await Clipboard.setData(
                              ClipboardData(text: uri.toString()),
                            );
                            messenger?.showSnackBar(
                              SnackBar(
                                content: Text('Copied Jupiter swap link: $uri'),
                              ),
                            );
                          }
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: isSell ? p.positive : null,
                        foregroundColor: isSell ? p.onAccent : null,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(
                        isSell
                            ? 'Sell ${token.symbol} on Jupiter'
                            : 'Swap ${token.symbol} on Jupiter',
                      ),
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
  }

  Widget _buildCurrencyRow(AppPalette p, {required String label}) {
    final token = widget.token;
    return Row(
      children: [
        Text(
          label,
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
                      token.mintAddress == SolanaWalletService.solMint) ||
                  (sym == 'USDC' &&
                      token.mintAddress == SolanaWalletService.usdcMint);
              final selected = _currency == sym;
              return ChoiceChip(
                selected: selected,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  sym,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: disabled
                        ? p.textMuted
                        : (selected ? p.onAccent : p.textPrimary),
                  ),
                ),
                selectedColor: p.accent,
                backgroundColor: p.surface,
                side: BorderSide(color: selected ? p.accent : p.border),
                onSelected: disabled
                    ? null
                    : (_) => setState(() {
                          _currency = sym;
                          _swapError = null;
                        }),
              );
            },
          ),
        ],
      ],
    );
  }
}
