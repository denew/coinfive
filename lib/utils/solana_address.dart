/// Result of parsing a token address (Solana Base58 or EVM `0x...`) from
/// raw text, QR payloads, or DEX/explorer URLs.
class ParsedTokenAddress {
  const ParsedTokenAddress({
    required this.address,
    required this.isEvm,
    this.networkHint,
  });

  final String address;
  final bool isEvm;

  /// Optional CoinGecko network ID inferred from a URL (e.g. `bsc`, `base`, `eth`).
  final String? networkHint;
}

/// Extracts a Solana base58 mint/account address (or multi-chain EVM `0x...`
/// token address) from raw text, `solana:` QR URIs, explorer/DEX URLs, or text.
class SolanaAddressParser {
  static final RegExp _strictAddress = RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,44}$');
  static final RegExp _embeddedAddress =
      RegExp(r'(?<![1-9A-HJ-NP-Za-km-z])[1-9A-HJ-NP-Za-km-z]{32,44}(?![1-9A-HJ-NP-Za-km-z])');
  static final RegExp _strictEvm = RegExp(r'^0x[a-fA-F0-9]{40}$');
  static final RegExp _embeddedEvm =
      RegExp(r'(?<![a-fA-F0-9])0x[a-fA-F0-9]{40}(?![a-fA-F0-9])');

  static const Map<String, String> _urlChainMap = {
    'ethereum': 'eth',
    'eth': 'eth',
    'bsc': 'bsc',
    'bnb': 'bsc',
    'base': 'base',
    'arbitrum': 'arbitrum',
    'arb': 'arbitrum',
    'polygon': 'polygon_pos',
    'matic': 'polygon_pos',
    'polygon_pos': 'polygon_pos',
    'optimism': 'optimism',
    'avalanche': 'avax',
    'avax': 'avax',
    'linea': 'linea',
    'blast': 'blast',
    'sonic': 'sonic',
    'sui': 'sui-network',
    'solana': 'solana',
  };

  static bool isValid(String candidate) => _strictAddress.hasMatch(candidate.trim());

  static bool isValidEvm(String candidate) => _strictEvm.hasMatch(candidate.trim());

  /// Extracts either an EVM `0x...` address or a Solana Base58 address,
  /// inferring a CoinGecko network hint from DEXScreener / GeckoTerminal URLs
  /// when present.
  static ParsedTokenAddress? extractAnyToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 1. Check for EVM 0x address first (0x... cannot be a Solana Base58 mint
    // because '0' is excluded from Base58).
    if (_strictEvm.hasMatch(trimmed)) {
      return ParsedTokenAddress(
        address: trimmed.toLowerCase(),
        isEvm: true,
      );
    }

    final evmMatch = _embeddedEvm.firstMatch(trimmed);
    if (evmMatch != null) {
      return ParsedTokenAddress(
        address: evmMatch.group(0)!.toLowerCase(),
        isEvm: true,
        networkHint: _inferNetworkFromUrl(trimmed),
      );
    }

    // 2. Fallback to Solana Base58 extraction.
    final solana = extract(trimmed);
    if (solana != null) {
      return ParsedTokenAddress(
        address: solana,
        isEvm: false,
        networkHint: 'solana',
      );
    }

    return null;
  }

  static String? _inferNetworkFromUrl(String raw) {
    final lower = raw.toLowerCase();
    for (final entry in _urlChainMap.entries) {
      if (lower.contains('/${entry.key}/') ||
          lower.contains('chain=${entry.key}') ||
          lower.contains('network=${entry.key}')) {
        return entry.value;
      }
    }
    return null;
  }

  /// Returns the most likely Solana address found in [raw], or null if none.
  static String? extract(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 1. Exact match
    if (_strictAddress.hasMatch(trimmed)) return trimmed;

    // 2. Solana Pay / wallet URI: solana:<address>?...
    if (trimmed.toLowerCase().startsWith('solana:')) {
      final afterScheme = trimmed.substring('solana:'.length);
      final mainPart = afterScheme.split(RegExp(r'[?&#/\s]')).first;
      if (_strictAddress.hasMatch(mainPart)) return mainPart;
    }

    // 3. Embedded address inside URLs (DexScreener, Solscan, Pump.fun, Birdeye) or text
    final directMatches = _embeddedAddress
        .allMatches(trimmed)
        .map((m) => m.group(0)!)
        .where(_looksLikeRealMint)
        .toList();
    if (directMatches.isNotEmpty) {
      // Prefer 43–44 char standard Ed25519 pubkeys if multiple matches exist
      directMatches.sort((a, b) => b.length.compareTo(a.length));
      return directMatches.first;
    }

    // 4. OCR line-wrap recovery: if an address wrapped across a newline
    final joinedLines = trimmed.replaceAll(RegExp(r'\s*\n\s*'), '');
    final wrappedMatches = _embeddedAddress
        .allMatches(joinedLines)
        .map((m) => m.group(0)!)
        .where(_looksLikeRealMint)
        .toList();
    if (wrappedMatches.isNotEmpty) {
      wrappedMatches.sort((a, b) => b.length.compareTo(a.length));
      return wrappedMatches.first;
    }

    return null;
  }

  /// Filters out plain English words or URL slugs that happen to be 32+ letters
  /// without any digits or mixed case.
  static bool _looksLikeRealMint(String s) {
    final hasDigit = RegExp(r'[1-9]').hasMatch(s);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(s);
    final hasLower = RegExp(r'[a-z]').hasMatch(s);
    return (hasDigit && (hasUpper || hasLower)) || (hasUpper && hasLower);
  }
}
