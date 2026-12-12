import 'package:flutter/material.dart';

enum LensTier { free, pro }

class LensOption {
  const LensOption({
    required this.id,
    required this.group,
    required this.title,
    required this.shortLabel,
    required this.description,
    required this.icon,
    required this.tier,
    this.backendCategory,
  });

  final String id;
  final String group;
  final String title;
  final String shortLabel;
  final String description;
  final IconData icon;
  final LensTier tier;
  final String? backendCategory;

  bool get isPro => tier == LensTier.pro;
}

/// Curated Solana lenses inspired by CoinGecko Onchain & Analyst API categories.
/// Users pick up to 5; once 5 are selected, remaining items grey out.
const List<LensOption> kLensCatalog = [
  // Group 1: Solana Onchain Pulse
  LensOption(
    id: 'trending',
    group: 'Solana Onchain Pulse',
    title: 'Trending on Solana',
    shortLabel: 'Trending',
    description: 'The 5 hottest active DEX pools on Solana over the last hour.',
    icon: Icons.local_fire_department_rounded,
    tier: LensTier.free,
    backendCategory: 'trending',
  ),
  LensOption(
    id: 'fresh',
    group: 'Solana Onchain Pulse',
    title: 'Fresh Pools (Filtered)',
    shortLabel: 'Fresh',
    description: 'Newly launched Solana pools with at least \$10k liquidity to cut spam.',
    icon: Icons.bolt_rounded,
    tier: LensTier.free,
    backendCategory: 'fresh',
  ),
  LensOption(
    id: 'movers',
    group: 'Solana Onchain Pulse',
    title: 'Top Movers (24h)',
    shortLabel: 'Movers',
    description: 'Biggest 24-hour percentage gainers backed by real trading volume.',
    icon: Icons.trending_up_rounded,
    tier: LensTier.free,
    backendCategory: 'movers',
  ),
  LensOption(
    id: 'volume_spikes',
    group: 'Solana Onchain Pulse',
    title: 'Volume Spikes',
    shortLabel: 'Volume',
    description: 'Pools experiencing unusual 1-hour transaction and volume surges.',
    icon: Icons.bar_chart_rounded,
    tier: LensTier.pro,
    backendCategory: 'volume',
  ),

  // Group 2: Analyst & Deep Signals
  LensOption(
    id: 'buy_pressure',
    group: 'Analyst & Deep Signals',
    title: 'Strong Buy Pressure',
    shortLabel: 'Buy Flow',
    description: 'Pools where buyer count and buy volume heavily outpace sells.',
    icon: Icons.call_made_rounded,
    tier: LensTier.pro,
    backendCategory: 'movers',
  ),
  LensOption(
    id: 'tokenized',
    group: 'Analyst & Deep Signals',
    title: 'Tokenized Stocks & RWAs',
    shortLabel: 'RWAs',
    description: 'On-chain equities and real-world asset pools trading on Solana.',
    icon: Icons.account_balance_rounded,
    tier: LensTier.pro,
    backendCategory: 'rwa',
  ),
  LensOption(
    id: 'deep_liquidity',
    group: 'Analyst & Deep Signals',
    title: 'High-Liquidity Majors',
    shortLabel: 'Majors',
    description: 'Deepest Solana liquidity pools for lower slippage and steady flow.',
    icon: Icons.water_drop_rounded,
    tier: LensTier.pro,
    backendCategory: 'majors',
  ),

  // Group 3: Personal
  LensOption(
    id: 'watchlist',
    group: 'Personal Focus',
    title: 'My 5 Watchlist',
    shortLabel: 'Watch',
    description: 'Your 5 hand-picked Solana tokens with optional push alerts.',
    icon: Icons.bookmark_rounded,
    tier: LensTier.free,
    backendCategory: null,
  ),
];

const List<String> kDefaultLensIds = [
  'trending',
  'fresh',
  'movers',
  'tokenized',
  'watchlist',
];

const int kMaxSelectedLenses = 5;
const int kMaxWatchlistTokens = 5;

LensOption? findLensById(String id) {
  for (final lens in kLensCatalog) {
    if (lens.id == id) return lens;
  }
  return null;
}

Map<String, List<LensOption>> groupedLensCatalog() {
  final map = <String, List<LensOption>>{};
  for (final lens in kLensCatalog) {
    map.putIfAbsent(lens.group, () => []).add(lens);
  }
  return map;
}
