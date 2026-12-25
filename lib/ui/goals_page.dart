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
    final r = await askNameAmount(context, 'Nueva categoría de ahorro',
        nameLabel: 'Ej. Emergencias, Viaje, Moto',
        amountLabel: 'Monto objetivo (déjalo vacío si no tiene)');
    if (r != null) await s.addGoal(r.name, r.amount);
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
    final all = s.allTime;
    final fromIncome = s.txns.where((t) => t.type == TxType.saving && t.fromIncome).toList();

    // Proyección del año (solo ahorro que sale de ingresos)
    final yearSaved = fromIncome
        .where((t) => Period.containing(t.date, s.startDay).year == cur.year)
        .fold<int>(0, (a, t) => a + t.amount);
    final elapsed = cur.month;
    final avg = yearSaved / elapsed;
    final remainingAfter = 12 - elapsed;
    final projected = yearSaved + avg * remainingAfter;
    final annualGoal = s.annualSavingGoal;
    final needed = annualGoal > yearSaved ? (annualGoal - yearSaved) / (remainingAfter + 1) : 0.0;

    final months = [for (var i = 5; i >= 0; i--) cur.shift(-i)];
    final monthly = [
      for (final p in months)
        s
            .inPeriod(p)
            .where((t) => t.type == TxType.saving && t.fromIncome)
            .fold(0.0, (a, t) => a + t.amount)
    ];

    final general = s.txns
        .where((t) => t.type == TxType.saving && t.goalId == null)
        .fold<int>(0, (a, t) => a + t.amount);

    return Scaffold(
      appBar: AppBar(title: const Text('Ahorros')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addGoal(context),
          icon: const Icon(Icons.add),
          label: const Text('Categoría')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          SectionCard(
            title: 'Total ahorrado',
            child: Column(children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(cop(all.savedTotal),
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold, color: kSaving)),
              ),
              MetricRow('De tus ingresos', cop(all.saving)),
              MetricRow('Ahorro anterior', cop(all.savingOld)),
            ]),
          ),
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
                    if (needed > 0) MetricRow('Necesitas ahorrar al mes desde ahora', cop(needed)),
                    Text(
                      projected >= annualGoal
                          ? 'Al ritmo actual cumples tu meta del año.'
                          : 'Al ritmo actual te faltarían ${cop(annualGoal - projected)} para tu meta.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ]),
          ),
          SectionCard(
            title: 'Ahorro por mes (de ingresos)',
            child: BarsChart(
                values: monthly,
                labels: [for (final p in months) mesCorto(p.month)],
                color: kSaving),
          ),
          if (general > 0)
            Card(
              child: ListTile(
                leading: const Icon(Icons.savings_outlined, color: kSaving),
                title: const Text('General (sin categoría)'),
                trailing: Text(cop(general), style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          if (s.goals.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                  child: Text('Crea categorías de ahorro (ej. "Emergencias") y asígnales tus ahorros.')),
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
    final all = s.txns.where((t) => t.type == TxType.saving && t.goalId == goal.id).toList();
    final contribs = all.where((t) => t.fromIncome).toList();
    final saved = all.fold<int>(0, (a, t) => a + t.amount);
    final old = all.where((t) => !t.fromIncome).fold<int>(0, (a, t) => a + t.amount);
    final avg = avgMonthly(contribs, cur);
    final hasTarget = goal.target > 0;
    final remaining = goal.target - saved;

    String eta;
    if (!hasTarget) {
      eta = avg > 0
          ? 'Ahorras en promedio ${cop(avg)} al mes en esta categoría.'
          : 'Sin monto objetivo. Puedes ponerle uno con "Editar".';
    } else if (remaining <= 0) {
      eta = '¡Meta cumplida!';
    } else if (avg <= 0) {
      eta = 'Registra ahorros de tus ingresos en esta categoría y estimaré cuándo la alcanzas.';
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
            if (hasTarget)
              LinearProgressIndicator(
                  value: (saved / goal.target).clamp(0.0, 1.0).toDouble(),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(6),
                  color: kSaving),
            if (hasTarget) const SizedBox(height: 4),
            Text(hasTarget
                ? '${cop(saved)} de ${cop(goal.target)} (${pct(saved / goal.target)})'
                : cop(saved)),
          ]),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eta),
          const SizedBox(height: 8),
          MetricRow('De tus ingresos', cop(saved - old)),
          MetricRow('Ahorro anterior', cop(old)),
          if (all.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Últimos aportes', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          for (final t in all.take(8))
            MetricRow('${fechaLarga.format(t.date)}${t.fromIncome ? '' : ' (anterior)'}', cop(t.amount)),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
              onPressed: () async {
                final r = await askNameAmount(context, 'Editar categoría',
                    name: goal.name,
                    amount: goal.target,
                    amountLabel: 'Monto objetivo (vacío si no tiene)');
                if (r != null) {
                  await s.updateGoal(
                      Goal(id: goal.id, name: r.name, target: r.amount, createdAt: goal.createdAt));
                }
              },
            ),
            TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar'),
              onPressed: () async {
                if (await confirm(context,
                    '¿Eliminar "${goal.name}"? Tus ahorros quedan como ahorro general.')) {
                  await s.deleteGoal(goal.id!);
                }
              },
            ),
          ]),
        ],
      ),
    );
  }
}
