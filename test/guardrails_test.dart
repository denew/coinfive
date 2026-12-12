import 'package:coinfive/models/guardrails.dart';
import 'package:coinfive/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Balanced guardrails pass deep established token (SOL)', () {
    const config = GuardrailsConfig.balanced;
    final sol = ApiService.sampleTokensFor('trending').first;
    final eval = config.evaluate(sol);

    expect(eval.activeCount, 5);
    expect(eval.passedCount, 5);
    expect(eval.allPassed, isTrue);
    expect(eval.severity, 0);
    expect(eval.maxPositionUsd, 10.0); // 2% of $500
  });

  test('Balanced guardrails flag thin fresh launch (DRIP)', () {
    const config = GuardrailsConfig.balanced;
    final drip = ApiService.sampleTokensFor('fresh').last; // 4h old, $18.5K liq, safety 31
    final eval = config.evaluate(drip);

    expect(eval.activeCount, 5);
    expect(eval.passedCount, lessThan(5));
    expect(eval.severity, 2);
  });

  test('GuardrailsConfig round-trips cleanly through JSON', () {
    final original = GuardrailsConfig.conservative.copyWith(
      budgetUsd: 1000,
      volatilityEnabled: false,
    );
    final restored = GuardrailsConfig.fromJson(original.toJson());

    expect(restored.minLiquidityUsd, original.minLiquidityUsd);
    expect(restored.minPoolAgeHours, original.minPoolAgeHours);
    expect(restored.volatilityEnabled, isFalse);
    expect(restored.budgetUsd, 1000);
    expect(restored.enabledCount, 4);
  });
}
