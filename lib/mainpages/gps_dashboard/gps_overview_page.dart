import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kivomotion/utils/gps3_analysis.dart';
import 'gps3_chart_widgets.dart';

class GpsOverviewPage extends StatefulWidget {
  final Gps3Analysis analysis;

  const GpsOverviewPage({Key? key, required this.analysis}) : super(key: key);

  @override
  State<GpsOverviewPage> createState() => _GpsOverviewPageState();
}

class _GpsOverviewPageState extends State<GpsOverviewPage> {
  // Data from Gps3Analysis
  late SessionSummaryData _sessionSummary;
  late Gps2vs3ComparisonData _gps2vs3;
  late MwDecompositionData _mwDecomp;
  late List<SpeedZoneData> _speedZones;
  late BundleWeyandData _bundleWeyand;

  @override
  void initState() {
    super.initState();
    _loadAnalysisData();
  }

  @override
  void didUpdateWidget(GpsOverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.analysis != widget.analysis) {
      _loadAnalysisData();
    }
  }

  void _loadAnalysisData() {
    _sessionSummary = widget.analysis.getSessionSummary();
    _gps2vs3 = widget.analysis.getGps2vs3Comparison();
    _mwDecomp = widget.analysis.getMwDecomposition();
    _speedZones = widget.analysis.getSpeedZones();
    _bundleWeyand = widget.analysis.getBundleWeyandModel();
  }

  // Speed zone colors
  Color _getSpeedZoneColor(String zoneName) {
    switch (zoneName.toLowerCase()) {
      case 'walking':
        return Gps3Colors.blue;
      case 'jogging':
        return Gps3Colors.green;
      case 'running':
        return Gps3Colors.yellow;
      case 'hsr':
        return Gps3Colors.orange;
      case 'sprinting':
      case 'sprint':
        return Gps3Colors.red;
      default:
        return Gps3Colors.muted;
    }
  }

  Widget _buildSectionCard({
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Gps3Colors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11.sp.clamp(10, 13),
              fontWeight: FontWeight.w700,
              color: Gps3Colors.cyan,
              letterSpacing: 0.8,
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10.sp.clamp(9, 12),
                  color: Gps3Colors.black,
                ),
              ),
            )
          else
            const SizedBox(height: 10),
          Expanded(child: child),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return SingleChildScrollView(
      child: Column(
        children: [
          // Session Summary
          wirePanel(
            width: screenWidth,
            height: screenHeight * 0.26,
            margin: const EdgeInsets.all(2),
            border: Border.all(color: const Color.fromARGB(255, 1, 67, 117)),
            child: _buildSectionCard(
              title: "Session Summary",
              subtitle: "Key metrics at a glance",
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.6,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  GpsStatCard(
                    label: "Distance",
                    value: (_sessionSummary.totalDistanceM / 1000).toStringAsFixed(1),
                    unit: "km",
                    valueColor: Gps3Colors.cyan,
                  ),
                  GpsStatCard(
                    label: "Duration",
                    value: _sessionSummary.durationMin.toStringAsFixed(1),
                    unit: "min",
                    valueColor: Gps3Colors.purple,
                  ),
                  GpsStatCard(
                    label: "Top Speed",
                    value: _sessionSummary.topSpeedKmh.toStringAsFixed(1),
                    unit: "km/h",
                    valueColor: Gps3Colors.pink,
                  ),
                  GpsStatCard(
                    label: "Total MW",
                    value: _sessionSummary.totalMwKj.toStringAsFixed(1),
                    unit: "kJ",
                    valueColor: Gps3Colors.green,
                  ),
                  GpsStatCard(
                    label: "Peak MP",
                    value: _sessionSummary.peakMpWkg.toStringAsFixed(1),
                    unit: "W/kg",
                    valueColor: Gps3Colors.orange,
                  ),
                  GpsStatCard(
                    label: "m/min",
                    value: _sessionSummary.mPerMin.toStringAsFixed(1),
                    unit: "",
                    valueColor: Gps3Colors.blue,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // GPS 2.0 vs 3.0 and MW Decomposition
          Row(
            children: [
              Expanded(
                child: wirePanel(
                  height: screenHeight * 0.22,
                  margin: const EdgeInsets.only(right: 4, left: 2),
                  border: Border.all(color: const Color.fromARGB(255, 1, 67, 117), width: 1),
                  child: _buildSectionCard(
                    title: "GPS 2.0 vs 3.0",
                    subtitle: "What traditional metrics miss",
                    child: Column(
                      children: [
                        Expanded(
                          child: GpsDoughnutChart(
                            data: [
                              DoughnutChartData("Linear", _gps2vs3.gps3LinearMwKj, Gps3Colors.blue),
                              DoughnutChartData("Non-Linear", _gps2vs3.gps3NonlinearMwKj, Gps3Colors.pink),
                            ],
                            centerValue: "${_gps2vs3.pctMwMissedByGps2.toStringAsFixed(1)}%",
                            centerLabel: "MISSED",
                            centerColor: Gps3Colors.pink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        GpsLegendRow(items: [
                          GpsLegendItem(color: Gps3Colors.blue, label: "Linear ${_gps2vs3.gps3LinearMwKj.toStringAsFixed(1)} kJ"),
                          GpsLegendItem(color: Gps3Colors.pink, label: "Non-linear ${_gps2vs3.gps3NonlinearMwKj.toStringAsFixed(1)} kJ"),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: wirePanel(
                  height: screenHeight * 0.22,
                  margin: const EdgeInsets.only(left:4, right:2),
                  border: Border.all(color: const Color.fromARGB(255, 1, 67, 117), width: 1),
                  child: _buildSectionCard(
                    title: "MW Decomposition",
                    subtitle: "MWthigh vs MWstride (Buchheit Fig.18)",
                    child: Column(
                      children: [
                        Expanded(
                          child: GpsDoughnutChart(
                            data: [
                              DoughnutChartData("MWthigh", _mwDecomp.mwThighKj, Gps3Colors.purple),
                              DoughnutChartData("MWstride", _mwDecomp.mwStrideKj, Gps3Colors.green),
                            ],
                            centerValue: "${_mwDecomp.mwThighPct.toStringAsFixed(0)}%",
                            centerLabel: "THIGH",
                            centerColor: Gps3Colors.purple,
                          ),
                        ),
                        const SizedBox(height: 6),
                        GpsLegendRow(items: [
                          GpsLegendItem(color: Gps3Colors.purple, label: "MWthigh ${_mwDecomp.mwThighKj.toStringAsFixed(1)} kJ"),
                          GpsLegendItem(color: Gps3Colors.green, label: "MWstride ${_mwDecomp.mwStrideKj.toStringAsFixed(1)} kJ"),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Speed Zones
          wirePanel(
            width: screenWidth,
            height: screenHeight * 0.22,
            margin: const EdgeInsets.all(2),
            border: Border.all(color: const Color.fromARGB(255, 1, 67, 117), width: 1),
            child: _buildSectionCard(
              title: "Speed Zones (GPS 2.0)",
              subtitle: "Absolute threshold distance",
              child: GpsBarChart(
                data: _speedZones
                    .map((z) => BarChartData(
                          z.zoneName,
                          z.distanceM,
                          _getSpeedZoneColor(z.zoneName),
                        ))
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Bundle-Weyand Model
          wirePanel(
            width: screenWidth,
            height: screenHeight * 0.22,
            margin: const EdgeInsets.all(2),
            border: Border.all(color: const Color.fromARGB(255, 1, 67, 117), width: 1),
            child: _buildSectionCard(
              title: "Bundle–Weyand Model",
              subtitle: "Peak 1-min vs estimated capacity",
              child: GpsProgressBar(
                percentage: _bundleWeyand.peakAsPctOfMax,
                label: "${_bundleWeyand.peakAsPctOfMax.toStringAsFixed(1)}% of estimated max",
                leftLabel: "Session peak: ${_bundleWeyand.sessionPeak1minMpWkg.toStringAsFixed(2)} W/kg",
                rightLabel: "Est. max MP₁ₘᵢₙ: ${_bundleWeyand.estimatedMaxMp1minWkg.toStringAsFixed(2)} W/kg",
                note: "Paper ref: 78±10% (range 59–97%)",
              ),
            ),
          ),
        ],
      ),
    );
  }
}
