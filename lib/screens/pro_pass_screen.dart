import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/solana_wallet_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/coingecko_attribution.dart';
import '../widgets/system_message_card.dart';

/// Real Solana Mobile Wallet Adapter (Seeker Seed Vault / MWA) Pro Pass
/// checkout supporting live CoinGecko-priced **SKR** and **SOL** payments.
///
/// All app functionality remains unlocked during Hackathon evaluation so judges
/// can test the MWA connect + sign prompt without needing to complete payment.
class ProPassScreen extends StatefulWidget {
  const ProPassScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ProPassScreen> createState() => _ProPassScreenState();
}

class _ProPassScreenState extends State<ProPassScreen> {
  String _plan = '30d';
  String _currency = 'SKR'; // 'SKR' or 'SOL'
  ProPassQuote? _quote;
  bool _loadingQuote = true;
  bool _busy = false;
  String? _statusError;
  String? _txSignature;

  @override
  void initState() {
    super.initState();
    _txSignature = widget.appState.proPassTxSignature;
    _loadQuote();
  }

  Future<void> _loadQuote() async {
    setState(() {
      _loadingQuote = true;
      _statusError = null;
    });
    final q = await widget.appState.api.fetchProPassQuote(plan: _plan);
    if (!mounted) return;
    setState(() {
      _quote = q;
      _loadingQuote = false;
    });
  }

  Future<void> _connectWallet() async {
    setState(() {
      _busy = true;
      _statusError = null;
    });
    try {
      final res = await SolanaWalletService.connectViaMwa();
      await widget.appState.connectWallet(
        res.address,
        authToken: res.authToken,
        label: res.accountLabel,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusError = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _payWithMwa() async {
    setState(() {
      _busy = true;
      _statusError = null;
    });

    try {
      // 1. Ensure a wallet is connected via MWA
      var payer = widget.appState.walletAddress;
      if (payer == null || payer.isEmpty) {
        final auth = await SolanaWalletService.connectViaMwa();
        await widget.appState.connectWallet(
          auth.address,
          authToken: auth.authToken,
          label: auth.accountLabel,
        );
        payer = auth.address;
      }

      // 2. Build unsigned Solana mainnet SOL or SKR transaction on Firebase Functions
      final prepared = await widget.appState.api.prepareProPassTx(
        payer: payer,
        currency: _currency,
        plan: _plan,
      );

      final txBytes = base64Decode(prepared.txBase64);

      // 3. Sign & broadcast via Seeker Seed Vault / MWA
      final sent = await SolanaWalletService.signAndSendTransaction(
        txBytes: txBytes,
        authToken: widget.appState.walletAuthToken,
      );

      await widget.appState.connectWallet(
        sent.address,
        authToken: sent.authToken,
        label: widget.appState.walletLabel,
      );

      final duration = _plan == '7d'
          ? const Duration(days: 7)
          : const Duration(days: 30);
      await widget.appState.activateProPass(
        duration: duration,
        txSignature: sent.signature,
      );

      if (mounted) {
        setState(() => _txSignature = sent.signature);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pro Pass activated via $_currency! Tx: ${sent.signature.substring(0, 10)}…',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusError = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final p = context.palette;
        final appState = widget.appState;
        final q = _quote;
        final nativeAmountLabel = q == null
            ? '…'
            : (_currency == 'SKR'
                  ? '${q.skrAmount.toStringAsFixed(2)} SKR'
                  : '${q.solAmount.toStringAsFixed(5)} SOL');

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CoinFive Pro Pass',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                Text(
                  'Live SKR / SOL pricing · Seeker MWA checkout',
                  style: TextStyle(fontSize: 11, color: p.textSecondary),
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                // Active pass banner if already purchased
                if (appState.hasActiveProPass) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.positive.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: p.positive.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              color: p.positive,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Pro Pass Active',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: p.positive,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Active until ${appState.proPassExpiresAt!.day}/${appState.proPassExpiresAt!.month}/${appState.proPassExpiresAt!.year}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: p.textPrimary,
                          ),
                        ),
                        if (_txSignature != null &&
                            _txSignature!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => SolanaWalletService.openExternalUrl(
                              'https://solscan.io/tx/$_txSignature',
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _txSignature!,
                                      style: SystemMessageCard.monoStyle(
                                        fontSize: 11,
                                        color: p.accent,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 14,
                                  color: p.accent,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Value prop card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.workspace_premium_outlined,
                            color: p.violet,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Supports Live CoinGecko Analyst Feeds',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your Pro Pass directly funds CoinGecko Pro Onchain API bandwidth, cached OHLCV charts, and push alerts.\n\n'
                        'Note: All lenses and tools remain unlocked during open evaluation so you can inspect the full app freely.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Plan selector: 30-Day ($3.99) vs 7-Day ($1.49)
                Text(
                  'SELECT PASS DURATION',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PlanCard(
                        title: '30-Day Pass',
                        priceUsd: '\$3.99',
                        subtitle: 'Best value',
                        selected: _plan == '30d',
                        onTap: () {
                          if (_plan == '30d') return;
                          setState(() => _plan = '30d');
                          _loadQuote();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _PlanCard(
                        title: '7-Day Pass',
                        priceUsd: '\$1.49',
                        subtitle: 'Short sprint',
                        selected: _plan == '7d',
                        onTap: () {
                          if (_plan == '7d') return;
                          setState(() => _plan = '7d');
                          _loadQuote();
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Currency dropdown: SKR or SOL with live CoinGecko conversion
                Text(
                  'PAY WITH',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _currency,
                            isExpanded: true,
                            dropdownColor: p.surface,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'SKR',
                                child: Text('SKR (Solana Seeker Token)'),
                              ),
                              DropdownMenuItem(
                                value: 'SOL',
                                child: Text('SOL (Native Solana)'),
                              ),
                            ],
                            onChanged: _busy
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _currency = val);
                                    }
                                  },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Live quote box
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Estimated Total',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.textSecondary,
                            ),
                          ),
                          if (q != null)
                            Text(
                              _currency == 'SKR'
                                  ? '1 SKR ≈ \$${q.skrPriceUsd.toStringAsFixed(4)}'
                                  : '1 SOL ≈ \$${q.solPriceUsd.toStringAsFixed(2)}',
                              style: SystemMessageCard.monoStyle(
                                fontSize: 10.5,
                                color: p.textMuted,
                              ),
                            ),
                        ],
                      ),
                      if (_loadingQuote)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.accent,
                          ),
                        )
                      else
                        Text(
                          nativeAmountLabel,
                          style: SystemMessageCard.monoStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: p.accent,
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Wallet status row
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                        color: appState.isWalletConnected
                            ? p.accent
                            : p.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          appState.isWalletConnected
                              ? 'Connected: ${appState.shortWalletAddress}'
                              : 'No Seeker wallet connected',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: appState.isWalletConnected
                                ? p.textPrimary
                                : p.textSecondary,
                          ),
                        ),
                      ),
                      if (!appState.isWalletConnected)
                        TextButton(
                          onPressed: _busy ? null : _connectWallet,
                          child: Text(
                            'Connect',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: p.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                if (_statusError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: p.negative.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: p.negative.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _statusError!,
                      style: TextStyle(fontSize: 12, color: p.negative),
                    ),
                  ),
                ],

                const SizedBox(height: 18),

                FilledButton.icon(
                  onPressed: (_busy || _loadingQuote) ? null : _payWithMwa,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _busy
                      ? SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.onAccent,
                          ),
                        )
                      : const Icon(Icons.bolt_rounded, size: 20),
                  label: Text(
                    _busy
                        ? 'Opening Seeker Wallet…'
                        : 'Sign & Pay $nativeAmountLabel via MWA',
                  ),
                ),

                const SizedBox(height: 12),
                const Center(child: CoinGeckoAttribution(compact: true)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.priceUsd,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String priceUsd;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? p.accent.withValues(alpha: 0.16) : p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? p.accent : p.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              priceUsd,
              style: SystemMessageCard.monoStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: selected ? p.accent : p.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 11, color: p.textMuted)),
          ],
        ),
      ),
    );
  }
}
