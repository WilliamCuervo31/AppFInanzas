import 'dart:math';
import 'models.dart';
import 'utils.dart';

/// Gasto por categoría. Los pagos de deuda se agrupan bajo la clave -1.
Map<int?, int> expenseByCategory(Iterable<Txn> ts) {
  final m = <int?, int>{};
  for (final t in ts) {
    if (t.type != TxType.expense) continue;
    final int? key = t.debtId != null ? -1 : t.categoryId;
    m[key] = (m[key] ?? 0) + t.amount;
  }
  return m;
}

List<MapEntry<int?, int>> ranked(Map<int?, int> m) =>
    m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

/// Promedio mensual desde el primer movimiento hasta el mes financiero actual.
double avgMonthly(Iterable<Txn> ts, Period current) {
  if (ts.isEmpty) return 0;
  final first = ts.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
  final months =
      max(1, current.index - Period.containing(first, current.startDay).index + 1);
  final sum = ts.fold<int>(0, (a, t) => a + t.amount);
  return sum / months;
}

class LoanResult {
  final double payment, total, interest;
  const LoanResult(this.payment, this.total, this.interest);
}

/// Cuota fija (sistema francés). [annualRate] es la tasa efectiva anual (0.25 = 25%).
LoanResult simulateLoan({
  required double principal,
  required double annualRate,
  required int months,
}) {
  if (principal <= 0 || months <= 0) return const LoanResult(0, 0, 0);
  final r = pow(1 + annualRate, 1 / 12).toDouble() - 1;
  final pay = r.abs() < 1e-12
      ? principal / months
      : principal * r / (1 - pow(1 + r, -months).toDouble());
  final total = pay * months;
  return LoanResult(pay, total, total - principal);
}
