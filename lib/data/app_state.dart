import 'dart:convert';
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

class AppState extends ChangeNotifier {
  late final SharedPreferences _prefs;
  int _nextId = 1;
  List<Categoria> categories = [];
  List<Goal> goals = [];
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
        'categories': [
          for (final c in categories) {'id': c.id, 'name': c.name, 'color': c.color}
        ],
        'goals': [
          for (final g in goals)
            {
              'id': g.id,
              'name': g.name,
              'target': g.target,
              'created_at': g.createdAt.millisecondsSinceEpoch
            }
        ],
        'txns': [
          for (final t in txns) {...t.toMap(), 'id': t.id}
        ],
        'settings': _settings,
      };

  void _load(Map<String, dynamic> j) {
    final cats = (j['categories'] as List)
        .map((m) => Categoria.fromMap(Map<String, Object?>.from(m as Map)))
        .toList();
    final gs = (j['goals'] as List)
        .map((m) => Goal.fromMap(Map<String, Object?>.from(m as Map)))
        .toList();
    final ts = (j['txns'] as List)
        .map((m) => Txn.fromMap(Map<String, Object?>.from(m as Map)))
        .toList();
    categories = cats;
    goals = gs;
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

  String exportJson() => jsonEncode(toJson());

  /// Reemplaza todos los datos por los del respaldo. Lanza si el texto no es válido.
  Future<void> importJson(String raw) async {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final backup = toJson();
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
    await _save();
    notifyListeners();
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
  int savedForGoal(int id) => txns
      .where((t) => t.type == TxType.saving && t.goalId == id)
      .fold(0, (a, t) => a + t.amount);
  Categoria? cat(int? id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  String catName(int? id) => cat(id)?.name ?? 'Sin categoría';

  // ---- Movimientos ----
  Future<void> addTxn(Txn t) async {
    txns = [
      ...txns,
      Txn(
        id: _nextId++,
        type: t.type,
        amount: t.amount,
        categoryId: t.categoryId,
        goalId: t.goalId,
        note: t.note,
        date: t.date,
      )
    ];
    _sortTxns();
    await _save();
    notifyListeners();
  }

  Future<void> deleteTxn(int id) async {
    txns = txns.where((t) => t.id != id).toList();
    await _save();
    notifyListeners();
  }

  Txn _detach(Txn t, {bool category = false, bool goal = false}) => Txn(
        id: t.id,
        type: t.type,
        amount: t.amount,
        categoryId: category ? null : t.categoryId,
        goalId: goal ? null : t.goalId,
        note: t.note,
        date: t.date,
      );

  // ---- Categorías ----
  Future<void> addCategory(String name) async {
    final color = kPalette[categories.length % kPalette.length];
    categories = [...categories, Categoria(id: _nextId++, name: name, color: color)];
    await _save();
    notifyListeners();
  }

  Future<void> deleteCategory(int id) async {
    categories = categories.where((c) => c.id != id).toList();
    txns = [for (final t in txns) t.categoryId == id ? _detach(t, category: true) : t];
    await _save();
    notifyListeners();
  }

  // ---- Metas ----
  Future<void> addGoal(String name, int target) async {
    goals = [
      ...goals,
      Goal(id: _nextId++, name: name, target: target, createdAt: DateTime.now())
    ];
    await _save();
    notifyListeners();
  }

  Future<void> deleteGoal(int id) async {
    goals = goals.where((g) => g.id != id).toList();
    txns = [for (final t in txns) t.goalId == id ? _detach(t, goal: true) : t];
    await _save();
    notifyListeners();
  }
}
