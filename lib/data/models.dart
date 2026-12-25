enum TxType { income, expense, saving }

extension TxTypeX on TxType {
  String get label => switch (this) {
        TxType.income => 'Ingreso',
        TxType.expense => 'Gasto',
        TxType.saving => 'Ahorro',
      };
}

/// De dónde sale un gasto.
enum Dest { budget, debt, other }

class Categoria {
  final int? id;
  final String name;
  final int color;
  const Categoria({this.id, required this.name, required this.color});
  factory Categoria.fromMap(Map<String, Object?> m) =>
      Categoria(id: m['id'] as int, name: m['name'] as String, color: m['color'] as int);
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'color': color};
}

/// Categoría de ahorro. [target] = 0 significa "sin monto objetivo".
class Goal {
  final int? id;
  final String name;
  final int target;
  final DateTime createdAt;
  const Goal({this.id, required this.name, this.target = 0, required this.createdAt});
  factory Goal.fromMap(Map<String, Object?> m) => Goal(
        id: m['id'] as int,
        name: m['name'] as String,
        target: (m['target'] as int?) ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'target': target,
        'created_at': createdAt.millisecondsSinceEpoch,
      };
}

class Debt {
  final int? id;
  final String name;
  final int total;
  final int installments; // 0 = sin cuotas definidas
  final int installmentValue; // 0 = sin cuota definida
  final DateTime createdAt;
  const Debt({
    this.id,
    required this.name,
    required this.total,
    this.installments = 0,
    this.installmentValue = 0,
    required this.createdAt,
  });
  factory Debt.fromMap(Map<String, Object?> m) => Debt(
        id: m['id'] as int,
        name: m['name'] as String,
        total: m['total'] as int,
        installments: (m['installments'] as int?) ?? 0,
        installmentValue: (m['installment_value'] as int?) ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'total': total,
        'installments': installments,
        'installment_value': installmentValue,
        'created_at': createdAt.millisecondsSinceEpoch,
      };
}

class BudgetItem {
  final int? id;
  final String name;
  final int planned;
  const BudgetItem({this.id, required this.name, required this.planned});
  factory BudgetItem.fromMap(Map<String, Object?> m) =>
      BudgetItem(id: m['id'] as int, name: m['name'] as String, planned: m['planned'] as int);
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'planned': planned};
}

class Txn {
  final int? id;
  final TxType type;
  final int amount; // COP, sin decimales
  final int? categoryId; // categoría de gasto
  final int? goalId; // categoría de ahorro
  final String note;
  final DateTime date;
  final Dest? dest; // solo gastos
  final int? budgetItemId;
  final int? debtId;
  final bool fromIncome; // solo ahorros: false = ahorro anterior
  const Txn({
    this.id,
    required this.type,
    required this.amount,
    this.categoryId,
    this.goalId,
    this.note = '',
    required this.date,
    this.dest,
    this.budgetItemId,
    this.debtId,
    this.fromIncome = true,
  });

  Txn copyWith({
    int? id,
    int? amount,
    Dest? dest,
    bool clearCategory = false,
    bool clearGoal = false,
    bool clearBudget = false,
    bool clearDebt = false,
  }) =>
      Txn(
        id: id ?? this.id,
        type: type,
        amount: amount ?? this.amount,
        categoryId: clearCategory ? null : categoryId,
        goalId: clearGoal ? null : goalId,
        note: note,
        date: date,
        dest: dest ?? this.dest,
        budgetItemId: clearBudget ? null : budgetItemId,
        debtId: clearDebt ? null : debtId,
        fromIncome: fromIncome,
      );

  factory Txn.fromMap(Map<String, Object?> m) {
    final raw = m['type'] as String;
    final legacyDebt = raw == 'debt'; // versión anterior: el pago de deuda era un tipo
    var note = (m['note'] as String?) ?? '';
    if (legacyDebt && note.isEmpty) note = 'Pago de deuda';
    return Txn(
      id: m['id'] as int?,
      type: legacyDebt ? TxType.expense : TxType.values.byName(raw),
      amount: m['amount'] as int,
      categoryId: m['category_id'] as int?,
      goalId: m['goal_id'] as int?,
      note: note,
      date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      dest: m['dest'] != null
          ? Dest.values.byName(m['dest'] as String)
          : (legacyDebt ? Dest.other : null),
      budgetItemId: m['budget_item_id'] as int?,
      debtId: m['debt_id'] as int?,
      fromIncome: (m['from_income'] as bool?) ?? true,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'category_id': categoryId,
        'goal_id': goalId,
        'note': note,
        'date': date.millisecondsSinceEpoch,
        'dest': dest?.name,
        'budget_item_id': budgetItemId,
        'debt_id': debtId,
        'from_income': fromIncome,
      };
}

class Totals {
  final int income, expense, saving, debt, savingOld;

  /// [expense] ya incluye los pagos de deuda; [debt] es solo informativo.
  /// [saving] es el ahorro que sale de los ingresos; [savingOld] el ahorro anterior.
  const Totals(this.income, this.expense, this.saving, this.debt, this.savingOld);

  factory Totals.of(Iterable<Txn> ts) {
    var i = 0, e = 0, s = 0, d = 0, o = 0;
    for (final t in ts) {
      switch (t.type) {
        case TxType.income:
          i += t.amount;
        case TxType.expense:
          e += t.amount;
          if (t.debtId != null) d += t.amount;
        case TxType.saving:
          if (t.fromIncome) {
            s += t.amount;
          } else {
            o += t.amount;
          }
      }
    }
    return Totals(i, e, s, d, o);
  }

  /// Dinero disponible: ingresos menos gastos (con deudas) menos ahorro que sale de ingresos.
  int get balance => income - expense - saving;
  int get savedTotal => saving + savingOld;
}
