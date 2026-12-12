import 'dart:convert';

import 'package:http/http.dart' as http;

class RugCheckRisk {
  const RugCheckRisk({
    required this.name,
    required this.level,
    this.value,
    this.description,
  });

  final String name;
  final String level;
  final String? value;
  final String? description;
}

class RugCheckSummary {
  const RugCheckSummary({
    required this.mint,
    required this.score,
    required this.rugged,
    required this.risks,
    this.scoreNormalised,
  });

  final String mint;
  final int score;
  final int? scoreNormalised;
  final bool rugged;
  final List<RugCheckRisk> risks;

  /// Human-friendly status bucket based on RugCheck's normalised/raw score.
  String get verdict {
    if (rugged) return 'RUGGED';
    if (risks.any((r) => r.level.toLowerCase() == 'danger')) return 'DANGER';
    if (risks.any((r) => r.level.toLowerCase() == 'warn')) return 'CAUTION';
    if (scoreNormalised != null) {
      if (scoreNormalised! <= 20) return 'GOOD';
      if (scoreNormalised! <= 50) return 'CAUTION';
      return 'HIGH RISK';
    }
    if (score <= 500) return 'GOOD';
    if (score <= 2000) return 'CAUTION';
    return 'HIGH RISK';
  }
}

/// Free, no-API-key Solana token safety lookup via RugCheck's public summary API.
class RugCheckService {
  RugCheckService._();

  static final Map<String, RugCheckSummary> _memoryCache = {};

  static Future<RugCheckSummary?> fetchSummary(String mintAddress) async {
    final mint = mintAddress.trim();
    if (mint.length < 32) return null;

    final cached = _memoryCache[mint];
    if (cached != null) return cached;

    try {
      final uri = Uri.https(
        'api.rugcheck.xyz',
        '/v1/tokens/$mint/report/summary',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawRisks = (decoded['risks'] as List<dynamic>? ?? const []);
      final risks = rawRisks.whereType<Map<String, dynamic>>().map((r) {
        return RugCheckRisk(
          name: (r['name'] ?? 'Risk').toString(),
          level: (r['level'] ?? 'info').toString(),
          value: r['value']?.toString(),
          description: r['description']?.toString(),
        );
      }).toList();

      final summary = RugCheckSummary(
        mint: mint,
        score: (decoded['score'] as num?)?.toInt() ?? 0,
        scoreNormalised: (decoded['score_normalised'] as num?)?.toInt(),
        rugged: decoded['rugged'] == true,
        risks: risks,
      );
      _memoryCache[mint] = summary;
      return summary;
    } catch (_) {
      return null;
    }
  }
}
