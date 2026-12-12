import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/token_item.dart';
import '../theme/app_theme.dart';
import '../widgets/coingecko_attribution.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({
    super.key,
    this.initialDimension,
    this.expandLegal = false,
  });

  /// Optionally pre-expand a specific dimension when deep-linked from the Radar.
  final RadarDimension? initialDimension;
  final bool expandLegal;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Help, Legal & Support',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            // Intro card
            Container(
              padding: const EdgeInsets.all(16),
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
                      Icon(Icons.pentagon_outlined, color: p.accent, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'The 5-Dimension Pentagon',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Each token is distilled into five normalized dimensions (0–100) so you can read its shape in a single glance. Tap any dimension on the radar chart to inspect why it scored there and morph the pentagon across the last 5 time periods.',
                    style: TextStyle(
                      fontSize: 13,
                      color: p.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),
            Text(
              'THE 5 DIMENSIONS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 8),

            for (final dim in RadarDimension.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: p.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: initialDimension == dim ? p.accent : p.border,
                      width: initialDimension == dim ? 1.5 : 1,
                    ),
                  ),
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: initialDimension == dim,
                      tilePadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: (initialDimension == dim ? p.accent : p.violet)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          _iconFor(dim),
                          size: 18,
                          color: initialDimension == dim ? p.accent : p.violet,
                        ),
                      ),
                      title: Text(
                        dim.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: p.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        dim.shortBasis,
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                      children: [
                        Text(
                          dim.helpText,
                          style: TextStyle(
                            fontSize: 13,
                            color: p.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            const SizedBox(height: 14),
            Text(
              'LEGAL & RISK DISCLAIMER',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 8),

            Material(
              color: p.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: expandLegal ? p.warning : p.border,
                  width: expandLegal ? 1.5 : 1,
                ),
              ),
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: true,
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  leading: Icon(
                    Icons.gavel_rounded,
                    color: p.warning,
                    size: 20,
                  ),
                  title: Text(
                    'Not Financial Advice (NFA) · DYOR',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: p.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Important disclosures & data attribution',
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                  children: [
                    Text(
                      'Information displayed in this application is provided strictly for educational and informational purposes and does not constitute financial, investment, legal, or tax advice. Digital assets and on-chain liquidity pools are highly volatile and carry substantial risk of loss.\n\n'
                      'Always do your own research (DYOR) and verify token contract addresses independently before executing any transaction.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: CoinGeckoAttribution(
                        compact: false,
                        showUrl: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            Text(
              'SUPPORT',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.mail_outline_rounded,
                      size: 18,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Questions, feedback, or need help?',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _launchSupportEmail(context),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'support@mailmutt.com',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.accent,
                                    decoration: TextDecoration.underline,
                                    decorationColor: p.accent,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 14,
                                  color: p.accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            const _MailmuttFooter(),
          ],
        ),
      ),
    );
  }

  Future<void> _launchSupportEmail(BuildContext context) async {
    const email = 'support@mailmutt.com';
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: const {'subject': 'CoinFive Support'},
    );
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      await Clipboard.setData(const ClipboardData(text: email));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copied support@mailmutt.com to clipboard'),
          ),
        );
      }
    }
  }

  IconData _iconFor(RadarDimension dim) {
    switch (dim) {
      case RadarDimension.liquidity:
        return Icons.water_drop_outlined;
      case RadarDimension.momentum:
        return Icons.trending_up_rounded;
      case RadarDimension.volume:
        return Icons.bar_chart_rounded;
      case RadarDimension.maturity:
        return Icons.schedule_rounded;
      case RadarDimension.safety:
        return Icons.shield_outlined;
    }
  }
}

class _MailmuttFooter extends StatefulWidget {
  const _MailmuttFooter();

  @override
  State<_MailmuttFooter> createState() => _MailmuttFooterState();
}

class _MailmuttFooterState extends State<_MailmuttFooter> {
  String _versionLabel = '1.0.0(1)';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final formatted = info.buildNumber.isNotEmpty
          ? '${info.version}(${info.buildNumber})'
          : info.version;
      if (formatted.isNotEmpty) {
        setState(() => _versionLabel = formatted);
      }
    } catch (_) {
      // Fallback to default version label in headless tests.
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Divider(color: p.border, height: 1),
        const SizedBox(height: 20),
        SvgPicture.asset(
          'assets/mailmutt.svg',
          height: 80,
          semanticsLabel: 'Mailmutt logo',
        ),
        const SizedBox(height: 10),
        Text(
          '© 2026 mailmutt.com · v$_versionLabel',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: p.textMuted,
          ),
        ),
      ],
    );
  }
}
