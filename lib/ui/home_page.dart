import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/finance_math.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _config(BuildContext context) async {
    final s = context.read<AppState>();
    final v = await askAmount(context, 'Día en que inicia tu mes (1–28)',
        initial: s.startDay, hint: 'Día', money: false);
    if (v != null && v >= 1 && v <= 28) await s.setSetting('start_day', '$v');
  }


  Future<void> _export(BuildContext context) async {
    final s = context.read<AppState>();
    await Clipboard.setData(ClipboardData(text: s.exportJson()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Respaldo copiado. Pégalo en Notas o en un correo para guardarlo.')));
    }
  }

  Future<void> _import(BuildContext context) async {
    final s = context.read<AppState>();
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importar respaldo'),
        content: TextField(
          controller: c,
          maxLines: 6,
          decoration: const InputDecoration(
              hintText: 'Pega aquí el respaldo',
              helperText: 'Reemplaza todos los datos actuales'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Importar')),
        ],
      ),
    );
    if (ok == true) {
      String msg;
      try {
        await s.importJson(c.text.trim());
        msg = 'Respaldo importado';
      } catch (_) {
        msg = 'El texto no es un respaldo válido';
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final p = s.period;
    final ts = s.inPeriod(p);
    final t = Totals.of(ts);
    final prev = Totals.of(s.inPeriod(p.shift(-1)));
    final all = s.allTime;
    final now = DateTime.now();
    final isCurrent = !now.isBefore(p.start) && now.isBefore(p.end);
    final elapsed = isCurrent ? now.difference(p.start).inDays + 1 : p.days;
    final dailyAvg = t.expense / elapsed;
    final projected = isCurrent ? dailyAvg * p.days : t.expense.toDouble();
    final goal = s.monthlySavingGoal;
    final savingRate = t.income > 0 ? t.saving / t.income : 0.0;
    final debtRatio = t.income > 0 ? t.debt / t.income : 0.0;
    final delta = prev.expense > 0 ? (t.expense - prev.expense) / prev.expense : null;
    final cats = ranked(expenseByCategory(ts)).take(4).toList();
    final rows = s.budgetRows(p);
    final bPlanned = rows.fold<int>(0, (a, r) => a + r.planned);
    final bSpent = rows.fold<int>(0, (a, r) => a + r.spent);

    return Scaffold(
      appBar: AppBar(title: const Text('Inicio'), actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (v) {
            switch (v) {
              case 'day':
                _config(context);
              case 'export':
                _export(context);
              case 'import':
                _import(context);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'day', child: Text('Día de inicio del mes')),
            PopupMenuItem(value: 'export', child: Text('Exportar respaldo')),
            PopupMenuItem(value: 'import', child: Text('Importar respaldo')),
          ],
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const MonthBar(),
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Disponible del mes', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(cop(t.balance),
                        style: theme.textTheme.headlineLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: t.balance < 0 ? kExpense : null)),
                  ),
                  const SizedBox(height: 8),
                  Text('Balance acumulado: ${cop(all.balance)}   ·   Total ahorrado: ${cop(all.savedTotal)}',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          Row(children: [
            Expanded(child: StatCard(label: 'Ingresos', value: t.income, color: kIncome, icon: typeIcon(TxType.income))),
            Expanded(child: StatCard(label: 'Gastos', value: t.expense, color: kExpense, icon: typeIcon(TxType.expense))),
          ]),
          Row(children: [
            Expanded(child: StatCard(label: 'Ahorro', value: t.saving, color: kSaving, icon: typeIcon(TxType.saving))),
            Expanded(child: StatCard(label: 'Pago de deudas', value: t.debt, color: kDebt, icon: Icons.credit_card)),
          ]),
          SectionCard(
            title: 'Meta de ahorro del mes',
            child: goal <= 0
                ? const Text('Define tu meta mensual en la pestaña Movimientos.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(
                          value: (t.saving / goal).clamp(0.0, 1.0).toDouble(),
                          minHeight: 10,
                          borderRadius: BorderRadius.circular(6),
                          color: kSaving),
                      const SizedBox(height: 8),
                      Text('${cop(t.saving)} de ${cop(goal)}  (${pct(t.saving / goal)})'),
                    ],
                  ),
          ),
          SectionCard(
            title: 'Presupuesto del mes',
            child: rows.isEmpty
                ? const Text('Crea tu presupuesto en la pestaña Presupuesto.')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LinearProgressIndicator(
                        value: bPlanned > 0 ? (bSpent / bPlanned).clamp(0.0, 1.0).toDouble() : 0,
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(6),
                        color: bSpent > bPlanned ? kExpense : kSaving),
                    const SizedBox(height: 8),
                    Text('${cop(bSpent)} de ${cop(bPlanned)}  ·  ${rows.where((r) => r.done).length} de ${rows.length} listos'),
                  ]),
          ),
          SectionCard(
            title: 'Métricas',
            child: Column(children: [
              MetricRow('Gasto promedio diario', cop(dailyAvg)),
              if (isCurrent)
                MetricRow('Gasto proyectado al cierre del mes', cop(projected)),
              MetricRow('Tasa de ahorro (ahorro / ingresos)', pct(savingRate)),
              if (s.debts.isNotEmpty) MetricRow('Deuda pendiente total', cop(s.totalDebtRemaining)),
              MetricRow('Pago de deudas / ingresos', pct(debtRatio),
                  color: debtRatio > 0.3 ? kExpense : null),
              MetricRow(
                'Gasto vs mes anterior',
                delta == null ? 'Sin datos' : '${delta >= 0 ? '+' : ''}${(delta * 100).round()}%',
                color: delta == null ? null : (delta > 0 ? kExpense : kIncome),
              ),
            ]),
          ),
          SectionCard(
            title: 'Donde más gastas',
            child: cats.isEmpty
                ? const Text('Aún no hay gastos en este mes.')
                : Column(children: [
                    for (final e in cats)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(children: [
                          Row(children: [
                            Expanded(child: Text(s.catName(e.key))),
                            Text(cop(e.value), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: t.expense > 0 ? e.value / t.expense : 0,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(4),
                            color: Color(s.cat(e.key)?.color ?? 0xFF90A4AE),
                          ),
                        ]),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}
