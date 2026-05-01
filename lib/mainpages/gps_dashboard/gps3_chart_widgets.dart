import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// GPS 3.0 Dashboard Color Palette (matching HTML dashboard)
class Gps3Colors {
  static const Color cyan = Color(0xFF22D3EE);
  static const Color purple = Color(0xFFA78BFA);
  static const Color pink = Color(0xFFF472B6);
  static const Color green = Color(0xFF34D399);
  static const Color orange = Color(0xFFFB923C);
  static const Color blue = Color(0xFF60A5FA);
  static const Color yellow = Color(0xFFFBBF24);
  static const Color red = Color(0xFFEF4444);
  static const Color background = Color(0xFF060B16);
  static const Color card = Color.fromARGB(255, 238, 238, 238);
  static const Color border = Color(0xFF1A2540);
  static const Color text = Color(0xFFE2E8F0);
  static const Color muted = Color(0xFF7B8BA5);
  static const Color black = Color.fromARGB(255, 0, 0, 0);
}

/// Stat Card for displaying a single metric
class GpsStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? unit;
  final Color? valueColor;

  const GpsStatCard({
    Key? key,
    required this.label,
    required this.value,
    this.unit,
    this.valueColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Gps3Colors.card.withOpacity(0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Gps3Colors.border.withOpacity(0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontFamily: 'SF Mono',
                    fontSize: 20.sp.clamp(16, 24),
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? Gps3Colors.cyan,
                  ),
                ),
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: TextStyle(
                      fontSize: 11.sp.clamp(9, 13),
                      fontWeight: FontWeight.w400,
                      color: Gps3Colors.black,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 9.sp.clamp(8, 11),
              color: Gps3Colors.black,
              letterSpacing: 0.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Doughnut chart for GPS 2.0 vs 3.0 or MW Decomposition
class GpsDoughnutChart extends StatelessWidget {
  final List<DoughnutChartData> data;
  final String centerValue;
  final String centerLabel;
  final Color centerColor;
  final double innerRadius;

  const GpsDoughnutChart({
    Key? key,
    required this.data,
    required this.centerValue,
    required this.centerLabel,
    this.centerColor = Gps3Colors.cyan,
    this.innerRadius = 70,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        SfCircularChart(
          margin: EdgeInsets.zero,
          series: <CircularSeries>[
            DoughnutSeries<DoughnutChartData, String>(
              dataSource: data,
              xValueMapper: (DoughnutChartData d, _) => d.label,
              yValueMapper: (DoughnutChartData d, _) => d.value,
              pointColorMapper: (DoughnutChartData d, _) => d.color,
              innerRadius: '$innerRadius%',
              radius: '85%',
              strokeWidth: 0,
              animationDuration: 800,
            ),
          ],
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              centerValue,
              style: TextStyle(
                fontFamily: 'SF Mono',
                fontSize: 10.sp.clamp(10, 18), // Increased size for percentage
                fontWeight: FontWeight.w800,
                color: centerColor,
              ),
            ),
            Text(
              centerLabel,
              style: TextStyle(
                fontSize: 9.sp.clamp(8, 11),
                color: Gps3Colors.black,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class DoughnutChartData {
  final String label;
  final double value;
  final Color color;

  DoughnutChartData(this.label, this.value, this.color);
}

/// Bar chart for Speed Zones, MW by Manoeuvre, IET
class GpsBarChart extends StatelessWidget {
  final List<BarChartData> data;
  final String? xAxisTitle;
  final String? yAxisTitle;
  final bool isHorizontal;
  final double? maxY;

  const GpsBarChart({
    Key? key,
    required this.data,
    this.xAxisTitle,
    this.yAxisTitle,
    this.isHorizontal = false,
    this.maxY,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SfCartesianChart(
      margin: const EdgeInsets.all(8),
      plotAreaBorderWidth: 0,
      primaryXAxis: CategoryAxis(
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: const MajorGridLines(width: 0),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: AxisLine(color: Gps3Colors.border.withOpacity(0.5)),
      ),
      primaryYAxis: NumericAxis(
        maximum: maxY,
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: MajorGridLines(
          width: 0.5,
          color: Gps3Colors.border.withOpacity(0.3),
        ),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: const AxisLine(width: 0),
      ),
      series: <CartesianSeries>[
        ColumnSeries<BarChartData, String>(
          dataSource: data,
          xValueMapper: (BarChartData d, _) => d.label,
          yValueMapper: (BarChartData d, _) => d.value,
          pointColorMapper: (BarChartData d, _) => d.color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          width: 0.7,
          animationDuration: 800,
        ),
      ],
      tooltipBehavior: TooltipBehavior(
        enable: true,
        color: Gps3Colors.card,
        textStyle: const TextStyle(color: Gps3Colors.text, fontSize: 11),
      ),
    );
  }
}

class BarChartData {
  final String label;
  final double value;
  final Color color;

  BarChartData(this.label, this.value, this.color);
}

/// Grouped Bar Chart for IET
class GpsGroupedBarChart extends StatelessWidget {
  final List<GroupedBarData> data;
  final List<String> seriesNames;
  final List<Color> seriesColors;

  const GpsGroupedBarChart({
    Key? key,
    required this.data,
    required this.seriesNames,
    required this.seriesColors,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SfCartesianChart(
      margin: const EdgeInsets.all(8),
      plotAreaBorderWidth: 0,
      primaryXAxis: CategoryAxis(
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: const MajorGridLines(width: 0),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: AxisLine(color: Gps3Colors.border.withOpacity(0.5)),
      ),
      primaryYAxis: NumericAxis(
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: MajorGridLines(
          width: 0.5,
          color: Gps3Colors.border.withOpacity(0.3),
        ),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: const AxisLine(width: 0),
      ),
      legend: Legend(
        isVisible: true,
        position: LegendPosition.bottom,
        textStyle: TextStyle(fontSize: 10, color: Gps3Colors.black),
      ),
      series: List.generate(seriesNames.length, (i) {
        return ColumnSeries<GroupedBarData, String>(
          name: seriesNames[i],
          dataSource: data,
          xValueMapper: (GroupedBarData d, _) => d.category,
          yValueMapper: (GroupedBarData d, _) => d.values[i],
          color: seriesColors[i],
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
          width: 0.8,
          spacing: 0.15,
          animationDuration: 800,
        );
      }),
      tooltipBehavior: TooltipBehavior(enable: true),
    );
  }
}

class GroupedBarData {
  final String category;
  final List<double> values;

  GroupedBarData(this.category, this.values);
}

/// Line chart for time series data (Speed, Power, AccV, Cumulative MW, MIP)
class GpsLineChart extends StatelessWidget {
  final List<LineSeriesData> seriesList;
  final List<ReferenceLine>? referenceLines;
  final String? xAxisTitle;
  final String? yAxisTitle;
  final double? minY;
  final double? maxY;
  final bool showMarkers;

  const GpsLineChart({
    Key? key,
    required this.seriesList,
    this.referenceLines,
    this.xAxisTitle,
    this.yAxisTitle,
    this.minY,
    this.maxY,
    this.showMarkers = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final List<CartesianSeries> allSeries = [];

    // Add data series
    for (final series in seriesList) {
      allSeries.add(
        series.isArea
            ? AreaSeries<LinePointData, double>(
                name: series.name,
                dataSource: series.data,
                xValueMapper: (LinePointData d, _) => d.x,
                yValueMapper: (LinePointData d, _) => d.y,
                color: series.color.withOpacity(0.3),
                borderColor: series.color,
                borderWidth: series.strokeWidth,
                animationDuration: 800,
              )
            : LineSeries<LinePointData, double>(
                name: series.name,
                dataSource: series.data,
                xValueMapper: (LinePointData d, _) => d.x,
                yValueMapper: (LinePointData d, _) => d.y,
                color: series.color,
                width: series.strokeWidth,
                dashArray: series.isDashed ? [5, 3] : null,
                markerSettings: MarkerSettings(
                  isVisible: showMarkers,
                  height: 6,
                  width: 6,
                  color: series.color,
                  borderColor: series.color,
                ),
                animationDuration: 800,
              ),
      );
    }

    return SfCartesianChart(
      margin: const EdgeInsets.all(8),
      plotAreaBorderWidth: 0,
      primaryXAxis: NumericAxis(
        title: AxisTitle(
          text: xAxisTitle ?? '',
          textStyle: TextStyle(fontSize: 10, color: Gps3Colors.black),
        ),
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: MajorGridLines(
          width: 0.5,
          color: Gps3Colors.border.withOpacity(0.3),
        ),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: AxisLine(color: Gps3Colors.border.withOpacity(0.5)),
      ),
      primaryYAxis: NumericAxis(
        minimum: minY,
        maximum: maxY,
        title: AxisTitle(
          text: yAxisTitle ?? '',
          textStyle: TextStyle(fontSize: 10, color: Gps3Colors.black),
        ),
        labelStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
        majorGridLines: MajorGridLines(
          width: 0.5,
          color: Gps3Colors.border.withOpacity(0.3),
        ),
        majorTickLines: const MajorTickLines(size: 0),
        axisLine: const AxisLine(width: 0),
        plotBands: referenceLines
            ?.map((ref) => PlotBand(
                  start: ref.value,
                  end: ref.value,
                  borderColor: ref.color,
                  borderWidth: ref.strokeWidth,
                  dashArray: ref.isDashed ? <double>[5, 3] : <double>[],
                ))
            .toList() ?? <PlotBand>[],
      ),
      legend: seriesList.length > 1
          ? Legend(
              isVisible: true,
              position: LegendPosition.bottom,
              textStyle: TextStyle(fontSize: 10, color: Gps3Colors.black),
            )
          : const Legend(isVisible: false),
      series: allSeries,
      trackballBehavior: TrackballBehavior(
        enable: true,
        activationMode: ActivationMode.singleTap,
        tooltipSettings: const InteractiveTooltip(
          textStyle: TextStyle(fontSize: 10),
        ),
      ),
    );
  }
}

class LineSeriesData {
  final String name;
  final List<LinePointData> data;
  final Color color;
  final double strokeWidth;
  final bool isDashed;
  final bool isArea;

  LineSeriesData({
    required this.name,
    required this.data,
    required this.color,
    this.strokeWidth = 2,
    this.isDashed = false,
    this.isArea = false,
  });
}

class LinePointData {
  final double x;
  final double y;

  LinePointData(this.x, this.y);
}

class ReferenceLine {
  final double value;
  final String? label;
  final Color color;
  final double strokeWidth;
  final bool isDashed;

  ReferenceLine({
    required this.value,
    this.label,
    required this.color,
    this.strokeWidth = 1.5,
    this.isDashed = true,
  });
}

/// Radar chart for Movement Signature
class GpsRadarChart extends StatelessWidget {
  final List<RadarChartData> data;
  final Color fillColor;
  final Color borderColor;

  const GpsRadarChart({
    Key? key,
    required this.data,
    this.fillColor = Gps3Colors.cyan,
    this.borderColor = Gps3Colors.cyan,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Using RadialBarSeries as a simple radar approximation
    // For true radar, consider custom painter or different approach
    return SfCircularChart(
      margin: EdgeInsets.zero,
      series: <CircularSeries>[
        RadialBarSeries<RadarChartData, String>(
          dataSource: data,
          xValueMapper: (RadarChartData d, _) => d.axis,
          yValueMapper: (RadarChartData d, _) => d.value,
          pointColorMapper: (RadarChartData d, _) => d.color ?? fillColor,
          cornerStyle: CornerStyle.bothCurve,
          innerRadius: '30%',
          radius: '90%',
          gap: '3%',
          trackColor: Gps3Colors.border.withOpacity(0.3),
          maximumValue: 100,
          animationDuration: 800,
        ),
      ],
      legend: Legend(
        isVisible: true,
        position: LegendPosition.bottom,
        overflowMode: LegendItemOverflowMode.wrap,
        textStyle: TextStyle(fontSize: 9, color: Gps3Colors.black),
      ),
    );
  }
}

class RadarChartData {
  final String axis;
  final double value;
  final Color? color;

  RadarChartData(this.axis, this.value, [this.color]);
}

/// Progress bar for Bundle-Weyand Model
class GpsProgressBar extends StatelessWidget {
  final double percentage;
  final String label;
  final String leftLabel;
  final String rightLabel;
  final String? note;

  const GpsProgressBar({
    Key? key,
    required this.percentage,
    required this.label,
    required this.leftLabel,
    required this.rightLabel,
    this.note,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 38,
          decoration: BoxDecoration(
            color: Gps3Colors.background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Stack(
            children: [
              FractionallySizedBox(
                widthFactor: (percentage / 100).clamp(0, 1),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      colors: [Gps3Colors.cyan, Gps3Colors.purple],
                    ),
                  ),
                ),
              ),
              Center(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              leftLabel,
              style: TextStyle(fontSize: 11, color: Gps3Colors.black),
            ),
            Text(
              rightLabel,
              style: TextStyle(fontSize: 11, color: Gps3Colors.black),
            ),
          ],
        ),
        if (note != null) ...[
          const SizedBox(height: 4),
          Text(
            note!,
            style: TextStyle(fontSize: 10, color: Gps3Colors.black),
          ),
        ],
      ],
    );
  }
}

/// Data table for IET Reference Values
class GpsDataTable extends StatelessWidget {
  final List<String> columns;
  final List<List<String>> rows;

  const GpsDataTable({
    Key? key,
    required this.columns,
    required this.rows,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Gps3Colors.border.withOpacity(0.5)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: Gps3Colors.border.withOpacity(0.3),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
            ),
            child: Row(
              children: columns
                  .map((col) => Expanded(
                        child: Text(
                          col,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Gps3Colors.cyan,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ))
                  .toList(),
            ),
          ),
          // Rows
          ...rows.map((row) => Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: Gps3Colors.border.withOpacity(0.3)),
                  ),
                ),
                child: Row(
                  children: row
                      .map((cell) => Expanded(
                            child: Text(
                              cell,
                              style: TextStyle(
                                fontSize: 11,
                                color: Gps3Colors.text,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ))
                      .toList(),
                ),
              )),
        ],
      ),
    );
  }
}

/// Legend item widget
class GpsLegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const GpsLegendItem({
    Key? key,
    required this.color,
    required this.label,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Gps3Colors.black),
        ),
      ],
    );
  }
}

/// Legend row with multiple items
class GpsLegendRow extends StatelessWidget {
  final List<GpsLegendItem> items;

  const GpsLegendRow({Key? key, required this.items}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 18,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: items,
    );
  }
}
