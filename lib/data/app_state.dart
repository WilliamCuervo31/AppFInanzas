import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'utils.dart';

const _defaultCategories = [
  ('Alimentación', 0xFFE57373),
  ('Transporte', 0xFF64B5F6),
  ('Vivienda', 0xFFBA68C8),
  ('Servicios', 0xFFFFB74D),
  ('Salud', 0xFF4DB6AC),
  ('Ocio', 0xFFF06292),
  ('Otros', 0xFF90A4AE),
];

const _storeKey = 'finanzas_data_v1';

/// Una fila del presupuesto del mes: un ítem propio o la cuota de una deuda.
class BudgetRow {
  final String title;
  final int planned, spent;
  final int? itemId, debtId;
  final String? subtitle;
  const BudgetRow({
    required this.title,
    required this.planned,
    required this.spent,
    this.itemId,
    this.debtId,
    this.subtitle,
  });
  bool get done => planned > 0 && spent >= planned;
  int get over => spent > planned ? spent - planned : 0;
}

class AppState extends ChangeNotifier {
  late final SharedPreferences _prefs;
  int _nextId = 1;
  List<Categoria> categories = [];
  List<Goal> goals = []; // categorías de ahorro
  List<Debt> debts = [];
  List<BudgetItem> budgetItems = [];
  List<Txn> txns = []; // ordenados por fecha desc
  final Map<String, String> _settings = {};
  late Period period;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs.getString(_storeKey);
    if (raw == null) {
      categories = [
        for (final c in _defaultCategories) Categoria(id: _nextId++, name: c.$1, color: c.$2)
      ];
      await _save();
    } else {
      _load(jsonDecode(raw) as Map<String, dynamic>);
    }
    period = currentPeriod;
  }

  // ---- Persistencia ----
  Map<String, dynamic> toJson() => {
        'nextId': _nextId,
        'categories': [for (final c in categories) c.toMap()],
        'goals': [for (final g in goals) g.toMap()],
        'debts': [for (final d in debts) d.toMap()],
        'budget': [for (final b in budgetItems) b.toMap()],
        'txns': [for (final t in txns) t.toMap()],
        'settings': _settings,
      };

  List<T> _list<T>(Object? raw, T Function(Map<String, Object?>) f) =>
      [for (final m in (raw as List? ?? const [])) f(Map<String, Object?>.from(m as Map))];

  void _load(Map<String, dynamic> j) {
    final cats = _list(j['categories'], Categoria.fromMap);
    final gs = _list(j['goals'], Goal.fromMap);
    final ds = _list(j['debts'], Debt.fromMap);
    final bs = _list(j['budget'], BudgetItem.fromMap);
    final ts = _list(j['txns'], Txn.fromMap);
    categories = cats;
    goals = gs;
    debts = ds;
    budgetItems = bs;
    txns = ts;
    _nextId = (j['nextId'] as int?) ?? 1;
    _settings
      ..clear()
      ..addAll(Map<String, String>.from((j['settings'] as Map?) ?? {}));
    _sortTxns();
  }

  void _sortTxns() {
    txns.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : (b.id ?? 0).compareTo(a.id ?? 0);
    });
  }

  Future<void> _save() => _prefs.setString(_storeKey, jsonEncode(toJson()));

  Future<void> _commit() async {
    await _save();
    notifyListeners();
  }

  String exportJson() => jsonEncode(toJson());

  /// Reemplaza todos los datos por los del respaldo. Lanza si el texto no es válido.
  Future<void> importJson(String raw) async {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final backup = jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>;
    try {
      _load(j);
    } catch (_) {
      _load(backup);
      rethrow;
    }
    await _save();
    period = currentPeriod;
    notifyListeners();
  }

  // ---- Ajustes ----
  int get startDay => (int.tryParse(_settings['start_day'] ?? '') ?? 1).clamp(1, 28).toInt();
  int get monthlySavingGoal => int.tryParse(_settings['monthly_saving'] ?? '') ?? 0;
  int get annualSavingGoal =>
      int.tryParse(_settings['annual_saving'] ?? '') ?? monthlySavingGoal * 12;
  Period get currentPeriod => Period.containing(DateTime.now(), startDay);

  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
    if (key == 'start_day') period = currentPeriod;
    await _commit();
  }

  void setPeriod(Period p) {
    period = p;
    notifyListeners();
  }

  // ---- Consultas ----
  Iterable<Txn> inRange(DateTime s, DateTime e) =>
      txns.where((t) => !t.date.isBefore(s) && t.date.isBefore(e));
  List<Txn> inPeriod(Period p) => inRange(p.start, p.end).toList();
  Totals get allTime => Totals.of(txns);

  /// Todo lo ahorrado en una categoría (ahorro anterior + de ingresos).
  int savedForGoal(int id) => txns
      .where((t) => t.type == TxType.saving && t.goalId == id)
      .fold(0, (a, t) => a + t.amount);

  Categoria? cat(int? id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  String catName(int? id) {
    if (id == -1) return 'Pago de deudas';
    return cat(id)?.name ?? 'Sin categoría';
  }

  String goalName(int? id) {
    for (final g in goals) {
      if (g.id == id) return g.name;
    }
    return 'General';
  }

  String budgetName(int? id) {
    for (final b in budgetItems) {
      if (b.id == id) return b.name;
    }
    return 'Presupuesto';
  }

  String debtName(int? id) {
    for (final d in debts) {
      if (d.id == id) return d.name;
    }
    return 'Deuda';
  }

  DateTime dateInPeriod(Period p) {
    final now = DateTime.now();
    if (!now.isBefore(p.start) && now.isBefore(p.end)) return now;
    return DateTime(p.start.year, p.start.month, p.start.day, 12);
  }

  // ---- Deudas ----
  int paidForDebt(int id) => txns
      .where((t) => t.type == TxType.expense && t.debtId == id)
      .fold(0, (a, t) => a + t.amount);
  int remainingDebt(Debt d) => max(0, d.total - paidForDebt(d.id!));
  int get totalDebtRemaining => debts.fold(0, (a, d) => a + remainingDebt(d));
  int paidDebtInPeriod(int id, Period p) => inPeriod(p)
      .where((t) => t.type == TxType.expense && t.debtId == id)
      .fold(0, (a, t) => a + t.amount);

  // ---- Presupuesto ----
  int spentOnItem(int itemId, Period p) => inPeriod(p)
      .where((t) => t.type == TxType.expense && t.budgetItemId == itemId)
      .fold(0, (a, t) => a + t.amount);

  List<BudgetRow> budgetRows(Period p) {
    final rows = <BudgetRow>[
      for (final i in budgetItems)
        BudgetRow(
            title: i.name, planned: i.planned, spent: spentOnItem(i.id!, p), itemId: i.id),
    ];
    for (final d in debts) {
      if (d.installmentValue <= 0) continue;
      final paid = paidDebtInPeriod(d.id!, p);
      final rem = remainingDebt(d);
      if (rem <= 0 && paid <= 0) continue;
      rows.add(BudgetRow(
        title: 'Cuota: ${d.name}',
        planned: min(d.installmentValue, rem + paid),
        spent: paid,
        debtId: d.id,
        subtitle: 'Falta por pagar de la deuda: ${cop(rem)}',
      ));
    }
    return rows;
  }

  /// Cuotas de deudas que se esperan el mes siguiente.
  int get nextMonthDebtCuotas => debts.fold(0, (a, d) {
        if (d.installmentValue <= 0) return a;
        final rem = remainingDebt(d);
        return a + (rem > 0 ? min(d.installmentValue, rem) : 0);
      });

  /// Cuánto se pasó (o 0) un ítem del presupuesto en el mes de [date].
  int overBudget(int itemId, DateTime date) {
    final p = Period.containing(date, startDay);
    for (final i in budgetItems) {
      if (i.id == itemId) {
        final over = spentOnItem(itemId, p) - i.planned;
        return over > 0 ? over : 0;
      }
    }
    return 0;
  }

  // ---- Movimientos ----
  Future<void> addTxn(Txn t) async {
    txns = [...txns, t.copyWith(id: _nextId++)];
    _sortTxns();
    await _commit();
  }

  Future<void> updateTxn(Txn t) async {
    txns = [for (final x in txns) x.id == t.id ? t : x];
    _sortTxns();
    await _commit();
  }

  Future<void> deleteTxn(int id) async {
    txns = txns.where((t) => t.id != id).toList();
    await _commit();
  }

  Future<void> deleteTxns(Iterable<int> ids) async {
    final set = ids.toSet();
    txns = txns.where((t) => !set.contains(t.id)).toList();
    await _commit();
  }

  /// Quita los pagos de una fila del presupuesto en un mes.
  Future<void> removeRowPayments(BudgetRow r, Period p) => deleteTxns(inPeriod(p)
      .where((t) =>
          t.type == TxType.expense &&
          ((r.itemId != null && t.budgetItemId == r.itemId) ||
              (r.debtId != null && t.debtId == r.debtId)))
      .map((t) => t.id!));

  // ---- Categorías de gasto ----
  Future<void> addCategory(String name) async {
    final color = kPalette[categories.length % kPalette.length];
    categories = [...categories, Categoria(id: _nextId++, name: name, color: color)];
    await _commit();
  }

  Future<void> deleteCategory(int id) async {
    categories = categories.where((c) => c.id != id).toList();
    txns = [for (final t in txns) t.categoryId == id ? t.copyWith(clearCategory: true) : t];
    await _commit();
  }

  // ---- Categorías de ahorro ----
  Future<void> addGoal(String name, int target) async {
    goals = [...goals, Goal(id: _nextId++, name: name, target: target, createdAt: DateTime.now())];
    await _commit();
  }

  Future<void> updateGoal(Goal g) async {
    goals = [for (final x in goals) x.id == g.id ? g : x];
    await _commit();
  }

  Future<void> deleteGoal(int id) async {
    goals = goals.where((g) => g.id != id).toList();
    txns = [for (final t in txns) t.goalId == id ? t.copyWith(clearGoal: true) : t];
    await _commit();
  }

  // ---- Deudas (CRUD) ----
  Future<void> addDebt(Debt d) async {
    debts = [
      ...debts,
      Debt(
        id: _nextId++,
        name: d.name,
        total: d.total,
        installments: d.installments,
        installmentValue: d.installmentValue,
        createdAt: d.createdAt,
      )
    ];
    await _commit();
  }

  Future<void> updateDebt(Debt d) async {
    debts = [for (final x in debts) x.id == d.id ? d : x];
    await _commit();
  }

  Future<void> deleteDebt(int id) async {
    debts = debts.where((d) => d.id != id).toList();
    txns = [
      for (final t in txns)
        t.debtId == id ? t.copyWith(clearDebt: true, dest: Dest.other) : t
    ];
    await _commit();
  }

  // ---- Ítems del presupuesto (CRUD) ----
  Future<void> addBudgetItem(String name, int planned) async {
    budgetItems = [...budgetItems, BudgetItem(id: _nextId++, name: name, planned: planned)];
    await _commit();
  }

  Future<void> updateBudgetItem(BudgetItem b) async {
    budgetItems = [for (final x in budgetItems) x.id == b.id ? b : x];
    await _commit();
  }

  Future<void> deleteBudgetItem(int id) async {
    budgetItems = budgetItems.where((b) => b.id != id).toList();
    txns = [
      for (final t in txns)
        t.budgetItemId == id ? t.copyWith(clearBudget: true, dest: Dest.other) : t
    ];
    await _commit();
  }
}
