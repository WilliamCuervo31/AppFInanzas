import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/finance_math.dart';
import '../data/models.dart';
import '../data/pdf_service.dart';
import '../data/utils.dart';
import 'widgets.dart';

enum RMode { week, month, year, custom }

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  RMode mode = RMode.month;
  DateTime anchor = DateTime.now();
  DateTimeRange? custom;

  ({DateTime start, DateTime end, String label}) _range(int startDay) {
    switch (mode) {
      case RMode.week:
        final s = DateTime(anchor.year, anchor.month, anchor.day - (anchor.weekday - 1));
        final e = DateTime(s.year, s.month, s.day + 7);
        final last = DateTime(s.year, s.month, s.day + 6);
        return (start: s, end: e, label: '${fechaCorta.format(s)} - ${fechaCorta.format(last)}');
      case RMode.month:
        final p = Period.containing(anchor, startDay);
        return (start: p.start, end: p.end, label: p.label);
      case RMode.year:
        return (start: DateTime(anchor.year), end: DateTime(anchor.year + 1), label: '${anchor.year}');
      case RMode.custom:
        final c = custom ??
            DateTimeRange(start: DateTime.now().subtract(const Duration(days: 30)), end: DateTime.now());
        return (
          start: DateTime(c.start.year, c.start.month, c.start.day),
          end: DateTime(c.end.year, c.end.month, c.end.day + 1),
          label: '${fechaLarga.format(c.start)} - ${fechaLarga.format(c.end)}'
        );
    }
  }

  void _shift(int n, int startDay) {
    setState(() {
      switch (mode) {
        case RMode.week:
          anchor = DateTime(anchor.year, anchor.month, anchor.day + 7 * n);
        case RMode.month:
          anchor = Period.containing(anchor, startDay).shift(n).start;
        case RMode.year:
          anchor = DateTime(anchor.year + n);
        case RMode.custom:
          break;
      }
    });
  }

  Future<void> _setMode(RMode m) async {
    if (m == RMode.custom) {
      final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
        initialDateRange: custom,
      );
      if (r == null) return;
      setState(() {
        custom = r;
        mode = m;
      });
    } else {
      setState(() => mode = m);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final r = _range(s.startDay);
    final ts = s.inRange(r.start, r.end).toList();
    final t = Totals.of(ts);
    final cats = ranked(expenseByCategory(ts));
    final expenses = ts.where((x) => x.type == TxType.expense).toList();

    // Barras de gasto: por mes (año / rangos largos) o por día
    final days = r.end.difference(r.start).inDays;
    final byMonth = mode == RMode.year || days > 92;
    final values = <double>[];
    final labels = <String>[];
    if (byMonth) {
      var y = r.start.year, m = r.start.month;
      while (DateTime(y, m).isBefore(r.end)) {
        final yy = y, mm = m;
        values.add(expenses
            .where((x) => x.date.year == yy && x.date.month == mm)
            .fold(0.0, (a, x) => a + x.amount));
        labels.add(mesCorto(m));
        m++;
        if (m > 12) {
          m = 1;
          y++;
        }
      }
    } else {
      for (var i = 0; i < days; i++) {
        final d = DateTime(r.start.year, r.start.month, r.start.day + i);
        values.add(expenses
            .where((x) => x.date.year == d.year && x.date.month == d.month && x.date.day == d.day)
            .fold(0.0, (a, x) => a + x.amount));
        labels.add(days <= 10 || i % 5 == 0 ? '${d.day}' : '');
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reportes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SegmentedButton<RMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: RMode.week, label: Text('Semana')),
              ButtonSegment(value: RMode.month, label: Text('Mes')),
              ButtonSegment(value: RMode.year, label: Text('Año')),
              ButtonSegment(value: RMode.custom, label: Text('Rango')),
            ],
            selected: {mode},
            onSelectionChanged: (v) => _setMode(v.first),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (mode != RMode.custom)
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1, s.startDay)),
            Flexible(
              child: TextButton(
                onPressed: mode == RMode.custom ? () => _setMode(RMode.custom) : null,
                child: Text(r.label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            if (mode != RMode.custom)
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1, s.startDay)),
          ]),
          Row(children: [
            Expanded(child: StatCard(label: 'Ingresos', value: t.income, color: kIncome, icon: typeIcon(TxType.income))),
            Expanded(child: StatCard(label: 'Gastos', value: t.expense, color: kExpense, icon: typeIcon(TxType.expense))),
          ]),
          Row(children: [
            Expanded(child: StatCard(label: 'Ahorro', value: t.saving, color: kSaving, icon: typeIcon(TxType.saving))),
            Expanded(child: StatCard(label: 'Balance', value: t.balance, color: t.balance < 0 ? kExpense : kIncome, icon: Icons.account_balance_wallet_outlined)),
          ]),
          SectionCard(
            title: 'Gasto por categoría',
            child: cats.isEmpty
                ? const Text('Sin gastos en este periodo.')
                : Column(children: [
                    Row(children: [
                      DonutChart(
                        values: [for (final e in cats) e.value.toDouble()],
                        colors: [for (final e in cats) Color(s.cat(e.key)?.color ?? 0xFF90A4AE)],
                        size: 130,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Mayor gasto:\n${s.catName(cats.first.key)}\n${cop(cats.first.value)} (${pct(cats.first.value / t.expense)})',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    for (final e in cats)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          CircleAvatar(radius: 6, backgroundColor: Color(s.cat(e.key)?.color ?? 0xFF90A4AE)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(s.catName(e.key))),
                          Text('${cop(e.value)}  ·  ${pct(e.value / t.expense)}'),
                        ]),
                      ),
                  ]),
          ),
          SectionCard(
            title: byMonth ? 'Gasto por mes' : 'Gasto por día',
            child: BarsChart(values: values, labels: labels, color: kExpense),
          ),
          const SizedBox(height: 4),
          FilledButton.icon(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Descargar extracto en PDF'),
            onPressed: () async {
              final bytes = await buildStatementPdf(
                  periodLabel: r.label, txns: ts, catName: s.catName);
              final safe = r.label.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
              await Printing.sharePdf(bytes: bytes, filename: 'extracto_$safe.pdf');
            },
          ),
        ],
      ),
    );
  }
}
