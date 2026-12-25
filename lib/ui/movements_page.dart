import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

void showDebtSheet(BuildContext context, {Debt? existing}) => showModalBottomSheet(
    context: context, isScrollControlled: true, builder: (_) => DebtSheet(existing: existing));

class MovementsPage extends StatefulWidget {
  const MovementsPage({super.key});
  @override
  State<MovementsPage> createState() => _MovementsPageState();
}

class _MovementsPageState extends State<MovementsPage> {
  TxType? _filter;

  void _openForm({Txn? edit}) => showModalBottomSheet(
      context: context, isScrollControlled: true, builder: (_) => TxForm(existing: edit));

  void _openCategories() => showModalBottomSheet(
      context: context, isScrollControlled: true, builder: (_) => const _CategoriesSheet());

  Future<void> _editGoal() async {
    final s = context.read<AppState>();
    final v = await askAmount(context, 'Meta de ahorro mensual',
        initial: s.monthlySavingGoal, hint: 'Cuánto quieres ahorrar al mes');
    if (v != null) await s.setSetting('monthly_saving', '$v');
  }

  String _subtitle(AppState s, Txn t) {
    final d = fechaCorta.format(t.date);
    switch (t.type) {
      case TxType.expense:
        final dest = t.dest ?? Dest.other;
        final where = switch (dest) {
          Dest.budget => 'Presupuesto · ${s.budgetName(t.budgetItemId)}',
          Dest.debt => 'Pago de deuda · ${s.debtName(t.debtId)}',
          Dest.other => 'Aparte · ${s.catName(t.categoryId)}',
        };
        return '$where · $d';
      case TxType.saving:
        return '${t.fromIncome ? 'De ingresos' : 'Ahorro anterior'} · ${s.goalName(t.goalId)} · $d';
      case TxType.income:
        return d;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final all = s.inPeriod(s.period);
    final list = _filter == null ? all : all.where((t) => t.type == _filter).toList();
    final saved = Totals.of(all).saving;

    return Scaffold(
      appBar: AppBar(title: const Text('Movimientos'), actions: [
        IconButton(
            icon: const Icon(Icons.category_outlined),
            tooltip: 'Categorías de gasto',
            onPressed: _openCategories),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _openForm, icon: const Icon(Icons.add), label: const Text('Nuevo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        children: [
          const MonthBar(),
          Card(
            child: ListTile(
              leading: const Icon(Icons.flag_outlined, color: kSaving),
              title: const Text('Meta de ahorro mensual'),
              subtitle: Text(s.monthlySavingGoal > 0
                  ? '${cop(saved)} de ${cop(s.monthlySavingGoal)} este mes'
                  : 'Toca para definirla'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _editGoal,
            ),
          ),
          if (s.debts.isNotEmpty)
            SectionCard(
              title: 'Deudas',
              child: Column(children: [
                for (final d in s.debts) _DebtTile(debt: d),
              ]),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                    label: const Text('Todos'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null)),
              ),
              for (final t in TxType.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                      label: Text(t.label),
                      selected: _filter == t,
                      onSelected: (_) => setState(() => _filter = t)),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Sin movimientos en este periodo.')),
            ),
          for (final t in list)
            Dismissible(
              key: ValueKey(t.id),
              direction: DismissDirection.endToStart,
              background: Container(
                color: kExpense,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.delete, color: Colors.white),
              ),
              confirmDismiss: (_) => confirm(context, '¿Eliminar este movimiento?'),
              onDismissed: (_) => s.deleteTxn(t.id!),
              child: ListTile(
                onTap: () => _openForm(edit: t),
                leading: CircleAvatar(
                    backgroundColor: typeColor(t.type).withValues(alpha: 0.15),
                    child: Icon(typeIcon(t.type), color: typeColor(t.type), size: 20)),
                title: Text(t.note.isNotEmpty ? t.note : t.type.label),
                subtitle: Text(_subtitle(s, t)),
                trailing: Text(
                  '${t.type == TxType.income ? '+' : (t.type == TxType.expense || t.fromIncome ? '-' : '')}${cop(t.amount)}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: typeColor(t.type)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DebtTile extends StatelessWidget {
  final Debt debt;
  const _DebtTile({required this.debt});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final paid = s.paidForDebt(debt.id!);
    final rem = s.remainingDebt(debt);
    final left = debt.installmentValue > 0 ? (rem / debt.installmentValue).ceil() : 0;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(debt.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 4),
        LinearProgressIndicator(
            value: (paid / debt.total).clamp(0.0, 1.0).toDouble(),
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
            color: kDebt),
        const SizedBox(height: 4),
        Text('Pagado ${cop(paid)} de ${cop(debt.total)} · Faltan ${cop(rem)}'),
        if (debt.installments > 0 && debt.installmentValue > 0)
          Text('${debt.installments} cuotas de ${cop(debt.installmentValue)}'
              '${rem > 0 ? ' · ~$left por pagar' : ' · ¡Pagada!'}'),
      ]),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => showDebtSheet(context, existing: debt),
    );
  }
}

class DebtSheet extends StatelessWidget {
  final Debt? existing;
  const DebtSheet({super.key, this.existing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(child: DebtForm(existing: existing)),
      );
}

class DebtForm extends StatefulWidget {
  final Debt? existing;
  const DebtForm({super.key, this.existing});
  @override
  State<DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends State<DebtForm> {
  late final TextEditingController name, total, cuotas, value;

  @override
  void initState() {
    super.initState();
    final d = widget.existing;
    name = TextEditingController(text: d?.name ?? '');
    total = TextEditingController(text: d != null ? '${d.total}' : '');
    cuotas = TextEditingController(text: d != null && d.installments > 0 ? '${d.installments}' : '');
    value = TextEditingController(
        text: d != null && d.installmentValue > 0 ? '${d.installmentValue}' : '');
  }

  @override
  void dispose() {
    for (final c in [name, total, cuotas, value]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final n = name.text.trim();
    final t = parseAmount(total.text);
    final c = int.tryParse(cuotas.text.trim()) ?? 0;
    var v = parseAmount(value.text);
    if (n.isEmpty || t <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Escribe el nombre y el valor total')));
      return;
    }
    if (v == 0 && c > 0) v = (t / c).ceil();
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final e = widget.existing;
    final d = Debt(
      id: e?.id,
      name: n,
      total: t,
      installments: c,
      installmentValue: v,
      createdAt: e?.createdAt ?? DateTime.now(),
    );
    if (e == null) {
      await s.addDebt(d);
    } else {
      await s.updateDebt(d);
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.existing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (e != null) Text('Editar deuda', style: Theme.of(context).textTheme.titleMedium),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Nombre (ej. Tarjeta, Préstamo)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: total,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              prefixText: r'$ ', labelText: 'Valor total de la deuda', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: cuotas,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'N.º de cuotas', helperText: 'Si aplica', border: OutlineInputBorder()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: value,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  prefixText: r'$ ',
                  labelText: 'Valor cuota',
                  helperText: 'Se calcula si lo dejas vacío',
                  border: OutlineInputBorder()),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        FilledButton(onPressed: _save, child: const Text('Guardar deuda')),
        if (e != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar deuda'),
            onPressed: () async {
              final s = context.read<AppState>();
              final nav = Navigator.of(context);
              if (await confirm(context, '¿Eliminar "${e.name}"? Los pagos ya hechos quedan como gastos.')) {
                await s.deleteDebt(e.id!);
                nav.pop();
              }
            },
          ),
      ],
    );
  }
}

enum _Kind { income, expense, saving, debt }

class TxForm extends StatefulWidget {
  final Txn? existing;
  const TxForm({super.key, this.existing});
  @override
  State<TxForm> createState() => _TxFormState();
}

class _TxFormState extends State<TxForm> {
  late _Kind kind;
  final amount = TextEditingController();
  final note = TextEditingController();
  int? categoryId, goalId, budgetItemId, debtId;
  Dest dest = Dest.other;
  bool fromIncome = true;
  late DateTime date;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e == null) {
      kind = _Kind.expense;
      date = DateTime.now();
    } else {
      kind = switch (e.type) {
        TxType.income => _Kind.income,
        TxType.expense => _Kind.expense,
        TxType.saving => _Kind.saving,
      };
      amount.text = '${e.amount}';
      note.text = e.note;
      categoryId = e.categoryId;
      goalId = e.goalId;
      budgetItemId = e.budgetItemId;
      debtId = e.debtId;
      dest = e.dest ?? Dest.other;
      fromIncome = e.fromIncome;
      date = e.date;
    }
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d != null) setState(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final v = parseAmount(amount.text);
    if (v <= 0) {
      _snack('Ingresa un valor mayor a 0');
      return;
    }
    final isExp = kind == _Kind.expense;
    if (isExp && dest == Dest.budget && budgetItemId == null) {
      _snack('Elige el ítem del presupuesto');
      return;
    }
    if (isExp && dest == Dest.debt && debtId == null) {
      _snack('Elige la deuda que estás pagando');
      return;
    }
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final type = switch (kind) {
      _Kind.income => TxType.income,
      _Kind.saving => TxType.saving,
      _ => TxType.expense,
    };
    var n = note.text.trim();
    if (isExp && n.isEmpty) {
      if (dest == Dest.budget) n = s.budgetName(budgetItemId);
      if (dest == Dest.debt) n = 'Pago: ${s.debtName(debtId)}';
    }
    final t = Txn(
      id: widget.existing?.id,
      type: type,
      amount: v,
      categoryId: isExp && dest != Dest.debt ? categoryId : null,
      goalId: kind == _Kind.saving ? goalId : null,
      note: n,
      date: date,
      dest: isExp ? dest : null,
      budgetItemId: isExp && dest == Dest.budget ? budgetItemId : null,
      debtId: isExp && dest == Dest.debt ? debtId : null,
      fromIncome: kind == _Kind.saving ? fromIncome : true,
    );
    if (widget.existing == null) {
      await s.addTxn(t);
    } else {
      await s.updateTxn(t);
    }
    String? warn;
    if (isExp && dest == Dest.budget && budgetItemId != null) {
      final over = s.overBudget(budgetItemId!, date);
      if (over > 0) warn = 'Te pasaste en "${s.budgetName(budgetItemId)}" por ${cop(over)}';
    }
    nav.pop();
    if (warn != null) messenger.showSnackBar(SnackBar(content: Text(warn)));
  }

  List<Widget> _fields(AppState s) {
    final isExp = kind == _Kind.expense;
    final isSav = kind == _Kind.saving;
    return [
      TextField(
        controller: amount,
        autofocus: widget.existing == null,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
            prefixText: r'$ ', labelText: 'Valor', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: note,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nota (opcional)', border: OutlineInputBorder()),
      ),
      if (isExp) ...[
        const SizedBox(height: 12),
        const Text('¿De dónde sale este gasto?'),
        const SizedBox(height: 4),
        SegmentedButton<Dest>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: Dest.budget, label: Text('Presupuesto')),
            ButtonSegment(value: Dest.debt, label: Text('Deuda')),
            ButtonSegment(value: Dest.other, label: Text('Aparte')),
          ],
          selected: {dest},
          onSelectionChanged: (v) => setState(() => dest = v.first),
        ),
        if (dest == Dest.budget) ...[
          const SizedBox(height: 8),
          if (s.budgetItems.isEmpty)
            const Text('Aún no tienes ítems. Créalos en la pestaña Presupuesto.')
          else
            Wrap(spacing: 8, children: [
              for (final i in s.budgetItems)
                ChoiceChip(
                  label: Text(i.name),
                  selected: budgetItemId == i.id,
                  onSelected: (v) => setState(() {
                    budgetItemId = v ? i.id : null;
                    if (v && amount.text.isEmpty) amount.text = '${i.planned}';
                  }),
                ),
            ]),
        ],
        if (dest == Dest.debt) ...[
          const SizedBox(height: 8),
          if (s.debts.isEmpty)
            const Text('Aún no tienes deudas. Créalas con "Deuda" al agregar un movimiento nuevo.')
          else
            Wrap(spacing: 8, children: [
              for (final d in s.debts)
                if (s.remainingDebt(d) > 0 || debtId == d.id)
                  ChoiceChip(
                    label: Text(d.name),
                    selected: debtId == d.id,
                    onSelected: (v) => setState(() {
                      debtId = v ? d.id : null;
                      if (v && amount.text.isEmpty && d.installmentValue > 0) {
                        amount.text = '${d.installmentValue}';
                      }
                    }),
                  ),
            ]),
        ],
        if (dest != Dest.debt) ...[
          const SizedBox(height: 12),
          const Text('Categoría (opcional)'),
          Wrap(spacing: 8, children: [
            for (final c in s.categories)
              ChoiceChip(
                label: Text(c.name),
                selected: categoryId == c.id,
                onSelected: (v) => setState(() => categoryId = v ? c.id : null),
              ),
          ]),
        ],
      ],
      if (isSav) ...[
        const SizedBox(height: 12),
        const Text('¿Este ahorro sale de tus ingresos?'),
        const SizedBox(height: 4),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: true, label: Text('De mis ingresos')),
            ButtonSegment(value: false, label: Text('Ahorro anterior')),
          ],
          selected: {fromIncome},
          onSelectionChanged: (v) => setState(() => fromIncome = v.first),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            fromIncome
                ? 'Se resta de lo que tienes disponible este mes.'
                : 'Ya lo tenías guardado: suma a tu total ahorrado sin restar de este mes.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 12),
        const Text('Categoría de ahorro'),
        if (s.goals.isEmpty)
          const Text('Crea categorías en la pestaña Ahorros (ej. Emergencias, Viaje).')
        else
          Wrap(spacing: 8, children: [
            for (final g in s.goals)
              ChoiceChip(
                label: Text(g.name),
                selected: goalId == g.id,
                onSelected: (v) => setState(() => goalId = v ? g.id : null),
              ),
          ]),
      ],
      const SizedBox(height: 12),
      OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.event),
          label: Text(fechaLarga.format(date))),
      const SizedBox(height: 12),
      FilledButton(onPressed: _save, child: const Text('Guardar')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.existing == null)
              SegmentedButton<_Kind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Kind.income, label: Text('Ingreso')),
                  ButtonSegment(value: _Kind.expense, label: Text('Gasto')),
                  ButtonSegment(value: _Kind.saving, label: Text('Ahorro')),
                  ButtonSegment(value: _Kind.debt, label: Text('Deuda')),
                ],
                selected: {kind},
                onSelectionChanged: (v) => setState(() => kind = v.first),
              )
            else
              Text('Editar movimiento', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (kind == _Kind.debt) const DebtForm() else ..._fields(s),
          ],
        ),
      ),
    );
  }
}

class _CategoriesSheet extends StatefulWidget {
  const _CategoriesSheet();
  @override
  State<_CategoriesSheet> createState() => _CategoriesSheetState();
}

class _CategoriesSheetState extends State<_CategoriesSheet> {
  final ctrl = TextEditingController();
  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Categorías de gasto', style: Theme.of(context).textTheme.titleMedium),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final c in s.categories)
                ListTile(
                  leading: CircleAvatar(radius: 8, backgroundColor: Color(c.color)),
                  title: Text(c.name),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context,
                          '¿Eliminar "${c.name}"? Sus gastos quedarán sin categoría.')) {
                        await s.deleteCategory(c.id!);
                      }
                    },
                  ),
                ),
            ]),
          ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: ctrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nueva categoría'),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_circle),
              onPressed: () async {
                final n = ctrl.text.trim();
                if (n.isEmpty) return;
                await s.addCategory(n);
                ctrl.clear();
              },
            ),
          ]),
        ],
      ),
    );
  }
}
