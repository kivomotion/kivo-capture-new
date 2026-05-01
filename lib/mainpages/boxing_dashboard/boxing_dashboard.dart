import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:ui' show FontFeature;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';
import '../../utils/sports_algo/punch_analyzer.dart';
import 'dart:math';

class BoxingsDashboardPage extends StatefulWidget {
  @override
  State<BoxingsDashboardPage> createState() => _BoxingsDashboardPageState();
}

class _BoxingsDashboardPageState extends State<BoxingsDashboardPage> {
  String? _athleteName;
  bool _isLoading = true;
  String _loadingText = '';

  // Chart data - populated by loadPunchData()
  List<PunchData> _punchTimeline = [];
  String _timelineFilter = 'All'; // 'All', 'Left', 'Right'
  List<FatigueData> _fatigueData = [];
  String _fatigueFilter = 'All'; // 'All', 'Left', 'Right'
  List<FatigueData> _fatigueLeftData = [];
  List<FatigueData> _fatigueRightData = [];
  List<VarianceData> _varianceData = [];
  List<EfficiencyData> _efficiencyLeftData = [];
  List<EfficiencyData> _efficiencyRightData = [];
  List<TypeDistribution> _typeDistribution = [];
  List<PowerByType> _powerByType = [];
  List<ActivityData> _activityData = [];

  // Top 5 hardest punches
  List<Punch> _topPunches = [];

  // Summary stats - calculated from punch data
  int _totalPunches = 0;
  int _leftPunches = 0;
  int _rightPunches = 0;
  double _avgPower = 0.0;
  double _maxPower = 0.0;
  double _impactRate = 0.0;
  double _fatigueIndex = 0.0;

  // Efficiency averages
  double _leftEfficiencyAvg = 0.0;
  double _rightEfficiencyAvg = 0.0;
  double _leftVarianceAvg = 0.0;
  double _rightVarianceAvg = 0.0;

  // Athlete list loaded from backend
  List<Map<String, dynamic>> _athletes = [];

  final GlobalKey _athleteIconKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _fetchAthleteListAndInit();
  }

  // ====================================================================
  // ATHLETE LOADING
  // ====================================================================

  Future<void> _fetchAthleteListAndInit() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final userType = prefs.getString('userType')?.toLowerCase() ?? '';

    if (userId == null) {
      if (mounted) setState(() { _athletes = []; });
      return;
    }

    List<Map<String, dynamic>> athletes = [];

    if (userType == 'athlete') {
      debugPrint('Boxing Dashboard: Athlete user detected, loading only own data for $userId');
      final firstName = prefs.getString('userFirstName') ?? '';
      final lastName = prefs.getString('userLastName') ?? '';
      final name = ('$firstName $lastName').trim();
      athletes = [
        {'id': userId, 'name': name.isNotEmpty ? name : 'My Data'},
      ];
    } else {
      try {
        final url =
            'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';
        final response = await http.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'userID': userId, 'action': 'getTeamData'}),
        );

        debugPrint('Boxing Dashboard: API response status: ${response.statusCode}');

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          List<Map<String, dynamic>> rawAthletes = [];

          if (data is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data);
          } else if (data is Map && data['athletes'] is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data['athletes']);
          }

          final normalized = rawAthletes.map((ath) {
            final id =
                (ath['userId'] ?? ath['userID'] ?? ath['id'] ?? ath['athleteId'] ?? ath['userDataId'])
                    ?.toString() ??
                    '';
            final first = (ath['userFirstName'] ?? ath['firstName'] ?? '')?.toString() ?? '';
            final last = (ath['userLastName'] ?? ath['lastName'] ?? '')?.toString() ?? '';
            final name = ('$first $last').trim();
            return {
              'id': id,
              'name': name.isNotEmpty ? name : (ath['displayName'] ?? ath['name'] ?? 'Unnamed User'),
            };
          }).toList();

          athletes = normalized.where((a) {
            final aid = (a['id'] ?? '').toString();
            if (aid.isEmpty) return false;
            return aid != userId;
          }).toList();

          debugPrint('Boxing Dashboard: Loaded ${athletes.length} athletes');
        }
      } catch (e, st) {
        debugPrint('Boxing Dashboard: Error fetching athlete list: $e\n$st');
      }
    }

    if (mounted) {
      setState(() { _athletes = athletes; });
      if (_athletes.isNotEmpty) {
        _onSelectAthlete(_athletes.first['id']);
      }
    }
  }

  // ====================================================================
  // ATHLETE SELECTION + FULL PIPELINE
  // ====================================================================

  void _onSelectAthlete(String? userId) async {
    if (userId == null) return;

    final athlete = _athletes.firstWhere(
      (a) => a['id'] == userId,
      orElse: () => <String, dynamic>{'name': 'Athlete'},
    );

    setState(() {
      _athleteName = athlete['name'] ?? 'Athlete';
      _isLoading = true;
      _loadingText = 'Fetching session data...';
    });

    print("parsing shadow data for athleteId: $userId");

    final shadowRows = await _fetchLatestShadowCsv(userId);

    if (shadowRows.isEmpty) {
      debugPrint('No shadow session data found');
      setState(() {
        _isLoading = false;
        _loadingText = '';
      });
      return;
    }

    setState(() { _loadingText = 'Analyzing punches...'; });

    // Move heavy punch analysis to a microtask to keep loading spinner visible
    Future.microtask(() {
      // 1. Build SensorFrames from parsed rows
      if (shadowRows.isNotEmpty) {
        print('CSV headers: ' + shadowRows.first.keys.join(', '));
      }
      for (var i = 0; i < 5 && i < shadowRows.length; i++) {
        final row = shadowRows[i];
        print('Row $i LEFT: ' + [
          row['AccX (g)_L'], row['AccY (g)_L'], row['AccZ (g)_L'],
          row['GyroX (deg/s)_L'], row['GyroY (deg/s)_L'], row['GyroZ (deg/s)_L'],
          row['EulerX (deg)_L'], row['LinAccX (g)_L'], row['LinAccY (g)_L'], row['LinAccZ (g)_L'],
        ].join(', '));
        print('Row $i RIGHT: ' + [
          row['AccX (g)_R'], row['AccY (g)_R'], row['AccZ (g)_R'],
          row['GyroX (deg/s)_R'], row['GyroY (deg/s)_R'], row['GyroZ (deg/s)_R'],
          row['EulerX (deg)_R'], row['LinAccX (g)_R'], row['LinAccY (g)_R'], row['LinAccZ (g)_R'],
        ].join(', '));
      }
      final frames = _buildSensorFrames(shadowRows);

      // 2. Run algorithm
      final analyzer = PunchAnalyzer();
      final leftPunches = analyzer.processFrame(frames['Left']!, 'Left');
      final rightPunches = analyzer.processFrame(frames['Right']!, 'Right');
      final allPunches = [...leftPunches, ...rightPunches]
        ..sort((a, b) => a.peakTime.compareTo(b.peakTime));
      if (allPunches.isEmpty) {
        setState(() {
          _isLoading = false;
          _loadingText = '';
        });
        return;
      }
      // 3. Map to chart models
      final punchTimeline = allPunches
          .map((p) => PunchData(p.hand, p.peakTime, p.peakAcceleration, p.isImpact, p.punchType))
          .toList();
      final fatigueData = _computeFatigue(allPunches);
      final fatigueLeftData = _computeFatigue(leftPunches);
      final fatigueRightData = _computeFatigue(rightPunches);
      final efficiencyLeft = leftPunches
          .map((p) => EfficiencyData(
                p.peakTime,
                p.retractionAcceleration / p.peakAcceleration.clamp(0.01, 999),
              ))
          .toList();
      final efficiencyRight = rightPunches
          .map((p) => EfficiencyData(
                p.peakTime,
                p.retractionAcceleration / p.peakAcceleration.clamp(0.01, 999),
              ))
          .toList();
      final varianceData = _computeVariance(leftPunches, rightPunches);
      const typeColors = {
        'Jab': Color(0xFF3B82F6),
        'Hook': Color(0xFFFBBF24),
        'Uppercut': Color(0xFFEF4444),
      };
      final typeDistribution = ['Jab', 'Hook', 'Uppercut'].map((t) {
        return TypeDistribution(
          t,
          allPunches.where((p) => p.punchType == t).length,
          typeColors[t]!,
        );
      }).toList();
      final powerByType = ['Jab', 'Hook', 'Uppercut'].map((t) {
        final typed = allPunches.where((p) => p.punchType == t).toList();
        final avg = typed.isEmpty
            ? 0.0
            : typed.map((p) => p.peakAcceleration).reduce((a, b) => a + b) / typed.length;
        return PowerByType(t, avg, typeColors[t]!);
      }).toList();
      final activityData = _computeActivity(allPunches);
      final sortedByPower = [...allPunches]
        ..sort((a, b) => b.peakAcceleration.compareTo(a.peakAcceleration));
      final topPunches = sortedByPower.take(5).toList();
      final leftEffAvg = efficiencyLeft.isEmpty
          ? 0.0
          : efficiencyLeft.map((e) => e.efficiency).reduce((a, b) => a + b) / efficiencyLeft.length;
      final rightEffAvg = efficiencyRight.isEmpty
          ? 0.0
          : efficiencyRight.map((e) => e.efficiency).reduce((a, b) => a + b) / efficiencyRight.length;
      final leftVarAvg = varianceData.isEmpty
          ? 0.0
          : varianceData.map((v) => v.leftVariance).reduce((a, b) => a + b) / varianceData.length;
      final rightVarAvg = varianceData.isEmpty
          ? 0.0
          : varianceData.map((v) => v.rightVariance).reduce((a, b) => a + b) / varianceData.length;
      final summary = analyzer.summary(allPunches);
      setState(() {
        _totalPunches = summary.total;
        _leftPunches = leftPunches.length;
        _rightPunches = rightPunches.length;
        _avgPower = summary.avgPeakAcceleration;
        _maxPower = summary.maxPeakAcceleration;
        _impactRate = summary.impactRate;
        _fatigueData = fatigueData;
        _fatigueLeftData = fatigueLeftData;
        _fatigueRightData = fatigueRightData;
        _fatigueIndex = fatigueData.isEmpty
            ? 0.0
            : fatigueData.map((f) => f.fatigue).reduce((a, b) => a + b) / fatigueData.length;
        _leftEfficiencyAvg = leftEffAvg;
        _rightEfficiencyAvg = rightEffAvg;
        _leftVarianceAvg = leftVarAvg;
        _rightVarianceAvg = rightVarAvg;
        _topPunches = topPunches;
        _isLoading = false;
        _loadingText = '';
      });
      loadPunchData(
        punchTimeline: punchTimeline,
        fatigueData: fatigueData,
        efficiencyLeftData: efficiencyLeft,
        efficiencyRightData: efficiencyRight,
        varianceData: varianceData,
        typeDistribution: typeDistribution,
        powerByType: powerByType,
        activityData: activityData,
      );
    });
  }

  // ====================================================================
  // S3 FETCH + CSV PARSE
  // ====================================================================

  Future<List<Map<String, dynamic>>> _fetchLatestShadowCsv(String athleteId) async {
    try {
      final listOperation = await Amplify.Storage.list(
        path: StoragePath.fromString('public/$athleteId/boxing_data'),
      );
      final listResult = await listOperation.result;
      final files = listResult.items
          .where((item) => item.path.toLowerCase().endsWith('_shadow.csv'))
          .toList();
      if (files.isEmpty) return [];

      files.sort((a, b) =>
          b.lastModified?.compareTo(a.lastModified ?? DateTime(1970)) ?? 0);
      final latestFile = files.first;

      final downloadOperation = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(latestFile.path),
      );
      final downloadResult = await downloadOperation.result;
      print('Downloaded shadow CSV: ${latestFile.path}');
      final fileString = String.fromCharCodes(downloadResult.bytes);
      final lines =
          fileString.split('\n').where((l) => l.trim().isNotEmpty).toList();
      if (lines.isEmpty) return [];
      return _parseCsvLinesGeneric(lines);
    } catch (e) {
      debugPrint('Error fetching shadow CSV from S3: $e');
      return [];
    }
  }

  List<Map<String, dynamic>> _parseCsvLinesGeneric(List<String> lines) {
    if (lines.isEmpty) return [];
    final header = lines.first.split(',').map((e) => e.trim()).toList();
    final allRows = <Map<String, dynamic>>[];
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final parts = lines[i].split(',');
      final row = <String, dynamic>{};
      for (int j = 0; j < header.length; j++) {
        if (j < parts.length) row[header[j]] = parts[j].trim();
      }
      allRows.add(row);
    }
    return allRows;
  }

  // ====================================================================
  // SENSOR FRAME BUILDER  (bridges your parser → algorithm)
  // ====================================================================

  Map<String, SensorFrame> _buildSensorFrames(List<Map<String, dynamic>> rows) {
    double v(Map row, String key) {
      final raw = row[key]?.toString() ?? '';
      // Parse as double with up to 8 decimal places
      final parsed = double.tryParse(raw);
      if (parsed == null) return 0.0;
      // Truncate/round to 8 decimal places for precision
      return double.parse(parsed.toStringAsFixed(8));
    }

    final ts = rows.map((r) => v(r, 'Timestamp (s)')).toList();

    return {
      'Left': SensorFrame(
        timestamp: ts,
        accX: rows.map((r) => v(r, 'AccX (g)_L')).toList(),
        accY: rows.map((r) => v(r, 'AccY (g)_L')).toList(),
        accZ: rows.map((r) => v(r, 'AccZ (g)_L')).toList(),
        gyroX: rows.map((r) => v(r, 'GyroX (deg/s)_L')).toList(),
        gyroY: rows.map((r) => v(r, 'GyroY (deg/s)_L')).toList(),
        gyroZ: rows.map((r) => v(r, 'GyroZ (deg/s)_L')).toList(),
        eulerX: rows.map((r) => v(r, 'EulerX (deg)_L')).toList(),
        linAccX: rows.map((r) => v(r, 'LinAccX (g)_L')).toList(),
        linAccY: rows.map((r) => v(r, 'LinAccY (g)_L')).toList(),
        linAccZ: rows.map((r) => v(r, 'LinAccZ (g)_L')).toList(),
      ),
      'Right': SensorFrame(
        timestamp: ts,
        accX: rows.map((r) => v(r, 'AccX (g)_R')).toList(),
        accY: rows.map((r) => v(r, 'AccY (g)_R')).toList(),
        accZ: rows.map((r) => v(r, 'AccZ (g)_R')).toList(),
        gyroX: rows.map((r) => v(r, 'GyroX (deg/s)_R')).toList(),
        gyroY: rows.map((r) => v(r, 'GyroY (deg/s)_R')).toList(),
        gyroZ: rows.map((r) => v(r, 'GyroZ (deg/s)_R')).toList(),
        eulerX: rows.map((r) => v(r, 'EulerX (deg)_R')).toList(),
        linAccX: rows.map((r) => v(r, 'LinAccX (g)_R')).toList(),
        linAccY: rows.map((r) => v(r, 'LinAccY (g)_R')).toList(),
        linAccZ: rows.map((r) => v(r, 'LinAccZ (g)_R')).toList(),
      ),
    };
  }

  // ====================================================================
  // DERIVED METRIC HELPERS
  // ====================================================================

  /// Rolling 8-punch fatigue index (retraction ÷ peak, scaled to 0-100)
  List<FatigueData> _computeFatigue(List<Punch> punches) {
    const windowSize = 8;
    final result = <FatigueData>[];
    for (var i = windowSize - 1; i < punches.length; i++) {
      final window = punches.sublist(i - windowSize + 1, i + 1);
      final avgRetract =
          window.map((p) => p.retractionAcceleration).reduce((a, b) => a + b) / windowSize;
      final avgPeak =
          window.map((p) => p.peakAcceleration).reduce((a, b) => a + b) / windowSize;
      final fatigue = (avgRetract / avgPeak.clamp(0.01, 999)) * 100;
      result.add(FatigueData(punches[i].peakTime, fatigue.clamp(0, 100)));
    }
    return result;
  }

  /// Rolling 8-punch std-dev of retraction ratio per hand
  List<VarianceData> _computeVariance(List<Punch> left, List<Punch> right) {
    const windowSize = 8;

    double stdDev(List<double> vals) {
      if (vals.length < 2) return 0;
      final mean = vals.reduce((a, b) => a + b) / vals.length;
      final variance =
          vals.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) / vals.length;
      return sqrt(variance);
    }

    final allTimes = [
      ...left.map((p) => p.peakTime),
      ...right.map((p) => p.peakTime),
    ]..sort();

    final result = <VarianceData>[];
    for (var i = windowSize - 1; i < allTimes.length; i++) {
      final t = allTimes[i];
      final lVals = left
          .where((p) => p.peakTime <= t)
          .toList()
          .reversed
          .take(windowSize)
          .map((p) => p.retractionAcceleration / p.peakAcceleration.clamp(0.01, 999))
          .toList();
      final rVals = right
          .where((p) => p.peakTime <= t)
          .toList()
          .reversed
          .take(windowSize)
          .map((p) => p.retractionAcceleration / p.peakAcceleration.clamp(0.01, 999))
          .toList();
      result.add(VarianceData(t, stdDev(lVals), stdDev(rVals)));
    }
    return result;
  }

  /// 15-second bucket activity timeline
  List<ActivityData> _computeActivity(List<Punch> punches) {
    if (punches.isEmpty) return [];
    const bucketSize = 15.0;
    final maxTime = punches.map((p) => p.peakTime).reduce(max);
    final result = <ActivityData>[];
    for (var t = 0.0; t <= maxTime; t += bucketSize) {
      final count =
          punches.where((p) => p.peakTime >= t && p.peakTime < t + bucketSize).length;
      result.add(ActivityData(t, count));
    }
    return result;
  }

  // ====================================================================
  // LOAD PUNCH DATA  (populate chart state)
  // ====================================================================

  void loadPunchData({
    required List<PunchData> punchTimeline,
    required List<FatigueData> fatigueData,
    required List<EfficiencyData> efficiencyLeftData,
    required List<EfficiencyData> efficiencyRightData,
    required List<VarianceData> varianceData,
    required List<TypeDistribution> typeDistribution,
    required List<PowerByType> powerByType,
    required List<ActivityData> activityData,
  }) {
    setState(() {
      _punchTimeline = punchTimeline;
      _fatigueData = fatigueData;
      _efficiencyLeftData = efficiencyLeftData;
      _efficiencyRightData = efficiencyRightData;
      _varianceData = varianceData;
      _typeDistribution = typeDistribution;
      _powerByType = powerByType;
      _activityData = activityData;
    });
  }

  // ====================================================================
  // SUMMARY STAT HELPERS
  // ====================================================================

  String _getLeftEfficiencyRatio() {
    if (_leftEfficiencyAvg <= 0) return '--';
    return _leftEfficiencyAvg.toStringAsFixed(2);
  }

  String _getRightEfficiencyRatio() {
    if (_rightEfficiencyAvg <= 0) return '--';
    return _rightEfficiencyAvg.toStringAsFixed(2);
  }

  String _getLeftVariance() {
    if (_leftVarianceAvg <= 0) return '--';
    return _leftVarianceAvg.toStringAsFixed(3);
  }

  String _getRightVariance() {
    if (_rightVarianceAvg <= 0) return '--';
    return _rightVarianceAvg.toStringAsFixed(3);
  }

  double get _leftVarianceRatio => _leftVarianceAvg;
  double get _rightVarianceRatio => _rightVarianceAvg;

  // ====================================================================
  // CHART BUILDERS
  // ====================================================================

  String _formatSecondsToMMSS(double seconds) {
    final int min = seconds ~/ 60;
    final int sec = seconds.round() % 60;
    return '${min.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  Widget _buildTimelineFilters() {
    final filters = ['All', 'Left', 'Right'];
    return Row(
      children: filters.map((f) {
        final active = _timelineFilter == f;
        Color bg;
        if (active && f == 'Left') bg = const Color(0xFF3B82F6);
        else if (active && f == 'Right') bg = const Color(0xFFEF4444);
        else if (active) bg = const Color(0xFF374151);
        else bg = Colors.transparent;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: TextButton(
            style: TextButton.styleFrom(
              backgroundColor: bg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            ),
            onPressed: () => setState(() { _timelineFilter = f; }),
            child: Text(
              f.toUpperCase(),
              style: TextStyle(
                color: active ? Colors.white : const Color(0xFF8892A4),
                fontWeight: FontWeight.w600,
                fontSize: 11,
                letterSpacing: 1,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPunchTimelineChart() {
    List<PunchData> punches;
    if (_timelineFilter == 'All') {
      punches = _punchTimeline;
    } else {
      punches = _punchTimeline.where((p) => p.hand == _timelineFilter).toList();
    }

    if (punches.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Color(0xFF8892A4))));
    }

    final minTime = punches.map((p) => p.time).reduce((a, b) => a < b ? a : b);
    final maxTime = punches.map((p) => p.time).reduce((a, b) => a > b ? a : b);

    String _formatSecondsToMMSS(double seconds) {
      final int mins = seconds ~/ 60;
      final int secs = seconds.round() % 60;
      return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }

    return Column(
      children: [
        _buildTimelineFilters(),
        const SizedBox(height: 12),
        Expanded(
          child: SfCartesianChart(
            backgroundColor: Colors.transparent,
            plotAreaBorderWidth: 0,
            primaryXAxis: NumericAxis(
              minimum: minTime,
              maximum: maxTime,
              interval: ((maxTime - minTime) / 6).clamp(5, 60),
              labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11),
              axisLine: const AxisLine(width: 0),
              majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
              majorTickLines: const MajorTickLines(width: 0),
              title: AxisTitle(
                  text: 'Time (MM:ss)',
                  textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
              // Use axisLabelFormatter for custom X axis labels as MM:ss
              axisLabelFormatter: (AxisLabelRenderDetails details) {
                final value = details.value;
                final double seconds = value.toDouble();
                return ChartAxisLabel(_formatSecondsToMMSS(seconds), details.textStyle);
              },
            ),
            primaryYAxis: NumericAxis(
              minimum: 0,
              maximum:
                  punches.map((p) => p.power).fold<double>(0, (prev, v) => v > prev ? v : prev) +
                      2,
              interval: 5,
              labelFormat: '{value}g',
              labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
              axisLine: const AxisLine(width: 0),
              majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
              majorTickLines: const MajorTickLines(width: 0),
              title: AxisTitle(
                  text: 'g-force',
                  textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
            ),
            series: <BubbleSeries<PunchData, double>>[
              BubbleSeries<PunchData, double>(
                dataSource: punches,
                xValueMapper: (p, _) => p.time,
                yValueMapper: (p, _) => p.power,
                sizeValueMapper: (p, _) => p.power > 15 ? 7 : p.power > 10 ? 5 : 3.5,
                pointColorMapper: (p, _) =>
                    p.hand == 'Left' ? const Color(0xFF3B82F6) : const Color(0xFFEF4444),
                name: 'Punch',
                opacity: 0.7,
              ),
            ],
            legend: Legend(isVisible: false),
            tooltipBehavior: TooltipBehavior(
                enable: true,
                color: const Color(0xFF262B36),
                textStyle: const TextStyle(color: Colors.white)),
          ),
        ),
      ],
    );
  }

  Widget _buildFatigueFilters() {
    final filters = ['All', 'Left', 'Right'];
    return Row(
      children: filters.map((f) {
        final active = _fatigueFilter == f;
        Color bg;
        if (active && f == 'Left') bg = const Color(0xFF3B82F6);
        else if (active && f == 'Right') bg = const Color(0xFFEF4444);
        else if (active) bg = const Color(0xFF374151);
        else bg = Colors.transparent;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: TextButton(
            style: TextButton.styleFrom(
              backgroundColor: bg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            ),
            onPressed: () => setState(() { _fatigueFilter = f; }),
            child: Text(f.toUpperCase(), style: TextStyle(
              color: active ? Colors.white : const Color(0xFF8892A4),
              fontWeight: FontWeight.w600,
              fontSize: 11,
              letterSpacing: 1,
            )),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFatigueChart() {
    List<FatigueData> fatigueData;
    if (_fatigueFilter == 'Left') {
      fatigueData = _fatigueLeftData;
    } else if (_fatigueFilter == 'Right') {
      fatigueData = _fatigueRightData;
    } else {
      fatigueData = _fatigueData;
    }
    if (fatigueData.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Color(0xFF8892A4))));
    }
    return Column(
      children: [
        _buildFatigueFilters(),
        const SizedBox(height: 12),
        Expanded(
          child: SfCartesianChart(
            backgroundColor: Colors.transparent,
            plotAreaBorderWidth: 0,
            primaryXAxis: NumericAxis(
              minimum: 1,
              maximum: fatigueData.length.toDouble(),
              interval: 2,
              labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11),
              axisLine: const AxisLine(width: 0),
              majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
              majorTickLines: const MajorTickLines(width: 0),
              title: AxisTitle(
                  text: 'Punch #',
                  textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
              axisLabelFormatter: (details) {
                final idx = details.value.toInt();
                return ChartAxisLabel(idx.toString(), details.textStyle);
              },
            ),
            primaryYAxis: NumericAxis(
              minimum: 0,
              maximum: 100,
              interval: 20,
              labelFormat: '{value}',
              labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
              axisLine: const AxisLine(width: 0),
              majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
              majorTickLines: const MajorTickLines(width: 0),
              title: AxisTitle(
                  text: 'Fatigue Index',
                  textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
            ),
            series: <SplineSeries<FatigueData, double>>[
              SplineSeries<FatigueData, double>(
                name: 'Fatigue',
                dataSource: fatigueData,
                xValueMapper: (f, i) => (i + 1).toDouble(),
                yValueMapper: (f, _) => f.fatigue,
                color: _fatigueFilter == 'Left'
                    ? const Color(0xFF3B82F6)
                    : _fatigueFilter == 'Right'
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF6366F1),
                width: 2.5,
              ),
            ],
            legend: Legend(isVisible: false),
            tooltipBehavior: TooltipBehavior(
                enable: true,
                color: const Color(0xFF262B36),
                textStyle: const TextStyle(color: Colors.white)),
          ),
        ),
      ],
    );
  }

  Widget _buildEfficiencyChart() {
    if (_efficiencyLeftData.isEmpty && _efficiencyRightData.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Color(0xFF8892A4))));
    }
    final maxLen = [_efficiencyLeftData.length, _efficiencyRightData.length].reduce((a, b) => a > b ? a : b);
    return SfCartesianChart(
      backgroundColor: Colors.transparent,
      plotAreaBorderWidth: 0,
      primaryXAxis: NumericAxis(
        minimum: 1,
        maximum: maxLen.toDouble(),
        interval: 2,
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Punch #',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
        axisLabelFormatter: (details) {
          final idx = details.value.toInt();
          return ChartAxisLabel(idx.toString(), details.textStyle);
        },
      ),
      primaryYAxis: NumericAxis(
        minimum: 0,
        maximum: 1,
        interval: 0.2,
        labelFormat: '{value}',
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Retraction Efficiency',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
      ),
      series: <ScatterSeries<EfficiencyData, double>>[
        if (_efficiencyLeftData.isNotEmpty)
          ScatterSeries<EfficiencyData, double>(
            name: 'Left',
            dataSource: _efficiencyLeftData,
            xValueMapper: (e, i) => (i + 1).toDouble(),
            yValueMapper: (e, _) => e.efficiency,
            color: const Color(0xFF3B82F6),
            opacity: 0.7,
          ),
        if (_efficiencyRightData.isNotEmpty)
          ScatterSeries<EfficiencyData, double>(
            name: 'Right',
            dataSource: _efficiencyRightData,
            xValueMapper: (e, i) => (i + 1).toDouble(),
            yValueMapper: (e, _) => e.efficiency,
            color: const Color(0xFFEF4444),
            opacity: 0.7,
          ),
      ],
      legend: Legend(
        isVisible: true,
        textStyle: const TextStyle(color: Color(0xFFE2E8F0)),
      ),
      tooltipBehavior: TooltipBehavior(
        enable: true,
        color: const Color(0xFF262B36),
        textStyle: const TextStyle(color: Colors.white)),
    );
  }

  Widget _buildVarianceChart() {
    if (_varianceData.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Color(0xFF8892A4))));
    }
    return SfCartesianChart(
      backgroundColor: Colors.transparent,
      plotAreaBorderWidth: 0,
      primaryXAxis: NumericAxis(
        minimum: 1,
        maximum: _varianceData.length.toDouble(),
        interval: 2,
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Punch #',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
        axisLabelFormatter: (details) {
          final idx = details.value.toInt();
          return ChartAxisLabel(idx.toString(), details.textStyle);
        },
      ),
      primaryYAxis: NumericAxis(
        minimum: 0,
        maximum: _varianceData.map((v) => v.leftVariance > v.rightVariance ? v.leftVariance : v.rightVariance).fold<double>(0, (prev, v) => v > prev ? v : prev) + 0.1,
        interval: 0.1,
        labelFormat: '{value}',
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Retraction Variability',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
      ),
      series: <SplineSeries<VarianceData, double>>[
        SplineSeries<VarianceData, double>(
          name: 'Left',
          dataSource: _varianceData,
          xValueMapper: (v, i) => (i + 1).toDouble(),
          yValueMapper: (v, _) => v.leftVariance,
          color: const Color(0xFF3B82F6),
          width: 2.5,
        ),
        SplineSeries<VarianceData, double>(
          name: 'Right',
          dataSource: _varianceData,
          xValueMapper: (v, i) => (i + 1).toDouble(),
          yValueMapper: (v, _) => v.rightVariance,
          color: const Color(0xFFEF4444),
          width: 2.5,
        ),
      ],
      legend: Legend(
        isVisible: true,
        textStyle: const TextStyle(color: Color(0xFFE2E8F0)),
      ),
      tooltipBehavior: TooltipBehavior(
        enable: true,
        color: const Color(0xFF262B36),
        textStyle: const TextStyle(color: Colors.white)),
    );
  }

  Widget _buildTypeDistributionChart() {
    final types = ['Jab', 'Hook', 'Uppercut'];
    final typeColors = {
      'Jab': const Color(0xFF3B82F6),
      'Hook': const Color(0xFFFBBF24),
      'Uppercut': const Color(0xFFEF4444),
    };

    // Use real data if available, else zeroes
    final leftCounts = {
      for (var t in types)
        t: _typeDistribution.isEmpty
            ? 0
            : _punchTimeline
                .where((p) => p.hand == 'Left' && p.type == t)
                .length,
    };
    final rightCounts = {
      for (var t in types)
        t: _typeDistribution.isEmpty
            ? 0
            : _punchTimeline
                .where((p) => p.hand == 'Right' && p.type == t)
                .length,
    };

    Widget buildBar(Map<String, int> counts) {
      final total = counts.values.fold(0, (a, b) => a + b);
      if (total == 0) {
        return Container(
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFF262B36),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Center(
            child: Text('No data', style: TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
          ),
        );
      }
      return Row(
        children: types.map((t) {
          final count = counts[t]!;
          if (count == 0) return const SizedBox.shrink();
          return Expanded(
            flex: count,
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                color: typeColors[t],
                borderRadius: t == types.first
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(8), bottomLeft: Radius.circular(8))
                    : t == types.last
                        ? const BorderRadius.only(
                            topRight: Radius.circular(8), bottomRight: Radius.circular(8))
                        : BorderRadius.zero,
              ),
              child: Center(
                child: Text(
                  '$count',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ),
          );
        }).toList(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Left',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF3B82F6))),
        const SizedBox(height: 8),
        buildBar(leftCounts),
        const SizedBox(height: 12),
        const Text('Right',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
        const SizedBox(height: 8),
        buildBar(rightCounts),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: types.map((t) => Row(children: [
            Container(
              width: 16, height: 16,
              decoration: BoxDecoration(color: typeColors[t], borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 4),
            Text(t, style: const TextStyle(fontSize: 11, color: Color.fromARGB(255, 0, 0, 0))),
            const SizedBox(width: 12),
          ])).toList(),
        ),
      ],
    );
  }

  Widget _buildPowerByTypeChart() {
    final types = ['Jab', 'Hook', 'Uppercut'];

    // Build per-hand avg power maps from real data
    Map<String, double> buildAvg(String hand) {
      return {
        for (var t in types)
          t: () {
            final punches =
                _punchTimeline.where((p) => p.hand == hand && p.type == t).toList();
            if (punches.isEmpty) return 0.0;
            return punches.map((p) => p.power).reduce((a, b) => a + b) / punches.length;
          }(),
      };
    }

    final leftAvg = buildAvg('Left');
    final rightAvg = buildAvg('Right');
    final maxY = [
      ...leftAvg.values,
      ...rightAvg.values,
      20.0,
    ].reduce(max);

    return SfCartesianChart(
      backgroundColor: Colors.transparent,
      plotAreaBorderWidth: 0,
      primaryXAxis: CategoryAxis(
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0),
        majorTickLines: const MajorTickLines(width: 0),
      ),
      primaryYAxis: NumericAxis(
        minimum: 0,
        maximum: maxY + 2,
        interval: 5,
        labelFormat: '{value}g',
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
      ),
      series: <ColumnSeries<String, String>>[
        ColumnSeries<String, String>(
          dataSource: types,
          xValueMapper: (type, _) => type,
          yValueMapper: (type, _) => leftAvg[type] ?? 0.0,
          pointColorMapper: (type, _) => const Color(0xFF3B82F6),
          name: 'Left',
          width: 0.4,
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4), topRight: Radius.circular(4)),
        ),
        ColumnSeries<String, String>(
          dataSource: types,
          xValueMapper: (type, _) => type,
          yValueMapper: (type, _) => rightAvg[type] ?? 0.0,
          pointColorMapper: (type, _) => const Color(0xFFEF4444),
          name: 'Right',
          width: 0.4,
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4), topRight: Radius.circular(4)),
        ),
      ],
      legend: Legend(
        isVisible: true,
        position: LegendPosition.bottom,
        textStyle: const TextStyle(color: Color(0xFFE2E8F0)),
        legendItemBuilder:
            (String name, dynamic series, dynamic point, int index) {
          final iconColor =
              name == 'Left' ? const Color(0xFF3B82F6) : const Color(0xFFEF4444);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: iconColor, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(name, style: const TextStyle(color: Color(0xFFE2E8F0))),
            ],
          );
        },
      ),
      tooltipBehavior: TooltipBehavior(
          enable: true,
          color: const Color(0xFF262B36),
          textStyle: const TextStyle(color: Colors.white)),
    );
  }

  Widget _buildActivityTimelineChart() {
    if (_activityData.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Color(0xFF8892A4))));
    }

    // Split activity into left/right buckets
    Map<double, int> buildBuckets(String hand) {
      const bucketSize = 15.0;
      final buckets = <double, int>{};
      for (final p in _punchTimeline.where((p) => p.hand == hand)) {
        final bucket = (p.time / bucketSize).floor() * bucketSize;
        buckets[bucket.toDouble()] = (buckets[bucket.toDouble()] ?? 0) + 1;
      }
      return buckets;
    }

    final leftBuckets = buildBuckets('Left');
    final rightBuckets = buildBuckets('Right');
    final allTimes = {...leftBuckets.keys, ...rightBuckets.keys}.toList()..sort();
    final maxY =
        [...leftBuckets.values, ...rightBuckets.values, 5].reduce(max).toDouble();

    return SfCartesianChart(
      backgroundColor: Colors.transparent,
      plotAreaBorderWidth: 0,
      primaryXAxis: NumericAxis(
        minimum: allTimes.first,
        maximum: allTimes.last + 15,
        interval: 30,
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Time (seconds)',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
      ),
      primaryYAxis: NumericAxis(
        minimum: 0,
        maximum: maxY + 2,
        interval: 5,
        labelStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 10),
        axisLine: const AxisLine(width: 0),
        majorGridLines: const MajorGridLines(width: 0.5, color: Color(0xFF262B36)),
        majorTickLines: const MajorTickLines(width: 0),
        title: AxisTitle(
            text: 'Punches per 15s',
            textStyle: const TextStyle(color: Color(0xFF8892A4), fontSize: 11)),
      ),
      series: <ColumnSeries<double, double>>[
        ColumnSeries<double, double>(
          dataSource: allTimes,
          xValueMapper: (t, _) => t,
          yValueMapper: (t, _) => (leftBuckets[t] ?? 0).toDouble(),
          color: const Color(0xFF3B82F6),
          name: 'Left',
          width: 0.8,
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4), topRight: Radius.circular(4)),
        ),
        ColumnSeries<double, double>(
          dataSource: allTimes,
          xValueMapper: (t, _) => t,
          yValueMapper: (t, _) => (rightBuckets[t] ?? 0).toDouble(),
          color: const Color(0xFFEF4444),
          name: 'Right',
          width: 0.8,
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4), topRight: Radius.circular(4)),
        ),
      ],
      legend: Legend(
        isVisible: true,
        position: LegendPosition.bottom,
        textStyle: const TextStyle(color: Color(0xFFE2E8F0)),
        legendItemBuilder:
            (String name, dynamic series, dynamic point, int index) {
          final iconColor =
              name == 'Left' ? const Color(0xFF3B82F6) : const Color(0xFFEF4444);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: iconColor, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(name, style: const TextStyle(color: Color(0xFFE2E8F0))),
            ],
          );
        },
      ),
      tooltipBehavior: TooltipBehavior(
          enable: true,
          color: const Color(0xFF262B36),
          textStyle: const TextStyle(color: Colors.white)),
    );
  }

  // ====================================================================
  // REUSABLE UI WIDGETS
  // ====================================================================

  Widget _buildHeroStat({
    required String label,
    required String value,
    String? subtitle,
    Color? valueColor,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2,
                  color: Color.fromARGB(255, 36, 36, 36)),
              textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w400,
                  height: 1.0,
                  color: valueColor ?? const Color.fromARGB(255, 8, 8, 8),
                  fontFeatures: const [FontFeature.tabularFigures()]),
              textAlign: TextAlign.center),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle,
                style: const TextStyle(fontSize: 12, color: Color.fromARGB(255, 63, 63, 63)),
                textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }

  Widget _buildCard({required String title, String? subtitle, required Widget child}) {
    return wirePanel(
      color: AppColors.card,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min ,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.5,
                      color: Color(0xFF8892A4))),
              if (subtitle != null)
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF8892A4),
                        fontStyle: FontStyle.italic)),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildMobileStat({
    required String label,
    required String value,
    String? subtitle,
    Color? valueColor,
  }) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                color: Color(0xFF8892A4)),
            textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w400,
                height: 1.0,
                color: valueColor ?? const Color(0xFFE2E8F0),
                fontFeatures: const [FontFeature.tabularFigures()]),
            textAlign: TextAlign.center),
        // if (subtitle != null) ...[
        //   const SizedBox(height: 2),
        //   Text(subtitle,
        //       style: const TextStyle(fontSize: 9, color: Color(0xFF8892A4)),
        //       textAlign: TextAlign.center),
        // ],
      ],
    );
  }

  // ====================================================================
  // TOP PUNCHES HELPERS
  // ====================================================================

  Widget _buildTopPunchCard(int index, Punch? punch, {bool isLarge = false}) {
    final isGold = index == 0;
    final value = punch != null ? '${punch.peakAcceleration.toStringAsFixed(1)}g' : '--';
    final label = punch != null ? '${punch.hand} ${punch.punchType}' : '—';
    final time = punch != null
        ? '${(punch.peakTime ~/ 60).toString().padLeft(1, '0')}:${(punch.peakTime % 60).toStringAsFixed(0).padLeft(2, '0')}'
        : '--';

    return Container(
      margin: EdgeInsets.only(right: isLarge ? 0 : 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1117),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isGold ? const Color(0xFFFBBF24) : const Color(0xFF262B36), width: 1),
      ),
      child: Column(
        children: [
          if (isGold)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                  color: const Color(0xFFFBBF24),
                  borderRadius: BorderRadius.circular(10)),
              child: const Text('BEST',
                  style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: Colors.black)),
            ),
          Text(value,
              style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w400,
                  height: 1.0,
                  color: Color(0xFFE2E8F0))),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFE2E8F0))),
          const SizedBox(height: 2),
          Text(time, style: const TextStyle(fontSize: 10, color: Color(0xFF8892A4))),
        ],
      ),
    );
  }

  // ====================================================================
  // BUILD
  // ====================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 255, 255, 255),
      body: SafeArea(
        child: kIsWeb ? _buildWebView(context) : _buildMobileView(context),
      ),
    );
  }

  // ====================================================================
  // WEB VIEW
  // ====================================================================

  Widget _buildWebView(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.9),
              child: Column(
                children: [
                  // Header
                  Column(children: [
                    const Text('FIGHT ANALYTICS',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 6,
                            color: Color(0xFFFBBF24))),
                    const SizedBox(height: 4),
                    const Text('SESSION REPORT',
                        style: TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w400,
                            letterSpacing: 2,
                            height: 1.0,
                            color: Color.fromARGB(255, 0, 0, 0))),
                    const SizedBox(height: 6),
                    Text(
                      _athleteName != null
                          ? '$_athleteName — Shadow — Session'
                          : 'Athlete — Session',
                      style: const TextStyle(fontSize: 13, color: Color.fromARGB(255, 70, 70, 70)),
                    ),
                  ]),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (_athletes.isNotEmpty)
                        IconButton(
                          key: _athleteIconKey,
                          tooltip: 'Select Athlete',
                          icon: const Icon(Icons.person, color: Colors.amber, size: 26),
                          onPressed: () async {
                            final RenderBox button = _athleteIconKey.currentContext!
                                .findRenderObject() as RenderBox;
                            final RenderBox overlay =
                                Overlay.of(context).context.findRenderObject() as RenderBox;
                            final Offset buttonPosition =
                                button.localToGlobal(Offset.zero, ancestor: overlay);
                            final Size buttonSize = button.size;
                            final RelativeRect position = RelativeRect.fromRect(
                              Rect.fromLTWH(buttonPosition.dx,
                                  buttonPosition.dy + buttonSize.height, buttonSize.width, 0),
                              Offset.zero & overlay.size,
                            );
                            final selected = await showMenu<String>(
                              context: context,
                              position: position,
                              items: _athletes
                                  .map((athlete) => PopupMenuItem<String>(
                                        value: athlete['id'],
                                        child: Text(athlete['name'] ?? ''),
                                      ))
                                  .toList(),
                            );
                            if (selected != null) _onSelectAthlete(selected);
                          },
                        ),
                      IconButton(
                        tooltip: 'Return Home',
                        icon: const Icon(Icons.keyboard_return, color: Color.fromARGB(255, 1, 1, 1), size: 26),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Hero Stats
                  wirePanel(
                    color: const Color.fromARGB(156, 5, 38, 65),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        _buildHeroStat(
                          label: 'TOTAL PUNCHES',
                          value: '$_totalPunches',
                          subtitle: _totalPunches > 0
                              ? '${_leftPunches}L / ${_rightPunches}R'
                              : null,
                        ),
                        _buildHeroStat(
                          label: 'AVG POWER',
                          value: _avgPower > 0
                              ? '${_avgPower.toStringAsFixed(1)}g'
                              : '--',
                          valueColor: const Color(0xFF22D3EE),
                        ),
                        _buildHeroStat(
                          label: 'MAX POWER',
                          value: _maxPower > 0
                              ? '${_maxPower.toStringAsFixed(1)}g'
                              : '--',
                          valueColor: const Color(0xFFFBBF24),
                        ),
                        _buildHeroStat(
                          label: 'IMPACT RATE',
                          value: _impactRate > 0
                              ? '${(_impactRate * 100).toStringAsFixed(0)}%'
                              : '--',
                          valueColor: const Color(0xFF4ADE80),
                        ),
                        _buildHeroStat(
                          label: 'FATIGUE INDEX',
                          value: _fatigueIndex > 0
                              ? '${_fatigueIndex.toStringAsFixed(0)}'
                              : '--',
                          subtitle: _fatigueIndex > 0 ? 'session average' : null,
                          valueColor: const Color(0xFFFF923C),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Row 1: Timeline + Fatigue
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildCard(
                          title: 'PUNCH POWER TIMELINE',
                          subtitle: 'bubble = power',
                          child: SizedBox(height: 220, child: _buildPunchTimelineChart()),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildCard(
                          title: 'FATIGUE INDEX',
                          subtitle: 'rolling 8-punch · retract ratio + variance',
                          child: SizedBox(height: 220, child: _buildFatigueChart()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Row 2: Efficiency + Variance
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildCard(
                          title: 'RETRACTION EFFICIENCY',
                          subtitle: 'retract ÷ peak · lower = sharper snap-back',
                          child: Column(children: [
                            SizedBox(height: 200, child: _buildEfficiencyChart()),
                            const SizedBox(height: 12),
                            Row(children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                      color: const Color(0xFF0F1117),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Column(children: [
                                    const Text('LEFT AVG RATIO',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1,
                                            color: Color(0xFF8892A4))),
                                    const SizedBox(height: 4),
                                    Text(_getLeftEfficiencyRatio(),
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w400,
                                            color: Color(0xFF3B82F6))),
                                  ]),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                      color: const Color(0xFF0F1117),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Column(children: [
                                    const Text('RIGHT AVG RATIO',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1,
                                            color: Color(0xFF8892A4))),
                                    const SizedBox(height: 4),
                                    Text(_getRightEfficiencyRatio(),
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w400,
                                            color: Color(0xFFEF4444))),
                                  ]),
                                ),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildCard(
                          title: 'RETRACTION VARIANCE',
                          subtitle: 'consistency over session',
                          child: Column(children: [
                            SizedBox(height: 200, child: _buildVarianceChart()),
                            const SizedBox(height: 12),
                            Row(children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                      color: const Color(0xFF0F1117),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Column(children: [
                                    const Text('LEFT STD DEV',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1,
                                            color: Color(0xFF8892A4))),
                                    const SizedBox(height: 4),
                                    Text(_getLeftVariance(),
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w400,
                                            color: Color(0xFF3B82F6))),
                                  ]),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                      color: const Color(0xFF0F1117),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Column(children: [
                                    const Text('RIGHT STD DEV',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: 1,
                                            color: Color(0xFF8892A4))),
                                    const SizedBox(height: 4),
                                    Text(_getRightVariance(),
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w400,
                                            color: Color(0xFFEF4444))),
                                  ]),
                                ),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Row 3: Type Dist + Power by Type + Activity
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildCard(
                          title: 'PUNCH TYPE DISTRIBUTION',
                          child: SizedBox(height: 200, child: _buildTypeDistributionChart()),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildCard(
                          title: 'AVG POWER BY TYPE',
                          child: SizedBox(height: 200, child: _buildPowerByTypeChart()),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildCard(
                          title: 'ACTIVITY TIMELINE',
                          subtitle: '15s buckets',
                          child: SizedBox(height: 200, child: _buildActivityTimelineChart()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Top 5 Hardest Punches
                  _buildCard(
                    title: 'HARDEST PUNCHES',
                    child: Row(
                      children: List.generate(5, (i) {
                        final punch = i < _topPunches.length ? _topPunches[i] : null;
                        return Expanded(child: _buildTopPunchCard(i, punch));
                      }),
                    ),
                  ),

                  const SizedBox(height: 24),
                  const Text('IMU SENSOR ANALYSIS • 200Hz • ALGORITHM v3.1',
                      style: TextStyle(fontSize: 11, letterSpacing: 1, color: Color(0xFF8892A4)),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  IconButton(
                    tooltip: 'Return Home',
                    icon: const Icon(Icons.keyboard_return, color: Colors.white, size: 26),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_isLoading) _buildLoadingOverlay(),
      ],
    );
  }

  // ====================================================================
  // MOBILE VIEW
  // ====================================================================

  Widget _buildMobileView(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Mobile Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                 Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('FIGHT ANALYTICS',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 6,
                            color: Color.fromARGB(255, 222, 169, 34))),
                    const SizedBox(height: 4),
                    const Text('SESSION REPORT',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w400,
                            letterSpacing: 2,
                            height: 1.0,
                            color: Color.fromARGB(255, 0, 0, 0))),
                    const SizedBox(height: 6),
                    Text(
                      _athleteName != null
                          ? '$_athleteName — Shadow — Session'
                          : 'Athlete — Session',
                      style: const TextStyle(fontSize: 13, color: Color.fromARGB(255, 70, 70, 70)),
                    ),
                  ]),
                  Row(children: [
                    if (_athletes.isNotEmpty)
                      IconButton(
                        tooltip: 'Select Athlete',
                        icon: const Icon(Icons.person, color: Colors.amber, size: 22),
                        onPressed: () async {
                          final selected = await showModalBottomSheet<String>(
                            context: context,
                            backgroundColor: const Color(0xFF181C25),
                            shape: const RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.vertical(top: Radius.circular(16))),
                            builder: (_) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text('Select Athlete',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                ),
                                ..._athletes.map((a) => ListTile(
                                      title: Text(a['name'] ?? '',
                                          style: const TextStyle(color: Colors.white)),
                                      onTap: () => Navigator.pop(context, a['id']),
                                    )),
                                const SizedBox(height: 16),
                              ],
                            ),
                          );
                          if (selected != null) _onSelectAthlete(selected);
                        },
                      ),
                    IconButton(
                      tooltip: 'Return',
                      icon: const Icon(Icons.keyboard_return, color: Colors.black, size: 24),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ]),
                ],
              ),
              const SizedBox(height: 12),

              // Hero Stats Grid
              wirePanel(
                padding: const EdgeInsets.all(16),
                color: const Color(0xFF181C25),
                child: Column(children: [
                  Row(
                    children: [
                    Expanded(
                        child: _buildMobileStat(
                            label: 'TOTAL',
                            value: '$_totalPunches',
                            subtitle: _totalPunches > 0
                                ? '${_leftPunches}L/${_rightPunches}R'
                                : null,
                                valueColor: const Color.fromARGB(255, 238, 34, 34)
                    )),
                    
                    Expanded(
                        child: _buildMobileStat(
                            label: 'AVG',
                            value: _avgPower > 0
                                ? '${_avgPower.toStringAsFixed(1)}g'
                                : '--',
                            valueColor: const Color(0xFF22D3EE))),
                  
                    Expanded(
                        child: _buildMobileStat(
                            label: 'MAX',
                            value: _maxPower > 0
                                ? '${_maxPower.toStringAsFixed(1)}g'
                                : '--',
                            valueColor: const Color(0xFFFBBF24))),
                  ]),
                    const SizedBox(height: 12),
                  Row(
                  children: [
                    Expanded(
                        child: _buildMobileStat(
                            label: 'IMPACT',
                            value: _impactRate > 0
                                ? '${(_impactRate * 100).toStringAsFixed(0)}%'
                                : '--',
                            valueColor: const Color(0xFF4ADE80))),
                 
                    Expanded(
                          child:_buildMobileStat(
                        label: 'FATIGUE INDEX',
                        value: _fatigueIndex > 0
                            ? '${_fatigueIndex.toStringAsFixed(0)}'
                            : '--',
                        subtitle: _fatigueIndex > 0 ? 'session average' : null,
                        valueColor: const Color(0xFFFF923C))),
                   ]),
                ]),
              ),
              const SizedBox(height: 12),

              _buildCard(
                  title: 'PUNCH POWER TIMELINE',
                  subtitle: 'bubble = power',
                  child: SizedBox(height: 200, child: _buildPunchTimelineChart())),
              const SizedBox(height: 16),

              _buildCard(
                  title: 'FATIGUE INDEX',
                  subtitle: 'rolling 8-punch',
                  child: SizedBox(height: 180, child: _buildFatigueChart())),
              const SizedBox(height: 12),

              _buildCard(
                title: 'RETRACTION EFFICIENCY',
                child: Column(children: [
                  SizedBox(height: 150, child: _buildEfficiencyChart()),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                            color: const Color(0xFF0F1117),
                            borderRadius: BorderRadius.circular(8)),
                        child: Column(children: [
                          const Text('LEFT',
                              style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                  color: Color(0xFF8892A4))),
                          const SizedBox(height: 4),
                          Text(_getLeftEfficiencyRatio(),
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFF3B82F6))),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                            color: const Color(0xFF0F1117),
                            borderRadius: BorderRadius.circular(8)),
                        child: Column(children: [
                          const Text('RIGHT',
                              style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                  color: Color(0xFF8892A4))),
                          const SizedBox(height: 4),
                          Text(_getRightEfficiencyRatio(),
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFFEF4444))),
                        ]),
                      ),
                    ),
                  ]),
                ]),
              ),
              _buildCard(
                title: 'RETRACTION VARIANCE',
                subtitle: 'consistency over session',
                child: Column(children: [
                  SizedBox(height: 200, child: _buildVarianceChart()),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                            color: const Color(0xFF0F1117),
                            borderRadius: BorderRadius.circular(8)),
                        child: Column(children: [
                          const Text('LEFT STD DEV',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                  color: Color(0xFF8892A4))),
                          const SizedBox(height: 4),
                          Text(_getLeftVariance(),
                              style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFF3B82F6))),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                            color: const Color(0xFF0F1117),
                            borderRadius: BorderRadius.circular(8)),
                        child: Column(children: [
                          const Text('RIGHT STD DEV',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                  color: Color(0xFF8892A4))),
                          const SizedBox(height: 4),
                          Text(_getRightVariance(),
                              style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFFEF4444))),
                        ]),
                      ),
                    ),
                  ]),
                ]),
              ),
                      
              const SizedBox(height: 12),

              _buildCard(
                  title: 'PUNCH TYPE DISTRIBUTION',
                  child: _buildTypeDistributionChart()),
              const SizedBox(height: 12),

              _buildCard(
                  title: 'AVG POWER BY TYPE',
                  child: SizedBox(height: 180, child: _buildPowerByTypeChart())),
              const SizedBox(height: 12),

              _buildCard(
                  title: 'ACTIVITY TIMELINE',
                  subtitle: '15s buckets',
                  child: SizedBox(height: 180, child: _buildActivityTimelineChart())),
              const SizedBox(height: 12),

              // Top 3 Punches
              _buildCard(
                title: 'TOP PUNCHES',
                child: Column(
                  children: List.generate(3, (i) {
                    final punch = i < _topPunches.length ? _topPunches[i] : null;
                    final value = punch != null
                        ? '${punch.peakAcceleration.toStringAsFixed(1)}g'
                        : '--';
                    final label = punch != null
                        ? '${punch.hand} ${punch.punchType}'
                        : '—';
                    final time = punch != null
                        ? '${(punch.peakTime ~/ 60).toString().padLeft(1, '0')}:${(punch.peakTime % 60).toStringAsFixed(0).padLeft(2, '0')}'
                        : '--';
                    return Container(
                      margin: EdgeInsets.only(bottom: i < 2 ? 12 : 0),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1117),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: i == 0
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF262B36),
                            width: 1),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (i == 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                  color: const Color(0xFFFBBF24),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Text('BEST',
                                  style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                      color: Colors.black)),
                            )
                          else
                            Text('#${i + 1}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF8892A4))),
                          Text(value,
                              style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFFE2E8F0))),
                          Text(label,
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFE2E8F0))),
                          Text(time,
                              style: const TextStyle(
                                  fontSize: 10, color: Color(0xFF8892A4))),
                        ],
                      ),
                    );
                  }),
                ),
              ),

              const SizedBox(height: 24),
              const Center(
                child: Text('IMU SENSOR ANALYSIS • 200Hz',
                    style:
                        TextStyle(fontSize: 9, letterSpacing: 1, color: Color(0xFF8892A4))),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
        if (_isLoading) _buildLoadingOverlay(),
      ],
    );
  }

  // ====================================================================
  // LOADING OVERLAY
  // ====================================================================

  Widget _buildLoadingOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.6),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Colors.amber),
              const SizedBox(height: 16),
              Text(
                _loadingText.isNotEmpty ? _loadingText : 'Loading...',
                style: const TextStyle(
                    color: Colors.amber, fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DATA MODELS FOR CHARTS
// ============================================================================

class PunchData {
  final double time;
  final double power;
  final bool isImpact;
  final String hand;
  final String type;
  final double? uniformTimeMs;

  PunchData(this.hand, this.time, this.power, this.isImpact, this.type,
      [this.uniformTimeMs]);
}

class FatigueData {
  final double time;
  final double fatigue;

  FatigueData(this.time, this.fatigue);
}

class EfficiencyData {
  final double time;
  final double efficiency;

  EfficiencyData(this.time, this.efficiency);
}

class VarianceData {
  final double time;
  final double leftVariance;
  final double rightVariance;

  VarianceData(this.time, this.leftVariance, this.rightVariance);
}

class TypeDistribution {
  final String type;
  final int count;
  final Color color;

  TypeDistribution(this.type, this.count, this.color);
}

class PowerByType {
  final String type;
  final double avgPower;
  final Color color;

  PowerByType(this.type, this.avgPower, this.color);
}

class ActivityData {
  final double time;
  final int punchCount;

  ActivityData(this.time, this.punchCount);
}