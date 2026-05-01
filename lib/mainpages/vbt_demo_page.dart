//
// VBT Demo Page — static/demo data only, no BLE / Riverpod dependencies.
// Intended as a web-visible showcase of the VBT UI.

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'dart:math';
import '../global_data.dart';
import '../widgets/kivo_logo.dart';
import '../widgets/custom_nav_bar.dart';

// ─── Models ──────────────────────────────────────────────────────────────────

class _RepData {
  final String label;
  final double velocity;
  final int setIndex;
  const _RepData(this.label, this.velocity, this.setIndex);
}

class _SetMean {
  final int set;
  final double mean;
  const _SetMean(this.set, this.mean);
}

// ─── Demo datasets ───────────────────────────────────────────────────────────

class _DemoExercise {
  final String name;
  final double weight;
  final double threshold;
  final List<_RepData> reps;

  const _DemoExercise({
    required this.name,
    required this.weight,
    required this.threshold,
    required this.reps,
  });

  List<double> get setMeans {
    final sets = reps.map((r) => r.setIndex).toSet().toList()..sort();
    return sets.map((s) {
      final vs = reps.where((r) => r.setIndex == s).map((r) => r.velocity);
      return vs.reduce((a, b) => a + b) / vs.length;
    }).toList();
  }
}

const List<_DemoExercise> _kDemoExercises = [
  _DemoExercise(
    name: 'Barbell Back Squat',
    weight: 100,
    threshold: 0.80,
    reps: [
      _RepData('S1R1', 1.18, 1), _RepData('S1R2', 1.12, 1), _RepData('S1R3', 1.09, 1),
      _RepData('S1R4', 1.01, 1), _RepData('S1R5', 0.95, 1),
      _RepData('S2R1', 1.05, 2), _RepData('S2R2', 0.99, 2), _RepData('S2R3', 0.91, 2),
      _RepData('S2R4', 0.86, 2), _RepData('S2R5', 0.78, 2),
      _RepData('S3R1', 0.95, 3), _RepData('S3R2', 0.88, 3), _RepData('S3R3', 0.83, 3),
      _RepData('S3R4', 0.75, 3), _RepData('S3R5', 0.70, 3),
    ],
  ),
  _DemoExercise(
    name: 'Barbell Bench Press',
    weight: 80,
    threshold: 0.70,
    reps: [
      _RepData('S1R1', 0.88, 1), _RepData('S1R2', 0.85, 1), _RepData('S1R3', 0.80, 1),
      _RepData('S1R4', 0.76, 1),
      _RepData('S2R1', 0.79, 2), _RepData('S2R2', 0.75, 2), _RepData('S2R3', 0.71, 2),
      _RepData('S2R4', 0.66, 2),
      _RepData('S3R1', 0.72, 3), _RepData('S3R2', 0.68, 3), _RepData('S3R3', 0.63, 3),
    ],
  ),
  _DemoExercise(
    name: 'Hang Power Clean',
    weight: 70,
    threshold: 1.00,
    reps: [
      _RepData('S1R1', 1.42, 1), _RepData('S1R2', 1.38, 1), _RepData('S1R3', 1.30, 1),
      _RepData('S1R4', 1.25, 1),
      _RepData('S2R1', 1.35, 2), _RepData('S2R2', 1.28, 2), _RepData('S2R3', 1.20, 2),
      _RepData('S2R4', 1.15, 2),
      _RepData('S3R1', 1.22, 3), _RepData('S3R2', 1.14, 3), _RepData('S3R3', 1.05, 3),
      _RepData('S3R4', 0.97, 3),
    ],
  ),
];

// ─── Painters ────────────────────────────────────────────────────────────────

class _DottedLinePainter extends CustomPainter {
  final Color color;
  const _DottedLinePainter({this.color = Colors.red});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    const double dashW = 6, dashGap = 4;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashW, 0), paint);
      x += dashW + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ─── Page ────────────────────────────────────────────────────────────────────

class VbtDemoPage extends StatefulWidget {
  const VbtDemoPage({super.key});

  @override
  State<VbtDemoPage> createState() => _VbtDemoPageState();
}

enum _ViewMode { graph, target }

class _VbtDemoPageState extends State<VbtDemoPage> {
  int _exerciseIndex = 0;
  _ViewMode _viewMode = _ViewMode.target;

  _DemoExercise get _ex => _kDemoExercises[_exerciseIndex];

  double get _lastVelocity => _ex.reps.last.velocity;
  double get _liveMean => _ex.setMeans.last;

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      child: Stack(
        children: [
          SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: wirePanel(
              width: MediaQuery.of(context).size.width * 0.6,
              border: Border.all(color: Colors.transparent, width: 0),
              child: Column(
                children: [
                  KivoLogo(width: 50, height: 50),

                  _buildDemoBanner(),
                  const SizedBox(height: 6),

                  // ── Header row ───────────────────────────────────────────────
                  _buildHeader(),
                  const SizedBox(height: 10),

                  // ── Exercise tabs ────────────────────────────────────────────
                  _buildExerciseTabs(),
                  const SizedBox(height: 8),

                  // ── Weight + threshold summary ───────────────────────────────
                  SmallCenteredPanel(
                    height: 80,
                    child: Row(
                      children: [
                        Expanded(child: _infoTile('Weight', '${_ex.weight.toStringAsFixed(0)} kg', Colors.black87)),
                        const SizedBox(width: 12),
                        Expanded(child: _infoTile('Min Threshold', '${_ex.threshold.toStringAsFixed(2)} m/s', Colors.red)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Main chart panel ─────────────────────────────────────────
                  SmallCenteredPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${_ex.name} — Velocity per Rep',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),

                        if (_viewMode == _ViewMode.graph) ...[
                          _buildBarChart(),
                          const SizedBox(height: 10),
                          _buildLegend(),
                        ] else ...[
                          _buildTargetCard(),
                          const SizedBox(height: 10),
                          _buildLegend(),
                        ],

                        const SizedBox(height: 12),
                        _buildStatsRow(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── Trend chart ──────────────────────────────────────────────
                  SmallCenteredPanel(child: _buildTrendChart()),

                  const SizedBox(height: 24),

                  // ── Session summary table ────────────────────────────────────
                  SmallCenteredPanel(child: _buildSessionTable()),

                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),

          // ── Demo watermark badge ─────────────────────────────────────────────
          Positioned(
            top: 12,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_circle_outline_rounded, size: 13, color: Colors.orange.shade700),
                  const SizedBox(width: 4),
                  Text(
                    'DEMO DATA',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // // ── Floating nav bar ─────────────────────────────────────────────────
          // Positioned(
          //   left: 24,
          //   bottom: 10,
          //   right: 24,
          //   child: Container(
          //     decoration: BoxDecoration(
          //       color: const Color.fromARGB(0, 255, 255, 255).withValues(alpha: 0),
          //     ),
          //     child: CustomNavBar(selectedIndex: 4),
          //   ),
          // ),
        ],
      ),
    );
  }

  // ── Demo banner ──────────────────────────────────────────────────────────────

  Widget _buildDemoBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.blue.shade700, Colors.blue.shade500],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.speed_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Velocity-Based Training',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    'Live demo — connect a sensor to track real lifts',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header row ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // "Device" indicator — always shows demo state
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.orange,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.orange.withValues(alpha: 0.5),
                      blurRadius: 6,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Demo Session',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text('This Feature is available in mobile app only',
                      style: TextStyle(fontSize: 12, color: const Color.fromARGB(255, 0, 0, 0))),
                ],
              ),
            ],
          ),

          // Graph / Target toggle
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _toggleBtn('Graph', _ViewMode.graph),
                _toggleBtn('Target', _ViewMode.target),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggleBtn(String label, _ViewMode mode) {
    final selected = _viewMode == mode;
    return GestureDetector(
      onTap: () => setState(() => _viewMode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 2))]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? Colors.black87 : Colors.black45,
          ),
        ),
      ),
    );
  }

  // ── Exercise tabs ─────────────────────────────────────────────────────────────

  Widget _buildExerciseTabs() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _kDemoExercises.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final active = i == _exerciseIndex;
          final shortName = _kDemoExercises[i].name
              .replaceAll('Barbell ', '')
              .replaceAll('Hang ', '');
          return GestureDetector(
            onTap: () => setState(() => _exerciseIndex = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: active ? Colors.blue : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: active ? Colors.blue : Colors.grey.shade300),
              ),
              child: Text(
                shortName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : Colors.black54,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Info tile ─────────────────────────────────────────────────────────────────

  Widget _infoTile(String label, String value, Color color) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
            textAlign: TextAlign.center),
        Text(label,
            style: const TextStyle(fontSize: 10, color: Colors.black54),
            textAlign: TextAlign.center),
      ],
    );
  }

  // ── Target velocity card ──────────────────────────────────────────────────────

  Widget _buildTargetCard() {
    final velocity  = _lastVelocity;
    final threshold = _ex.threshold;
    final diff      = velocity - threshold;
    final isAbove   = velocity >= threshold;

    final cardColor = isAbove ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final statusBg  = isAbove ? const Color(0xFFF0FDF4) : const Color(0xFFFEF2F2);
    final statusTxt = isAbove ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final statusLbl = isAbove ? '✓ Above Threshold' : '✗ Below Threshold';

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: cardColor.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                velocity.toStringAsFixed(2),
                style: const TextStyle(fontSize: 72, fontWeight: FontWeight.bold, color: Colors.white, height: 1.0),
              ),
              const SizedBox(height: 4),
              const Text('m/s', style: TextStyle(fontSize: 18, color: Colors.white70, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: statusBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: statusTxt.withValues(alpha: 0.3)),
          ),
          child: Text(statusLbl,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: statusTxt)),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Threshold: ', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            Text('${threshold.toStringAsFixed(2)} m/s',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('·', style: TextStyle(color: Colors.grey.shade400)),
            ),
            Text('Diff: ', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            Text(
              '${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isAbove ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Bar chart ─────────────────────────────────────────────────────────────────

  Widget _buildBarChart() {
    final data      = _ex.reps;
    final threshold = _ex.threshold;
    final allV      = data.map((d) => d.velocity).toList();
    final yMin      = (allV.reduce(min) - 0.15).clamp(0.0, double.infinity);
    final yMax      = allV.reduce(max) + 0.20;

    // Build set divider plot bands
    final dividers = <PlotBand>[];
    final maxSet = data.map((d) => d.setIndex).reduce(max);
    for (int s = 1; s < maxSet; s++) {
      final lastIdx = data.lastIndexWhere((d) => d.setIndex == s);
      if (lastIdx != -1 && lastIdx < data.length - 1) {
        dividers.add(PlotBand(
          isVisible: true,
          start: data[lastIdx].label,
          end: data[lastIdx].label,
          borderColor: Colors.black26,
          borderWidth: 1,
          dashArray: const <double>[4, 4],
        ));
      }
    }

    return SizedBox(
      height: 220,
      child: SfCartesianChart(
        margin: EdgeInsets.zero,
        plotAreaBorderWidth: 0,
        backgroundColor: Colors.transparent,
        primaryXAxis: CategoryAxis(
          labelStyle: const TextStyle(fontSize: 8, color: Colors.black54),
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0.5, color: Colors.black26),
          labelRotation: -30,
          plotBands: dividers,
        ),
        primaryYAxis: NumericAxis(
          minimum: yMin,
          maximum: yMax,
          interval: 0.3,
          labelStyle: const TextStyle(fontSize: 9, color: Colors.black54),
          axisLine: const AxisLine(width: 0),
          majorGridLines: const MajorGridLines(
            width: 0.5,
            color: Colors.black12,
            dashArray: <double>[4, 4],
          ),
          plotBands: [
            PlotBand(
              isVisible: true,
              start: threshold,
              end: threshold,
              borderColor: Colors.red,
              borderWidth: 1.5,
              dashArray: const <double>[6, 4],
            ),
          ],
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          format: 'point.x : point.y m/s',
          tooltipPosition: TooltipPosition.pointer,
        ),
        series: <CartesianSeries>[
          ColumnSeries<_RepData, String>(
            dataSource: data,
            xValueMapper: (d, _) => d.label,
            yValueMapper: (d, _) => d.velocity,
            pointColorMapper: (d, _) {
              if (d.velocity > threshold) return const Color(0xFF4CAF50);
              if (d.velocity < threshold) return const Color(0xFFE53935);
              return const Color(0xFFFFC107);
            },
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(4),
            ),
            dataLabelSettings: const DataLabelSettings(
              isVisible: true,
              labelAlignment: ChartDataLabelAlignment.top,
              textStyle: TextStyle(fontSize: 8, color: Colors.black54, fontWeight: FontWeight.bold),
            ),
            dataLabelMapper: (d, _) => d.velocity.toStringAsFixed(2),
            width: 0.6,
            spacing: 0.1,
            animationDuration: 500,
          ),
        ],
      ),
    );
  }

  // ── Legend ────────────────────────────────────────────────────────────────────

  Widget _buildLegend() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 4,
      children: [
        _legendDot(const Color(0xFF4CAF50), 'Above'),
        _legendDot(const Color(0xFFFFC107), 'Warning'),
        _legendDot(const Color(0xFFE53935), 'Below'),
        _legendDashed(Colors.red, 'Threshold'),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54)),
    ]);
  }

  Widget _legendDashed(Color color, String label) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: 20, height: 12, child: CustomPaint(painter: _DottedLinePainter(color: color))),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54)),
    ]);
  }

  // ── Stats row ─────────────────────────────────────────────────────────────────

  Widget _buildStatsRow() {
    final means    = _ex.setMeans;
    final totalSet = means.length;
    final totalRep = _ex.reps.length;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _statBadge('Sets', totalSet.toString(), Colors.blue),
        _statBadge('Reps', totalRep.toString(), Colors.orange),
        _statBadge('Last Mean', _liveMean.toStringAsFixed(2), Colors.purple),
        _statBadge('Threshold', '${_ex.threshold.toStringAsFixed(2)} m/s', Colors.red),
      ],
    );
  }

  Widget _statBadge(String label, String value, Color color) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
      Text(label, style: const TextStyle(fontSize: 9, color: Colors.black54)),
    ]);
  }

  // ── Trend chart ───────────────────────────────────────────────────────────────

  Widget _buildTrendChart() {
    final means     = _ex.setMeans;
    final threshold = _ex.threshold;
    final chartData = means.asMap().entries.map((e) => _SetMean(e.key + 1, e.value)).toList();
    final yMin      = (means.reduce(min) - 0.15).clamp(0.0, double.infinity);
    final yMax      = means.reduce(max) + 0.20;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Set Mean Velocity Trend',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          child: SfCartesianChart(
            margin: EdgeInsets.zero,
            plotAreaBorderWidth: 0,
            primaryXAxis: NumericAxis(
              title: AxisTitle(text: 'Set', textStyle: const TextStyle(fontSize: 10)),
              interval: 1,
              majorGridLines: const MajorGridLines(width: 0),
            ),
            primaryYAxis: NumericAxis(
              title: AxisTitle(text: 'Mean (m/s)', textStyle: const TextStyle(fontSize: 10)),
              minimum: yMin,
              maximum: yMax,
              plotBands: [
                PlotBand(
                  isVisible: true,
                  start: threshold,
                  end: threshold,
                  borderColor: Colors.red,
                  borderWidth: 2,
                  dashArray: const <double>[6, 4],
                  text: 'Threshold ${threshold.toStringAsFixed(2)} m/s',
                  textStyle: const TextStyle(fontSize: 9, color: Colors.red),
                  verticalTextAlignment: TextAnchor.end,
                ),
              ],
            ),
            tooltipBehavior: TooltipBehavior(enable: true, header: 'Set'),
            series: <CartesianSeries>[
              AreaSeries<_SetMean, int>(
                dataSource: chartData,
                xValueMapper: (d, _) => d.set,
                yValueMapper: (d, _) => d.mean,
                color: Colors.blue.withValues(alpha: 0.15),
                borderWidth: 0,
              ),
              LineSeries<_SetMean, int>(
                dataSource: chartData,
                xValueMapper: (d, _) => d.set,
                yValueMapper: (d, _) => d.mean,
                color: Colors.blue,
                width: 2.5,
                markerSettings: const MarkerSettings(
                  isVisible: true,
                  shape: DataMarkerType.circle,
                  width: 8,
                  height: 8,
                  color: Colors.white,
                  borderColor: Colors.blue,
                  borderWidth: 2,
                ),
                dataLabelSettings: const DataLabelSettings(
                  isVisible: true,
                  labelAlignment: ChartDataLabelAlignment.top,
                  textStyle: TextStyle(fontSize: 9, color: Colors.black54),
                ),
                dataLabelMapper: (d, _) => d.mean.toStringAsFixed(2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Session summary table ─────────────────────────────────────────────────────

  Widget _buildSessionTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.list_alt_rounded, size: 14, color: Colors.blueGrey),
            const SizedBox(width: 6),
            const Text('Demo Session Summary',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blueGrey)),
            const Spacer(),
            Text('${_kDemoExercises.length} exercises',
                style: const TextStyle(fontSize: 11, color: Colors.black38)),
          ],
        ),
        const SizedBox(height: 6),
        // Header
        Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          ),
          child: _tableRow(isHeader: true),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade200),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
          ),
          child: Column(
            children: _kDemoExercises.asMap().entries.map((entry) {
              final i    = entry.key;
              final ex   = entry.value;
              final isActive = i == _exerciseIndex;
              final isLast   = i == _kDemoExercises.length - 1;
              return Column(
                children: [
                  InkWell(
                    onTap: () => setState(() => _exerciseIndex = i),
                    borderRadius: isLast
                        ? const BorderRadius.vertical(bottom: Radius.circular(8))
                        : BorderRadius.zero,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isActive ? Colors.blue.shade50 : Colors.transparent,
                        borderRadius: isLast
                            ? const BorderRadius.vertical(bottom: Radius.circular(8))
                            : BorderRadius.zero,
                      ),
                      child: _tableRow(
                        isHeader: false,
                        isActive: isActive,
                        cells: [
                          ex.name,
                          ex.setMeans.length.toString(),
                          ex.reps.length.toString(),
                          '${ex.weight.toStringAsFixed(0)} kg',
                          '${ex.threshold.toStringAsFixed(2)}',
                        ],
                      ),
                    ),
                  ),
                  if (!isLast) Divider(height: 1, color: Colors.grey.shade200, indent: 8, endIndent: 8),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _tableRow({
    required bool isHeader,
    bool isActive = false,
    List<String>? cells,
  }) {
    final headers = const ['Exercise', 'Sets', 'Reps', 'Weight', 'Thr.'];
    final flexes  = [5, 2, 2, 3, 2];
    final display = cells ?? headers;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: display.asMap().entries.map((e) {
          final flex   = flexes[e.key];
          final isName = e.key == 0;
          return Expanded(
            flex: flex,
            child: Text(
              e.value,
              style: TextStyle(
                fontSize: isHeader ? 10 : 11,
                fontWeight: isHeader
                    ? FontWeight.bold
                    : isName
                        ? FontWeight.w600
                        : FontWeight.normal,
                color: isHeader
                    ? Colors.black54
                    : isActive && isName
                        ? Colors.blue
                        : Colors.black87,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 2,
            ),
          );
        }).toList(),
      ),
    );
  }
}
