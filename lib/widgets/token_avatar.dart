import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Circular token logo that loads CoinGecko's image URL when present,
/// and falls back cleanly to a styled symbol monogram.
class TokenAvatar extends StatelessWidget {
  const TokenAvatar({
    super.key,
    required this.symbol,
    this.imageUrl,
    this.size = 34,
  });

  final String symbol;
  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = imageUrl;

    Widget fallback() {
      final clean = symbol.trim().toUpperCase();
      final letters = clean.length >= 2 ? clean.substring(0, 2) : clean;
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.surfaceHigh,
          shape: BoxShape.circle,
          border: Border.all(color: p.border),
        ),
        child: Text(
          letters.isEmpty ? '?' : letters,
          style: TextStyle(
            fontSize: size * 0.34,
            fontWeight: FontWeight.w800,
            color: p.accent,
            letterSpacing: -0.3,
          ),
        ),
      );
    }

    if (url == null || url.isEmpty) {
      return fallback();
    }

    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: p.surfaceHigh,
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return fallback();
          },
        ),
      ),
    );
  }
}
