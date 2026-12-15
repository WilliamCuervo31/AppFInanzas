import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/finance_math.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

class SimulatorPage extends StatefulWidget {
  const SimulatorPage({super.key});
  @override
  State<SimulatorPage> createState() => _SimulatorPageState();
}

class _SimulatorPageState extends State<SimulatorPage> {
  final amount = TextEditingController();
  final rate = TextEditingController(text: '25');
  final months = TextEditingController(text: '24');
  final income = TextEditingController();
  final expenses = TextEditingController();
  final debt = TextEditingController();

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    for (final c in [amount, rate, months, income, expenses, debt]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Promedia los últimos 3 meses completos con datos (o el actual si no hay).
  void _prefill() {
    final s = context.read<AppState>();
    final cur = s.currentPeriod;
    var ps = [for (var i = 1; i <= 3; i++) cur.shift(-i)]
        .where((p) => s.inPeriod(p).isNotEmpty)
        .toList();
    if (ps.isEmpty && s.inPeriod(cur).isNotEmpty) ps = [cur];
    if (ps.isEmpty) return;
    var i = 0, e = 0, d = 0;
    for (final p in ps) {
      final t = Totals.of(s.inPeriod(p));
      i += t.income;
      e += t.expense;
      d += t.debt;
    }
    income.text = '${i ~/ ps.length}';
    expenses.text = '${e ~/ ps.length}';
    debt.text = '${d ~/ ps.length}';
  }

  Widget _field(TextEditingController c, String label, {String? prefix, String? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              labelText: label, prefixText: prefix, suffixText: suffix, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final inc = parseAmount(income.text);
    final exp = parseAmount(expenses.text);
    final dbt = parseAmount(debt.text);
    final principal = parseAmount(amount.text);
    final rateV = double.tryParse(rate.text.replaceAll(',', '.')) ?? 0;
    final n = int.tryParse(months.text) ?? 0;
    final loan = simulateLoan(principal: principal.toDouble(), annualRate: rateV / 100, months: n);
    final dti = inc > 0 ? (dbt + loan.payment) / inc : 1.0;
    final free = inc - exp - dbt - loan.payment;
    final goal = s.monthlySavingGoal;

    Color vColor = kIncome;
    IconData vIcon = Icons.check_circle;
    String vTitle = 'Es viable';
    String vText = 'La nueva cuota cabe dentro de tu flujo sin comprometer tu estabilidad.';
    if (inc <= 0) {
      vColor = Colors.grey;
      vIcon = Icons.info_outline;
      vTitle = 'Falta tu ingreso mensual';
      vText = 'Ingresa tu ingreso promedio para evaluar.';
    } else if (dti > 0.40 || free < 0) {
      vColor = kExpense;
      vIcon = Icons.cancel;
      vTitle = 'Riesgo alto';
      vText = free < 0
          ? 'Con esta cuota tus gastos y deudas superarían tus ingresos cada mes.'
          : 'Tus deudas sumarían más del 40% de tus ingresos.';
    } else if (dti > 0.30 || free < goal) {
      vColor = kDebt;
      vIcon = Icons.warning_amber;
      vTitle = 'Precaución';
      vText = free < goal
          ? 'Podrías pagarla, pero no alcanzarías tu meta de ahorro mensual (${cop(goal)}).'
          : 'Tus deudas quedarían entre 30% y 40% de tus ingresos: poco margen para imprevistos.';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Simulador de crédito')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            title: 'La deuda que estás evaluando',
            child: Column(children: [
              _field(amount, 'Valor del crédito / compra', prefix: r'$ '),
              Row(children: [
                Expanded(child: _field(rate, 'Tasa E.A.', suffix: '%')),
                const SizedBox(width: 10),
                Expanded(child: _field(months, 'Plazo', suffix: 'meses')),
              ]),
            ]),
          ),
          SectionCard(
            title: 'Tu situación mensual',
            trailing: TextButton(
                onPressed: () => setState(_prefill), child: const Text('Usar mis datos')),
            child: Column(children: [
              _field(income, 'Ingreso mensual', prefix: r'$ '),
              _field(expenses, 'Gastos mensuales (sin deudas)', prefix: r'$ '),
              _field(debt, 'Cuotas de deuda actuales', prefix: r'$ '),
            ]),
          ),
          if (loan.payment > 0) ...[
            Card(
              color: vColor.withValues(alpha: 0.12),
              child: ListTile(
                leading: Icon(vIcon, color: vColor, size: 32),
                title: Text(vTitle, style: TextStyle(fontWeight: FontWeight.bold, color: vColor)),
                subtitle: Text(vText),
              ),
            ),
            SectionCard(
              title: 'Resultado',
              child: Column(children: [
                MetricRow('Cuota mensual', cop(loan.payment)),
                MetricRow('Total a pagar', cop(loan.total)),
                MetricRow('Intereses', cop(loan.interest), color: kExpense),
                const Divider(),
                MetricRow('Deudas / ingresos (con la nueva cuota)', pct(dti),
                    color: dti > 0.4 ? kExpense : (dti > 0.3 ? kDebt : kIncome)),
                MetricRow('Te quedaría libre al mes', cop(free),
                    color: free < 0 ? kExpense : null),
                if (goal > 0) MetricRow('Tu meta de ahorro mensual', cop(goal)),
              ]),
            ),
            Text(
              'Referencia: una relación deuda/ingreso menor a 30% se considera saludable; '
              'entre 30% y 40% exige cuidado; más de 40% es riesgoso. '
              'Usa la tasa efectiva anual (E.A.) que te informe el banco.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
