import 'package:intl/intl.dart';

final NumberFormat _cop =
    NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0);
String cop(num v) => _cop.format(v);
String pct(double v) => '${(v * 100).round()}%';
int parseAmount(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

const _meses = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
];
String nombreMes(int m) => _meses[(m - 1) % 12];
String mesCorto(int m) => nombreMes(m).substring(0, 3);

final DateFormat fechaCorta = DateFormat('d MMM', 'es_CO');
final DateFormat fechaLarga = DateFormat('d MMM yyyy', 'es_CO');

const kPalette = <int>[
  0xFFE57373, 0xFF64B5F6, 0xFFBA68C8, 0xFFFFB74D, 0xFF4DB6AC,
  0xFFF06292, 0xFF90A4AE, 0xFFAED581, 0xFF7986CB, 0xFFA1887F,
];

/// Un "mes financiero": empieza el día [startDay] y termina (exclusivo) el
/// mismo día del mes siguiente. Con startDay = 1 es el mes calendario.
class Period {
  final int year, month, startDay;
  const Period(this.year, this.month, this.startDay);

  factory Period.containing(DateTime d, int startDay) {
    final a = d.day < startDay ? DateTime(d.year, d.month - 1) : DateTime(d.year, d.month);
    return Period(a.year, a.month, startDay);
  }

  DateTime get start => DateTime(year, month, startDay);
  DateTime get end => DateTime(year, month + 1, startDay);
  int get days => end.difference(start).inDays;
  int get index => year * 12 + month;

  Period shift(int n) {
    final a = DateTime(year, month + n);
    return Period(a.year, a.month, startDay);
  }

  String get label => startDay == 1
      ? '${nombreMes(month)} $year'
      : '${nombreMes(month)} $year (desde el $startDay)';

  @override
  bool operator ==(Object o) =>
      o is Period && o.year == year && o.month == month && o.startDay == startDay;
  @override
  int get hashCode => Object.hash(year, month, startDay);
}
