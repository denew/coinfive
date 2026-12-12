import 'package:flutter_test/flutter_test.dart';

import 'package:coinfive/utils/solana_address.dart';

void main() {
  const solMint = 'So11111111111111111111111111111111111111112';
  const jupMint = 'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN';

  test('parses raw Solana mint address', () {
    expect(SolanaAddressParser.extract(solMint), solMint);
    expect(SolanaAddressParser.isValid(jupMint), isTrue);
  });

  test('parses solana: URI QR payloads', () {
    expect(
      SolanaAddressParser.extract('solana:$jupMint?amount=1.5&label=Demo'),
      jupMint,
    );
  });

  test('extracts mint from DEX / explorer URLs', () {
    expect(
      SolanaAddressParser.extract(
        'https://dexscreener.com/solana/$jupMint',
      ),
      jupMint,
    );
    expect(
      SolanaAddressParser.extract('https://solscan.io/token/$solMint'),
      solMint,
    );
  });

  test('extracts mint from noisy multi-line OCR text', () {
    const ocrText = '''
    CA: JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN
    24h Vol: \$42.5M
    ''';
    expect(SolanaAddressParser.extract(ocrText), jupMint);

    const wrappedOcr = 'CA:\nSo11111111111111111111\n111111111111111111112';
    expect(SolanaAddressParser.extract(wrappedOcr), solMint);
  });

  test('returns null for non-address strings', () {
    expect(SolanaAddressParser.extract('hello world'), isNull);
    expect(SolanaAddressParser.extract('0x1234567890abcdef'), isNull);
  });

  test('extractAnyToken parses EVM 0x addresses and DEXScreener chain hints', () {
    const evmAddr = '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48';
    final raw = SolanaAddressParser.extractAnyToken(evmAddr);
    expect(raw, isNotNull);
    expect(raw!.isEvm, isTrue);
    expect(raw.address, evmAddr.toLowerCase());
    expect(raw.networkHint, isNull);

    final bscUrl = SolanaAddressParser.extractAnyToken(
      'https://dexscreener.com/bsc/$evmAddr',
    );
    expect(bscUrl, isNotNull);
    expect(bscUrl!.isEvm, isTrue);
    expect(bscUrl.networkHint, 'bsc');

    final ethUrl = SolanaAddressParser.extractAnyToken(
      'https://dexscreener.com/ethereum/$evmAddr',
    );
    expect(ethUrl!.networkHint, 'eth');

    final sol = SolanaAddressParser.extractAnyToken(jupMint);
    expect(sol, isNotNull);
    expect(sol!.isEvm, isFalse);
    expect(sol.address, jupMint);
    expect(sol.networkHint, 'solana');
  });
}
