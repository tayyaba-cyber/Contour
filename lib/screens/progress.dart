import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../widgets/common.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});
  @override
  State<ProgressScreen> createState() => _ProgressState();
}

class _ProgressState extends State<ProgressScreen> {
  bool measureTable = false, weightTable = false;

  double _total(Map x) => ['waist', 'belly', 'hips', 'thigh'].fold<double>(0, (sum, f) => sum + ((x[f] as num?)?.toDouble() ?? 0));

  Widget _chart(List<FlSpot> points, {double? targetLine, bool zero = true}) {
    return SizedBox(
      height: 185,
      child: LineChart(
        LineChartData(
          minY: zero ? 0.0 : null,
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(spots: points, isCurved: true, color: pink, barWidth: 3, dotData: const FlDotData(show: true), belowBarData: BarAreaData(show: true, color: pink.withOpacity(0.10))),
          ],
          extraLinesData: targetLine == null ? null : ExtraLinesData(horizontalLines: [HorizontalLine(y: targetLine, color: violet, dashArray: [6, 4])]),
          titlesData: const FlTitlesData(topTitles: AxisTitles(), rightTitles: AxisTitles(), leftTitles: AxisTitles()),
        ),
      ),
    );
  }

  Widget _stat(String title, String value, IconData icon, Color color) => GlassCard(
        padding: const EdgeInsets.all(13),
        child: Row(children: [
          Icon(icon, color: color, size: 25),
          const SizedBox(width: 9),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 10, color: muted)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ])),
        ]),
      );

  Widget _toggle(bool table, ValueChanged<bool> on) => SegmentedButton<bool>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [ButtonSegment(value: false, label: Text('Chart'), icon: Icon(Icons.show_chart, size: 16)), ButtonSegment(value: true, label: Text('Table'), icon: Icon(Icons.table_rows_outlined, size: 16))],
        selected: {table},
        onSelectionChanged: (s) => on(s.first),
      );

  String _d(String iso) => DateFormat('d MMM yy').format(DateTime.parse(iso));
  String _chg(double v, {int dp = 1}) => v == 0 ? '—' : '${v > 0 ? '+' : ''}${v.toStringAsFixed(dp)}';

  Future<void> _confirmDel(String what, VoidCallback onYes) async {
    if (await confirmDialog(context, 'Delete this entry?', 'This $what entry will be removed and your charts will update.')) onYes();
  }

  Widget _row(String date, String value, String change, VoidCallback del) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(flex: 3, child: Text(date, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
          Expanded(flex: 4, child: Text(value, style: const TextStyle(fontSize: 11))),
          Expanded(flex: 2, child: Text(change, style: TextStyle(fontSize: 11, color: pink, fontWeight: FontWeight.w700))),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Delete', onPressed: del, icon: Icon(Icons.delete_outline, color: pink, size: 20)),
        ]),
      );

  Widget _head(String a, String b, String c) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(children: [
          Expanded(flex: 3, child: Text(a, style: const TextStyle(fontSize: 10, color: muted))),
          Expanded(flex: 4, child: Text(b, style: const TextStyle(fontSize: 10, color: muted))),
          Expanded(flex: 2, child: Text(c, style: const TextStyle(fontSize: 10, color: muted))),
          const SizedBox(width: 40),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, child) {
        final measurements = List<Map>.from(store.d['measures']);
        final weights = List<Map>.from(store.d['weights']);
        final lost = measurements.length < 2 ? 0.0 : _total(measurements.first) - _total(measurements.last);
        final measurementDue = measurements.isEmpty || DateTime.now().difference(DateTime.parse(measurements.last['date'])).inDays >= 7;
        final weightDue = weights.isEmpty || DateTime.now().difference(DateTime.parse(weights.last['date'])).inDays >= 14;
        final days = List.generate(7, (i) => store.key(6 - i));

        return ListView(
          padding: const EdgeInsets.fromLTRB(15, 5, 15, 25),
          children: [
            Text('Your progress ✨', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const Text('Celebrate every little win.', style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _stat('Current streak', '${store.streak} days', Icons.local_fire_department, pink)),
              const SizedBox(width: 9),
              Expanded(child: _stat('This week', '${store.weekWins}/7 days', Icons.emoji_events, violet)),
            ]),
            sectionTitle('Calorie journey', subtitle: 'Your real saved daily totals'),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Daily goal · ${store.target} kcal', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                _chart([for (var i = 0; i < days.length; i++) FlSpot(i.toDouble(), store.kcal(days[i]).toDouble())], targetLine: store.target.toDouble()),
              ]),
            ),
            sectionTitle('Body measurements', subtitle: 'Weekly check-ins and personal trends', trailing: _toggle(measureTable, (v) => setState(() => measureTable = v))),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${lost.toStringAsFixed(1)} inches change across recorded check-ins', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(measurementDue ? 'Your weekly check-in is due ♡' : 'Keep logging consistently', style: const TextStyle(color: muted, fontSize: 11)),
                const SizedBox(height: 10),
                if (measureTable && measurements.isEmpty)
                  const Padding(padding: EdgeInsets.all(12), child: Text('No check-ins yet.', style: TextStyle(color: muted)))
                else if (measureTable) ...[
                    _head('Date', 'Waist / Belly / Hips / Thigh', 'Change'),
                    for (var i = measurements.length - 1; i >= 0; i--)
                      _row(
                        _d('${measurements[i]['date']}'),
                        '${measurements[i]['waist']} / ${measurements[i]['belly']} / ${measurements[i]['hips']} / ${measurements[i]['thigh']}',
                        i == 0 ? '—' : _chg(_total(measurements[i]) - _total(measurements[i - 1])),
                        () => _confirmDel('measurement', () => store.delMeasure(i)),
                      ),
                  ]
                else if (measurements.length > 1)
                  _chart([for (var i = 0; i < measurements.length; i++) FlSpot(i.toDouble(), _total(measurements[i]))])
                else
                  const Padding(padding: EdgeInsets.all(12), child: Text('Add at least two check-ins to see your measurement chart.', style: TextStyle(color: muted))),
              ]),
            ),
            const SizedBox(height: 9),
            FilledButton.icon(
              icon: const Icon(Icons.straighten),
              label: const Text('Weekly inch check-in'),
              onPressed: () async {
                final values = await promptFields(context, 'Measurements (inches)', ['Natural waist', 'Lower belly (navel)', 'Hips', 'Thigh', 'Face / chin notes']);
                if (values == null) return;
                double parse(String v) => double.tryParse(v) ?? 0;
                store.addMeasure({'waist': parse(values[0]), 'belly': parse(values[1]), 'hips': parse(values[2]), 'thigh': parse(values[3]), 'notes': values[4]});
              },
            ),
            sectionTitle('Weight tracking', subtitle: 'Only your recorded entries appear here', trailing: _toggle(weightTable, (v) => setState(() => weightTable = v))),
            OutlinedButton.icon(
              icon: const Icon(Icons.monitor_weight_outlined),
              label: Text(weightDue ? 'Log weight (check-in due)' : 'Log weight'),
              onPressed: () async {
                final values = await promptFields(context, 'Weight', ['Weight in kg']);
                if (values == null) return;
                final kg = double.tryParse(values[0]);
                if (kg != null && kg > 0) store.addWeight(kg);
              },
            ),
            const SizedBox(height: 9),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (weights.isNotEmpty) Text('Latest recorded weight: ${weights.last['kg']} kg', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (weights.length > 1) Text('Change since first entry: ${_chg(((weights.last['kg'] as num) - (weights.first['kg'] as num)).toDouble())} kg', style: const TextStyle(color: muted, fontSize: 11)),
                const SizedBox(height: 8),
                if (weights.isEmpty)
                  const Text('No weight entries yet.', style: TextStyle(color: muted))
                else if (weightTable) ...[
                  _head('Date', 'Weight', 'Change'),
                  for (var i = weights.length - 1; i >= 0; i--)
                    _row(
                      _d('${weights[i]['date']}'),
                      '${weights[i]['kg']} kg',
                      i == 0 ? '—' : _chg(((weights[i]['kg'] as num) - (weights[i - 1]['kg'] as num)).toDouble()),
                      () => _confirmDel('weight', () => store.delWeight(i)),
                    ),
                ] else if (weights.length > 1)
                  _chart([for (var i = 0; i < weights.length; i++) FlSpot(i.toDouble(), (weights[i]['kg'] as num).toDouble())], zero: false)
                else
                  const Text('Add at least two weights to see your chart.', style: TextStyle(color: muted)),
              ]),
            ),
          ],
        );
      },
    );
  }
}
