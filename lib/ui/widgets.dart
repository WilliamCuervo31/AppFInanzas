import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/utils.dart';

const kIncome = Color(0xFF4ADE80);
const kExpense = Color(0xFFF87171);
const kSaving = Color(0xFFA78BFA);
const kDebt = Color(0xFFFBBF24);

Color typeColor(TxType t) => switch (t) {
      TxType.income => kIncome,
      TxType.expense => kExpense,
      TxType.saving => kSaving,
    };

IconData typeIcon(TxType t) => switch (t) {
      TxType.income => Icons.south_west,
      TxType.expense => Icons.north_east,
      TxType.saving => Icons.savings_outlined,
    };

Future<int?> askAmount(BuildContext context, String title,
    {int initial = 0, String hint = 'Valor', bool money = true}) {
  final c = TextEditingController(text: initial > 0 ? '$initial' : '');
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(prefixText: money ? r'$ ' : null, labelText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, parseAmount(c.text)),
            child: const Text('Guardar')),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String msg, {String action = 'Eliminar'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return r ?? false;
}

Future<({String name, int amount})?> askNameAmount(
  BuildContext context,
  String title, {
  String name = '',
  int amount = 0,
  String nameLabel = 'Nombre',
  String amountLabel = 'Valor',
}) async {
  final n = TextEditingController(text: name);
  final a = TextEditingController(text: amount > 0 ? '$amount' : '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
            controller: n,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: nameLabel)),
        TextField(
            controller: a,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(prefixText: r'$ ', labelText: amountLabel)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
      ],
    ),
  );
  if (ok != true || n.text.trim().isEmpty) return null;
  return (name: n.text.trim(), amount: parseAmount(a.text));
}

class MonthBar extends StatelessWidget {
  const MonthBar({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => s.setPeriod(s.period.shift(-1))),
        Flexible(
          child: Text(s.period.label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => s.setPeriod(s.period.shift(1))),
      ],
    );
  }
}

class StatCard extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final IconData icon;
  const StatCard(
      {super.key, required this.label, required this.value, required this.color, required this.icon});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(label, style: Theme.of(context).textTheme.labelLarge),
            ]),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(cop(value),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                  child: Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600))),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class MetricRow extends StatelessWidget {
  final String label, value;
  final Color? color;
  const MetricRow(this.label, this.value, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      );
}

/// Dona sin dependencias externas.
class DonutChart extends StatelessWidget {
  final List<double> values;
  final List<Color> colors;
  final double size;
  const DonutChart({super.key, required this.values, required this.colors, this.size = 150});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _DonutPainter(values, colors));
}

class _DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  _DonutPainter(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold(0.0, (a, b) => a + b);
    final stroke = size.width * 0.2;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    Paint p(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = c;
    canvas.drawArc(rect, 0, 2 * pi, false, p(Colors.grey.withValues(alpha: 0.15)));
    if (total <= 0) return;
    var start = -pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * pi;
      canvas.drawArc(rect, start, sweep, false, p(colors[i % colors.length]));
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

/// Barras simples hechas con widgets (sin dependencias).
class BarsChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color color;
  final double height;
  const BarsChart(
      {super.key, required this.values, required this.labels, required this.color, this.height = 150});
  @override
  Widget build(BuildContext context) {
    final maxV = values.fold(0.0, max);
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        final h = c.maxHeight - 18;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: maxV <= 0 ? 0 : max(values[i] / maxV * h, values[i] > 0 ? 2 : 0),
                        decoration: BoxDecoration(
                            color: color, borderRadius: BorderRadius.circular(3)),
                      ),
                      SizedBox(
                        height: 18,
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(labels[i], style: const TextStyle(fontSize: 10))),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}
