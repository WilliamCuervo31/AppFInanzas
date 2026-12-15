import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'finance_math.dart';
import 'models.dart';

final _num = NumberFormat('#,##0', 'es_CO');
String _m(int v) => '\$${_num.format(v)}';

Future<Uint8List> buildStatementPdf({
  required String periodLabel,
  required List<Txn> txns,
  required String Function(int?) catName,
}) async {
  final doc = pw.Document();
  final t = Totals.of(txns);
  final df = DateFormat('dd/MM/yyyy');
  final cats = ranked(expenseByCategory(txns));
  final sorted = [...txns]..sort((a, b) => a.date.compareTo(b.date));
  final h2 = pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (ctx) => [
      pw.Text('Extracto financiero',
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Text('Periodo: $periodLabel'),
      pw.Text('Generado: ${df.format(DateTime.now())}'),
      pw.SizedBox(height: 16),
      pw.Text('Resumen', style: h2),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Concepto', 'Valor'],
        data: [
          ['Ingresos', _m(t.income)],
          ['Gastos', _m(t.expense)],
          ['Ahorro', _m(t.saving)],
          ['Pago de deudas', _m(t.debt)],
          ['Balance (disponible)', _m(t.balance)],
        ],
        cellAlignments: {1: pw.Alignment.centerRight},
      ),
      pw.SizedBox(height: 16),
      pw.Text('Gastos por categoria', style: h2),
      pw.SizedBox(height: 6),
      if (cats.isEmpty)
        pw.Text('Sin gastos en el periodo.')
      else
        pw.TableHelper.fromTextArray(
          headers: ['Categoria', 'Valor', '%'],
          data: [
            for (final e in cats)
              [
                catName(e.key),
                _m(e.value),
                '${t.expense > 0 ? (e.value / t.expense * 100).round() : 0}%'
              ]
          ],
          cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
        ),
      pw.SizedBox(height: 16),
      pw.Text('Movimientos', style: h2),
      pw.SizedBox(height: 6),
      if (sorted.isEmpty)
        pw.Text('Sin movimientos en el periodo.')
      else
        pw.TableHelper.fromTextArray(
          headers: ['Fecha', 'Tipo', 'Detalle', 'Valor'],
          data: [
            for (final x in sorted)
              [
                df.format(x.date),
                x.type.label,
                x.note.isNotEmpty
                    ? x.note
                    : (x.type == TxType.expense ? catName(x.categoryId) : ''),
                '${x.type == TxType.income ? '+' : '-'}${_m(x.amount)}',
              ]
          ],
          cellAlignments: {3: pw.Alignment.centerRight},
        ),
    ],
  ));
  return doc.save();
}
