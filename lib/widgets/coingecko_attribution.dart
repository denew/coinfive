import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/solana_wallet_service.dart';
import '../theme/app_theme.dart';

/// Reusable CoinGecko attribution badge aligned with CoinGecko's Attribution
/// Guide ("Data powered by [logo] coingecko", linking to coingecko.com/en/api).
class CoinGeckoAttribution extends StatelessWidget {
  const CoinGeckoAttribution({
    super.key,
    this.compact = true,
    this.showUrl = false,
  });

  static const String apiUrl = 'https://www.coingecko.com/en/api';
  static const Color brandGreen = Color(0xFF8DC63F);

  final bool compact;
  final bool showUrl;

  Future<void> _onTap(BuildContext context) async {
    final opened = await SolanaWalletService.openExternalUrl(apiUrl);
    if (!opened && context.mounted) {
      await Clipboard.setData(const ClipboardData(text: apiUrl));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copied CoinGecko API link: $apiUrl'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fontSize = compact ? 11.0 : 12.5;
    final markSize = compact ? 14.0 : 17.0;

    return Tooltip(
      message: apiUrl,
      child: InkWell(
        onTap: () => _onTap(context),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 2,
                children: [
                  Text(
                    'Data powered by',
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w500,
                      color: p.textMuted,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CoinGeckoMark(size: markSize),
                      const SizedBox(width: 4),
                      Text(
                        'coingecko',
                        style: TextStyle(
                          fontSize: fontSize,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: compact ? 10.5 : 12.0,
                        color: p.textMuted,
                      ),
                    ],
                  ),
                ],
              ),
              if (showUrl) ...[
                const SizedBox(height: 2),
                Text(
                  apiUrl,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: p.accent,
                    decoration: TextDecoration.underline,
                    decorationColor: p.accent.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Official CoinGecko Brand Kit symbol (`assets/CG-Symbol.svg`).
class _CoinGeckoMark extends StatelessWidget {
  const _CoinGeckoMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/CG-Symbol.svg',
      width: size,
      height: size,
      semanticsLabel: 'CoinGecko logo',
    );
  }
}
