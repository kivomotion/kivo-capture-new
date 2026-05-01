import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'gps3_chart_widgets.dart';
import '../../utils/gps3_analysis.dart';

class GpsMechanicalWorkPage extends StatefulWidget {
  final Gps3Analysis analysis;

  const GpsMechanicalWorkPage({Key? key, required this.analysis}) : super(key: key);

  @override
  State<GpsMechanicalWorkPage> createState() => _GpsMechanicalWorkPageState();
}

class _GpsMechanicalWorkPageState extends State<GpsMechanicalWorkPage> {
  late MechanicalWorkData _mwData;
  late MwDecompositionData _mwDecomp;
  late List<LinePointData> _cumulativeTotalMW;
  late List<LinePointData> _cumulativeThighMW;
  late List<LinePointData> _cumulativeStrideMW;

  @override
  void initState() {
    super.initState();
    _loadAnalysisData();
  }

  @override
  void didUpdateWidget(GpsMechanicalWorkPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysis != widget.analysis) {
      _loadAnalysisData();
    }
  }

  void _loadAnalysisData() {
    _mwData = widget.analysis.getMechanicalWorkData();
    _mwDecomp = widget.analysis.getMwDecomposition();

    // Build cumulative chart data
    _cumulativeTotalMW = _buildLineData(
      _mwData.timeSeriesS,
      _mwData.mwCumulativeKj,
    );
    _cumulativeThighMW = _buildLineData(
      _mwData.timeSeriesS,
      _mwData.mwThighCumulativeKj,
    );
    _cumulativeStrideMW = _buildLineData(
      _mwData.timeSeriesS,
      _mwData.mwStrideCumulativeKj,
    );
  }

  /// Builds line chart data from time series (converts seconds to minutes)
  List<LinePointData> _buildLineData(List<double> timesS, List<double> values) {
    final List<LinePointData> data = [];
    // Downsample if too many points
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

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          // Cumulative Mechanical Work Chart
          _buildSectionCard(
            title: "CUMULATIVE MECHANICAL WORK",
            subtitle: "Total, thigh, and stride work over time",
            height: MediaQuery.of(context).size.height * 0.28,
            child: GpsLineChart(
              seriesList: [
                LineSeriesData(
                  name: 'Total MW',
                  data: _cumulativeTotalMW,
                  color: Gps3Colors.cyan,
                  strokeWidth: 2,
                ),
                LineSeriesData(
                  name: 'MWthigh',
                  data: _cumulativeThighMW,
                  color: Gps3Colors.purple,
                  strokeWidth: 2,
                ),
                LineSeriesData(
                  name: 'MWstride',
                  data: _cumulativeStrideMW,
                  color: Gps3Colors.green,
                  strokeWidth: 2,
                ),
              ],
              xAxisTitle: 'Time (min)',
              yAxisTitle: 'kJ',
              minY: 0,
            ),
          ),
          const SizedBox(height: 8),

          // Bottom Row: MW Component Split + Linear vs Non-Linear
          Row(
            children: [
              // MW Component Split Bar Chart
              Expanded(
                child: _buildSectionCard(
                  title: "MW COMPONENT SPLIT",
                  subtitle: "Thigh vs stride contribution",
                  height: MediaQuery.of(context).size.height * 0.25,
                  child: GpsBarChart(
                    data: [
                      BarChartData('MWthigh', _mwDecomp.mwThighKj, Gps3Colors.purple),
                      BarChartData('MWstride', _mwDecomp.mwStrideKj, Gps3Colors.green),
                    ],
                    yAxisTitle: 'kJ',
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Linear vs Non-Linear MW Bar Chart
              Expanded(
                child: _buildSectionCard(
                  title: "LINEAR VS NON-LINEAR MW",
                  subtitle: "Traditional vs non-linear work",
                  height: MediaQuery.of(context).size.height * 0.25,
                  child: GpsBarChart(
                    data: [
                      BarChartData('Linear', _mwDecomp.mwLinearKj, Gps3Colors.cyan),
                      BarChartData('Non-Linear', _mwDecomp.mwNonlinearKj, Gps3Colors.pink),
                    ],
                    yAxisTitle: 'kJ',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Summary Stats
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: Gps3Colors.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Gps3Colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "WORK SUMMARY",
                  style: TextStyle(
                    fontSize: 10.sp.clamp(12, 16),
                    fontWeight: FontWeight.bold,
                    color: Gps3Colors.cyan,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Key mechanical work metrics for the session",
                  style: TextStyle(
                    fontSize: 9.sp.clamp(8, 11),
                    color: Gps3Colors.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildMiniStat('Total MW', _mwData.totalMwKj.toStringAsFixed(1), 'kJ', Gps3Colors.cyan),
                    _buildMiniStat('MWthigh', _mwDecomp.mwThighKj.toStringAsFixed(1), 'kJ', Gps3Colors.purple),
                    _buildMiniStat('MWstride', _mwDecomp.mwStrideKj.toStringAsFixed(1), 'kJ', Gps3Colors.green),
                    _buildMiniStat('Non-Linear', '${_mwDecomp.mwNonlinearPct.toStringAsFixed(0)}%', '', Gps3Colors.pink),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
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
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 9.sp.clamp(8, 11),
              color: Gps3Colors.black,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value, String unit, Color color) {
    return Column(
      children: [
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: value,
                style: TextStyle(
                  fontFamily: 'SF Mono',
                  fontSize: 18.sp.clamp(14, 22),
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              if (unit.isNotEmpty)
                TextSpan(
                  text: ' $unit',
                  style: TextStyle(
                    fontSize: 10.sp.clamp(9, 12),
                    color: Gps3Colors.muted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.sp.clamp(8, 11),
            color: Gps3Colors.muted,
          ),
        ),
      ],
    );
  }
}
