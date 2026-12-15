enum TxType { income, expense, saving, debt }

extension TxTypeX on TxType {
  String get label => switch (this) {
        TxType.income => 'Ingreso',
        TxType.expense => 'Gasto',
        TxType.saving => 'Ahorro',
        TxType.debt => 'Deuda',
      };
}

class Categoria {
  final int? id;
  final String name;
  final int color;
  const Categoria({this.id, required this.name, required this.color});
  factory Categoria.fromMap(Map<String, Object?> m) =>
      Categoria(id: m['id'] as int, name: m['name'] as String, color: m['color'] as int);
}

class Goal {
  final int? id;
  final String name;
  final int target;
  final DateTime createdAt;
  const Goal({this.id, required this.name, required this.target, required this.createdAt});
  factory Goal.fromMap(Map<String, Object?> m) => Goal(
        id: m['id'] as int,
        name: m['name'] as String,
        target: m['target'] as int,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

class Txn {
  final int? id;
  final TxType type;
  final int amount; // COP, sin decimales
  final int? categoryId;
  final int? goalId;
  final String note;
  final DateTime date;
  const Txn({
    this.id,
    required this.type,
    required this.amount,
    this.categoryId,
    this.goalId,
    this.note = '',
    required this.date,
  });

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int,
        type: TxType.values.byName(m['type'] as String),
        amount: m['amount'] as int,
        categoryId: m['category_id'] as int?,
        goalId: m['goal_id'] as int?,
        note: m['note'] as String,
        date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      );

  Map<String, Object?> toMap() => {
        'type': type.name,
        'amount': amount,
        'category_id': categoryId,
        'goal_id': goalId,
        'note': note,
        'date': date.millisecondsSinceEpoch,
      };
}

class Totals {
  final int income, expense, saving, debt;
  const Totals(this.income, this.expense, this.saving, this.debt);

  factory Totals.of(Iterable<Txn> ts) {
    var i = 0, e = 0, s = 0, d = 0;
    for (final t in ts) {
      switch (t.type) {
        case TxType.income:
          i += t.amount;
        case TxType.expense:
          e += t.amount;
        case TxType.saving:
          s += t.amount;
        case TxType.debt:
          d += t.amount;
      }
    }
    return Totals(i, e, s, d);
  }

  /// Dinero disponible: lo que entra menos todo lo que sale (gasto, ahorro y deuda).
  int get balance => income - expense - saving - debt;
}
