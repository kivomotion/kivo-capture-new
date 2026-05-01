// filepath: lib/utils/summary_stats.dart
// Summary statistics utilities for raw GPS CSV-derived data.
// Pure Dart (no Flutter), reusable across pages.

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

class StatCell extends StatelessWidget {
  final String label;
  final dynamic value;
  const StatCell({required this.label, required this.value});

  Color _getIconColor(String label) {
    if (label.contains('Timestamp')) return Colors.deepPurple;
    if (label.contains('Duration')) return Colors.orange;
    if (label.contains('Distance')) return Colors.green;
    if (label.contains('Speed')) return Colors.blue;
    if (label.contains('Pace')) return Colors.indigo;
    if (label.contains('Acceleration')) return Colors.redAccent;
    if (label.contains('Sprint')) return Colors.amber;
    return Colors.blueGrey;
  }

  Widget _getLabel(String label, BuildContext context) {
    // Use Material Icons instead of emoji — emoji are not reliably rendered
    // on Flutter web (skwasm/CanvasKit has no OS color-emoji font).
    const double size = 22;
    if (label == 'Total Duration')   return const Icon(Icons.timer,          size: size, color: Colors.orange);
    if (label == 'Active Duration')  return const Icon(Icons.local_fire_department, size: size, color: Colors.deepOrange);
    if (label == 'Total Distance')   return const Icon(Icons.straighten,     size: size, color: Colors.green);
    if (label == 'HSM Distance')     return const Icon(Icons.directions_run, size: size, color: Colors.teal);
    if (label == 'VHSM Distance')    return const Icon(Icons.my_location,    size: size, color: Colors.red);
    if (label == 'Max Speed')        return const Icon(Icons.rocket_launch,  size: size, color: Colors.blue);
    if (label == 'Max Speed M')      return const Icon(Icons.bolt,           size: size, color: Colors.amber);
    if (label == 'Max Speed Km')     return const Icon(Icons.bolt,           size: size, color: Colors.amber);
    if (label == 'Max Acceleration') return const Icon(Icons.trending_up,    size: size, color: Colors.redAccent);
    return const Icon(Icons.bar_chart, size: size, color: Colors.blueGrey);
  }

  String? _getUnit(String label) {
    switch (label) {
      case 'Total Distance (km)':
        return 'km';
      case 'Top Speed (m/s)':
        return 'm/s';
      case 'Top Speed (km/h)':
        return 'km/h';
      case 'Average Pace (min/km)':
        return 'min/km';
      case 'Max Acceleration (m/s²)':
      case 'Min Acceleration (m/s²)':
      case 'Average Acceleration (m/s²)':
        return 'm/s²';
      case 'Sprint Count':
        return null;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = _getUnit(label);
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _getLabel(label, context),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 14)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    value.toString(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: _getIconColor(label),
                    ),
                  ),
                  if (unit != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      style: TextStyle(fontSize: 16, color: _getIconColor(label)),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ChartRow {
  final double x;
  final double y;
  ChartRow(this.x, this.y);
}

Color getSegmentColor(int i) {
  const palette = [
    Color(0xFF4A90D9),
    Color(0xFF50E3C2),
    Color(0xFFFFC542),
    Color(0xFFFF6F61),
    Color(0xFFB15DFF),
    Color(0xFF00B8D9),
    Color(0xFF36B37E),
  ];
  return palette[i % palette.length];
}

Widget buildSummaryStatsChart({
  required List<Map<String, dynamic>> data,
  List<Map<String, dynamic>> periods = const [],
  String athleteId = '',
}) {
  final chartData = data.map((row) {
    final sec = (row['seconds'] as num?)?.toDouble() ?? 0.0;
    final vel = (row['velocity'] as num?)?.toDouble() ?? 0.0;
    return ChartRow(sec, vel);
  }).toList();

  final plotBands = <PlotBand>[];
  for (int i = 0; i < periods.length; i++) {
    final period = periods[i];
    final athletes = period['athletes'] as Map<String, dynamic>?;
    if (athletes == null) continue;
    final athleteData = athletes[athleteId] as Map<String, dynamic>?;
    if (athleteData == null) continue;
    final startSec = (athleteData['startSeconds'] as num?)?.toDouble() ?? 0.0;
    final endSec = (athleteData['endSeconds'] as num?)?.toDouble() ?? 0.0;
    final color = getSegmentColor(i);
    plotBands.add(PlotBand(
      isVisible: true,
      start: startSec,
      end: endSec,
      color: color.withOpacity(0.2),
      borderColor: color,
      borderWidth: 1,
      text: period['name'] ?? 'Period ${i + 1}',
      textStyle: TextStyle(
        color: color,
        fontSize: 8,
        fontWeight: FontWeight.w600,
      ),
      verticalTextAlignment: TextAnchor.start,
      horizontalTextAlignment: TextAnchor.middle,
    ));
  }

  double minSec = chartData.isNotEmpty ? chartData.first.x : 0;
  double maxSec = chartData.isNotEmpty ? chartData.last.x : 1;

  // Convert seconds to MM:ss for X axis labels
  String formatSecondsToMMSS(double seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  return SfCartesianChart(
    margin: const EdgeInsets.all(4),
    plotAreaBorderWidth: 0,
    primaryXAxis: NumericAxis(
      minimum: minSec,
      maximum: maxSec,
      plotBands: plotBands,
      labelStyle: const TextStyle(fontSize: 8, color: Colors.grey),
      majorGridLines: const MajorGridLines(width: 0.5, color: Colors.grey),
      minorGridLines: const MinorGridLines(width: 0),
      axisLine: const AxisLine(width: 0.5, color: Colors.grey),
      title: AxisTitle(
        text: 'Time (MM:ss)',
        textStyle: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.black87),
      ),
      // Custom label formatter for MM:ss
      labelFormat: '{value}',
      axisLabelFormatter: (AxisLabelRenderDetails details) {
        final seconds = details.value.toDouble();
        return ChartAxisLabel(formatSecondsToMMSS(seconds), const TextStyle(fontSize: 8, color: Colors.grey));
      },
    ),
    primaryYAxis: NumericAxis(
      minimum: 0,
      labelStyle: const TextStyle(fontSize: 8, color: Colors.grey),
      majorGridLines: const MajorGridLines(width: 0.5, color: Colors.grey),
      minorGridLines: const MinorGridLines(width: 0),
      axisLine: const AxisLine(width: 0.5, color: Colors.grey),
      title: AxisTitle(
        text: 'Velocity (km/h)',
        textStyle: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.black87),
      ),
    ),
    series: <CartesianSeries<ChartRow, double>>[
      ColumnSeries<ChartRow, double>(
        dataSource: chartData,
        xValueMapper: (ChartRow row, _) => row.x,
        yValueMapper: (ChartRow row, _) => row.y,
        color: Colors.blue,
        width: 1,
        animationDuration: 0,
      ),
    ],
    trackballBehavior: TrackballBehavior(
      enable: true,
      activationMode: ActivationMode.singleTap,
      tooltipSettings: const InteractiveTooltip(
        format: 'point.x sec\npoint.y km/h',
        textStyle: TextStyle(fontSize: 10),
      ),
    ),
  );
}

class SummaryStats {
  // Total duration using 'seconds' column (seconds from start/end)
  static double getTotalDuration(List<Map<String, dynamic>> data) {
    if (data.length < 2) return 0.0;
    final first = _toDouble(data.first['seconds']);
    final last = _toDouble(data.last['seconds']);
    if (first == null || last == null) return 0.0;
    return last - first;
  }

  // Active duration: velocity > 3.0 m/s. CSV velocity is km/h -> convert to m/s
  static double getActiveDuration(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return 0.0;
    final velocitiesMs = data.map((row) {
      final raw = _toDouble(row['velocity']) ?? 0.0; // km/h
      return raw / 3.6; // m/s
    }).toList();
    final numActiveFrames = velocitiesMs.where((v) => v > 3.0).length;
    const dt = 0.1; // seconds per sample (fallback; this mirrors original logic)
    return numActiveFrames * dt;
  }

  // Total distance (km): use odometer delta if available; otherwise integrate velocity over time
  static double getTotalDistance(List<Map<String, dynamic>> data) {
    if (data.length < 2) return 0.0;

    // Try to use first/last valid odometer values
    double? firstOdo;
    double? lastOdo;
    for (final row in data) {
      final v = _toDouble(row['odometer']);
      if (v != null) {
        firstOdo = v;
        break;
      }
    }
    for (int i = data.length - 1; i >= 0; i--) {
      final v = _toDouble(data[i]['odometer']);
      if (v != null) {
        lastOdo = v;
        break;
      }
    }
    if (firstOdo != null && lastOdo != null) {
      final meters = lastOdo - firstOdo;
      if (meters > 0) return meters / 1000.0;
    }

    // Fallback: integrate velocity between samples (velocity in km/h -> m/s)
    double meters = 0.0;
    for (int i = 0; i < data.length - 1; i++) {
      final a = data[i];
      final b = data[i + 1];

      // Prefer odometer deltas when both present
      final odoA = _toDouble(a['odometer']);
      final odoB = _toDouble(b['odometer']);
      double? odoDelta;
      if (odoA != null && odoB != null) {
        odoDelta = odoB - odoA;
      }

      double dt = 0.1;
      final sA = _toDouble(a['seconds']);
      final sB = _toDouble(b['seconds']);
      if (sA != null && sB != null) {
        final diff = (sB - sA).abs();
        if (diff > 0) dt = diff;
      }

      if (odoDelta != null) {
        if (odoDelta > 0) meters += odoDelta;
      } else {
        final vAkmh = _toDouble(a['velocity']) ?? 0.0;
        final vBkmh = _toDouble(b['velocity']) ?? 0.0;
        final vA = vAkmh / 3.6; // m/s
        final vB = vBkmh / 3.6; // m/s
        final vAvg = (vA + vB) / 2.0;
        final delta = vAvg * dt;
        if (delta > 0) meters += delta;
      }
    }
    return meters / 1000.0;
  }

  // Top speed returned in m/s (CSV velocity in km/h)
  static double getTopSpeed(List<Map<String, dynamic>> data) {
    double? maxKmh;
    for (final row in data) {
      final v = _toDouble(row['velocity']);
      if (v == null) continue;
      if (maxKmh == null || v > maxKmh) maxKmh = v;
    }
    if (maxKmh == null) return 0.0;
    final maxMs = maxKmh / 3.6;
    return ((maxMs * 100).roundToDouble()) / 100.0; // 2 dp
  }

  static double getMaxAcceleration(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return 0.0;
    double? max;
    for (final row in data) {
      final a = _toDouble(row['acceleration']);
      if (a == null) continue;
      if (max == null || a > max) max = a;
    }
    return max ?? 0.0;
  }

  static double getMaxDeceleration(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return 0.0;
    double? min;
    for (final row in data) {
      final a = _toDouble(row['acceleration']);
      if (a == null) continue;
      if (min == null || a < min) min = a;
    }
    return min ?? 0.0;
  }

  // Time-based helper to count efforts where acceleration stays above/below a threshold
  // for at least `minDurationSeconds`. Uses 'seconds' column for dt (falls back to 0.1s).
  // ignore: unused_element
  static int _countEffortsByTime(
    List<Map<String, dynamic>> data,
    double threshold,
    double minDurationSeconds, {
    required bool above,
  }) {
    if (data.isEmpty) return 0;
    int count = 0;
    double consecutiveTime = 0.0;
    const double eps = 1e-9;
    double lastDt = 0.1;

    for (int i = 0; i < data.length - 1; i++) {
      final row = data[i];
      final nextRow = data[i + 1];

      final a = _toDouble(row['acceleration']);

      // dt from seconds column
      double dt = 0.1;
      final sA = _toDouble(row['seconds']);
      final sB = _toDouble(nextRow['seconds']);
      if (sA != null && sB != null) {
        final diff = (sB - sA).abs();
        if (diff > 0) dt = diff;
      }
      lastDt = dt;

      if (a == null) {
        if (consecutiveTime >= minDurationSeconds) count++;
        consecutiveTime = 0.0;
        continue;
      }

      final condition = above ? (a >= threshold - eps) : (a <= threshold + eps);
      if (condition) {
        consecutiveTime += dt;
      } else {
        if (consecutiveTime >= minDurationSeconds) count++;
        consecutiveTime = 0.0;
      }
    }

    if (data.isNotEmpty) {
      final lastA = _toDouble(data.last['acceleration']);
      if (lastA != null) {
        final lastCond = above ? (lastA >= threshold - eps) : (lastA <= threshold + eps);
        if (lastCond) consecutiveTime += lastDt;
      }
      if (consecutiveTime >= minDurationSeconds) count++;
    }

    return count;
  }

  static String formatSecondsToHMS(double seconds) {
    final int h = seconds ~/ 3600;
    final int m = (seconds % 3600) ~/ 60;
    final int s = seconds.round() % 60;
    return [h, m, s].map((v) => v.toString().padLeft(2, '0')).join(':');
  }

  static double _sumDistanceWhenVelocityAbove(List<Map<String, dynamic>> data, double thresholdMs) {
    if (data.length < 2) return 0.0;
    double total = 0.0;
    for (int i = 0; i < data.length - 1; i++) {
      final rowA = data[i];
      final rowB = data[i + 1];

      double vA = 0.0;
      double vB = 0.0;
      final parsedA = _toDouble(rowA['velocity']);
      final parsedB = _toDouble(rowB['velocity']);
      if (parsedA != null) vA = parsedA / 3.6;
      if (parsedB != null) vB = parsedB / 3.6;

      double dt = 0.1;
      final sA = _toDouble(rowA['seconds']);
      final sB = _toDouble(rowB['seconds']);
      if (sA != null && sB != null) dt = (sB - sA).abs();
      if (dt <= 0) dt = 0.1;

      double deltaMeters = 0.0;
      final parsedOdoA = _toDouble(rowA['odometer']);
      final parsedOdoB = _toDouble(rowB['odometer']);
      if (parsedOdoA != null && parsedOdoB != null) {
        deltaMeters = parsedOdoB - parsedOdoA;
      } else {
        final vAvg = (vA + vB) / 2.0;
        deltaMeters = vAvg * dt;
      }

      final vAvgSegment = (vA + vB) / 2.0;
      if (vA > thresholdMs || vB > thresholdMs || vAvgSegment > thresholdMs) {
        if (deltaMeters > 0) total += deltaMeters;
      }
    }
    return total;
  }

  static double getHighSpeedDistance(List<Map<String, dynamic>> data, {double thresholdMs = 5.3}) {
    return _sumDistanceWhenVelocityAbove(data, thresholdMs);
  }

  static double getVeryHighSpeedDistance(List<Map<String, dynamic>> data, {double thresholdMs = 7.0}) {
    return _sumDistanceWhenVelocityAbove(data, thresholdMs);
  }

  static Map<String, dynamic> getCoreStats(List<Map<String, dynamic>> data) {
    final totalDuration = getTotalDuration(data);
    final totalDistanceKm = getTotalDistance(data);
    final topSpeedKmh = getTopSpeed(data);
    final accel = getMaxAcceleration(data);
    return {
      'Total Distance': '${totalDistanceKm.toStringAsFixed(2)} km',
      'Total Duration': formatSecondsToHMS(totalDuration),
      'Max Speed Km': '${topSpeedKmh.toStringAsFixed(2)} km/h',
      'Max Acceleration': '${accel.toStringAsFixed(2)} m/s²',
    };
  }

  static Map<String, dynamic> getExtraStats(List<Map<String, dynamic>> data) {
    final activeDuration = getActiveDuration(data);
    final topSpeedMs = getTopSpeed(data);
    final topSpeedKmh = ((topSpeedMs / 3.6) * 100).roundToDouble() / 100.0;
    final hsmMeters = getHighSpeedDistance(data);
    final vhsmMeters = getVeryHighSpeedDistance(data);
    return {
      'Active Duration': formatSecondsToHMS(activeDuration),
      'Max Speed m': '${topSpeedKmh.toStringAsFixed(2)} m/s',
      'HSM Distance': '${hsmMeters.toStringAsFixed(2)} m',
      'VHSM Distance': '${vhsmMeters.toStringAsFixed(2)} m',
    };
  }

  static Map<String, dynamic> getSummaryStats(List<Map<String, dynamic>> data) {
    // Combine both core and extra stats
    final core = getCoreStats(data);
    final extra = getExtraStats(data);
    return {
      ...core,
      ...extra,
    };
  }

  // -----------------
  // Helpers
  // -----------------
  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim());
  }
}
