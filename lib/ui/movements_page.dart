import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/utils.dart';
import 'widgets.dart';

class MovementsPage extends StatefulWidget {
  const MovementsPage({super.key});
  @override
  State<MovementsPage> createState() => _MovementsPageState();
}

class _MovementsPageState extends State<MovementsPage> {
  TxType? _filter;

  void _openForm() => showModalBottomSheet(
      context: context, isScrollControlled: true, builder: (_) => const TxForm());

  void _openCategories() => showModalBottomSheet(
      context: context, isScrollControlled: true, builder: (_) => const _CategoriesSheet());

  Future<void> _editGoal() async {
    final s = context.read<AppState>();
    final v = await askAmount(context, 'Meta de ahorro mensual',
        initial: s.monthlySavingGoal, hint: 'Cuánto quieres ahorrar al mes');
    if (v != null) await s.setSetting('monthly_saving', '$v');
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
            tooltip: 'Categorías',
            onPressed: _openCategories),
      ]),
      floatingActionButton:
          FloatingActionButton.extended(onPressed: _openForm, icon: const Icon(Icons.add), label: const Text('Nuevo')),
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
                leading: CircleAvatar(
                    backgroundColor: typeColor(t.type).withValues(alpha: 0.15),
                    child: Icon(typeIcon(t.type), color: typeColor(t.type), size: 20)),
                title: Text(t.note.isNotEmpty ? t.note : (t.type == TxType.expense ? s.catName(t.categoryId) : t.type.label)),
                subtitle: Text(
                    '${t.type == TxType.expense ? '${s.catName(t.categoryId)} · ' : ''}${fechaCorta.format(t.date)}'),
                trailing: Text(
                  '${t.type == TxType.income ? '+' : '-'}${cop(t.amount)}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: typeColor(t.type)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class TxForm extends StatefulWidget {
  const TxForm({super.key});
  @override
  State<TxForm> createState() => _TxFormState();
}

class _TxFormState extends State<TxForm> {
  TxType type = TxType.expense;
  final amount = TextEditingController();
  final note = TextEditingController();
  int? categoryId;
  int? goalId;
  DateTime date = DateTime.now();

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

  Future<void> _save() async {
    final v = parseAmount(amount.text);
    if (v <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Ingresa un valor mayor a 0')));
      return;
    }
    final s = context.read<AppState>();
    await s.addTxn(Txn(
      type: type,
      amount: v,
      categoryId: type == TxType.expense ? categoryId : null,
      goalId: type == TxType.saving ? goalId : null,
      note: note.text.trim(),
      date: date,
    ));
    if (mounted) Navigator.pop(context);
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
            SegmentedButton<TxType>(
              showSelectedIcon: false,
              segments: [for (final t in TxType.values) ButtonSegment(value: t, label: Text(t.label))],
              selected: {type},
              onSelectionChanged: (v) => setState(() => type = v.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(prefixText: r'$ ', labelText: 'Valor', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                  labelText: type == TxType.debt ? 'Detalle (ej. cuota tarjeta)' : 'Nota (opcional)',
                  border: const OutlineInputBorder()),
            ),
            if (type == TxType.expense) ...[
              const SizedBox(height: 12),
              const Text('Categoría'),
              Wrap(spacing: 8, children: [
                for (final c in s.categories)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: categoryId == c.id,
                    onSelected: (v) => setState(() => categoryId = v ? c.id : null),
                  ),
              ]),
            ],
            if (type == TxType.saving && s.goals.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('¿Para qué meta? (opcional)'),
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
