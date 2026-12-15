import 'package:flutter_test/flutter_test.dart';
import 'package:finanzas/data/finance_math.dart';
import 'package:finanzas/data/utils.dart';

void main() {
  test('crédito sin interés divide en cuotas iguales', () {
    final r = simulateLoan(principal: 1000000, annualRate: 0, months: 10);
    expect(r.payment, closeTo(100000, 0.01));
    expect(r.interest, closeTo(0, 0.01));
  });

  test('crédito con interés paga más que el capital', () {
    final r = simulateLoan(principal: 1000000, annualRate: 0.25, months: 12);
    expect(r.payment, greaterThan(1000000 / 12));
    expect(r.interest, greaterThan(0));
  });

  test('mes financiero que inicia el día 3', () {
    final p = Period.containing(DateTime(2026, 12, 2), 3);
    expect(p.month, 11);
    expect(p.start, DateTime(2026, 11, 3));
    expect(p.end, DateTime(2026, 12, 3));
  });
}
