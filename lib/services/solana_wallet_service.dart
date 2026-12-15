import 'package:flutter/foundation.dart';
import 'package:solana_mobile_client/solana_mobile_client.dart';
import 'package:url_launcher/url_launcher.dart';

class MwaWalletResult {
  const MwaWalletResult({
    required this.address,
    required this.authToken,
    this.accountLabel,
  });

  final String address;
  final String authToken;
  final String? accountLabel;
}

/// Real Solana Mobile Wallet Adapter (Seeker Seed Vault / Phantom / Solflare)
/// authorization + Jupiter swap deep-link hand-off.
class SolanaWalletService {
  SolanaWalletService._();

  static const String solMint = 'So11111111111111111111111111111111111111112';
  static const String usdcMint = 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v';

  static final Uri _identityUri = Uri.parse('https://mailmutt.com');
  static final Uri _iconUri = Uri.parse('favicon.ico');
  static const String _identityName = 'CoinFive';
  static const String _cluster = 'mainnet-beta';

  static bool get isMwaSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Launches the device's Solana Mobile Wallet Adapter (Seeker Seed Vault,
  /// Phantom, Solflare, etc.) to authorize CoinFive and return the Base58
  /// public address + session auth token.
  static Future<MwaWalletResult> connectViaMwa() async {
    if (!isMwaSupported) {
      throw StateError(
        'Solana Mobile Wallet Adapter is only available on Android / Seeker.',
      );
    }

    final available = await LocalAssociationScenario.isAvailable();
    if (!available) {
      throw StateError(
        'No MWA-compatible wallet found on this device. Install Seed Vault, Phantom, or Solflare, or paste a public address below.',
      );
    }

    final scenario = await LocalAssociationScenario.create();
    try {
      // Launch the wallet activity without blocking on result; MWA communicates
      // over the local WebSocket association.
      scenario.startActivityForResult(null).ignore();

      final client = await scenario.start();
      final result = await client.authorize(
        identityUri: _identityUri,
        iconUri: _iconUri,
        identityName: _identityName,
        cluster: _cluster,
      );

      if (result == null) {
        throw StateError('Wallet authorization was cancelled.');
      }

      final address = encodeBase58(result.publicKey);
      return MwaWalletResult(
        address: address,
        authToken: result.authToken,
        accountLabel: result.accountLabel,
      );
    } finally {
      await scenario.close();
    }
  }

  /// Signs and broadcasts a serialized Solana transaction via MWA
  /// (Seeker Seed Vault / Phantom / Solflare) and returns the Base58 signature.
  static Future<({String signature, String address, String authToken})>
      signAndSendTransaction({
    required Uint8List txBytes,
    String? authToken,
  }) async {
    if (!isMwaSupported) {
      throw StateError(
        'Solana Mobile Wallet Adapter is only available on Android / Seeker.',
      );
    }

    final available = await LocalAssociationScenario.isAvailable();
    if (!available) {
      throw StateError(
        'No MWA-compatible wallet found on this device.',
      );
    }

    final scenario = await LocalAssociationScenario.create();
    try {
      scenario.startActivityForResult(null).ignore();
      final client = await scenario.start();

      AuthorizationResult? auth;
      if (authToken != null && authToken.isNotEmpty) {
        try {
          auth = await client.reauthorize(
            identityUri: _identityUri,
            iconUri: _iconUri,
            identityName: _identityName,
            authToken: authToken,
          );
        } catch (_) {
          auth = null;
        }
      }

      auth ??= await client.authorize(
        identityUri: _identityUri,
        iconUri: _iconUri,
        identityName: _identityName,
        cluster: _cluster,
      );

      if (auth == null) {
        throw StateError('Wallet authorization was cancelled.');
      }

      final sendResult = await client.signAndSendTransactions(
        transactions: [txBytes],
      );
      if (sendResult.signatures.isEmpty) {
        throw StateError('Transaction was not signed or broadcast.');
      }

      return (
        signature: encodeBase58(sendResult.signatures.first),
        address: encodeBase58(auth.publicKey),
        authToken: auth.authToken,
      );
    } finally {
      await scenario.close();
    }
  }

  /// Best-effort MWA deauthorization when disconnecting a wallet.
  static Future<void> deauthorizeViaMwa(String? authToken) async {
    if (!isMwaSupported || authToken == null || authToken.isEmpty) return;
    final available = await LocalAssociationScenario.isAvailable();
    if (!available) return;

    final scenario = await LocalAssociationScenario.create();
    try {
      scenario.startActivityForResult(null).ignore();
      final client = await scenario.start();
      await client.deauthorize(authToken: authToken);
    } catch (_) {
      // Local disconnect still succeeds even if the user cancels the wallet UI.
    } finally {
      await scenario.close();
    }
  }

  /// Builds a Jupiter swap URL pre-filled with the target Solana mint.
  /// Uses query parameters (`sell` & `buy`) so even unverified fresh long-tail
  /// mints resolve cleanly in Jupiter's swap UI.
  static Uri jupiterSwapUri(String outputMint) {
    final trimmed = outputMint.trim();
    if (trimmed == solMint) {
      return Uri.https('jup.ag', '/swap', {
        'sell': usdcMint,
        'buy': solMint,
      });
    }
    return Uri.https('jup.ag', '/swap', {
      'sell': solMint,
      'buy': trimmed,
    });
  }

  /// Opens Jupiter swap in an external browser / Seeker wallet dApp browser.
  static Future<bool> openJupiterSwap(String outputMint) async {
    return openExternalUrl(jupiterSwapUri(outputMint).toString());
  }

  /// Jupiter deep link pre-filled to SELL [inputMint] into SOL or USDC.
  static Uri jupiterSellUri(
    String inputMint, {
    String receiveCurrency = 'SOL',
  }) {
    final trimmed = inputMint.trim();
    final wantUsdc = receiveCurrency.toUpperCase() == 'USDC';
    final buyMint = wantUsdc
        ? (trimmed == usdcMint ? solMint : usdcMint)
        : (trimmed == solMint ? usdcMint : solMint);
    return Uri.https('jup.ag', '/swap', {
      'sell': trimmed,
      'buy': buyMint,
    });
  }

  /// Opens Jupiter sell swap in an external browser / Seeker wallet dApp browser.
  static Future<bool> openJupiterSell(
    String inputMint, {
    String receiveCurrency = 'SOL',
  }) async {
    return openExternalUrl(
      jupiterSellUri(inputMint, receiveCurrency: receiveCurrency).toString(),
    );
  }

  /// Opens an external HTTPS link (Jupiter, CoinGecko attribution, etc.).
  static Future<bool> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static const String _base58Alphabet =
      '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  /// Pure-Dart Base58 encoder for 32-byte Solana Ed25519 public keys.
  static String encodeBase58(Uint8List bytes) {
    if (bytes.isEmpty) return '';

    var leadingZeros = 0;
    for (final b in bytes) {
      if (b == 0) {
        leadingZeros++;
      } else {
        break;
      }
    }

    var value = BigInt.zero;
    for (final b in bytes) {
      value = (value << 8) + BigInt.from(b);
    }

    final base = BigInt.from(58);
    final chars = <String>[];
    while (value > BigInt.zero) {
      final remainder = (value % base).toInt();
      value = value ~/ base;
      chars.add(_base58Alphabet[remainder]);
    }

    final prefix = '1' * leadingZeros;
    return prefix + chars.reversed.join();
  }
}
