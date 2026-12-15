import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coinfive/main.dart';
import 'package:coinfive/models/app_message.dart';
import 'package:coinfive/models/guardrails.dart';
import 'package:coinfive/models/investment_entry.dart';
import 'package:coinfive/services/solana_wallet_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Splash -> Pick Your 5 -> Home -> Radar Morph & Help', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const CoinFiveApp());
    await tester.pumpAndSettle();

    // Splash screen
    expect(find.text('CoinFive'), findsOneWidget);
    await tester.tap(find.text('Pick Your 5 Lenses'));
    await tester.pumpAndSettle();

    // Pick Your 5
    expect(find.text('0 / 5 selected'), findsOneWidget);
    await tester.tap(find.text('Recommended 5'));
    await tester.pumpAndSettle();
    expect(find.text('5 / 5 selected'), findsOneWidget);

    await tester.tap(find.text('Lock In My 5'));
    await tester.pumpAndSettle();

    // One-time startup Notepad dialog appears on first arrival at Home
    expect(find.text('Quick Note from CoinFive'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Quick Note from CoinFive'), findsNothing);

    // Home screen shows 5 cards; tap #1 card (SOL in preview mode)
    expect(find.text('SOL'), findsOneWidget);
    await tester.tap(find.text('SOL'));
    await tester.pumpAndSettle();

    // Radar Quick Check opens in overview mode with TAP A DIMENSION above pills
    expect(find.text('5-AXIS OVERVIEW'), findsOneWidget);
    expect(find.text('TAP A DIMENSION'), findsOneWidget);

    // Scroll to verify the 5 Guardrails card renders inside Quick Check
    await tester.scrollUntilVisible(
      find.text('5 GUARDRAILS · 5/5 PASSED'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('5 GUARDRAILS · 5/5 PASSED'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('5-AXIS OVERVIEW'),
      -180,
      scrollable: find.byType(Scrollable).last,
    );

    // Tap Momentum chip to morph pentagon to 5-period history
    await tester.tap(find.text('Momentum').last);
    await tester.pumpAndSettle();
    expect(find.text('MOMENTUM · 5-PERIOD MORPH'), findsOneWidget);
    expect(find.text('← All 5'), findsOneWidget);

    // Open Help directly from the dimension card
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    expect(find.text('Help, Legal & Support'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Not Financial Advice (NFA) · DYOR'),
      250,
    );
    expect(find.text('Not Financial Advice (NFA) · DYOR'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('support@mailmutt.com'),
      250,
    );
    expect(find.text('Questions, feedback, or need help?'), findsOneWidget);
    expect(find.text('support@mailmutt.com'), findsOneWidget);

    // Navigate back and verify Drawer Light/Dark toggle exists
    await tester.pageBack();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('MOMENTUM · 5-PERIOD MORPH'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Connect Wallet'), findsOneWidget);
    expect(find.text('My 5 Guardrails'), findsOneWidget);
    await tester.drag(find.byType(Drawer), const Offset(0, -380));
    await tester.pumpAndSettle();
    expect(find.text('Dark Theme'), findsOneWidget);
    await tester.tap(find.text('Dark Theme'));
    await tester.pumpAndSettle();
    expect(find.text('Light Theme'), findsOneWidget);
  });

  test('AppMessage time window & Markdown pipe-table parsing', () {
    final now = DateTime(2026, 12, 11, 20, 0);
    final msg = AppMessage(
      id: 'sys-md-test',
      kind: AppMessageKind.system,
      title: 'TABLE TEST',
      body: 'Summary line\n'
          '| TOKEN | LIQ | DELTA |\n'
          '|---|---|---|\n'
          '| WIF | \$21.9K | -20.1% |',
      createdAt: now,
      startsAt: now.subtract(const Duration(hours: 1)),
      expiresAt: now.add(const Duration(hours: 1)),
    );

    expect(msg.isActiveAt(now), isTrue);
    expect(msg.isActiveAt(now.add(const Duration(hours: 2))), isFalse);
    expect(msg.proseBody, 'Summary line');
    final table = msg.resolvedTable;
    expect(table, isNotNull);
    expect(table!.headers, ['TOKEN', 'LIQ', 'DELTA']);
    expect(table.rows.first, ['WIF', '\$21.9K', '-20.1%']);
    expect(table.isRightAligned(0), isFalse);
    expect(table.isRightAligned(1), isTrue);
    expect(table.isRightAligned(2), isTrue);
  });

  test('Guardrails preset exact vs overridden state & persistence', () {
    final balanced = GuardrailsConfig.forPreset(GuardrailPreset.balanced);
    expect(
      balanced.presetState(GuardrailPreset.balanced),
      PresetMatchState.exact,
    );
    expect(
      balanced.presetState(GuardrailPreset.conservative),
      PresetMatchState.inactive,
    );
    expect(balanced.isCustomised, isFalse);

    // Override a single threshold -> active preset becomes overridden
    final overridden = balanced.copyWith(minSafetyScore: 75);
    expect(overridden.isCustomised, isTrue);
    expect(
      overridden.presetState(GuardrailPreset.balanced),
      PresetMatchState.overridden,
    );

    // Round-trip via JSON preserves overridden preset state
    final restored = GuardrailsConfig.fromJson(overridden.toJson());
    expect(
      restored.presetState(GuardrailPreset.balanced),
      PresetMatchState.overridden,
    );
  });

  test('SolanaWalletService Base58 encoder & Jupiter swap URLs', () {
    // 32 zero bytes == Solana System Program address
    final systemProgram = Uint8List(32);
    expect(
      SolanaWalletService.encodeBase58(systemProgram),
      '11111111111111111111111111111111',
    );
    // Known Base58 vector: "Hello World!" -> "2NEpo7TZRRrLZSi2U"
    final hello = Uint8List.fromList('Hello World!'.codeUnits);
    expect(SolanaWalletService.encodeBase58(hello), '2NEpo7TZRRrLZSi2U');

    // Jupiter swap URLs (query-param format supports unverified fresh mints)
    expect(
      SolanaWalletService.jupiterSwapUri(SolanaWalletService.solMint).toString(),
      'https://jup.ag/swap?sell=EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v&buy=So11111111111111111111111111111111111111112',
    );
    expect(
      SolanaWalletService.jupiterSwapUri(
        'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
      ).toString(),
      'https://jup.ag/swap?sell=So11111111111111111111111111111111111111112&buy=JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
    );
    expect(
      SolanaWalletService.jupiterSellUri(
        'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
      ).toString(),
      'https://jup.ag/swap?sell=JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN&buy=So11111111111111111111111111111111111111112',
    );
    expect(
      SolanaWalletService.jupiterSellUri(
        'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
        receiveCurrency: 'USDC',
      ).toString(),
      'https://jup.ag/swap?sell=JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN&buy=EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v',
    );
  });

  test('InvestmentEntry P&L math & Last 5 period bucketing', () {
    final now = DateTime(2026, 12, 12, 15, 0);
    final trade = InvestmentEntry(
      id: 't1',
      symbol: 'BROCCOLI',
      name: 'Broccoli',
      mintAddress: '2vQpWEtm111111111111111111111111111111111111',
      entryPriceUsd: 0.01,
      currentPriceUsd: 0.015,
      amountUsd: 10.0,
      timestamp: now.subtract(const Duration(minutes: 20)),
    );

    expect(trade.currentValueUsd, closeTo(15.0, 0.001));
    expect(trade.pnlUsd, closeTo(5.0, 0.001));
    expect(trade.pnlPct, closeTo(50.0, 0.001));
    expect(trade.isClosed, isFalse);

    final closed = trade.copyWith(
      exitPriceUsd: 0.02,
      closedAt: now,
      currentPriceUsd: 0.005,
    );
    expect(closed.isClosed, isTrue);
    expect(closed.effectivePriceUsd, closeTo(0.02, 0.0001));
    expect(closed.pnlUsd, closeTo(10.0, 0.001));
    expect(InvestmentEntry.fromJson(closed.toJson()).isClosed, isTrue);

    final hourBuckets = InvestmentPeriodBucket.buildLastFive(
      [trade],
      InvestmentViewMode.hours,
      now: now,
    );
    expect(hourBuckets.length, 5);
    expect(hourBuckets.first.tradeCount, 1);
    expect(hourBuckets.first.pnlUsd, closeTo(5.0, 0.001));
    expect(hourBuckets[1].tradeCount, 0);
  });
}
