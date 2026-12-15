import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/finance_math.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key});

  Future<void> _addGoal(BuildContext context) async {
    final s = context.read<AppState>();
    final name = TextEditingController();
    final target = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva meta'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Para qué ahorras (ej. Moto, Viaje)')),
          TextField(
              controller: target,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(prefixText: r'$ ', labelText: 'Monto objetivo')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear')),
        ],
      ),
    );
    final n = name.text.trim();
    final v = parseAmount(target.text);
    if (ok == true && n.isNotEmpty && v > 0) await s.addGoal(n, v);
    name.dispose();
    target.dispose();
  }

  Future<void> _editAnnual(BuildContext context) async {
    final s = context.read<AppState>();
    final v = await askAmount(context, 'Meta de ahorro del año',
        initial: s.annualSavingGoal, hint: 'Cuánto quieres ahorrar este año');
    if (v != null) await s.setSetting('annual_saving', '$v');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cur = s.currentPeriod;
    final savings = s.txns.where((t) => t.type == TxType.saving).toList();

    // Proyección del año (por mes financiero)
    final yearSaved = savings
        .where((t) => Period.containing(t.date, s.startDay).year == cur.year)
        .fold<int>(0, (a, t) => a + t.amount);
    final elapsed = cur.month; // meses transcurridos del año, incluido el actual
    final avg = yearSaved / elapsed;
    final remainingAfter = 12 - elapsed;
    final projected = yearSaved + avg * remainingAfter;
    final annualGoal = s.annualSavingGoal;
    final needed = annualGoal > yearSaved ? (annualGoal - yearSaved) / (remainingAfter + 1) : 0.0;

    // Ahorro por mes (últimos 6)
    final months = [for (var i = 5; i >= 0; i--) cur.shift(-i)];
    final monthly = [
      for (final p in months)
        s.inPeriod(p).where((t) => t.type == TxType.saving).fold(0.0, (a, t) => a + t.amount)
    ];

    final assigned = s.goals.fold<int>(0, (a, g) => a + s.savedForGoal(g.id!));
    final general = s.allTime.saving - assigned;

    return Scaffold(
      appBar: AppBar(title: const Text('Metas de ahorro')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addGoal(context), icon: const Icon(Icons.add), label: const Text('Meta')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          SectionCard(
            title: 'Meta del año ${cur.year}',
            trailing: IconButton(
                icon: const Icon(Icons.edit_outlined), onPressed: () => _editAnnual(context)),
            child: annualGoal <= 0
                ? const Text('Define tu meta anual (lápiz) o tu meta mensual en Movimientos.')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LinearProgressIndicator(
                        value: (yearSaved / annualGoal).clamp(0.0, 1.0).toDouble(),
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(6),
                        color: kSaving),
                    const SizedBox(height: 8),
                    Text('${cop(yearSaved)} de ${cop(annualGoal)} (${pct(yearSaved / annualGoal)})'),
                    const Divider(height: 24),
                    MetricRow('Ahorro promedio por mes', cop(avg)),
                    MetricRow('Proyección a diciembre', cop(projected),
                        color: projected >= annualGoal ? kIncome : kExpense),
                    if (needed > 0)
                      MetricRow('Necesitas ahorrar al mes desde ahora', cop(needed)),
                    Text(
                      projected >= annualGoal
                          ? 'Al ritmo actual cumples tu meta del año.'
                          : 'Al ritmo actual te faltarían ${cop(annualGoal - projected)} para tu meta.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ]),
          ),
          SectionCard(
            title: 'Ahorro por mes',
            child: BarsChart(
                values: monthly,
                labels: [for (final p in months) mesCorto(p.month)],
                color: kSaving),
          ),
          if (general > 0)
            Card(
              child: ListTile(
                leading: const Icon(Icons.savings_outlined, color: kSaving),
                title: const Text('Ahorro general (sin meta asignada)'),
                trailing: Text(cop(general), style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          if (s.goals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Crea una meta (ej. "Moto") y asígnale tus ahorros.')),
            ),
          for (final g in s.goals) _GoalTile(goal: g),
        ],
      ),
    );
  }
}

class _GoalTile extends StatelessWidget {
  final Goal goal;
  const _GoalTile({required this.goal});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cur = s.currentPeriod;
    final contribs =
        s.txns.where((t) => t.type == TxType.saving && t.goalId == goal.id).toList();
    final saved = contribs.fold<int>(0, (a, t) => a + t.amount);
    final avg = avgMonthly(contribs, cur);
    final remaining = goal.target - saved;

    String eta;
    if (remaining <= 0) {
      eta = '¡Meta cumplida!';
    } else if (avg <= 0) {
      eta = 'Registra ahorros para esta meta y estimaré cuándo la alcanzas.';
    } else {
      final m = (remaining / avg).ceil();
      final d = DateTime(DateTime.now().year, DateTime.now().month + m);
      eta = 'Al ritmo actual (${cop(avg)}/mes) la alcanzas en ~$m meses (${nombreMes(d.month)} ${d.year}).';
    }

    return Card(
      child: ExpansionTile(
        shape: const Border(),
        title: Text(goal.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LinearProgressIndicator(
                value: (saved / goal.target).clamp(0.0, 1.0).toDouble(),
                minHeight: 8,
                borderRadius: BorderRadius.circular(6),
                color: kSaving),
            const SizedBox(height: 4),
            Text('${cop(saved)} de ${cop(goal.target)} (${pct(saved / goal.target)})'),
          ]),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eta),
          const SizedBox(height: 8),
          if (contribs.isNotEmpty) const Text('Últimos aportes', style: TextStyle(fontWeight: FontWeight.w600)),
          for (final t in contribs.take(8))
            MetricRow(fechaLarga.format(t.date), cop(t.amount)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar meta'),
              onPressed: () async {
                if (await confirm(context,
                    '¿Eliminar la meta "${goal.name}"? Tus ahorros quedan como ahorro general.')) {
                  await s.deleteGoal(goal.id!);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
