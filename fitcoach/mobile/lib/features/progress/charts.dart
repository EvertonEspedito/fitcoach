import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';

/// Um ponto de gráfico com a data que aparece no eixo.
typedef DatedValue = ({DateTime date, double value});

Widget _label(TitleMeta meta, String text) =>
    SideTitleWidget(meta: meta, child: Text(text, style: const TextStyle(fontSize: 10)));

FlTitlesData _titles(List<DatedValue> points) {
  // No máximo cerca de cinco datas, para não se sobreporem.
  final step = (points.length / 5).ceil();
  return FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 48,
        getTitlesWidget: (value, meta) => _label(meta, meta.formattedValue),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 28,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final index = value.round();
          final visible = value == index.toDouble() &&
              index >= 0 &&
              index < points.length &&
              index % step == 0;
          return _label(meta, visible ? formatShortDate(points[index].date) : '');
        },
      ),
    ),
  );
}

/// Os números também aparecem em texto para leitores de tela.
String _describe(List<DatedValue> points, String unit) => points
    .map((point) => '${formatShortDate(point.date)}: ${formatNumber(point.value)} $unit')
    .join('; ');

class BarSeriesChart extends StatelessWidget {
  const BarSeriesChart({super.key, required this.points, required this.unit});

  final List<DatedValue> points;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: _describe(points, unit),
      child: SizedBox(
        height: 220,
        child: BarChart(
          BarChartData(
            titlesData: _titles(points),
            borderData: FlBorderData(show: false),
            gridData: const FlGridData(drawVerticalLine: false),
            barGroups: [
              for (final (index, point) in points.indexed)
                BarChartGroupData(
                  x: index,
                  barRods: [
                    BarChartRodData(
                      toY: point.value,
                      color: color,
                      width: points.length > 26 ? 3 : 8,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class LineSeriesChart extends StatelessWidget {
  const LineSeriesChart({super.key, required this.points, required this.unit});

  /// Em ordem de data. O eixo é uniforme entre registros.
  final List<DatedValue> points;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: _describe(points, unit),
      child: SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            titlesData: _titles(points),
            borderData: FlBorderData(show: false),
            gridData: const FlGridData(drawVerticalLine: false),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (final (index, point) in points.indexed)
                    FlSpot(index.toDouble(), point.value),
                ],
                color: color,
                barWidth: 3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
