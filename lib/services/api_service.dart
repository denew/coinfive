import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/app_message.dart';
import '../models/token_item.dart';

class FeedResult {
  const FeedResult({
    required this.items,
    required this.isLive,
    required this.fetchedAt,
    this.note,
  });

  final List<TokenItem> items;
  final bool isLive;
  final DateTime fetchedAt;
  final String? note;
}

class PricePoint {
  const PricePoint({required this.timestamp, required this.priceUsd});

  final DateTime timestamp;
  final double priceUsd;
}

class PriceSeriesResult {
  const PriceSeriesResult({
    required this.points,
    required this.isLive,
  });

  final List<PricePoint> points;
  final bool isLive;

  double get high => points.isEmpty
      ? 0
      : points.map((p) => p.priceUsd).reduce((a, b) => a > b ? a : b);

  double get low => points.isEmpty
      ? 0
      : points.map((p) => p.priceUsd).reduce((a, b) => a < b ? a : b);

  double get changePct {
    if (points.length < 2 || points.first.priceUsd <= 0) return 0;
    return ((points.last.priceUsd - points.first.priceUsd) /
            points.first.priceUsd) *
        100;
  }
}

class ProPassQuote {
  const ProPassQuote({
    required this.plan,
    required this.usdPrice,
    required this.solPriceUsd,
    required this.skrPriceUsd,
    required this.solAmount,
    required this.skrAmount,
    required this.treasuryConfigured,
  });

  final String plan;
  final double usdPrice;
  final double solPriceUsd;
  final double skrPriceUsd;
  final double solAmount;
  final double skrAmount;
  final bool treasuryConfigured;
}

class PreparedProPassTx {
  const PreparedProPassTx({
    required this.txBase64,
    required this.currency,
    required this.plan,
    required this.usdPrice,
    required this.amountNative,
    required this.recipient,
    required this.isSelfTest,
  });

  final String txBase64;
  final String currency;
  final String plan;
  final double usdPrice;
  final double amountNative;
  final String recipient;
  final bool isSelfTest;
}

class PreparedSwapTx {
  const PreparedSwapTx({
    required this.txBase64,
    required this.payCurrency,
    required this.payAmount,
    required this.amountUsd,
    required this.priceImpactPct,
    this.side = 'buy',
    this.receiveCurrency,
    this.receiveAmount,
  });

  final String txBase64;
  final String payCurrency;
  final double payAmount;
  final double amountUsd;
  final double priceImpactPct;
  final String side;
  final String? receiveCurrency;
  final double? receiveAmount;
}

class ApiService {
  ApiService({required this.baseUrl});

  /// Default points to Android emulator localhost for Firebase Functions emulator.
  /// Can be overridden in settings for Seeker USB/LAN testing or deployed Cloud Functions.
  final String baseUrl;

  Future<FeedResult> fetchTopFive(String? backendCategory) async {
    if (backendCategory == null) {
      return FeedResult(
        items: const [],
        isLive: true,
        fetchedAt: DateTime.now(),
      );
    }

    try {
      final uri = Uri.parse(
        '$baseUrl/getTopFive?category=${Uri.encodeQueryComponent(backendCategory)}',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final rawList = (decoded['data'] as List<dynamic>? ?? []);
        final includedList = (decoded['included'] as List<dynamic>? ?? []);
        final tokenImages = _extractTokenImages(includedList);
        final items = rawList
            .take(5)
            .map(
              (e) => _parsePoolToToken(
                e as Map<String, dynamic>,
                tokenImages: tokenImages,
              ),
            )
            .toList();

        if (items.isNotEmpty) {
          return FeedResult(
            items: items,
            isLive: true,
            fetchedAt: DateTime.tryParse(
                  decoded['fetchedAt']?.toString() ?? '',
                ) ??
                DateTime.now(),
          );
        }
      }
    } catch (_) {
      // Gracefully fall back to sample data when local emulator isn't reachable.
    }

    return FeedResult(
      items: sampleTokensFor(backendCategory),
      isLive: false,
      fetchedAt: DateTime.now(),
      note: 'Preview data (connect Firebase Functions for live CoinGecko feeds)',
    );
  }

  Future<TokenItem> quickCheck(
    String mintAddress, {
    String? network,
  }) async {
    try {
      final netParam = (network != null && network.isNotEmpty)
          ? '&network=${Uri.encodeQueryComponent(network)}'
          : '';
      final uri = Uri.parse(
        '$baseUrl/quickCheck?address=${Uri.encodeQueryComponent(mintAddress)}$netParam',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final resolvedNetwork =
            (decoded['network'] as String? ?? network ?? 'solana')
                .toLowerCase();
        final tokenWrap = decoded['token'] as Map<String, dynamic>?;
        final data = tokenWrap?['data'] as Map<String, dynamic>?;
        final attrs = data?['attributes'] as Map<String, dynamic>?;

        if (attrs != null) {
          final price = _toDouble(attrs['price_usd']);
          final vol = _toDouble(
            (attrs['volume_usd'] as Map<String, dynamic>?)?['h24'],
          );
          final reserve = _toDouble(attrs['total_reserve_in_usd']);
          final symbol = (attrs['symbol'] ?? 'TOKEN').toString();
          final name = (attrs['name'] ?? symbol).toString();

          // Extract 24h % change, pool age, pool address, and DEX from included top_pools if present.
          double change24h = 0;
          String dexName = resolvedNetwork == 'solana'
              ? 'Solana Onchain'
              : '${resolvedNetwork.toUpperCase()} Onchain';
          String ageLabel = 'Onchain';
          int? ageHours;
          String? poolAddress;
          final tokenIncluded =
              (tokenWrap?['included'] as List<dynamic>? ?? const []);
          for (final entry in tokenIncluded) {
            if (entry is! Map<String, dynamic>) continue;
            if (entry['type'] != 'pool') continue;
            final poolAttrs = entry['attributes'] as Map<String, dynamic>?;
            if (poolAttrs == null) continue;
            poolAddress = poolAttrs['address']?.toString();
            final pctMap =
                poolAttrs['price_change_percentage'] as Map<String, dynamic>?;
            change24h = _toDouble(pctMap?['h24']);
            final createdAt = DateTime.tryParse(
              poolAttrs['pool_created_at']?.toString() ?? '',
            );
            if (createdAt != null) {
              ageHours =
                  DateTime.now().difference(createdAt).inHours.clamp(0, 99999);
              ageLabel = ageHours < 24
                  ? '${ageHours}h'
                  : '${(ageHours / 24).floor()}d';
            }
            final rels = entry['relationships'] as Map<String, dynamic>?;
            final dexId = ((rels?['dex'] as Map<String, dynamic>?)?['data']
                    as Map<String, dynamic>?)?['id']
                ?.toString();
            if (dexId != null) dexName = _prettifyDex(dexId);
            break;
          }

          final infoWrap = decoded['info'] as Map<String, dynamic>?;
          final infoAttrs = (infoWrap?['data']
              as Map<String, dynamic>?)?['attributes'] as Map<String, dynamic>?;
          final gtScore = _toDouble(infoAttrs?['gt_score'], fallback: 65);
          final imageUrl = _cleanImageUrl(
            attrs['image_url'] ?? infoAttrs?['image_url'],
          );
          final momScore = (50 + change24h * 0.8).clamp(10.0, 98.0);
          final matScore = ageHours != null
              ? _logScore(ageHours.toDouble() + 1, 1, 24 * 180)
              : 70.0;

          return TokenItem(
            symbol: symbol,
            name: name,
            mintAddress: mintAddress,
            priceUsd: price,
            change24hPct: change24h,
            liquidityUsd: reserve,
            volume24hUsd: vol,
            dexName: dexName,
            radar: RadarScores(
              liquidity: _logScore(reserve, 5000, 5000000),
              momentum: momScore,
              volume: _logScore(vol, 5000, 10000000),
              maturity: matScore,
              safety: gtScore.clamp(15, 100),
            ),
            sparkline: _syntheticSparkline(change24h, symbol.hashCode),
            signals: _buildSignals(
              liquidityUsd: reserve,
              change24hPct: change24h,
              volume24hUsd: vol,
              safetyScore: gtScore,
            ),
            poolAgeLabel: ageLabel,
            poolAgeHours: ageHours,
            poolAddress: poolAddress,
            imageUrl: imageUrl,
            network: resolvedNetwork,
            isLive: true,
          );
        }
      }
    } catch (_) {
      // Fallback below
    }

    final fallbackNet =
        (network != null && network.isNotEmpty)
            ? network.toLowerCase()
            : (mintAddress.toLowerCase().startsWith('0x') ? 'eth' : 'solana');
    return TokenItem(
      symbol: mintAddress.substring(0, min(4, mintAddress.length)).toUpperCase(),
      name: '${fallbackNet == 'solana' ? 'Solana' : fallbackNet.toUpperCase()} Token (${mintAddress.substring(0, 6)}…)',
      mintAddress: mintAddress,
      priceUsd: 0.0425,
      change24hPct: 14.8,
      liquidityUsd: 185000,
      volume24hUsd: 620000,
      dexName: fallbackNet == 'solana'
          ? 'Raydium (Preview)'
          : '${fallbackNet.toUpperCase()} DEX (Preview)',
      radar: const RadarScores(
        liquidity: 72,
        momentum: 81,
        volume: 76,
        maturity: 54,
        safety: 68,
      ),
      sparkline: const [10, 10.4, 10.1, 10.9, 11.2, 11.8, 11.5],
      signals: const [
        'Healthy liquidity depth',
        'Positive 24h momentum',
        'Preview mode — connect Functions for live lookup',
      ],
      poolAgeLabel: '18d',
      network: fallbackNet,
      isLive: false,
    );
  }

  /// Fetches live native SOL + SPL / Token-2022 balances for [walletAddress]
  /// via the backend `/getWalletHoldings` Solana RPC proxy.
  /// Returns a map of `{mintAddress: uiAmount}` or `null` on failure.
  Future<Map<String, double>?> fetchWalletHoldings(String walletAddress) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/getWalletHoldings?wallet=${Uri.encodeQueryComponent(walletAddress)}',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final rawHoldings =
            decoded['holdings'] as Map<String, dynamic>? ?? const {};
        final out = <String, double>{};
        for (final entry in rawHoldings.entries) {
          final val = entry.value;
          if (val is Map<String, dynamic>) {
            final amt = _toDouble(val['amount']);
            if (amt > 0) out[entry.key] = amt;
          } else if (val is num) {
            final amt = val.toDouble();
            if (amt > 0) out[entry.key] = amt;
          }
        }
        return out;
      }
    } catch (_) {
      // Offline / RPC unreachable
    }
    return null;
  }

  static Map<String, String> _extractTokenImages(List<dynamic> included) {
    final map = <String, String>{};
    for (final entry in included) {
      if (entry is! Map<String, dynamic>) continue;
      if (entry['type'] != 'token') continue;
      final id = entry['id']?.toString();
      final attrs = entry['attributes'] as Map<String, dynamic>?;
      final url = _cleanImageUrl(attrs?['image_url']);
      if (id != null && url != null) {
        map[id] = url;
      }
    }
    return map;
  }

  static String? _cleanImageUrl(dynamic raw) {
    if (raw == null) return null;
    final url = raw.toString().trim();
    if (url.isEmpty || url.contains('missing.png')) return null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
    return url;
  }

  TokenItem _parsePoolToToken(
    Map<String, dynamic> pool, {
    Map<String, String> tokenImages = const {},
  }) {
    final attrs = (pool['attributes'] as Map<String, dynamic>?) ?? {};
    final fullName = (attrs['name'] ?? 'SOL / USDC').toString();
    final symbol = fullName.split('/').first.trim();

    final price = _toDouble(attrs['base_token_price_usd']);
    final priceChangeMap =
        (attrs['price_change_percentage'] as Map<String, dynamic>?) ?? {};
    final change24h = _toDouble(priceChangeMap['h24']);
    final reserve = _toDouble(attrs['reserve_in_usd']);
    final volMap = (attrs['volume_usd'] as Map<String, dynamic>?) ?? {};
    final vol24h = _toDouble(volMap['h24']);

    final rels = (pool['relationships'] as Map<String, dynamic>?) ?? {};
    final baseId = ((rels['base_token'] as Map<String, dynamic>?)?['data']
            as Map<String, dynamic>?)?['id']
        ?.toString();
    final mint = baseId != null && baseId.startsWith('solana_')
        ? baseId.substring('solana_'.length)
        : (attrs['address'] ?? '').toString();

    final dexId = ((rels['dex'] as Map<String, dynamic>?)?['data']
            as Map<String, dynamic>?)?['id']
        ?.toString();

    final createdAt = DateTime.tryParse(
      attrs['pool_created_at']?.toString() ?? '',
    );
    final ageHours = createdAt != null
        ? DateTime.now().difference(createdAt).inHours.clamp(0, 99999)
        : 72;
    final ageLabel = ageHours < 24
        ? '${ageHours}h'
        : '${(ageHours / 24).floor()}d';

    final liqScore = _logScore(reserve, 5000, 5000000);
    final volScore = _logScore(vol24h, 5000, 10000000);
    final momScore = (50 + change24h * 0.8).clamp(10.0, 98.0);
    final matScore = _logScore(ageHours.toDouble() + 1, 1, 24 * 180);
    final safetyScore = ((liqScore * 0.55) + (matScore * 0.45)).clamp(15.0, 95.0);

    return TokenItem(
      symbol: symbol,
      name: fullName,
      mintAddress: mint,
      priceUsd: price,
      change24hPct: change24h,
      liquidityUsd: reserve,
      volume24hUsd: vol24h,
      dexName: _prettifyDex(dexId),
      radar: RadarScores(
        liquidity: liqScore,
        momentum: momScore,
        volume: volScore,
        maturity: matScore,
        safety: safetyScore,
      ),
      sparkline: _syntheticSparkline(change24h, symbol.hashCode),
      signals: _buildSignals(
        liquidityUsd: reserve,
        change24hPct: change24h,
        volume24hUsd: vol24h,
        safetyScore: safetyScore,
        ageHours: ageHours,
      ),
      poolAgeLabel: ageLabel,
      poolAgeHours: ageHours,
      poolAddress: attrs['address']?.toString(),
      imageUrl: baseId != null ? tokenImages[baseId] : null,
      isLive: true,
      intervalChangePct: {
        for (final k in const ['m5', 'h1', 'h6', 'h24'])
          if (priceChangeMap[k] != null) k: _toDouble(priceChangeMap[k]),
      },
      intervalVolumeUsd: {
        for (final k in const ['m5', 'h1', 'h6', 'h24'])
          if (volMap[k] != null) k: _toDouble(volMap[k]),
      },
    );
  }

  /// Fetches active time-delimited messages from Firestore `messages/{id}`.
  Future<List<AppMessage>> fetchMessages({String? walletAddress}) async {
    try {
      final query = (walletAddress != null && walletAddress.isNotEmpty)
          ? '?wallet=${Uri.encodeQueryComponent(walletAddress)}'
          : '';
      final uri = Uri.parse('$baseUrl/getMessages$query');
      final response =
          await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final raw = (decoded['messages'] as List<dynamic>? ?? const []);
        return raw
            .whereType<Map<String, dynamic>>()
            .map(AppMessage.fromJson)
            .toList();
      }
    } catch (_) {
      // Offline / unreachable — caller retains fallback gracefully.
    }
    return const [];
  }

  /// Fetches live CoinGecko-derived SOL and SKR pricing for the Pro Pass.
  Future<ProPassQuote> fetchProPassQuote({String plan = '30d'}) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/getProPassQuote?plan=${Uri.encodeQueryComponent(plan)}',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final d = jsonDecode(response.body) as Map<String, dynamic>;
        return ProPassQuote(
          plan: (d['plan'] ?? plan).toString(),
          usdPrice: _toDouble(d['usdPrice'], fallback: plan == '7d' ? 1.49 : 3.99),
          solPriceUsd: _toDouble(d['solPriceUsd'], fallback: 150),
          skrPriceUsd: _toDouble(d['skrPriceUsd'], fallback: 0.05),
          solAmount: _toDouble(d['solAmount'], fallback: 0.0266),
          skrAmount: _toDouble(d['skrAmount'], fallback: 79.8),
          treasuryConfigured: d['treasuryConfigured'] == true,
        );
      }
    } catch (_) {
      // Fallback estimate if offline
    }
    final usd = plan == '7d' ? 1.49 : 3.99;
    return ProPassQuote(
      plan: plan,
      usdPrice: usd,
      solPriceUsd: 150,
      skrPriceUsd: 0.05,
      solAmount: double.parse((usd / 150).toStringAsFixed(5)),
      skrAmount: double.parse((usd / 0.05).toStringAsFixed(2)),
      treasuryConfigured: false,
    );
  }

  /// Requests an unsigned Solana mainnet transaction (SOL or SKR) from Cloud
  /// Functions ready for MWA `signAndSendTransactions`.
  Future<PreparedProPassTx> prepareProPassTx({
    required String payer,
    required String currency,
    String plan = '30d',
  }) async {
    final uri = Uri.parse('$baseUrl/prepareProPassTx');
    final response = await http
        .post(
          uri,
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'payer': payer,
            'currency': currency,
            'plan': plan,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      String msg = 'Failed to prepare transaction (${response.statusCode})';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        if (err['error'] != null) msg = err['error'].toString();
      } catch (_) {}
      throw StateError(msg);
    }

    final d = jsonDecode(response.body) as Map<String, dynamic>;
    return PreparedProPassTx(
      txBase64: (d['txBase64'] ?? '').toString(),
      currency: (d['currency'] ?? currency).toString(),
      plan: (d['plan'] ?? plan).toString(),
      usdPrice: _toDouble(d['usdPrice']),
      amountNative: _toDouble(d['amountNative']),
      recipient: (d['recipient'] ?? '').toString(),
      isSelfTest: d['isSelfTest'] == true,
    );
  }

  /// Requests an unsigned Jupiter Swap v1 VersionedTransaction from Cloud
  /// Functions ready for Seeker MWA `signAndSendTransactions`.
  Future<PreparedSwapTx> prepareJupiterSwap({
    required String payer,
    required String outputMint,
    required String payCurrency,
    required double amountUsd,
    int slippageBps = 150,
  }) async {
    final uri = Uri.parse('$baseUrl/prepareJupiterSwap');
    final response = await http
        .post(
          uri,
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'payer': payer,
            'outputMint': outputMint,
            'payCurrency': payCurrency,
            'amountUsd': amountUsd,
            'slippageBps': slippageBps,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      String msg = 'Failed to build Jupiter swap (${response.statusCode})';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        if (err['error'] != null) msg = err['error'].toString();
      } catch (_) {}
      throw StateError(msg);
    }

    final d = jsonDecode(response.body) as Map<String, dynamic>;
    final txBase64 = (d['txBase64'] ?? '').toString();
    if (txBase64.isEmpty) {
      throw StateError('Jupiter returned an empty swap transaction.');
    }
    return PreparedSwapTx(
      txBase64: txBase64,
      payCurrency: (d['payCurrency'] ?? payCurrency).toString(),
      payAmount: _toDouble(d['payAmount']),
      amountUsd: _toDouble(d['amountUsd'], fallback: amountUsd),
      priceImpactPct: _toDouble(d['priceImpactPct']),
      side: 'buy',
    );
  }

  /// Requests an unsigned Jupiter Swap v1 sell VersionedTransaction from Cloud
  /// Functions (selling [sellPct]% of the wallet's balance of [inputMint] into
  /// SOL or USDC) ready for Seeker MWA `signAndSendTransactions`.
  Future<PreparedSwapTx> prepareJupiterSellSwap({
    required String payer,
    required String inputMint,
    required String receiveCurrency,
    required double sellPct,
    int slippageBps = 200,
  }) async {
    final uri = Uri.parse('$baseUrl/prepareJupiterSwap');
    final response = await http
        .post(
          uri,
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'payer': payer,
            'side': 'sell',
            'inputMint': inputMint,
            'receiveCurrency': receiveCurrency,
            'sellPct': sellPct,
            'slippageBps': slippageBps,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      String msg = 'Failed to build Jupiter sell swap (${response.statusCode})';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        if (err['error'] != null) msg = err['error'].toString();
      } catch (_) {}
      throw StateError(msg);
    }

    final d = jsonDecode(response.body) as Map<String, dynamic>;
    final txBase64 = (d['txBase64'] ?? '').toString();
    if (txBase64.isEmpty) {
      throw StateError('Jupiter returned an empty sell transaction.');
    }
    final recvCurr = (d['receiveCurrency'] ?? receiveCurrency).toString();
    return PreparedSwapTx(
      txBase64: txBase64,
      payCurrency: recvCurr,
      payAmount: _toDouble(d['payAmount']),
      amountUsd: _toDouble(d['amountUsd']),
      priceImpactPct: _toDouble(d['priceImpactPct']),
      side: 'sell',
      receiveCurrency: recvCurr,
      receiveAmount: _toDouble(d['receiveAmount']),
    );
  }

  /// Fetches live cached OHLCV price history for a pool & timeframe, falling
  /// back to a deterministic preview curve when offline or without a pool ID.
  Future<PriceSeriesResult> fetchPriceHistory({
    required TokenItem token,
    required RadarPeriod period,
  }) async {
    final pool = token.poolAddress;
    if (pool != null && pool.length >= 32) {
      try {
        final uri = Uri.parse(
          '$baseUrl/getPriceHistory?pool=${Uri.encodeQueryComponent(pool)}&period=${period.name}&network=${Uri.encodeQueryComponent(token.network)}',
        );
        final response =
            await http.get(uri).timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          final rawPoints = (decoded['points'] as List<dynamic>? ?? const []);
          final pts = <PricePoint>[];
          for (final item in rawPoints) {
            if (item is List && item.length >= 2) {
              final tsSec = (item[0] as num?)?.toInt();
              final price = (item[1] as num?)?.toDouble();
              if (tsSec != null && price != null && price > 0) {
                pts.add(
                  PricePoint(
                    timestamp:
                        DateTime.fromMillisecondsSinceEpoch(tsSec * 1000),
                    priceUsd: price,
                  ),
                );
              }
            }
          }
          if (pts.length >= 2) {
            return PriceSeriesResult(points: pts, isLive: true);
          }
        }
      } catch (_) {
        // Fall through to deterministic preview series.
      }
    }

    // Fallback preview curve anchored to token's current price & 24h change
    final count = switch (period) {
      RadarPeriod.hour => 12,
      RadarPeriod.day => 24,
      RadarPeriod.week => 28,
      RadarPeriod.month => 30,
    };
    final step = switch (period) {
      RadarPeriod.hour => const Duration(minutes: 5),
      RadarPeriod.day => const Duration(hours: 1),
      RadarPeriod.week => const Duration(hours: 6),
      RadarPeriod.month => const Duration(days: 1),
    };
    final rng = Random(token.symbol.hashCode ^ (period.index + 1) * 53);
    final endPrice = token.priceUsd > 0 ? token.priceUsd : 1.0;
    final periodDrift = (token.change24hPct / 100.0).clamp(-0.45, 0.75) *
        switch (period) {
          RadarPeriod.hour => 0.18,
          RadarPeriod.day => 1.0,
          RadarPeriod.week => 1.4,
          RadarPeriod.month => 1.9,
        };
    final startPrice =
        (endPrice / (1 + periodDrift)).clamp(endPrice * 0.35, endPrice * 2.2);

    final now = DateTime.now();
    final pts = <PricePoint>[];
    for (var i = 0; i < count; i++) {
      final t = i / (count - 1);
      final base = startPrice + (endPrice - startPrice) * t;
      final wave = sin(t * pi * 3 + period.index) * 0.035;
      final jitter = (rng.nextDouble() - 0.5) * 0.03;
      final price =
          i == count - 1 ? endPrice : (base * (1 + wave + jitter)).abs();
      pts.add(
        PricePoint(
          timestamp: now.subtract(step * (count - 1 - i)),
          priceUsd: price,
        ),
      );
    }
    return PriceSeriesResult(points: pts, isLive: false);
  }

  static double _toDouble(dynamic value, {double fallback = 0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? fallback;
  }

  static double _logScore(double value, double minVal, double maxVal) {
    if (value <= minVal) return 15;
    if (value >= maxVal) return 98;
    final numLog = log(value) - log(minVal);
    final denLog = log(maxVal) - log(minVal);
    return (15 + (numLog / denLog) * 83).clamp(15.0, 98.0);
  }

  static String _prettifyDex(String? raw) {
    if (raw == null || raw.isEmpty) return 'Solana DEX';
    return raw
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static List<double> _syntheticSparkline(double changePct, int seed) {
    final rng = Random(seed);
    final points = <double>[100];
    final target = 100 + changePct.clamp(-45, 80) * 0.4;
    for (var i = 1; i <= 6; i++) {
      final t = i / 6.0;
      final noise = (rng.nextDouble() - 0.5) * 6;
      points.add(100 + (target - 100) * t + noise);
    }
    return points;
  }

  static List<String> _buildSignals({
    required double liquidityUsd,
    required double change24hPct,
    required double volume24hUsd,
    required double safetyScore,
    int? ageHours,
  }) {
    final signals = <String>[];
    if (ageHours != null && ageHours < 24) {
      signals.add('Fresh pool (${ageHours}h old) — higher volatility');
    }
    if (liquidityUsd >= 250000) {
      signals.add('Deep liquidity (${TokenItem.formatCompactUsd(liquidityUsd)})');
    } else if (liquidityUsd < 25000) {
      signals.add('Thin liquidity — watch slippage');
    }
    if (change24hPct >= 20) {
      signals.add('Strong 24h momentum (+${change24hPct.toStringAsFixed(1)}%)');
    } else if (change24hPct <= -15) {
      signals.add('Sharp 24h pullback (${change24hPct.toStringAsFixed(1)}%)');
    }
    if (volume24hUsd > liquidityUsd * 2 && liquidityUsd > 0) {
      signals.add('High turnover (24h vol > 2× liquidity)');
    }
    if (safetyScore >= 75) {
      signals.add('Balanced 5-axis profile');
    }
    if (signals.isEmpty) {
      signals.add('Steady on-chain activity');
    }
    return signals.take(3).toList();
  }

  static List<TokenItem> sampleTokensFor(String category) {
    switch (category) {
      case 'fresh':
        return const [
          TokenItem(
            symbol: 'KORA',
            name: 'Kora Finance / SOL',
            mintAddress: 'KoRa111111111111111111111111111111111111111',
            priceUsd: 0.0184,
            change24hPct: 64.2,
            liquidityUsd: 48500,
            volume24hUsd: 310000,
            dexName: 'Meteora',
            radar: RadarScores(
              liquidity: 54,
              momentum: 91,
              volume: 82,
              maturity: 24,
              safety: 49,
            ),
            sparkline: [10, 10.8, 12.1, 11.7, 13.8, 15.2, 16.4],
            signals: [
              'Fresh pool (6h old) — higher volatility',
              'High turnover (24h vol > 6× liquidity)',
            ],
            poolAgeLabel: '6h',
          ),
          TokenItem(
            symbol: 'VEX',
            name: 'Vexil AI / SOL',
            mintAddress: 'VeXi111111111111111111111111111111111111111',
            priceUsd: 0.0049,
            change24hPct: 31.5,
            liquidityUsd: 29000,
            volume24hUsd: 145000,
            dexName: 'Raydium',
            radar: RadarScores(
              liquidity: 44,
              momentum: 78,
              volume: 69,
              maturity: 28,
              safety: 42,
            ),
            sparkline: [10, 9.8, 10.5, 11.2, 11.9, 12.6, 13.1],
            signals: [
              'Fresh pool (11h old) — higher volatility',
              'Strong 24h momentum (+31.5%)',
            ],
            poolAgeLabel: '11h',
          ),
          TokenItem(
            symbol: 'SOLX',
            name: 'SolX Yield / USDC',
            mintAddress: 'SoLX111111111111111111111111111111111111111',
            priceUsd: 0.412,
            change24hPct: 12.4,
            liquidityUsd: 124000,
            volume24hUsd: 215000,
            dexName: 'Orca',
            radar: RadarScores(
              liquidity: 71,
              momentum: 64,
              volume: 67,
              maturity: 35,
              safety: 63,
            ),
            sparkline: [10, 10.1, 10.3, 10.2, 10.7, 11.0, 11.2],
            signals: ['Fresh pool (19h old)', 'Solid initial liquidity (\$124K)'],
            poolAgeLabel: '19h',
          ),
          TokenItem(
            symbol: 'NUVA',
            name: 'Nuva Perps / SOL',
            mintAddress: 'NuVa111111111111111111111111111111111111111',
            priceUsd: 0.0875,
            change24hPct: -8.3,
            liquidityUsd: 62000,
            volume24hUsd: 190000,
            dexName: 'Meteora',
            radar: RadarScores(
              liquidity: 58,
              momentum: 38,
              volume: 65,
              maturity: 31,
              safety: 51,
            ),
            sparkline: [10, 10.4, 10.1, 9.7, 9.5, 9.3, 9.2],
            signals: ['Fresh pool (15h old)', 'Cooling after launch spike'],
            poolAgeLabel: '15h',
          ),
          TokenItem(
            symbol: 'DRIP',
            name: 'DripNet / SOL',
            mintAddress: 'DrIp111111111111111111111111111111111111111',
            priceUsd: 0.0019,
            change24hPct: 19.0,
            liquidityUsd: 18500,
            volume24hUsd: 92000,
            dexName: 'PumpSwap',
            radar: RadarScores(
              liquidity: 34,
              momentum: 72,
              volume: 58,
              maturity: 19,
              safety: 31,
            ),
            sparkline: [10, 10.2, 10.0, 10.6, 11.1, 11.5, 11.9],
            signals: ['Thin liquidity — watch slippage', 'Fresh pool (4h old)'],
            poolAgeLabel: '4h',
          ),
        ];
      case 'movers':
        return const [
          TokenItem(
            symbol: 'JUP',
            name: 'Jupiter / USDC',
            mintAddress: 'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
            priceUsd: 1.184,
            change24hPct: 24.6,
            liquidityUsd: 8400000,
            volume24hUsd: 42500000,
            dexName: 'Orca',
            radar: RadarScores(
              liquidity: 96,
              momentum: 84,
              volume: 95,
              maturity: 92,
              safety: 94,
            ),
            sparkline: [10, 10.3, 10.7, 11.0, 11.5, 12.1, 12.5],
            signals: ['Deep liquidity (\$8.4M)', 'Strong 24h momentum (+24.6%)'],
            poolAgeLabel: '310d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/34188/small/jup.png',
          ),
          TokenItem(
            symbol: 'KMNO',
            name: 'Kamino / SOL',
            mintAddress: 'KMNo3nJsBXfcpJTVhZcXLW7RmTwTt4GVFE7suUBo9sS',
            priceUsd: 0.162,
            change24hPct: 18.9,
            liquidityUsd: 2100000,
            volume24hUsd: 6800000,
            dexName: 'Meteora',
            radar: RadarScores(
              liquidity: 88,
              momentum: 79,
              volume: 85,
              maturity: 84,
              safety: 87,
            ),
            sparkline: [10, 10.1, 10.5, 10.8, 11.1, 11.6, 11.9],
            signals: ['Deep liquidity (\$2.1M)', 'Balanced 5-axis profile'],
            poolAgeLabel: '220d',
          ),
          TokenItem(
            symbol: 'DRIFT',
            name: 'Drift Protocol / USDC',
            mintAddress: 'DriFtupJYLTosbwoN8koMbEYSx54aFAVLddWsbksjwg7',
            priceUsd: 0.892,
            change24hPct: 15.2,
            liquidityUsd: 3400000,
            volume24hUsd: 11200000,
            dexName: 'Raydium',
            radar: RadarScores(
              liquidity: 90,
              momentum: 75,
              volume: 88,
              maturity: 86,
              safety: 89,
            ),
            sparkline: [10, 9.9, 10.4, 10.6, 11.0, 11.3, 11.5],
            signals: ['Deep liquidity (\$3.4M)', 'High turnover'],
            poolAgeLabel: '240d',
          ),
          TokenItem(
            symbol: 'TNSR',
            name: 'Tensor / SOL',
            mintAddress: 'TNSRxcUxoT9xBG3de7PiJyTDYu7kskLqcpddxnEJAS6',
            priceUsd: 0.541,
            change24hPct: 11.7,
            liquidityUsd: 980000,
            volume24hUsd: 3900000,
            dexName: 'Orca',
            radar: RadarScores(
              liquidity: 80,
              momentum: 71,
              volume: 79,
              maturity: 82,
              safety: 81,
            ),
            sparkline: [10, 10.2, 10.1, 10.4, 10.7, 10.9, 11.2],
            signals: ['Balanced 5-axis profile', 'Steady volume inflow'],
            poolAgeLabel: '250d',
          ),
          TokenItem(
            symbol: 'CLOUD',
            name: 'Sanctum / SOL',
            mintAddress: 'CLoUDKc4Ane7HeQcPpE3YHnznRxhMimJ4MyaUqyHFzAu',
            priceUsd: 0.318,
            change24hPct: 9.4,
            liquidityUsd: 1450000,
            volume24hUsd: 2700000,
            dexName: 'Meteora',
            radar: RadarScores(
              liquidity: 84,
              momentum: 68,
              volume: 76,
              maturity: 79,
              safety: 83,
            ),
            sparkline: [10, 10.0, 10.2, 10.3, 10.5, 10.8, 10.9],
            signals: ['Deep liquidity (\$1.5M)', 'Balanced 5-axis profile'],
            poolAgeLabel: '165d',
          ),
        ];
      default:
        return const [
          TokenItem(
            symbol: 'SOL',
            name: 'Wrapped SOL / USDC',
            mintAddress: 'So11111111111111111111111111111111111111112',
            priceUsd: 194.20,
            change24hPct: 6.8,
            liquidityUsd: 48200000,
            volume24hUsd: 185000000,
            dexName: 'Orca',
            radar: RadarScores(
              liquidity: 98,
              momentum: 74,
              volume: 98,
              maturity: 98,
              safety: 97,
            ),
            sparkline: [10, 10.1, 10.0, 10.3, 10.5, 10.6, 10.7],
            signals: ['Deep liquidity (\$48.2M)', 'Balanced 5-axis profile'],
            poolAgeLabel: '900d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/4128/small/solana.png',
          ),
          TokenItem(
            symbol: 'BONK',
            name: 'Bonk / SOL',
            mintAddress: 'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263',
            priceUsd: 0.000031,
            change24hPct: 16.4,
            liquidityUsd: 12400000,
            volume24hUsd: 54000000,
            dexName: 'Raydium',
            radar: RadarScores(
              liquidity: 94,
              momentum: 82,
              volume: 93,
              maturity: 91,
              safety: 90,
            ),
            sparkline: [10, 10.2, 10.6, 10.4, 11.0, 11.3, 11.6],
            signals: ['Deep liquidity (\$12.4M)', 'High turnover'],
            poolAgeLabel: '720d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/28600/small/bonk.jpg',
          ),
          TokenItem(
            symbol: 'PYTH',
            name: 'Pyth Network / USDC',
            mintAddress: 'HZ1JovNiVvGrGNiiYvEozEVgZ58xaU3RKwX8eACQBCt3',
            priceUsd: 0.428,
            change24hPct: 8.2,
            liquidityUsd: 5100000,
            volume24hUsd: 14200000,
            dexName: 'Orca',
            radar: RadarScores(
              liquidity: 91,
              momentum: 70,
              volume: 86,
              maturity: 89,
              safety: 92,
            ),
            sparkline: [10, 10.0, 10.2, 10.1, 10.5, 10.7, 10.8],
            signals: ['Deep liquidity (\$5.1M)', 'Balanced 5-axis profile'],
            poolAgeLabel: '380d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/31924/small/pyth.png',
          ),
          TokenItem(
            symbol: 'RENDER',
            name: 'Render / SOL',
            mintAddress: 'rndrizKT3MK1iimdxRdWabcF7Zg7AR5T4nud4EkHBof',
            priceUsd: 7.84,
            change24hPct: -3.1,
            liquidityUsd: 3900000,
            volume24hUsd: 9800000,
            dexName: 'Raydium',
            radar: RadarScores(
              liquidity: 89,
              momentum: 48,
              volume: 84,
              maturity: 88,
              safety: 90,
            ),
            sparkline: [10, 10.1, 9.9, 9.8, 9.9, 9.7, 9.7],
            signals: ['Deep liquidity (\$3.9M)', 'Mild consolidation'],
            poolAgeLabel: '360d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/11636/small/rndr.png',
          ),
          TokenItem(
            symbol: 'WIF',
            name: 'dogwifhat / SOL',
            mintAddress: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
            priceUsd: 2.34,
            change24hPct: 11.9,
            liquidityUsd: 9600000,
            volume24hUsd: 62000000,
            dexName: 'Raydium',
            radar: RadarScores(
              liquidity: 93,
              momentum: 77,
              volume: 94,
              maturity: 87,
              safety: 88,
            ),
            sparkline: [10, 9.9, 10.3, 10.6, 10.8, 11.0, 11.2],
            signals: ['Deep liquidity (\$9.6M)', 'High turnover (24h vol > 6× liq)'],
            poolAgeLabel: '370d',
            imageUrl:
                'https://coin-images.coingecko.com/coins/images/33566/small/dogwifhat.jpg',
          ),
        ];
    }
  }
}
