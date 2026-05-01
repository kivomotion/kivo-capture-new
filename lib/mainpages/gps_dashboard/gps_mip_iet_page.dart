import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'gps3_chart_widgets.dart';
import '../../utils/gps3_analysis.dart';

class GpsMipIetPage extends StatefulWidget {
  final Gps3Analysis analysis;

  const GpsMipIetPage({Key? key, required this.analysis}) : super(key: key);

  @override
  State<GpsMipIetPage> createState() => _GpsMipIetPageState();
}

class _GpsMipIetPageState extends State<GpsMipIetPage> {
  late MipData _mipData;
  late IetData _ietData;
  late List<LinePointData> _mipCurveData;
  late List<GroupedBarData> _ietGroupedBarData;
  late List<List<String>> _ietTableRows;
  late List<List<String>> _capacityTableRows;

  @override
  void initState() {
    super.initState();
    _loadAnalysisData();
  }

  @override
  void didUpdateWidget(GpsMipIetPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysis != widget.analysis) {
      _loadAnalysisData();
    }
  }

  void _loadAnalysisData() {
    _mipData = widget.analysis.getMipData();
    _ietData = widget.analysis.getIetData();

    // Build Power-Duration curve data
    _mipCurveData = [];
    final windowOrder = ['30s', '60s', '180s', '300s'];
    for (final label in windowOrder) {
      final window = _mipData.windows[label];
      if (window != null) {
        _mipCurveData.add(LinePointData(
          window.windowSec.toDouble(),
          window.mpWkgPeak,
        ));
      }
    }

    // Build IET grouped bar data from multi-metric
    _ietGroupedBarData = [];
    _ietTableRows = [];
    final metricLabels = ['MP_Wkg', 'TD_m_per_min', 'HSR_m_per_min', 'AccDec_per_min'];
    final displayLabels = ['MP (W/kg)', 'TD (m/min)', 'HSR (m/min)', 'Acc/Dec'];

    for (int i = 0; i < metricLabels.length; i++) {
      final metric = _ietData.multiMetric[metricLabels[i]];
      if (metric != null) {
        final t60 = metric.thresholds[60]?.timeAboveMin ?? 0.0;
        final t70 = metric.thresholds[70]?.timeAboveMin ?? 0.0;
        final t80 = metric.thresholds[80]?.timeAboveMin ?? 0.0;
        _ietGroupedBarData.add(GroupedBarData(displayLabels[i], [t60 * 60, t70 * 60, t80 * 60]));
        _ietTableRows.add([
          displayLabels[i],
          metric.mip.toStringAsFixed(2),
          '${(t60 * 60).toStringAsFixed(0)}s',
          '${(t70 * 60).toStringAsFixed(0)}s',
          '${(t80 * 60).toStringAsFixed(0)}s',
        ]);
      }
    }

    // Build capacity-based IET table
    _capacityTableRows = [];
    final mpMetric = _ietData.capacityBased['MP_Wkg'];
    if (mpMetric != null) {
      final totalSessionTime = widget.analysis.getSessionSummary().durationMin * 60;
      for (final pct in [60, 70, 80, 90]) {
        final thresh = mpMetric.thresholds[pct];
        if (thresh != null) {
          final timeS = thresh.timeAboveMin * 60;
          final pctSession = totalSessionTime > 0 ? (timeS / totalSessionTime * 100) : 0.0;
          _capacityTableRows.add([
            '>${pct}% MP',
            '${timeS.toStringAsFixed(0)}s',
            '${pctSession.toStringAsFixed(1)}%',
          ]);
        }
      }
    }

    // Fallback if no data
    if (_mipCurveData.isEmpty) {
      _mipCurveData = [LinePointData(60, 0)];
    }
    if (_ietGroupedBarData.isEmpty) {
      _ietGroupedBarData = [GroupedBarData('No Data', [0, 0, 0])];
    }
    if (_ietTableRows.isEmpty) {
      _ietTableRows = [['--', '--', '--', '--', '--']];
    }
    if (_capacityTableRows.isEmpty) {
      _capacityTableRows = [['--', '--', '--']];
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          // Power-Duration Curve
          _buildSectionCard(
            title: "POWER–DURATION CURVE (MIPS)",
            subtitle: "Peak mechanical power for different durations",
            height: MediaQuery.of(context).size.height * 0.25,
            child: GpsLineChart(
              seriesList: [
                LineSeriesData(
                  name: 'MIP',
                  data: _mipCurveData,
                  color: Gps3Colors.cyan,
                  strokeWidth: 2.5,
                ),
              ],
              xAxisTitle: 'Duration (s)',
              yAxisTitle: 'W/kg',
              minY: 0,
              maxY: 10,
              showMarkers: true,
            ),
          ),
          const SizedBox(height: 8),

          // Intensity Exposure Time (IET) Grouped Bar
          _buildSectionCard(
            title: "INTENSITY EXPOSURE TIME (IET)",
            subtitle: "Time above intensity thresholds for key metrics",
            height: MediaQuery.of(context).size.height * 0.25,
            child: GpsGroupedBarChart(
              data: _ietGroupedBarData,
              seriesNames: ['>60%', '>70%', '>80%'],
              seriesColors: [Gps3Colors.green, Gps3Colors.orange, Gps3Colors.red],
            ),
          ),
          const SizedBox(height: 8),

          // Bottom Row: IET Reference + Capacity-Based IET
          Row(
            children: [
              // IET Reference Values Table
              Expanded(
                child: _buildSectionCard(
                  title: "IET REFERENCE VALUES",
                  subtitle: "Reference: time above % of session MIP",
                  height: MediaQuery.of(context).size.height * 0.28,
                  child: SingleChildScrollView(
                    child: GpsDataTable(
                      columns: const ['Metric', 'MIP', '>60%', '>70%', '>80%'],
                      rows: _ietTableRows,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Capacity-Based IET
              Expanded(
                child: _buildSectionCard(
                  title: "CAPACITY-BASED IET",
                  subtitle: "Time above % of estimated max power",
                  height: MediaQuery.of(context).size.height * 0.28,
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: GpsDataTable(
                            columns: const ['Capacity', 'Time', '%Session'],
                            rows: _capacityTableRows,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Gps3Colors.border.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: Gps3Colors.muted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Based on Osgnach et al. (2010) metabolic power thresholds',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: Gps3Colors.muted,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    String? subtitle,
    required double height,
    required Widget child,
  }) {
    return Container(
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
                fontSize: 9.sp.clamp(11, 14),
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
