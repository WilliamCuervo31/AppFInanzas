import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  int _view = 0;
  final income = TextEditingController();
  final other = TextEditingController();
  final saving = TextEditingController();
  final List<({String label, int amount})> adj = []; // + ingreso extra, - imprevisto

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    for (final c in [income, other, saving]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Datos de referencia: promedio de los últimos 3 meses con información.
  void _prefill() {
    final s = context.read<AppState>();
    final cur = s.currentPeriod;
    final last3 = [for (var i = 0; i < 3; i++) cur.shift(-i)];
    final withIncome = last3.where((p) => Totals.of(s.inPeriod(p)).income > 0).toList();
    if (withIncome.isNotEmpty) {
      final sum = withIncome.fold<int>(0, (a, p) => a + Totals.of(s.inPeriod(p)).income);
      income.text = '${sum ~/ withIncome.length}';
    }
    final withData = last3.where((p) => s.inPeriod(p).isNotEmpty).toList();
    if (withData.isNotEmpty) {
      final sum = withData.fold<int>(
          0,
          (a, p) =>
              a +
              s
                  .inPeriod(p)
                  .where((t) =>
                      t.type == TxType.expense && t.budgetItemId == null && t.debtId == null)
                  .fold<int>(0, (b, t) => b + t.amount));
      other.text = '${sum ~/ withData.length}';
    }
    final g = s.monthlySavingGoal;
    saving.text = g > 0 ? '$g' : '';
  }

  Future<void> _addItem(BuildContext context) async {
    final s = context.read<AppState>();
    final r = await askNameAmount(context, 'Nuevo ítem del presupuesto',
        nameLabel: 'Ej. Arriendo, Mercado, Internet', amountLabel: 'Valor planeado al mes');
    if (r != null && r.amount > 0) await s.addBudgetItem(r.name, r.amount);
  }

  Future<void> _editItem(BuildContext context, BudgetRow r) async {
    final s = context.read<AppState>();
    final res = await askNameAmount(context, 'Editar ítem',
        name: r.title, amount: r.planned, amountLabel: 'Valor planeado al mes');
    if (res != null && res.amount > 0) {
      await s.updateBudgetItem(BudgetItem(id: r.itemId, name: res.name, planned: res.amount));
    }
  }

  Future<void> _toggle(BuildContext context, BudgetRow r) async {
    final s = context.read<AppState>();
    final p = s.period;
    final messenger = ScaffoldMessenger.of(context);
    if (r.done) {
      final ok = await confirm(context, '¿Quitar los pagos de "${r.title}" en este mes?',
          action: 'Quitar');
      if (ok) await s.removeRowPayments(r, p);
      return;
    }
    final remaining = r.planned - r.spent;
    final v = await askAmount(context, 'Registrar pago: ${r.title}',
        initial: remaining > 0 ? remaining : 0, hint: 'Valor pagado');
    if (v == null || v <= 0) return;
    await s.addTxn(Txn(
      type: TxType.expense,
      amount: v,
      note: r.debtId != null ? 'Pago: ${s.debtName(r.debtId)}' : r.title,
      date: s.dateInPeriod(p),
      dest: r.debtId != null ? Dest.debt : Dest.budget,
      budgetItemId: r.itemId,
      debtId: r.debtId,
    ));
    final over = r.spent + v - r.planned;
    if (over > 0) {
      messenger.showSnackBar(
          SnackBar(content: Text('Te pasaste en "${r.title}" por ${cop(over)}')));
    }
  }

  Widget _field(TextEditingController c, String label, {String? prefix}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              labelText: label, prefixText: prefix, border: const OutlineInputBorder()),
        ),
      );

  List<Widget> _month(BuildContext context, AppState s) {
    final rows = s.budgetRows(s.period);
    final planned = rows.fold<int>(0, (a, r) => a + r.planned);
    final spent = rows.fold<int>(0, (a, r) => a + r.spent);
    final overs = rows.where((r) => r.over > 0).toList();
    return [
      const MonthBar(),
      SectionCard(
        title: 'Resumen del mes',
        child: rows.isEmpty
            ? const Text('Crea tus ítems con el botón "Ítem" (arriendo, mercado, servicios...). '
                'Es una plantilla: se repite cada mes y solo marcas lo que vas pagando.')
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LinearProgressIndicator(
                    value: planned > 0 ? (spent / planned).clamp(0.0, 1.0).toDouble() : 0,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(6),
                    color: spent > planned ? kExpense : kSaving),
                const SizedBox(height: 8),
                MetricRow('Presupuestado', cop(planned)),
                MetricRow('Usado / pagado', cop(spent)),
                MetricRow('Pendiente', cop(planned > spent ? planned - spent : 0)),
              ]),
      ),
      if (overs.isNotEmpty)
        Card(
          color: kExpense.withValues(alpha: 0.12),
          child: ListTile(
            leading: const Icon(Icons.warning_amber, color: kExpense),
            title: Text(overs.length == 1
                ? 'Te pasaste en "${overs.first.title}"'
                : 'Te pasaste en ${overs.length} ítems'),
            subtitle: Text(overs.map((r) => '${r.title}: +${cop(r.over)}').join('\n')),
          ),
        ),
      for (final r in rows)
        Card(
          child: ListTile(
            leading: Checkbox(value: r.done, onChanged: (_) => _toggle(context, r)),
            title: Text(r.title,
                style: TextStyle(decoration: r.done ? TextDecoration.lineThrough : null)),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cop(r.spent)} de ${cop(r.planned)}'),
              if (r.over > 0)
                Text('Te pasaste por ${cop(r.over)}', style: const TextStyle(color: kExpense)),
              if (r.subtitle != null)
                Text(r.subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ]),
            trailing: r.itemId != null
                ? PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        await _editItem(context, r);
                      } else if (await confirm(context,
                          '¿Eliminar "${r.title}" del presupuesto? Sus gastos quedan como gastos aparte.')) {
                        await s.deleteBudgetItem(r.itemId!);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Editar')),
                      PopupMenuItem(value: 'del', child: Text('Eliminar')),
                    ],
                  )
                : null,
            onTap: () => _toggle(context, r),
          ),
        ),
    ];
  }

  List<Widget> _projection(BuildContext context, AppState s) {
    final next = s.currentPeriod.shift(1);
    final itemsPlanned = s.budgetItems.fold<int>(0, (a, i) => a + i.planned);
    final cuotas = s.nextMonthDebtCuotas;
    final inc = parseAmount(income.text);
    final oth = parseAmount(other.text);
    final sv = parseAmount(saving.text);
    final extraIn = adj.where((a) => a.amount > 0).fold<int>(0, (a, x) => a + x.amount);
    final extraOut = adj.where((a) => a.amount < 0).fold<int>(0, (a, x) => a - x.amount);
    final totalIn = inc + extraIn;
    final totalOut = itemsPlanned + cuotas + oth + extraOut + sv;
    final free = totalIn - totalOut;

    var vColor = kIncome;
    var vIcon = Icons.check_circle;
    var vTitle = 'Te alcanza';
    var vText = 'En este escenario cubres tu presupuesto y tu ahorro con margen.';
    if (totalIn <= 0) {
      vColor = Colors.grey;
      vIcon = Icons.info_outline;
      vTitle = 'Falta tu ingreso esperado';
      vText = 'Escribe cuánto esperas ganar el próximo mes.';
    } else if (free < 0) {
      vColor = kExpense;
      vIcon = Icons.cancel;
      vTitle = 'No te alcanza';
      vText = 'Te faltarían ${cop(-free)}. Revisa el presupuesto, el ahorro o los imprevistos.';
    } else if (free < totalIn * 0.10) {
      vColor = kDebt;
      vIcon = Icons.warning_amber;
      vTitle = 'Muy justo';
      vText = 'Te quedaría menos del 10% de tus ingresos para imprevistos.';
    }

    Future<void> addAdj(bool isIncome) async {
      final r = await askNameAmount(
        context,
        isIncome ? 'Ingreso extra' : 'Imprevisto o gasto nuevo',
        nameLabel: isIncome ? 'Ej. Trabajo extra' : 'Ej. Reparación, matrícula',
      );
      if (r != null && r.amount > 0) {
        setState(() => adj.add((label: r.name, amount: isIncome ? r.amount : -r.amount)));
      }
    }

    return [
      SectionCard(
        title: 'Proyección de ${next.label}',
        trailing: TextButton(
            onPressed: () => setState(_prefill), child: const Text('Usar mis datos')),
        child: Column(children: [
          _field(income, 'Ingreso esperado', prefix: r'$ '),
          _field(other, 'Gastos aparte del presupuesto', prefix: r'$ '),
          _field(saving, 'Ahorro que quieres hacer', prefix: r'$ '),
          MetricRow('Ítems del presupuesto', cop(itemsPlanned)),
          MetricRow('Cuotas de deudas', cop(cuotas)),
        ]),
      ),
      SectionCard(
        title: 'Cambios e imprevistos',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (adj.isEmpty)
            const Text('Agrega aquí lo que cambie el próximo mes: un gasto nuevo, un imprevisto o un ingreso extra.'),
          for (var i = 0; i < adj.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(adj[i].label),
              subtitle: Text(adj[i].amount > 0 ? 'Ingreso extra' : 'Gasto / imprevisto'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(cop(adj[i].amount.abs()),
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: adj[i].amount > 0 ? kIncome : kExpense)),
                IconButton(
                    icon: const Icon(Icons.close), onPressed: () => setState(() => adj.removeAt(i))),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
                onPressed: () => addAdj(false),
                icon: const Icon(Icons.add),
                label: const Text('Imprevisto')),
            OutlinedButton.icon(
                onPressed: () => addAdj(true),
                icon: const Icon(Icons.add),
                label: const Text('Ingreso extra')),
          ]),
        ]),
      ),
      Card(
        color: vColor.withValues(alpha: 0.12),
        child: ListTile(
          leading: Icon(vIcon, color: vColor, size: 32),
          title: Text(vTitle, style: TextStyle(fontWeight: FontWeight.bold, color: vColor)),
          subtitle: Text(vText),
        ),
      ),
      SectionCard(
        title: 'Resultado proyectado',
        child: Column(children: [
          MetricRow('Ingresos', cop(totalIn), color: kIncome),
          MetricRow('Presupuesto + cuotas', cop(itemsPlanned + cuotas)),
          MetricRow('Gastos aparte + imprevistos', cop(oth + extraOut)),
          MetricRow('Ahorro', cop(sv)),
          const Divider(),
          MetricRow('Te quedaría libre', cop(free), color: free < 0 ? kExpense : kIncome),
          if (totalIn > 0) MetricRow('Cuotas / ingresos', pct(cuotas / totalIn)),
        ]),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Presupuesto')),
      floatingActionButton: _view == 0
          ? FloatingActionButton.extended(
              onPressed: () => _addItem(context),
              icon: const Icon(Icons.add),
              label: const Text('Ítem'))
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Este mes')),
              ButtonSegment(value: 1, label: Text('Proyección')),
            ],
            selected: {_view},
            onSelectionChanged: (v) => setState(() => _view = v.first),
          ),
          const SizedBox(height: 8),
          if (_view == 0) ..._month(context, s) else ..._projection(context, s),
        ],
      ),
    );
  }
}
