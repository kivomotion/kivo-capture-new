import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'gps3_chart_widgets.dart';
import '../../utils/gps3_analysis.dart';

class GpsSpeedPowerPage extends StatefulWidget {
  final Gps3Analysis analysis;

  const GpsSpeedPowerPage({Key? key, required this.analysis}) : super(key: key);

  @override
  State<GpsSpeedPowerPage> createState() => _GpsSpeedPowerPageState();
}

class _GpsSpeedPowerPageState extends State<GpsSpeedPowerPage> {
  late SpeedPowerData _speedPowerData;
  late List<LinePointData> _speedData;
  late List<LinePointData> _mpData;
  late List<LinePointData> _rollingAvgMpData;
  late List<LinePointData> _accVData;

  @override
  void initState() {
    super.initState();
    _loadAnalysisData();
  }

  @override
  void didUpdateWidget(GpsSpeedPowerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysis != widget.analysis) {
      _loadAnalysisData();
    }
  }

  void _loadAnalysisData() {
    _speedPowerData = widget.analysis.getSpeedPowerData();

    // Convert time series to minutes and build chart data
    _speedData = _buildLineData(
      _speedPowerData.timeSeriesS,
      _speedPowerData.speedKmh,
    );
    _mpData = _buildLineData(
      _speedPowerData.timeSeriesS,
      _speedPowerData.mpWkg,
    );
    _accVData = _buildLineData(
      _speedPowerData.timeSeriesS,
      _speedPowerData.accV,
    );

    // Compute 60s rolling average for mechanical power
    _rollingAvgMpData = _computeRollingAverage(
      _speedPowerData.timeSeriesS,
      _speedPowerData.mpWkg,
      windowSec: 60,
    );
  }

  /// Builds line chart data from time series (converts seconds to minutes)
  List<LinePointData> _buildLineData(List<double> timesS, List<double> values) {
    final List<LinePointData> data = [];
    // Downsample if too many points (e.g., keep every nth point)
    final step = timesS.length > 3000 ? (timesS.length ~/ 1500) : 1;
    for (int i = 0; i < timesS.length; i += step) {
      final tMin = timesS[i] / 60.0; // Convert to minutes
      final val = values[i];
      if (!val.isNaN && !val.isInfinite) {
        data.add(LinePointData(tMin, val));
      }
    }
    return data;
  }

  /// Computes rolling average with a given window in seconds
  List<LinePointData> _computeRollingAverage(
    List<double> timesS,
    List<double> values,
    {required int windowSec}
  ) {
    final List<LinePointData> result = [];
    if (timesS.isEmpty) return result;

    final step = timesS.length > 3000 ? (timesS.length ~/ 1500) : 1;
    for (int i = 0; i < timesS.length; i += step) {
      final currentTime = timesS[i];
      final windowStart = currentTime - windowSec;

      // Find values within window
      double sum = 0;
      int count = 0;
      for (int j = 0; j <= i; j++) {
        if (timesS[j] >= windowStart) {
          final v = values[j];
          if (!v.isNaN && !v.isInfinite) {
            sum += v;
            count++;
          }
        }
      }
      final avg = count > 0 ? sum / count : 0.0;
      result.add(LinePointData(currentTime / 60.0, avg));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          // Speed Profile Chart
          _buildSectionCard(
            title: "SPEED PROFILE",
            subtitle: "Session speed over time with MAS/HSR reference lines",
            height: MediaQuery.of(context).size.height * 0.25,
            child: GpsLineChart(
              seriesList: [
                LineSeriesData(
                  name: 'Speed',
                  data: _speedData,
                  color: Gps3Colors.cyan,
                  strokeWidth: 2,
                ),
              ],
              referenceLines: [
                ReferenceLine(
                  value: 16.0,
                  label: 'MAS',
                  color: Gps3Colors.green,
                  isDashed: true,
                ),
                ReferenceLine(
                  value: 19.8,
                  label: 'HSR',
                  color: Gps3Colors.orange,
                  isDashed: true,
                ),
              ],
              xAxisTitle: 'Time (min)',
              yAxisTitle: 'km/h',
              minY: 0,
              maxY: 28,
            ),
          ),
          const SizedBox(height: 4),
          // Reference Lines Legend
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: GpsLegendRow(
              items: [
                GpsLegendItem(color: Gps3Colors.cyan, label: 'Speed'),
                GpsLegendItem(color: Gps3Colors.green, label: 'MAS (16 km/h)'),
                GpsLegendItem(color: Gps3Colors.orange, label: 'HSR (19.8 km/h)'),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Mechanical Power Chart
          _buildSectionCard(
            title: "MECHANICAL POWER",
            subtitle: "Instantaneous and rolling average mechanical power",
            height: MediaQuery.of(context).size.height * 0.25,
            child: GpsLineChart(
              seriesList: [
                LineSeriesData(
                  name: 'Instant MP',
                  data: _mpData,
                  color: Gps3Colors.cyan,
                  strokeWidth: 1.5,
                ),
                LineSeriesData(
                  name: '60s Avg',
                  data: _rollingAvgMpData,
                  color: Gps3Colors.purple,
                  strokeWidth: 2,
                ),
              ],
              referenceLines: [
                ReferenceLine(
                  value: 8.07,
                  label: 'Est Max',
                  color: Gps3Colors.red,
                  isDashed: true,
                ),
              ],
              xAxisTitle: 'Time (min)',
              yAxisTitle: 'W/kg',
              minY: 0,
              maxY: 10,
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: GpsLegendRow(
              items: [
                GpsLegendItem(color: Gps3Colors.cyan, label: 'Instant MP'),
                GpsLegendItem(color: Gps3Colors.purple, label: '60s Rolling Avg'),
                GpsLegendItem(color: Gps3Colors.red, label: 'Est Max (8.07 W/kg)'),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Resultant Acceleration Chart
          _buildSectionCard(
            title: "RESULTANT ACCELERATION (ACCV)",
            subtitle: "Resultant acceleration (vector sum) over time",
            height: MediaQuery.of(context).size.height * 0.25,
            child: GpsLineChart(
              seriesList: [
                LineSeriesData(
                  name: 'AccV',
                  data: _accVData,
                  color: Gps3Colors.green,
                  strokeWidth: 1.5,
                ),
              ],
              referenceLines: [
                ReferenceLine(
                  value: 0,
                  color: Gps3Colors.muted,
                  isDashed: false,
                  strokeWidth: 1,
                ),
              ],
              xAxisTitle: 'Time (min)',
              yAxisTitle: 'm/s²',
              minY: -4,
              maxY: 4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required double height,
    required Widget child,
    String? subtitle,
  }) {
    return Container(
      width: MediaQuery.of(context).size.width,
      height: height,
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Gps3Colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Gps3Colors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 10.sp.clamp(12, 16),
              fontWeight: FontWeight.bold,
              color: Gps3Colors.cyan,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 8.sp.clamp(10, 14),
                color: Gps3Colors.black,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Expanded(child: child),
        ],
      ),
    );
  }
}
