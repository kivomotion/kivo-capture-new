import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'gps3_chart_widgets.dart';
import '../../utils/gps3_analysis.dart';

class GpsMovementSignaturePage extends StatefulWidget {
  final Gps3Analysis analysis;

  const GpsMovementSignaturePage({Key? key, required this.analysis}) : super(key: key);

  @override
  State<GpsMovementSignaturePage> createState() => _GpsMovementSignaturePageState();
}

class _GpsMovementSignaturePageState extends State<GpsMovementSignaturePage> {
  // Movement categories with their colors (matching HTML SC palette)
  // SC=[CC.red,CC.pink,CC.orange,CC.yellow,CC.green,CC.cyan,CC.purple,CC.blue]
  static const Map<String, Color> _categoryColors = {
    'low_intensity': Gps3Colors.muted,
    'slow_down_linear': Gps3Colors.red,
    'slow_down_turn_left': Gps3Colors.pink,
    'slow_down_turn_right': Gps3Colors.orange,
    'speed_up_linear': Gps3Colors.yellow,
    'speed_up_turn_left': Gps3Colors.green,
    'speed_up_turn_right': Gps3Colors.cyan,
    'turn_left_constant_speed': Gps3Colors.purple,
    'turn_right_constant_speed': Gps3Colors.blue,
  };

  // Movement maneuver labels (matching HTML LB mapping)
  static const manoeuvreLabels = <String, String>{
    'low_intensity': 'Low Intensity',
    'slow_down_linear': 'Decel Lin',
    'slow_down_turn_left': 'Decel+TL',
    'slow_down_turn_right': 'Decel+TR',
    'speed_up_linear': 'Accel Lin',
    'speed_up_turn_left': 'Accel+TL',
    'speed_up_turn_right': 'Accel+TR',
    'turn_left_constant_speed': 'Turn L',
    'turn_right_constant_speed': 'Turn R',
  };

  // All maneuver categories in order (low_intensity will be filtered out for display)
  static const orderedCategories = [
    'low_intensity',
    'slow_down_linear',
    'slow_down_turn_left',
    'slow_down_turn_right',
    'speed_up_linear',
    'speed_up_turn_left',
    'speed_up_turn_right',
    'turn_left_constant_speed',
    'turn_right_constant_speed',
  ];

  late MovementSignatureData _signatureData;
  late List<RadarChartData> _timePercentData;
  late List<RadarChartData> _mwPercentData;
  late List<BarChartData> _mwByManoeuvreData;
  late List<Map<String, dynamic>> _activeCategoryList;

  @override
  void initState() {
    super.initState();
    _loadAnalysisData();
  }

  @override
  void didUpdateWidget(GpsMovementSignaturePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysis != widget.analysis) {
      _loadAnalysisData();
    }
  }

  void _loadAnalysisData() {
    _signatureData = widget.analysis.getMovementSignatureData();

    _timePercentData = [];
    _mwPercentData = [];
    _mwByManoeuvreData = [];
    _activeCategoryList = [];

    // Filter out low_intensity and build chart data (matching HTML: SA=D.sig.filter(s => s.m!=='low_intensity'))
    for (final catKey in orderedCategories) {
      // Skip low_intensity for display (it's tracked but not shown)
      if (catKey == 'low_intensity') continue;
      
      final cat = _signatureData.categories[catKey];
      final color = _categoryColors[catKey] ?? Gps3Colors.muted;
      final label = manoeuvreLabels[catKey] ?? catKey;

      if (cat != null && (cat.timePct > 0 || cat.mwKj > 0)) {
        _timePercentData.add(RadarChartData(label, cat.timePct, color));
        _mwPercentData.add(RadarChartData(label, cat.mwPct, color));
        _mwByManoeuvreData.add(BarChartData(label, cat.mwKj, color));
        _activeCategoryList.add({'name': label, 'color': color});
      }
    }

    // If no active data found, add zero values for all categories (except low_intensity)
    if (_timePercentData.isEmpty) {
      for (final catKey in orderedCategories) {
        if (catKey == 'low_intensity') continue;
        
        final color = _categoryColors[catKey] ?? Gps3Colors.muted;
        final label = manoeuvreLabels[catKey] ?? catKey;
        _timePercentData.add(RadarChartData(label, 0, color));
        _mwPercentData.add(RadarChartData(label, 0, color));
        _mwByManoeuvreData.add(BarChartData(label, 0, color));
        _activeCategoryList.add({'name': label, 'color': color});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          // Top Row: Two Radar Charts
          Row(
            children: [
              // Movement Signature - Time %
              Expanded(
                child: _buildSectionCard(
                  title: "MOVEMENT SIGNATURE — TIME %",
                  subtitle: "% of session time in each movement category",
                  height: MediaQuery.of(context).size.height * 0.28,
                  child: GpsRadarChart(
                    data: _timePercentData,
                    fillColor: Gps3Colors.cyan,
                    borderColor: Gps3Colors.cyan,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Movement Signature - MW (kJ)
              Expanded(
                child: _buildSectionCard(
                  title: "MOVEMENT SIGNATURE — MW (KJ)",
                  subtitle: "% of total mechanical work by movement category",
                  height: MediaQuery.of(context).size.height * 0.28,
                  child: GpsRadarChart(
                    data: _mwPercentData,
                    fillColor: Gps3Colors.purple,
                    borderColor: Gps3Colors.purple,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // MW by Manoeuvre Bar Chart
          _buildSectionCard(
            title: "MW BY MANOEUVRE",
            subtitle: "Mechanical work (kJ) by movement type",
            height: MediaQuery.of(context).size.height * 0.28,
            child: GpsBarChart(
              data: _mwByManoeuvreData,
              yAxisTitle: 'kJ',
            ),
          ),
          const SizedBox(height: 8),

          // Movement Legend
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
                  "MOVEMENT CATEGORIES",
                  style: TextStyle(
                    fontSize: 10.sp.clamp(12, 16),
                    fontWeight: FontWeight.bold,
                    color: Gps3Colors.cyan,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Legend for radar and bar charts above",
                  style: TextStyle(
                    fontSize: 9.sp.clamp(8, 11),
                    color: Gps3Colors.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: _activeCategoryList
                      .map((cat) => GpsLegendItem(
                            color: cat['color'] as Color,
                            label: cat['name'] as String,
                          ))
                      .toList(),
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
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 9.sp.clamp(8, 11),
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
