import 'package:flutter/material.dart';

import '../screens/guardrails_screen.dart';
import '../screens/help_screen.dart';
import '../screens/investments_screen.dart';
import '../screens/messages_screen.dart';
import '../screens/pro_pass_screen.dart';
import '../services/solana_wallet_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/solana_address.dart';
import 'coinfive_logo.dart';
import 'coingecko_attribution.dart';
import 'system_message_card.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.appState,
    required this.onOpenLensSelector,
    required this.onOpenQuickCheck,
    required this.onOpenSplash,
  });

  final AppState appState;
  final VoidCallback onOpenLensSelector;
  final VoidCallback onOpenQuickCheck;
  final VoidCallback onOpenSplash;

  void _openHelp(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const HelpScreen()));
  }

  void _openGuardrails(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GuardrailsScreen(appState: appState),
      ),
    );
  }

  void _openMessages(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessagesScreen(appState: appState),
      ),
    );
  }

  void _openInvestments(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvestmentsScreen(appState: appState),
      ),
    );
  }

  void _openProPass(BuildContext context) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProPassScreen(appState: appState),
      ),
    );
  }

  void _openWalletSheet(BuildContext context) {
    Navigator.pop(context);
    final p = context.palette;
    final controller = TextEditingController(
      text: appState.walletAddress ?? '',
    );
    String? errorText;
    bool connecting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final connected = appState.isWalletConnected;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      color: p.accent,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      connected ? 'Solana Wallet Connected' : 'Connect Wallet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Used for signing Swap hand-offs and Pro Pass payments via Seeker Connect. CoinFive never holds your keys.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                if (connected) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              appState.walletAddress!,
                              style: SystemMessageCard.monoStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final token = appState.walletAuthToken;
                      await appState.disconnectWallet();
                      await SolanaWalletService.deauthorizeViaMwa(token);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.negative,
                      side: BorderSide(
                        color: p.negative.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.link_off_rounded, size: 18),
                    label: const Text('Disconnect Wallet'),
                  ),
                ] else ...[
                  FilledButton.icon(
                    onPressed: connecting
                        ? null
                        : () async {
                            setSheetState(() {
                              connecting = true;
                              errorText = null;
                            });
                            try {
                              final res =
                                  await SolanaWalletService.connectViaMwa();
                              await appState.connectWallet(
                                res.address,
                                authToken: res.authToken,
                                label: res.accountLabel,
                              );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Connected ${res.accountLabel ?? appState.shortWalletAddress ?? 'Seeker wallet'} via MWA',
                                    ),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(() {
                                  connecting = false;
                                  errorText = e.toString().replaceFirst(
                                    'Bad state: ',
                                    '',
                                  );
                                });
                              }
                            }
                          },
                    icon: connecting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.onAccent,
                            ),
                          )
                        : const Icon(Icons.bolt_rounded, size: 19),
                    label: Text(
                      connecting
                          ? 'Waiting for Seeker Wallet…'
                          : 'Connect via Seeker MWA',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    style: TextStyle(fontSize: 13, color: p.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Or paste Solana public address',
                      hintText: 'Base58 public key…',
                      errorText: errorText,
                      filled: true,
                      fillColor: p.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      suffixIcon: IconButton(
                        tooltip: 'Save address',
                        icon: Icon(Icons.check_rounded, color: p.accent),
                        onPressed: () async {
                          final raw = controller.text.trim();
                          final extracted = SolanaAddressParser.extract(raw);
                          if (extracted == null) {
                            setSheetState(
                              () => errorText = 'Enter a valid Solana address',
                            );
                            return;
                          }
                          await appState.connectWallet(extracted);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDark = appState.isDarkMode;

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
              child: Row(
                children: [
                  const CoinFiveLogo(size: 36, animate: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CoinFive',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          'Five tokens. Zero noise.',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _DrawerItem(
                    icon: appState.isWalletConnected
                        ? Icons.account_balance_wallet_rounded
                        : Icons.account_balance_wallet_outlined,
                    title: appState.isWalletConnected
                        ? 'Wallet · ${appState.shortWalletAddress}'
                        : 'Connect Wallet',
                    subtitle: appState.isWalletConnected
                        ? 'Connected · Tap to manage'
                        : 'Seeker MWA · Swaps & Pro Pass',
                    accentColor: appState.isWalletConnected ? p.accent : null,
                    onTap: () => _openWalletSheet(context),
                  ),
                  _DrawerItem(
                    icon: Icons.tune_rounded,
                    title: 'My 5 Lenses',
                    subtitle: '${appState.selectedLensIds.length}/5 selected',
                    onTap: () {
                      Navigator.pop(context);
                      onOpenLensSelector();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.shield_outlined,
                    title: 'My 5 Guardrails',
                    subtitle:
                        '${appState.guardrails.enabledCount}/5 active · ${appState.guardrails.maxRiskPct}% risk cap',
                    accentColor: p.accent,
                    onTap: () => _openGuardrails(context),
                  ),
                  _DrawerItem(
                    icon: Icons.show_chart_rounded,
                    title: 'My Last 5 Investments',
                    subtitle: appState.investments.isEmpty
                        ? 'Track app trades & live P&L'
                        : '${appState.lastFiveInvestments.length} logged · ${appState.totalPnlUsd >= 0 ? '+' : '-'}\$${appState.totalPnlUsd.abs().toStringAsFixed(2)} P&L',
                    accentColor: appState.investments.isEmpty
                        ? null
                        : (appState.totalPnlUsd >= 0 ? p.positive : p.negative),
                    onTap: () => _openInvestments(context),
                  ),
                  _DrawerItem(
                    icon: Icons.notifications_none_rounded,
                    title: 'Notes & Alerts',
                    subtitle: appState.unreadMessageCount > 0
                        ? '${appState.unreadMessageCount} unread · Notepad & System Wire'
                        : 'Notepad & System Wire',
                    accentColor: appState.unreadMessageCount > 0
                        ? p.warning
                        : null,
                    onTap: () => _openMessages(context),
                  ),
                  _DrawerItem(
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'Scan & Quick Check',
                    subtitle: 'QR code · Paste mint address',
                    onTap: () {
                      Navigator.pop(context);
                      onOpenQuickCheck();
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.layers_outlined,
                    title: 'API Overlays (BYOK)',
                    subtitle: 'RugCheck (Live) · Grok Sentiment (Coming Soon)',
                    onTap: () {
                      Navigator.pop(context);
                      _showPlaceholderDialog(
                        context,
                        title: 'API Overlays (BYOK)',
                        body:
                            'Extra Quick Check overlays:\n\n'
                            '• RugCheck — Live & Free (mint/freeze & risk summary shown automatically in Quick Check)\n'
                            '• Grok / xAI — Coming Soon (BYOK live X sentiment pulse; keys stay on-device)\n\n'
                            'Your keys never leave your Seeker.',
                      );
                    },
                  ),
                  _DrawerItem(
                    icon: Icons.workspace_premium_outlined,
                    title: appState.hasActiveProPass
                        ? 'Pro Pass · Active'
                        : 'Pro Pass',
                    subtitle: appState.hasActiveProPass
                        ? 'Active · Tap for receipt & details'
                        : 'SKR / SOL · Live Seeker MWA checkout',
                    accentColor: appState.hasActiveProPass
                        ? p.positive
                        : p.violet,
                    onTap: () => _openProPass(context),
                  ),
                  const Divider(height: 20),
                  ListTile(
                    leading: Icon(
                      isDark
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      color: p.textPrimary,
                    ),
                    title: Text(
                      isDark ? 'Dark Theme' : 'Light Theme',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: p.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Tap to switch appearance',
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                    trailing: Switch(
                      value: isDark,
                      activeThumbColor: p.accent,
                      onChanged: (_) => appState.toggleThemeMode(),
                    ),
                    onTap: () => appState.toggleThemeMode(),
                  ),
                  _DrawerItem(
                    icon: Icons.help_outline_rounded,
                    title: 'Help, Legal & Support',
                    subtitle: 'The 5 dimensions, NFA & Support',
                    onTap: () => _openHelp(context),
                  ),
                  _DrawerItem(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Show Welcome Splash',
                    subtitle: appState.splashDismissed
                        ? 'Bypassed on launch (tap to view)'
                        : 'Shown on launch',
                    onTap: () {
                      Navigator.pop(context);
                      onOpenSplash();
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CoinGeckoAttribution(compact: true),
                  const SizedBox(height: 4),
                  Text(
                    'Informational only — Not financial advice (NFA). Always do your own research (DYOR).',
                    style: TextStyle(
                      fontSize: 11,
                      color: p.textMuted,
                      height: 1.35,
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

  void _showPlaceholderDialog(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    final p = context.palette;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text(title),
        content: Text(
          body,
          style: TextStyle(color: p.textSecondary, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accentColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListTile(
      leading: Icon(icon, color: accentColor ?? p.textPrimary),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: p.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: p.textSecondary),
      ),
      onTap: onTap,
    );
  }
}
