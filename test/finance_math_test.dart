import 'package:flutter_test/flutter_test.dart';
import 'package:finanzas/data/finance_math.dart';
import 'package:finanzas/data/models.dart';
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

  test('pago de deuda cuenta como gasto y ahorro anterior no resta', () {
    final d = DateTime(2026, 12, 1);
    final t = Totals.of([
      Txn(type: TxType.income, amount: 1000, date: d),
      Txn(type: TxType.expense, amount: 300, date: d, dest: Dest.debt, debtId: 1),
      Txn(type: TxType.saving, amount: 200, date: d),
      Txn(type: TxType.saving, amount: 500, date: d, fromIncome: false),
    ]);
    expect(t.balance, 500);
    expect(t.debt, 300);
    expect(t.savedTotal, 700);
  });

  test('datos antiguos: el tipo debt pasa a gasto', () {
    final t = Txn.fromMap({
      'id': 1, 'type': 'debt', 'amount': 100, 'note': '',
      'date': DateTime(2026, 1, 1).millisecondsSinceEpoch,
    });
    expect(t.type, TxType.expense);
    expect(t.fromIncome, true);
  });
}
