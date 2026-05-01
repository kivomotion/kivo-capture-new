import 'dart:io' show Platform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kivomotion/global_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:table_calendar/table_calendar.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'widgets/velocity_graph_widget.dart';
import 'widgets/period_summary_bar.dart';
import '../../widgets/custom_nav_bar.dart';
import '../../utils/trim_segment_detector.dart';

// ---------------------------------------------------------------------------
// Color palette
// ---------------------------------------------------------------------------
const List<Color> kSegmentColors = [
  Colors.red, Colors.green, Colors.blue, Colors.orange,
  Colors.purple, Colors.teal, Colors.amber, Colors.indigo,
  Colors.cyan, Colors.pink,
];
Color getSegmentColor(int idx) => kSegmentColors[idx % kSegmentColors.length];

class ChartRow {
  final double x;
  final double y;
  ChartRow(this.x, this.y);
}

// ---------------------------------------------------------------------------
// Page
// ---------------------------------------------------------------------------
class ManualTrimInsightSessionPage extends StatefulWidget {
  /// When ALL THREE are provided  →  param flow (load session JSON from S3).
  /// When any is null            →  no-param flow (scan S3 for GPS dates,
  ///                                show calendar + athlete sidebar).
  final String? fileName;
  final String? athleteId;
  final String? athleteName;

  const ManualTrimInsightSessionPage({
    Key? key,
    this.fileName,
    this.athleteId,
    this.athleteName,
  }) : super(key: key);

  @override
  _ManualTrimInsightSessionPageState createState() => _ManualTrimInsightSessionPageState();
}

class _ManualTrimInsightSessionPageState extends State<ManualTrimInsightSessionPage> {

  // ── Loading flags ──────────────────────────────────────────────────────────
  bool _loadingRawDates    = false;
  bool _loadingAthleteData = false;
  bool _sessionFileLoading = false;
  bool _sessionFileLoaded  = false;

  // ── User meta ──────────────────────────────────────────────────────────────
  String? _userType;
  String? _teamSport;

  // ── Raw data caches ────────────────────────────────────────────────────────
  List<Map<String, dynamic>> cutSegments = [];
  List<Map<String, dynamic>> allRows     = [];

  final Map<String, List<Map<String, dynamic>>> _athleteAllRows         = {};
  final Map<String, List<Map<String, dynamic>>> _athleteCutsById        = {};
  final Map<String, List<Map<String, dynamic>>> _athleteInitialCutsById = {};
  final Map<String, List<ChartRow>>             _athleteChartRows       = {};

  // ── GPS-date scanning (no-param flow) ─────────────────────────────────────
  Set<DateTime>                        _rawGpsDates          = {};
  Map<String, Set<DateTime>>           _rawGpsDatesByAthlete = {};
  Map<String, Map<String, dynamic>>    _athleteMetadata      = {};
  List<Map<String, dynamic>>           _athleteData          = [];
  DateTime?                            _selectedRawGpsDate;

  // ── Period / drill management ──────────────────────────────────────────────
  bool                       _isEditMode      = false;
  String?                    _teamCutPeriodId;
  List<Map<String, dynamic>> _periods         = [];
  List<Map<String, dynamic>> _drillTemp       = [];
  Map<String, dynamic>?      _selectedPeriod;
  String?                    _referenceAthleteId;
  bool                       _isSaving        = false;
  final Set<String>          _activeAthleteIds = {};
  String?                    _selectedAthleteId;

  // ── Convenience getter ─────────────────────────────────────────────────────
  bool get _hasParams =>
      widget.fileName != null &&
      widget.athleteId != null &&
      widget.athleteName != null;

  // ===========================================================================
  // LIFECYCLE
  // ===========================================================================
  @override
  void initState() {
    super.initState();
    cutSegments.clear();
    allRows.clear();

    if (widget.athleteId != null) _selectedAthleteId = widget.athleteId;

    debugPrint('ManualTrim: initState hasParams=$_hasParams '
        'fileName=${widget.fileName} athleteId=${widget.athleteId}');

    if (_hasParams) {
      _loadSessionFromFile(widget.fileName!);
    } else {
      _runNoParamInit();
    }
  }

  @override
  void dispose() {
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    super.dispose();
  }

  // ===========================================================================
  // NO-PARAM INIT CHAIN
  // ===========================================================================
  Future<void> _runNoParamInit() async {
    if (mounted) setState(() => _loadingRawDates = true);

    try {
      await _loadUserType();
      if (!mounted) return;

      await _fetchAthleteRoster();
      if (!mounted) return;

      await _scanRawGpsDates();
      if (!mounted) return;

      await _autoLoadRecentSession();
    } catch (e, st) {
      debugPrint('ManualTrim: _runNoParamInit error: $e\n$st');
      if (mounted) setState(() => _loadingRawDates = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Step 1 – load userType
  // ---------------------------------------------------------------------------
  Future<void> _loadUserType() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('userProfile');
    if (cached == null) return;
    final data = jsonDecode(cached) as Map<String, dynamic>;
    if (mounted) {
      setState(() {
        _userType  = (data['userType']  as String?)?.toLowerCase() ?? '';
        _teamSport = (data['userSport'] as String?) ?? '';
      });
      debugPrint('ManualTrim: userType=$_userType');
    }
  }

  // ---------------------------------------------------------------------------
  // Step 2 – fetch athlete roster
  // ---------------------------------------------------------------------------
  Future<void> _fetchAthleteRoster() async {
    final prefs    = await SharedPreferences.getInstance();
    final userId   = prefs.getString('userId');
    final userType = prefs.getString('userType')?.toLowerCase() ?? '';
    final userTeam = prefs.getString('userTeam') ?? '';

    if (userId == null) {
      if (mounted) setState(() { _athleteData = []; });
      return;
    }

    List<Map<String, dynamic>> athletes = [];

    if (userType == 'athlete') {
      debugPrint('ManualTrim: Athlete user – own data only ($userId)');
      final firstName = prefs.getString('userFirstName') ?? '';
      final lastName  = prefs.getString('userLastName')  ?? '';
      final name      = ('$firstName $lastName').trim();
      athletes = [
        {'id': userId, 'name': name.isNotEmpty ? name : 'My Data', 'team': userTeam},
      ];
    } else {
      try {
        final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';
        final response = await http.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'userID': userId, 'userTeam': userTeam, 'action': 'getTeamData'}),
        );
        debugPrint('ManualTrim: API response status: ${response.statusCode}');
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          List<Map<String, dynamic>> rawAthletes = [];
          if (data is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data);
          } else if (data is Map && data['athletes'] is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data['athletes']);
          }
          final normalized = rawAthletes.map((ath) {
            final id    = (ath['userId'] ?? ath['userID'] ?? ath['id'] ?? ath['athleteId'] ?? ath['userDataId'])?.toString() ?? '';
            final first = (ath['userFirstName'] ?? ath['firstName'] ?? '')?.toString() ?? '';
            final last  = (ath['userLastName']  ?? ath['lastName']  ?? '')?.toString() ?? '';
            final name  = ('$first $last').trim();
            return {
              'id'  : id,
              'name': name.isNotEmpty ? name : (ath['displayName'] ?? ath['name'] ?? 'Unnamed User'),
              'team': ath['userTeam']?.toString() ?? '',
            };
          }).toList();
          athletes = normalized.where((a) {
            final aid = (a['id'] ?? '').toString();
            if (aid.isEmpty) return false;
            return aid != userId;
          }).toList();
          debugPrint('ManualTrim: Loaded ${athletes.length} athletes');
        }
      } catch (e, st) {
        debugPrint('ManualTrim: Error fetching athlete list: $e\n$st');
      }
    }

    if (mounted) {
      setState(() { _athleteData = athletes; });
    }
  }

  // ---------------------------------------------------------------------------
  // Step 3 – scan S3 for RAW_GPSData.csv
  // ---------------------------------------------------------------------------
  Future<void> _scanRawGpsDates() async {
    List<String> idsToScan = _athleteData
        .map((a) => (a['id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toList();

    if (idsToScan.isEmpty) {
      final prefs  = await SharedPreferences.getInstance();
      final cached = prefs.getString('userProfile');
      if (cached != null) {
        final userId = (jsonDecode(cached)['userId'] as String?) ?? '';
        if (userId.isNotEmpty) idsToScan = [userId];
      }
    }

    if (idsToScan.isEmpty) {
      debugPrint('ManualTrim: no athlete IDs to scan');
      if (mounted) setState(() => _loadingRawDates = false);
      return;
    }

    final Map<String, Set<DateTime>>        gpsDatesByAthlete = {};
    final Set<DateTime>                     aggregated        = {};
    final Map<String, Map<String, dynamic>> athleteMeta       = {};

    for (final fetchId in idsToScan) {
      athleteMeta[fetchId] = (_athleteData
              .firstWhere((a) => (a['id'] ?? '') == fetchId, orElse: () => {})['raw']
          as Map<String, dynamic>?) ?? {};
      final Set<DateTime> thisDates = {};
      try {
        final listRes = await (await Amplify.Storage.list(
                path: StoragePath.fromString('public/$fetchId/')))
            .result;
        for (final item in listRes.items) {
          if (!item.path.contains('RAW_GPSData.csv')) continue;
          DateTime? date = item.lastModified;
          if (date == null) {
            final m = RegExp(r'(20\d{2}-\d{2}-\d{2})').firstMatch(item.path);
            if (m != null) {
              try { date = DateTime.parse(m.group(1)!); } catch (_) {}
            }
          }
          if (date != null) {
            final n = DateTime(date.year, date.month, date.day);
            thisDates.add(n);
            aggregated.add(n);
          }
        }
      } catch (e) {
        debugPrint('ManualTrim: error listing S3 for $fetchId: $e');
      }
      gpsDatesByAthlete[fetchId] = thisDates;
    }

    if (mounted) {
      setState(() {
        _rawGpsDatesByAthlete = gpsDatesByAthlete;
        _rawGpsDates          = aggregated;
        _athleteMetadata      = athleteMeta;
        _loadingRawDates      = false;
      });
      debugPrint('ManualTrim: scanned ${aggregated.length} GPS dates '
          'across ${idsToScan.length} athletes');
    }
  }

  // ---------------------------------------------------------------------------
  // Step 4 – auto-load most recent session
  // ---------------------------------------------------------------------------
  Future<void> _autoLoadRecentSession() async {
    if (_rawGpsDates.isEmpty) {
      debugPrint('ManualTrim: no GPS dates – nothing to auto-load');
      return;
    }

    final sorted     = _rawGpsDates.toList()..sort((a, b) => b.compareTo(a));
    final recentDate = sorted.first;
    final idsForDate = _rawGpsDatesByAthlete.entries
        .where((e) => e.value.contains(recentDate))
        .map((e) => e.key)
        .toList();
    if (idsForDate.isEmpty) return;

    if (mounted) setState(() => _selectedRawGpsDate = recentDate);

    debugPrint('ManualTrim: auto-loading $recentDate '
        'userType=$_userType ids=${idsForDate.length}');

    if (_userType == 'team') {
      // Group by team, load ALL athletes in the first group – all start active.
      final groups = <String, List<String>>{};
      for (final aid in idsForDate) {
        groups.putIfAbsent(_resolveTeamName(aid), () => []).add(aid);
      }
      await _loadTeamForDate(recentDate, groups.entries.first.value);
    } else if (_userType == 'coach') {
      final firstId = idsForDate.first;
      await _loadSessionForDateAndAthlete(recentDate, firstId);
      if (mounted) setState(() => _selectedAthleteId = firstId);
    } else {
      final firstId = idsForDate.first;
      await _loadSessionForDateAndAthlete(recentDate, firstId);
      if (mounted) setState(() => _selectedAthleteId = firstId);
    }
  }

  // ===========================================================================
  // NAME / TEAM HELPERS
  // ===========================================================================
  String _resolveTeamName(String aid) {
    final found = _athleteData.firstWhere(
        (a) => (a['id'] ?? '') == aid, orElse: () => {});
    if (found.isNotEmpty) return (found['team'] ?? '').toString();
    final meta = _athleteMetadata[aid] ?? {};
    return (meta['userTeam'] ?? meta['teamName'] ?? 'No Team').toString();
  }

  String _resolveAthleteName(String aid) {
    if (_hasParams && aid == widget.athleteId && widget.athleteName != null) {
      return widget.athleteName!;
    }
    final found = _athleteData.firstWhere(
        (a) => (a['id'] ?? '') == aid, orElse: () => {});
    if (found.isNotEmpty) return (found['name'] ?? aid).toString();
    final meta = _athleteMetadata[aid] ?? {};
    return (meta['userFirstName'] ?? meta['displayName'] ?? meta['name'] ?? aid).toString();
  }

  // ===========================================================================
  // CALENDAR POPUP
  // ===========================================================================
  Future<void> _showCalendarPopup() async {
    final currentYear = DateTime.now().year;
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          padding: const EdgeInsets.all(16),
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Select Session Date',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary)),
                  IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(ctx).pop()),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: TableCalendar(
                    firstDay: DateTime(currentYear - 5, 1, 1),
                    lastDay: DateTime(currentYear + 1, 12, 31),
                    focusedDay: _selectedRawGpsDate ??
                        DateTime(currentYear, DateTime.now().month, DateTime.now().day),
                    calendarFormat: CalendarFormat.month,
                    daysOfWeekHeight: 24,
                    selectedDayPredicate: (day) =>
                        _selectedRawGpsDate != null &&
                        day.year  == _selectedRawGpsDate!.year  &&
                        day.month == _selectedRawGpsDate!.month &&
                        day.day   == _selectedRawGpsDate!.day,
                    onDaySelected: (selectedDay, _) {
                      final n = DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
                      if (_rawGpsDates.contains(n)) {
                        setState(() => _selectedRawGpsDate = selectedDay);
                        Navigator.of(ctx).pop();
                      }
                    },
                    enabledDayPredicate: (day) {
                      final n = DateTime(day.year, day.month, day.day);
                      return _rawGpsDates.contains(n);
                    },
                    calendarStyle: CalendarStyle(
                      todayDecoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.2),
                          shape: BoxShape.circle),
                      selectedDecoration: BoxDecoration(
                          border: Border.all(color: AppColors.primary, width: 2),
                          color: Colors.blue,
                          shape: BoxShape.circle),
                      selectedTextStyle: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                      defaultTextStyle: const TextStyle(color: Colors.black),
                      weekendTextStyle: TextStyle(color: AppColors.primary),
                      outsideTextStyle: const TextStyle(color: Colors.black),
                      disabledTextStyle:
                          TextStyle(color: Colors.black.withOpacity(0.5)),
                    ),
                    daysOfWeekStyle: DaysOfWeekStyle(
                      weekendStyle: TextStyle(color: AppColors.primary, fontSize: 14),
                      weekdayStyle: const TextStyle(color: Colors.black, fontSize: 14),
                    ),
                    headerStyle: HeaderStyle(
                      formatButtonVisible: false,
                      titleCentered: true,
                      titleTextStyle: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary),
                      leftChevronIcon:
                          Icon(Icons.chevron_left, color: AppColors.primary),
                      rightChevronIcon:
                          Icon(Icons.chevron_right, color: AppColors.primary),
                    ),
                    calendarBuilders: CalendarBuilders(
                      markerBuilder: (context, date, _) {
                        final n = DateTime(date.year, date.month, date.day);
                        if (!_rawGpsDates.contains(n)) return null;
                        return Positioned(
                          bottom: 4,
                          child: Container(
                            width: 6, height: 6,
                            decoration: const BoxDecoration(
                                color: Colors.blue, shape: BoxShape.circle),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // DATA LOADING
  // ===========================================================================
  Future<Map<String, List<Map<String, dynamic>>?>> _loadAthleteDataForDate(
      DateTime date, String athleteId) async {
    try {
      final lines = await _downloadRawCsvForUserOnDate(athleteId, date);
      if (lines.isEmpty) return {'rows': null, 'segments': null};
      final rows = _parseCsvLinesToRows(lines);
      if (rows.isEmpty) return {'rows': null, 'segments': null};
      final segments = _detectSegmentsFromRows(rows)
          .map((s) => {...s, 'athleteId': athleteId})
          .toList();
      return {'rows': rows, 'segments': segments};
    } catch (e, st) {
      debugPrint('ManualTrim: _loadAthleteDataForDate $athleteId error: $e\n$st');
      return {'rows': null, 'segments': null};
    }
  }

  Future<void> _loadSessionForDateAndAthlete(
      DateTime date, String athleteId) async {
    if (mounted) setState(() => _loadingAthleteData = true);
    try {
      final result   = await _loadAthleteDataForDate(date, athleteId);
      final rows     = result['rows'];
      final segments = result['segments'];
      if (rows == null || rows.isEmpty || segments == null || segments.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('No usable RAW CSV found for athlete')));
        }
        return;
      }
      if (mounted) {
        setState(() {
          _athleteAllRows[athleteId]         = rows;
          _athleteCutsById[athleteId]        = segments;
          _athleteInitialCutsById[athleteId] =
              segments.map((s) => Map<String, dynamic>.from(s)).toList();
          _athleteChartRows[athleteId]       = rows
              .map((r) => ChartRow(
                    (r['seconds'] as num).toDouble(),
                    (r['velocity'] as num).toDouble(),
                  ))
              .toList();
          cutSegments =
              _athleteCutsById.entries.expand((e) => e.value).toList();
          // Mark as active when loaded
          _activeAthleteIds.add(athleteId);
        });
        if (_referenceAthleteId == null) {
          _createPeriodsFromReferenceAthlete(athleteId, segments);
        } else {
          _applyReferencePeriodsToAthlete(athleteId);
        }
      }
    } catch (e, st) {
      debugPrint('ManualTrim: _loadSessionForDateAndAthlete $athleteId error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to load session')));
      }
    } finally {
      if (mounted) setState(() => _loadingAthleteData = false);
    }
  }

  /// Load all athletes for a date in parallel batches.
  /// Every successfully loaded athlete is added to [_activeAthleteIds].
  Future<void> _loadTeamForDate(DateTime date, List<String> athleteIds) async {
    if (!mounted || athleteIds.isEmpty) return;
    if (mounted) setState(() => _loadingAthleteData = true);

    final Map<String, List<Map<String, dynamic>>> newRows       = {};
    final Map<String, List<Map<String, dynamic>>> newCuts       = {};
    final Map<String, List<Map<String, dynamic>>> newInitCuts   = {};
    final Map<String, List<ChartRow>>             newChartRows  = {};
    const int concurrency = 4;
    final pending = List<String>.from(athleteIds);
    String? firstId;

    try {
      while (pending.isNotEmpty) {
        final batch = pending.take(concurrency).toList();
        pending.removeRange(0, batch.length);
        await Future.wait(batch.map((aid) async {
          final res  = await _loadAthleteDataForDate(date, aid);
          final rows = res['rows'];
          final segs = res['segments'];
          if (rows != null && rows.isNotEmpty && segs != null && segs.isNotEmpty) {
            newRows[aid]      = rows;
            newCuts[aid]      = segs;
            newInitCuts[aid]  = segs.map((s) => Map<String, dynamic>.from(s)).toList();
            newChartRows[aid] = rows
                .map((r) => ChartRow(
                      (r['seconds'] as num).toDouble(),
                      (r['velocity'] as num).toDouble(),
                    ))
                .toList();
            firstId ??= aid;
          }
        }));
      }

      if (!mounted) return;
      setState(() {
        newRows.forEach((k, v)      => _athleteAllRows[k]         = v);
        newCuts.forEach((k, v)      => _athleteCutsById[k]        = v);
        newInitCuts.forEach((k, v)  => _athleteInitialCutsById[k] = v);
        newChartRows.forEach((k, v) => _athleteChartRows[k]       = v);
        cutSegments = _athleteCutsById.entries.expand((e) => e.value).toList();
        // All successfully loaded athletes are active by default
        _activeAthleteIds.addAll(newRows.keys);
      });

      if (firstId != null) {
        _createPeriodsFromReferenceAthlete(firstId!, newCuts[firstId]!);
        for (final aid in athleteIds) {
          if (aid != firstId && newRows.containsKey(aid)) {
            _applyReferencePeriodsToAthlete(aid);
          }
        }
      }
    } finally {
      if (mounted) setState(() => _loadingAthleteData = false);
    }
  }

  // ===========================================================================
  // PERIOD HELPERS
  // ===========================================================================
  double get _globalMinSeconds {
    if (_athleteAllRows.isEmpty) return 0.0;
    double m = double.infinity;
    for (final rows in _athleteAllRows.values) {
      if (rows.isNotEmpty) {
        final s = (rows.first['seconds'] as num?)?.toDouble() ?? 0.0;
        if (s < m) m = s;
      }
    }
    return m == double.infinity ? 0.0 : m;
  }

  double get _globalMaxSeconds {
    if (_athleteAllRows.isEmpty) return 0.0;
    double m = double.negativeInfinity;
    for (final rows in _athleteAllRows.values) {
      if (rows.isNotEmpty) {
        final s = (rows.last['seconds'] as num?)?.toDouble() ?? 0.0;
        if (s > m) m = s;
      }
    }
    return m == double.negativeInfinity ? 0.0 : m;
  }

  List<Map<String, dynamic>> get _currentDrills =>
      _isEditMode ? _drillTemp : _periods;

  void _toggleEditMode() {
    final entering = !_isEditMode;
    setState(() {
      _isEditMode = entering;
      if (entering) {
        _drillTemp = _periods.map((p) => Map<String, dynamic>.from(p)).toList();
      } else {
        _teamCutPeriodId = null;
        _selectedPeriod  = null;
        _drillTemp.clear();
      }
    });
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      SystemChrome.setPreferredOrientations(entering
          ? [DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
    }
  }

  void _onEditModeSave() {
    setState(() {
      _periods         = _drillTemp.map((p) => Map<String, dynamic>.from(p)).toList();
      _teamCutPeriodId = null;
      _selectedPeriod  = null;
      _drillTemp.clear();
      _isEditMode      = false;
    });
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
    }
  }

  void _onEditModeCancel() {
    setState(() {
      _teamCutPeriodId = null;
      _selectedPeriod  = null;
      _drillTemp.clear();
      _isEditMode      = false;
    });
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
    }
  }

  void _toggleTeamCutForPeriod(Map<String, dynamic> period) {
    setState(() {
      final id = period['id'] as String?;
      if (id != null) _teamCutPeriodId = _teamCutPeriodId == id ? null : id;
    });
  }

  /// Toggle an athlete's active state.
  /// Active = visible in graph, included in edit, included in save.
  void _toggleAthleteActive(String athleteId) {
    setState(() {
      if (_activeAthleteIds.contains(athleteId)) {
        _activeAthleteIds.remove(athleteId);
      } else {
        _activeAthleteIds.add(athleteId);
      }
    });
  }

  /// Toggle an athlete in/out of a specific drill (edit mode only).
  /// Copies the reference athlete's time range when adding.
  void _toggleAthleteInDrill(String athleteId, Map<String, dynamic> period) {
    setState(() {
      final ids      = List<String>.from(period['athleteIds'] ?? []);
      final athletes = Map<String, dynamic>.from(period['athletes'] ?? {});

      if (ids.contains(athleteId)) {
        // Remove from drill
        ids.remove(athleteId);
        athletes.remove(athleteId);
      } else {
        // Add to drill — copy time range from reference athlete if available
        ids.add(athleteId);
        final refId   = _referenceAthleteId;
        final refData = refId != null
            ? (period['athletes']?[refId] as Map<String, dynamic>?)
            : null;
        final start = (refData?['startSeconds'] as num?)?.toDouble() ?? 0.0;
        final end   = (refData?['endSeconds']   as num?)?.toDouble() ?? 0.0;
        athletes[athleteId] = {
          'name'        : _resolveAthleteName(athleteId),
          'startSeconds': start,
          'endSeconds'  : end,
          'duration'    : end - start,
        };
      }

      period['athleteIds'] = ids;
      period['athletes']   = athletes;

      // Sync back into _drillTemp (edit mode) or _periods
      final list = _isEditMode ? _drillTemp : _periods;
      final idx  = list.indexWhere((p) => p['id'] == period['id']);
      if (idx >= 0) list[idx] = period;
    });
  }

  void _createPeriodsFromReferenceAthlete(
      String athleteId, List<Map<String, dynamic>> segments) {
    if (segments.isEmpty) return;
    final periods = <Map<String, dynamic>>[];
    for (int i = 0; i < segments.length; i++) {
      final seg   = segments[i];
      final start = (seg['startSeconds'] as num?)?.toDouble() ?? 0.0;
      final end   = (seg['endSeconds']   as num?)?.toDouble() ?? 0.0;
      periods.add({
        'id'          : 'drill_${i + 1}_${DateTime.now().millisecondsSinceEpoch}',
        'drillNumber' : i + 1,
        'name'        : 'Drill ${i + 1}',
        'athleteIds'  : [athleteId],
        'athletes'    : {
          athleteId: {
            'name'        : _resolveAthleteName(athleteId),
            'startSeconds': start,
            'endSeconds'  : end,
            'duration'    : end - start,
          }
        },
      });
    }
    setState(() {
      _periods            = periods;
      _referenceAthleteId = athleteId;
    });
  }

  void _applyReferencePeriodsToAthlete(String athleteId) {
    if (_periods.isEmpty) return;
    final name = _resolveAthleteName(athleteId);
    setState(() {
      for (final period in _periods) {
        final refId   = _referenceAthleteId;
        if (refId == null) continue;
        final refData = period['athletes']?[refId] as Map<String, dynamic>?;
        if (refData == null) continue;
        final start   = (refData['startSeconds'] as num?)?.toDouble() ?? 0.0;
        final end     = (refData['endSeconds']   as num?)?.toDouble() ?? 0.0;

        if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
          // Mobile: single-athlete mode – replace rather than add.
          period['athleteIds'] = [athleteId];
          period['athletes']   = {
            athleteId: {
              'name': name, 'startSeconds': start, 'endSeconds': end,
              'duration': end - start,
            }
          };
        } else {
          // Web: multi-athlete – add to existing map.
          final ids      = List<String>.from(period['athleteIds'] ?? []);
          final athletes = Map<String, dynamic>.from(period['athletes'] ?? {});
          if (!ids.contains(athleteId)) ids.add(athleteId);
          athletes[athleteId] = {
            'name': name, 'startSeconds': start, 'endSeconds': end,
            'duration': end - start,
          };
          period['athleteIds'] = ids;
          period['athletes']   = athletes;
        }
      }
    });
  }

  void _onPeriodCreated(String athleteId, double start, double end) {
    if (start >= end) return;
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      _onPeriodCreatedForSingleAthlete(athleteId, start, end);
      return;
    }
    // On web: if multiple active athletes, show selection dialog.
    // Filter to only active athletes for the selection.
    if (_activeAthleteIds.length > 1) {
      _showAthleteSelectionDialog(athleteId, start, end);
    } else {
      _onPeriodCreatedForSingleAthlete(athleteId, start, end);
    }
  }

  void _onPeriodCreatedForSingleAthlete(
      String athleteId, double start, double end) {
    final num  = _currentDrills.length + 1;
    final ctrl = TextEditingController(text: 'Drill $num');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create New Drill'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                    labelText: 'Drill Name', border: OutlineInputBorder()),
                autofocus: true),
            const SizedBox(height: 16),
            _timeRangeBox(start, end, light: true),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _currentDrills.add({
                  'id'         : 'drill_${num}_${DateTime.now().millisecondsSinceEpoch}',
                  'drillNumber': num,
                  'name'       : ctrl.text.isEmpty ? 'Drill $num' : ctrl.text,
                  'athleteIds' : [athleteId],
                  'athletes'   : {
                    athleteId: {
                      'name'        : _resolveAthleteName(athleteId),
                      'startSeconds': start,
                      'endSeconds'  : end,
                      'duration'    : end - start,
                    }
                  },
                });
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue, foregroundColor: Colors.white),
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  /// Shows athlete selection dialog. Only [_activeAthleteIds] are shown.
  void _showAthleteSelectionDialog(
      String initiatingId, double start, double end) {
    final num  = _currentDrills.length + 1;
    final ctrl = TextEditingController(text: 'Drill $num');
    // Pre-select all currently active athletes
    final sel  = Map<String, bool>.fromIterable(
        _activeAthleteIds.toList(),
        key: (id) => id as String,
        value: (_) => true);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          title: const Text('Create New Drill'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    controller: ctrl,
                    decoration: const InputDecoration(
                        labelText: 'Drill Name', border: OutlineInputBorder()),
                    autofocus: true),
                const SizedBox(height: 16),
                _timeRangeBox(start, end),
                const SizedBox(height: 16),
                const Text('Select Athletes:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 300),
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8)),
                  child: ListView(
                    shrinkWrap: true,
                    children: _activeAthleteIds.map((aid) {
                      final name = _resolveAthleteName(aid);
                      return CheckboxListTile(
                        title: Row(children: [
                          CircleAvatar(
                              radius: 16,
                              child: Text(
                                  name.split(' ').where((s) => s.isNotEmpty)
                                      .map((s) => s[0]).take(2).join(),
                                  style: const TextStyle(fontSize: 12))),
                          const SizedBox(width: 12),
                          Expanded(child: Text(name)),
                        ]),
                        value: sel[aid] ?? false,
                        onChanged: (v) => ss(() => sel[aid] = v ?? false),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final ids = sel.entries
                    .where((e) => e.value)
                    .map((e) => e.key)
                    .toList();
                if (ids.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Select at least one athlete')));
                  return;
                }
                _createPeriodWithSelectedAthletes(ctrl.text, ids, start, end);
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue, foregroundColor: Colors.white),
              child: const Text('Create Drill'),
            ),
          ],
        ),
      ),
    );
  }

  void _createPeriodWithSelectedAthletes(
      String name, List<String> ids, double start, double end) {
    final num = _currentDrills.length + 1;
    setState(() {
      _currentDrills.add({
        'id'         : 'drill_${num}_${DateTime.now().millisecondsSinceEpoch}',
        'drillNumber': num,
        'name'       : name,
        'athleteIds' : ids,
        'athletes'   : {
          for (final aid in ids)
            aid: {
              'name'        : _resolveAthleteName(aid),
              'startSeconds': start,
              'endSeconds'  : end,
              'duration'    : end - start,
            }
        },
      });
    });
  }

  void _onPeriodUpdated(Map<String, dynamic> updated) {
    setState(() {
      final i = _currentDrills.indexWhere((p) => p['id'] == updated['id']);
      if (i >= 0) _currentDrills[i] = updated;
    });
  }

  void _onPeriodDeleted(Map<String, dynamic> period) {
    setState(() {
      _currentDrills.removeWhere((p) => p['id'] == period['id']);
      if (_selectedPeriod?['id']  == period['id']) _selectedPeriod  = null;
      if (_teamCutPeriodId        == period['id']) _teamCutPeriodId = null;
    });
  }

  Widget _timeRangeBox(double start, double end, {bool light = false}) {
    final textColor = Colors.blue.shade700;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Time Range: ${_formatSeconds(start)} – ${_formatSeconds(end)}',
            style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
        Text('Duration: ${_formatSeconds(end - start)}',
            style: TextStyle(color: textColor, fontSize: 12)),
      ]),
    );
  }

  String _formatSeconds(double s) {
    final m   = (s / 60).floor();
    final sec = (s % 60).floor();
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  // ===========================================================================
  // SAVE SESSION
  // Respects _activeAthleteIds: only periods/athletes that are currently active
  // are written to the JSON payload.
  // ===========================================================================
  Future<void> _saveSession() async {
    if (_periods.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No periods to save')));
      return;
    }
    if (_selectedRawGpsDate == null && widget.fileName == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No session date selected')));
      return;
    }
    setState(() => _isSaving = true);
    try {
      final prefs  = await SharedPreferences.getInstance();
      final userId = prefs.getString('userId');
      if (userId == null) throw Exception('User ID not found');

      String sportName = '';
      String dateStr   = '';
      String fileName  = widget.fileName ?? '';

      if (fileName.isNotEmpty) {
        final sm = RegExp(r'^[^_]+_([^_]+)_\d{4}-\d{2}-\d{2}_session_\d+\.json$')
            .firstMatch(fileName);
        final dm = RegExp(r'_(\d{4}-\d{2}-\d{2})_session_\d+\.json$')
            .firstMatch(fileName);
        if (sm != null) sportName = sm.group(1) ?? '';
        if (dm != null) dateStr   = dm.group(1) ?? '';
      } else if (_selectedRawGpsDate != null) {
        dateStr   = _selectedRawGpsDate!.toIso8601String().split('T').first;
        sportName = _teamSport ?? '';
        fileName  =
            '${userId}_${sportName}_${dateStr}_session_'
            '${DateTime.now().millisecondsSinceEpoch}.json';
      }

      final periodsWithData = <Map<String, dynamic>>[];
      for (final period in _periods) {
        final copy     = Map<String, dynamic>.from(period);
        final allPIds  = List<String>.from(period['athleteIds'] ?? []);

        // ── KEY CHANGE: only save athletes that are currently active ──────
        final activePIds = allPIds.where((id) => _activeAthleteIds.contains(id)).toList();
        if (activePIds.isEmpty) continue; // skip period if no active athlete

        final athletes = Map<String, dynamic>.from(period['athletes'] ?? {});
        final savedAthletes = <String, dynamic>{};

        for (final aid in activePIds) {
          final aData = athletes[aid] as Map<String, dynamic>?;
          if (aData == null) continue;
          final s = (aData['startSeconds'] as num?)?.toDouble();
          final e = (aData['endSeconds']   as num?)?.toDouble();
          if (s == null || e == null) continue;
          final aRows = _athleteAllRows[aid];
          if (aRows == null || aRows.isEmpty) continue;
          final aCopy  = Map<String, dynamic>.from(aData);
          aCopy['data'] = aRows.where((r) {
            final sec = (r['seconds'] as num?)?.toDouble();
            return sec != null && sec >= s && sec <= e;
          }).toList();
          savedAthletes[aid] = aCopy;
        }

        copy['athleteIds'] = activePIds;
        copy['athletes']   = savedAthletes;
        periodsWithData.add(copy);
      }

      if (periodsWithData.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No active athlete data to save')));
        }
        return;
      }

      final sessionData = {
        'sessionDate'       : dateStr,
        'createdAt'         : DateTime.now().toIso8601String(),
        'teamSport'         : _teamSport,
        'referenceAthleteId': _referenceAthleteId,
        'activeAthleteIds'  : _activeAthleteIds.toList(),
        'periods'           : periodsWithData,
      };

      await Amplify.Storage.uploadData(
        path: StoragePath.fromString('public/$userId/trim_export/$fileName'),
        data: StorageDataPayload.string(jsonEncode(sessionData)),
      ).result;

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Session saved: $fileName')));
      }
    } catch (e, st) {
      debugPrint('ManualTrim: _saveSession error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save session: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ===========================================================================
  // LOAD SESSION FROM FILE  (param flow)
  // ===========================================================================
  Future<void> _loadSessionFromFile(String fileName) async {
    setState(() { _sessionFileLoading = true; _sessionFileLoaded = false; });
    try {
      final prefs  = await SharedPreferences.getInstance();
      final userId = prefs.getString('userId');
      if (userId == null) throw Exception('User ID not found');

      final result  = await Amplify.Storage.downloadData(
          path: StoragePath.fromString(
              'public/$userId/trim_export/$fileName')).result;
      final jsonStr = String.fromCharCodes(result.bytes);
      final session = jsonDecode(jsonStr) as Map<String, dynamic>;

      final periods   = List<Map<String, dynamic>>.from(session['periods'] ?? []);
      final refId     = session['referenceAthleteId']?.toString();
      final teamSport = session['teamSport']?.toString();

      // Restore saved active IDs if present, otherwise derive from periods
      final savedActiveIds = session['activeAthleteIds'] is List
          ? List<String>.from(session['activeAthleteIds'])
          : <String>[];

      final athleteAllRows         = <String, List<Map<String, dynamic>>>{};
      final athleteCutsById        = <String, List<Map<String, dynamic>>>{};
      final athleteInitialCutsById = <String, List<Map<String, dynamic>>>{};
      final athleteChartRows       = <String, List<ChartRow>>{};
      final athleteData            = <Map<String, dynamic>>[];
      final activeIds              = <String>{};
      final athleteIds             = <String>{};

      for (final p in periods) {
        final a = p['athletes'] as Map<String, dynamic>?;
        if (a != null) athleteIds.addAll(a.keys);
      }

      if (session['athleteData'] is List) {
        for (final a in session['athleteData']) {
          if (a is Map<String, dynamic> && a['id'] != null) {
            athleteData.add(Map<String, dynamic>.from(a));
            athleteIds.add(a['id'].toString());
          }
        }
      } else {
        for (final aid in athleteIds) {
          athleteData.add({'id': aid, 'name': aid, 'team': '', 'raw': {}});
        }
      }

      for (final aid in athleteIds) {
        final aRows = <Map<String, dynamic>>[];
        for (final p in periods) {
          final athletes = p['athletes'] as Map<String, dynamic>?;
          if (athletes?[aid] is Map<String, dynamic>) {
            final d = athletes![aid] as Map<String, dynamic>;
            if (d['data'] is List) {
              for (final r in d['data']) {
                if (r is Map<String, dynamic>) aRows.add(Map.from(r));
              }
            }
          }
        }
        final seen   = <num>{};
        final unique = <Map<String, dynamic>>[];
        for (final r in aRows) {
          final s = r['seconds'];
          if (s is num && !seen.contains(s)) { seen.add(s); unique.add(r); }
        }
        if (unique.isNotEmpty) {
          athleteAllRows[aid]         = unique;
          final segs = _detectSegmentsFromRows(unique)
              .map((s) => {...s, 'athleteId': aid}).toList();
          athleteCutsById[aid]        = segs;
          athleteInitialCutsById[aid] =
              segs.map((s) => Map<String, dynamic>.from(s)).toList();
          athleteChartRows[aid]       = unique
              .map((r) => ChartRow(
                    (r['seconds'] as num).toDouble(),
                    (r['velocity'] as num).toDouble(),
                  ))
              .toList();
          // Restore saved active state, default to all active if not saved
          if (savedActiveIds.isEmpty || savedActiveIds.contains(aid)) {
            activeIds.add(aid);
          }
        }
      }

      setState(() {
        _sessionFileLoaded = true;
        _sessionFileLoading = false;
        _periods            = periods;
        _referenceAthleteId = refId;
        _teamSport          = teamSport;
        _athleteAllRows
          ..clear()..addAll(athleteAllRows);
        _athleteCutsById
          ..clear()..addAll(athleteCutsById);
        _athleteInitialCutsById
          ..clear()..addAll(athleteInitialCutsById);
        _athleteChartRows
          ..clear()..addAll(athleteChartRows);
        _athleteData
          ..clear()..addAll(athleteData);
        _activeAthleteIds
          ..clear()..addAll(activeIds);
        _selectedAthleteId =
            (widget.athleteId != null && athleteAllRows.containsKey(widget.athleteId))
                ? widget.athleteId
                : (refId != null && athleteAllRows.containsKey(refId))
                    ? refId
                    : athleteAllRows.isNotEmpty
                        ? athleteAllRows.keys.first
                        : null;
      });
    } catch (e, st) {
      debugPrint('ManualTrim: _loadSessionFromFile error: $e\n$st');
      setState(() { _sessionFileLoading = false; _sessionFileLoaded = false; });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to load session file: $e')));
      }
    }
  }

  // ===========================================================================
  // CSV HELPERS
  // ===========================================================================
  Future<List<String>> _downloadRawCsvForUserOnDate(
      String athleteId, DateTime date) async {
    try {
      final listRes = await (await Amplify.Storage.list(
              path: StoragePath.fromString('public/$athleteId/')))
          .result;
      for (final item in listRes.items) {
        if (!item.path.contains('RAW_GPSData.csv')) continue;
        final fd = item.lastModified;
        if (fd != null) {
          final nf = DateTime(fd.year, fd.month, fd.day);
          final nt = DateTime(date.year, date.month, date.day);
          if (nf != nt) continue;
        }
        final dl = await (await Amplify.Storage.downloadData(
                path: StoragePath.fromString(item.path)))
            .result;
        return String.fromCharCodes(dl.bytes)
            .split('\n')
            .where((l) => l.trim().isNotEmpty)
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('ManualTrim: _downloadRawCsv error $athleteId: $e');
      return [];
    }
  }

  List<Map<String, dynamic>> _parseCsvLinesToRows(List<String> lines) {
    if (lines.isEmpty) return [];
    int hi = -1;
    List<String> header = [];
    for (int i = 0; i < lines.length; i++) {
      final cols = lines[i].split(',').map((e) => e.trim().toLowerCase()).toList();
      if (cols.contains('timestamp') && cols.contains('seconds') &&
          cols.contains('velocity') && cols.contains('acceleration')) {
        hi = i; header = cols; break;
      }
    }
    if (hi == -1) return [];
    final ti  = header.indexOf('timestamp');
    final si  = header.indexOf('seconds');
    final vi  = header.indexOf('velocity');
    final ai  = header.indexOf('acceleration');
    final oi  = header.indexOf('odometer');
    if (ti == -1 || si == -1 || vi == -1 || ai == -1) return [];
    final max = [ti, si, vi, ai, oi].where((x) => x >= 0).reduce((a, b) => a > b ? a : b);
    final result = <Map<String, dynamic>>[];
    for (var i = hi + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final parts = lines[i].split(',');
      if (parts.length > max) {
        final s = double.tryParse(parts[si].trim());
        final v = double.tryParse(parts[vi].trim());
        final a = double.tryParse(parts[ai].trim());
        if (s != null && v != null && a != null) {
          result.add({
            'timestamp'   : parts[ti].trim(),
            'seconds'     : s,
            'velocity'    : v,
            'acceleration': a,
            'odometer'    : oi >= 0 ? double.tryParse(parts[oi].trim()) : null,
          });
        }
      }
    }
    return result;
  }

  List<Map<String, dynamic>> _detectSegmentsFromRows(
      List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return [];
    return TrimSegmentDetector.detectSegmentMetadata(
      rows,
      velocityKey  : 'velocity',
      secondsKey   : 'seconds',
      velocityInKmh: true,
    );
  }

  // ===========================================================================
  // PERIOD EDIT DIALOG
  // ===========================================================================
  void _showPeriodEditDialog(Map<String, dynamic> period) {
    final ctrl = TextEditingController(text: period['name']?.toString() ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.muted,
        title: const Text('Edit Period', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText : 'Period Drill Name',
            labelStyle: const TextStyle(color: Colors.white70),
            border    : const OutlineInputBorder(),
            enabledBorder : const OutlineInputBorder(
                borderSide: BorderSide(color: Colors.white30)),
            focusedBorder : OutlineInputBorder(
                borderSide: BorderSide(color: AppColors.primary)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white))),
          ElevatedButton(
            onPressed: () {
              final upd = Map<String, dynamic>.from(period);
              upd['name'] = ctrl.text;
              _onPeriodUpdated(upd);
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // VIEW-MODE CHART
  // ===========================================================================
  Widget _buildViewModeChart({
    required String athleteId,
    required List<Map<String, dynamic>> data,
    required List<Map<String, dynamic>> periods,
  }) {
    final chartData = data.map((r) => ChartRow(
          (r['seconds']  as num?)?.toDouble() ?? 0,
          (r['velocity'] as num?)?.toDouble() ?? 0,
        )).toList();

    final bands = <PlotBand>[];
    for (int i = 0; i < periods.length; i++) {
      final p = periods[i];
      final a = (p['athletes'] as Map<String, dynamic>?)?[athleteId]
          as Map<String, dynamic>?;
      if (a == null) continue;
      final s = (a['startSeconds'] as num?)?.toDouble() ?? 0;
      final e = (a['endSeconds']   as num?)?.toDouble() ?? 0;
      final c = getSegmentColor(i);
      bands.add(PlotBand(
        isVisible: true,
        start: s, end: e,
        color: c.withOpacity(0.2),
        borderColor: c, borderWidth: 1,
        text: p['name'] ?? 'Drill ${i + 1}',
        textStyle: TextStyle(color: c, fontSize: 8, fontWeight: FontWeight.w600),
        verticalTextAlignment  : TextAnchor.start,
        horizontalTextAlignment: TextAnchor.middle,
      ));
    }

    return SfCartesianChart(
      margin: const EdgeInsets.all(4),
      plotAreaBorderWidth: 0,
      primaryXAxis: NumericAxis(
        minimum: _globalMinSeconds, maximum: _globalMaxSeconds,
        plotBands: bands,
        labelStyle: const TextStyle(fontSize: 8, color: Colors.grey),
        majorGridLines: const MajorGridLines(width: 0.5, color: Colors.grey),
        minorGridLines: const MinorGridLines(width: 0),
        axisLine: const AxisLine(width: 0.5, color: Colors.grey),
      ),
      primaryYAxis: const NumericAxis(
        minimum: 0,
        labelStyle: TextStyle(fontSize: 8, color: Colors.grey),
        majorGridLines: MajorGridLines(width: 0.5, color: Colors.grey),
        minorGridLines: MinorGridLines(width: 0),
        axisLine: AxisLine(width: 0.5, color: Colors.grey),
      ),
      series: [
        ColumnSeries<ChartRow, double>(
          dataSource: chartData,
          xValueMapper: (r, _) => r.x,
          yValueMapper: (r, _) => r.y,
          color: Colors.blue, width: 1, animationDuration: 0,
        ),
      ],
      trackballBehavior: TrackballBehavior(
        enable: true,
        activationMode: ActivationMode.singleTap,
        tooltipSettings: const InteractiveTooltip(
            format: 'point.x sec\npoint.y km/h',
            textStyle: TextStyle(fontSize: 10)),
      ),
    );
  }

  // ===========================================================================
  // BUILD
  // ===========================================================================
  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      if (_sessionFileLoading || (_hasParams && !_sessionFileLoaded)) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return _buildMobileView(context);
    }

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: SafeArea(
        bottom: false, left: false, right: false,
        child: Stack(
          children: [
            _buildWebView(context),
            CustomNavBar(selectedIndex: 3),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // WEB VIEW
  // ===========================================================================
  Widget _buildWebView(BuildContext context) {
    if (_loadingRawDates || _sessionFileLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading session data...'),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 70),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Title ──────────────────────────────────────────────────────
          SmallCenteredPanel(
            width: double.infinity, height: 40,
            color: AppColors.transparent,
            borderRadius: BorderRadius.circular(0),
            padding: const EdgeInsets.all(2),
            margin: const EdgeInsets.all(2),
            boxShadow: const BoxShadow(color: AppColors.transparent, blurRadius: 0),
            child: const Row(children: [
              SizedBox(width: 8),
              Text('Trim Session Management',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ]),
          ),

          // ── Toolbar ────────────────────────────────────────────────────
          SmallCenteredPanel(
            width: double.infinity, height: 60,
            color: AppColors.muted,
            borderRadius: BorderRadius.circular(6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.all(8),
            child: Row(
              children: [
                // Calendar button (no-param flow only)
                if (!_hasParams) ...[
                  ElevatedButton.icon(
                    onPressed: () async {
                      await _showCalendarPopup();
                      final date = _selectedRawGpsDate;
                      if (date == null) return;
                      // Clear existing loaded data and active state when
                      // switching to a new date
                      setState(() {
                        _athleteAllRows.clear();
                        _athleteCutsById.clear();
                        _athleteInitialCutsById.clear();
                        _athleteChartRows.clear();
                        _activeAthleteIds.clear();
                        _periods.clear();
                        _drillTemp.clear();
                        _selectedPeriod  = null;
                        _teamCutPeriodId = null;
                        _referenceAthleteId = null;
                      });
                      final ids = _rawGpsDatesByAthlete.entries
                          .where((e) => e.value.contains(date))
                          .map((e) => e.key)
                          .toList();
                      if (ids.isEmpty) return;
                      if (_userType == 'team') {
                        await _loadTeamForDate(date, ids);
                      } else if (_userType == 'coach') {
                        await _loadSessionForDateAndAthlete(date, ids.first);
                        if (mounted) setState(() => _selectedAthleteId = ids.first);
                      } else {
                        await _loadSessionForDateAndAthlete(date, ids.first);
                        if (mounted) setState(() => _selectedAthleteId = ids.first);
                      }
                    },
                    icon: const Icon(Icons.calendar_today),
                    label: Text(_selectedRawGpsDate != null
                        ? _selectedRawGpsDate!
                            .toLocal().toIso8601String().split('T').first
                        : 'Select Date'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gray2,
                        foregroundColor: Colors.white),
                  ),
                  const SizedBox(width: 12),
                ],

                // Athlete name badge (param flow only)
                if (_hasParams) ...[
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      (widget.athleteName ?? '')
                          .split(' ').where((s) => s.isNotEmpty)
                          .map((s) => s[0]).take(2).join(),
                      style: const TextStyle(fontSize: 10, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(widget.athleteName ?? '',
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(width: 16),
                ],

                const Spacer(),

                // Active athlete count badge (team mode, no-param)
                if (!_hasParams && _userType == 'team' && _athleteAllRows.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.gray2,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primary.withOpacity(0.5)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.people, size: 14, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        '${_activeAthleteIds.length} / ${_athleteAllRows.length} active',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                ],

                // Save
                if (_periods.isNotEmpty) ...[
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveSession,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16, height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save),
                    label: Text(_isSaving ? 'Saving…' : 'Save Session'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white),
                  ),
                  const SizedBox(width: 12),
                ],

                // Edit toggle
                if (_athleteAllRows.isNotEmpty)
                  ElevatedButton(
                    onPressed: _toggleEditMode,
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _isEditMode ? const Color(0xFF4A90D9) : AppColors.gray2,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4)),
                    ),
                    child: Text(_isEditMode ? 'SAVE' : 'EDIT',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5)),
                  ),
              ],
            ),
          ),

          // ── Body ───────────────────────────────────────────────────────
          Expanded(
            child: Row(
              children: [
                _buildWebGraphPanel(context),
                if (!_hasParams) _buildWebAthleteListSidebar(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Web graph panel
  // ---------------------------------------------------------------------------
  Widget _buildWebGraphPanel(BuildContext context) {
    final screenW  = MediaQuery.of(context).size.width;
    final sidebarW = _hasParams ? 0.0 : screenW * 0.195;
    final panelW   = screenW - 70 - sidebarW - 16;

    return SmallCenteredPanel(
      height: MediaQuery.of(context).size.height - kToolbarHeight - 70,
      width : panelW,
      margin: const EdgeInsets.only(right: 8, left: 8),
      padding: EdgeInsets.zero,
      color: AppColors.muted,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        children: [
          Expanded(
            child: _loadingAthleteData && _athleteCutsById.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 24),
                        Text('Fetching athlete data…',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w500)),
                      ],
                    ))
                : _athleteCutsById.isEmpty
                    ? Center(
                        child: Text(
                          _rawGpsDates.isEmpty
                              ? 'No session data found in storage.'
                              : 'Select a date and athlete to begin.',
                          style: const TextStyle(fontSize: 16, color: Colors.grey),
                          textAlign: TextAlign.center,
                        ))
                    : _hasParams
                        ? _buildWebSingleAthleteGraph()
                        : _buildWebMultiAthleteGraphList(),
          ),

          if (_currentDrills.isNotEmpty)
            PeriodSummaryBar(
              // In team mode: show only drills that involve at least one active athlete
              periods: _hasParams && _selectedAthleteId != null
                  ? _currentDrills.where((p) {
                      final ids = p['athleteIds'] as List?;
                      return ids != null && ids.contains(_selectedAthleteId);
                    }).toList()
                  : _userType == 'team'
                      ? _currentDrills.where((p) {
                          final ids = p['athleteIds'] as List?;
                          if (ids == null) return false;
                          return ids.any((id) => _activeAthleteIds.contains(id));
                        }).toList()
                      : _currentDrills,
              globalMinSeconds: _globalMinSeconds,
              globalMaxSeconds: _globalMaxSeconds,
              selectedPeriod  : _selectedPeriod,
              isEditMode      : _isEditMode,
              teamCutPeriodId : _hasParams ? null : _teamCutPeriodId,
              maxDrillListHeight: 150,
              onPeriodSelected: (period) {
                if (_isEditMode) {
                  if (!_hasParams) _toggleTeamCutForPeriod(period);
                  setState(() => _selectedPeriod = period);
                } else {
                  _showPeriodEditDialog(period);
                }
              },
              onPeriodRenamed: _onPeriodUpdated,
              onPeriodDeleted: _onPeriodDeleted,
            ),
        ],
      ),
    );
  }

  Widget _buildWebSingleAthleteGraph() {
    final aid = _selectedAthleteId;
    if (aid == null || !_athleteAllRows.containsKey(aid)) {
      return const Center(
          child: Text('No data loaded.',
              style: TextStyle(fontSize: 16, color: Colors.grey)));
    }
    final rows = _athleteAllRows[aid]!;
    final name = widget.athleteName ?? aid;
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        SizedBox(
          height: 500,
          child: SmallCenteredPanel(
            color: AppColors.black3,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            margin: EdgeInsets.zero,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            width: double.infinity,
            child: _isEditMode
                ? VelocityGraphWidget(
                    athleteId: aid, athleteName: name,
                    data: rows, periods: _currentDrills, segments: null,
                    isEditMode: true,
                    globalMinSeconds: _globalMinSeconds,
                    globalMaxSeconds: _globalMaxSeconds,
                    selectedPeriod: _selectedPeriod, teamCutPeriodId: null,
                    onPeriodCreated: (s, e) => _onPeriodCreated(aid, s, e),
                    onPeriodUpdated: _onPeriodUpdated,
                    onPeriodTapped : (p) => setState(() => _selectedPeriod = p),
                  )
                : _buildViewModeChart(
                    athleteId: aid, data: rows, periods: _currentDrills),
          ),
        ),
      ],
    );
  }

  /// Renders one chart row per ACTIVE athlete.
  Widget _buildWebMultiAthleteGraphList() {
    // For athlete userType, show only the single selected athlete
    final keys = (_userType == 'athlete' && _selectedAthleteId != null)
        ? [_selectedAthleteId!]
        : _athleteCutsById.keys
            .where((aid) => _activeAthleteIds.contains(aid))
            .toList();

    if (keys.isEmpty) {
      return Center(
        child: Text(
          _userType == 'athlete'
              ? 'Loading your data…'
              : _athleteAllRows.isNotEmpty
                  ? 'No athletes selected. Tap an athlete in the sidebar to show their graph.'
                  : 'Select athletes from the sidebar.',
          style: const TextStyle(fontSize: 16, color: Colors.grey),
          textAlign: TextAlign.center,
        ),
      );
    }

    final rowH = _userType == 'athlete' ? 500.0 : 80.0;

    return ListView(
      padding: const EdgeInsets.all(8),
      children: keys.map((aid) {
        final rows    = _athleteAllRows[aid] ?? [];
        final display = _resolveAthleteName(aid);
        final initials = display.split(' ').where((s) => s.isNotEmpty)
            .map((s) => s[0]).take(2).join();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: wirePanel(
            width: double.infinity, height: rowH,
            color: AppColors.transparent,
            borderRadius: BorderRadius.circular(6),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            margin: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_userType != 'athlete') ...[
                  SmallCenteredPanel(
                    padding: const EdgeInsets.all(8), margin: EdgeInsets.zero,
                    color: AppColors.gray1, width: 60,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                            radius: 16,
                            child: Text(initials,
                                style: const TextStyle(fontSize: 12))),
                        const SizedBox(height: 4),
                        Text(display,
                            style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w600,
                                color: AppColors.black),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: SmallCenteredPanel(
                    color: AppColors.card,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    margin: EdgeInsets.zero,
                    borderRadius: const BorderRadius.all(Radius.circular(4)),
                    width: double.infinity,
                    child: _isEditMode
                        ? VelocityGraphWidget(
                            athleteId: aid, athleteName: display,
                            data: rows, periods: _currentDrills, segments: null,
                            isEditMode: true,
                            globalMinSeconds: _globalMinSeconds,
                            globalMaxSeconds: _globalMaxSeconds,
                            selectedPeriod: _selectedPeriod,
                            teamCutPeriodId:
                                _userType == 'team' ? _teamCutPeriodId : null,
                            onPeriodCreated: (s, e) => _onPeriodCreated(aid, s, e),
                            onPeriodUpdated: _onPeriodUpdated,
                            onPeriodTapped : (p) =>
                                setState(() => _selectedPeriod = p),
                          )
                        : _buildViewModeChart(
                            athleteId: aid, data: rows, periods: _currentDrills),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // Web: athlete sidebar (no-param flow only)
  // ---------------------------------------------------------------------------
  Widget _buildWebAthleteListSidebar(BuildContext context) {
    return SmallCenteredPanel(
      height: MediaQuery.of(context).size.height - kToolbarHeight - 70,
      width : MediaQuery.of(context).size.width * 0.195 - 6,
      margin: const EdgeInsets.only(right: 6),
      color : AppColors.muted,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _userType == 'athlete' ? 'Your Data' : 'Athlete List',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
          // ── Drill-select mode hint banner ──────────────────────────────
          if (_isEditMode && _selectedPeriod != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.green.shade800.withOpacity(0.25),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade600),
              ),
              child: Row(
                children: [
                  const Icon(Icons.touch_app, color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tap athlete to add/remove from "${_selectedPeriod!['name'] ?? 'drill'}"',
                      style: const TextStyle(
                          color: Colors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 2),
          Expanded(
            child: switch (_userType) {
              'team'  => _buildTeamAthleteList(),
              'coach' => _buildCoachAthleteList(),
              _       => _buildAthletePersonalCard(),
            },
          ),
        ],
      ),
    );
  }

  // ── Team: multi-select, grouped by team ───────────────────────────────────
  //
  // Behaviour:
  //   • On page load all athletes with data are loaded AND set active (done in
  //     _loadTeamForDate / _autoLoadRecentSession).
  //   • Tapping a loaded athlete toggles their active state immediately.
  //   • Tapping an unloaded athlete loads their data THEN makes them active.
  //   • Active state controls: graph visibility, edit scope, save output.
  // --------------------------------------------------------------------------
  Widget _buildTeamAthleteList() {
    if (_selectedRawGpsDate == null) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select a session date to see available athletes.',
                  textAlign: TextAlign.center)));
    }
    final date = _selectedRawGpsDate!;
    final ids  = _rawGpsDatesByAthlete.entries
        .where((e) => e.value.contains(date))
        .map((e) => e.key)
        .toList();
    if (ids.isEmpty) {
      return Center(
          child: Text('No RAW GPS files found for '
              '${date.toLocal().toIso8601String().split('T').first}'));
    }

    // Group by team name
    final groups = <String, List<String>>{};
    for (final aid in ids) {
      groups.putIfAbsent(_resolveTeamName(aid), () => []).add(aid);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: groups.entries.expand((entry) {
        final teamName = entry.key;
        final aids     = entry.value;

        // Count active athletes in this team group
        final activeCount = aids.where((a) => _activeAthleteIds.contains(a)).length;

        return [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: SmallCenteredPanel(
              width: double.infinity,
              color: AppColors.gray3,
              borderRadius: BorderRadius.circular(6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Team header row with "Select all / Deselect all" toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          teamName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      // "All" / "None" quick toggle for the whole team group
                      TextButton(
                        onPressed: () {
                          final allActive = activeCount == aids.length;
                          setState(() {
                            if (allActive) {
                              // Deselect all in group
                              for (final a in aids) _activeAthleteIds.remove(a);
                            } else {
                              // Select all loaded athletes in group;
                              // unloaded ones are loaded first then activated
                              for (final a in aids) {
                                if (_athleteAllRows.containsKey(a)) {
                                  _activeAthleteIds.add(a);
                                }
                              }
                              // Kick off load for any unloaded athletes
                              for (final a in aids) {
                                if (!_athleteAllRows.containsKey(a)) {
                                  _loadSessionForDateAndAthlete(date, a);
                                }
                              }
                            }
                          });
                        },
                        style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(48, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        child: Text(
                          activeCount == aids.length ? 'None' : 'All',
                          style: TextStyle(
                              color: AppColors.border, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Athlete rows
                  for (final aid in aids) ...[
                    Builder(builder: (context) {
                      final name     = _resolveAthleteName(aid);
                      final isActive = _activeAthleteIds.contains(aid);
                      final isLoaded = _athleteAllRows.containsKey(aid);
                      final isLoading = _loadingAthleteData && !isLoaded;
                      final initials  = name
                          .split(' ')
                          .where((s) => s.isNotEmpty)
                          .map((s) => s[0])
                          .take(2)
                          .join();

                      return InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () async {
                          if (isLoading) return;

                          // ── Edit mode + drill selected: toggle athlete in drill ──
                          if (_isEditMode && _selectedPeriod != null) {
                            if (!isLoaded) {
                              await _loadSessionForDateAndAthlete(date, aid);
                            }
                            _toggleAthleteInDrill(aid, _selectedPeriod!);
                            return;
                          }

                          // ── Normal: toggle active state ──
                          if (!isLoaded) {
                            await _loadSessionForDateAndAthlete(date, aid);
                          } else {
                            _toggleAthleteActive(aid);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              // Avatar — green ring when in drill, white ring when active
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: () {
                                    if (_isEditMode && _selectedPeriod != null) {
                                      final inDrill = ((_selectedPeriod!['athleteIds']
                                                  as List?)
                                              ?.contains(aid)) ??
                                          false;
                                      return Border.all(
                                          color: inDrill
                                              ? Colors.green
                                              : Colors.grey,
                                          width: 2.5);
                                    }
                                    return isActive
                                        ? Border.all(color: Colors.white, width: 2.5)
                                        : null;
                                  }(),
                                ),
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: () {
                                    if (_isEditMode && _selectedPeriod != null) {
                                      final inDrill = ((_selectedPeriod!['athleteIds']
                                                  as List?)
                                              ?.contains(aid)) ??
                                          false;
                                      return inDrill
                                          ? Colors.green.shade400
                                          : Colors.grey.shade600;
                                    }
                                    return isActive
                                        ? Colors.blue.shade300
                                        : Colors.grey.shade600;
                                  }(),
                                  child: isLoading
                                      ? SizedBox(
                                          width: 14, height: 14,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.black2))
                                      : Text(initials,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 10),

                              // Name
                              Expanded(
                                child: Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isActive
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isActive
                                        ? Colors.black
                                        : Colors.black38,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),

                              // State indicator
                              if (_isEditMode && _selectedPeriod != null)
                                Builder(builder: (ctx) {
                                  final inDrill =
                                      ((_selectedPeriod!['athleteIds'] as List?)
                                              ?.contains(aid)) ??
                                          false;
                                  return Icon(
                                    inDrill
                                        ? Icons.check_circle
                                        : Icons.add_circle_outline,
                                    color: inDrill ? Colors.green : Colors.grey,
                                    size: 18,
                                  );
                                })
                              else if (isLoading)
                                const SizedBox(
                                    width: 14, height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.grey))
                              else if (isActive)
                                const Icon(Icons.check_circle,
                                    color: Colors.blue, size: 18)
                              else if (isLoaded)
                                const Icon(Icons.radio_button_unchecked,
                                    color: Colors.white38, size: 18)
                              else
                                const Icon(Icons.add_circle_outline,
                                    color: Colors.white38, size: 18),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        ];
      }).toList(),
    );
  }

  // ── Coach: single-select ──────────────────────────────────────────────────
  Widget _buildCoachAthleteList() {
    if (_selectedRawGpsDate == null) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select a session date to see available athletes.',
                  textAlign: TextAlign.center)));
    }
    final date = _selectedRawGpsDate!;
    final ids  = _rawGpsDatesByAthlete.entries
        .where((e) => e.value.contains(date))
        .map((e) => e.key)
        .toList();
    if (ids.isEmpty) {
      return Center(
          child: Text('No RAW GPS files found for '
              '${date.toLocal().toIso8601String().split('T').first}'));
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      children: ids.map((aid) {
        final name       = _resolveAthleteName(aid);
        final isSelected = _selectedAthleteId == aid;
        final isLoaded   = _athleteAllRows.containsKey(aid);
        final isLoading  = _loadingAthleteData && !isLoaded;
        return InkWell(
          onTap: () async {
            if (isLoading) return;
            if (!isLoaded) {
              try {
                await _loadSessionForDateAndAthlete(date, aid);
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Failed to load session for selected athlete.')));
                }
                return;
              }
            }
            setState(() => _selectedAthleteId = aid);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primary.withOpacity(0.2)
                    : AppColors.gray3,
                borderRadius: BorderRadius.circular(8),
                border: isSelected
                    ? Border.all(color: AppColors.primary, width: 2)
                    : null,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: isSelected ? AppColors.primary : Colors.grey,
                    child: Text(
                      name.split(' ').where((s) => s.isNotEmpty)
                          .map((s) => s[0]).take(2).join(),
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(name,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal)),
                  ),
                  if (isLoading)
                    const SizedBox(
                        width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                  else if (isSelected)
                    Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Athlete: personal card ─────────────────────────────────────────────────
  Widget _buildAthletePersonalCard() {
    if (_selectedRawGpsDate == null) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select a session date above.',
                  textAlign: TextAlign.center)));
    }
    final date = _selectedRawGpsDate!;
    final ids  = _rawGpsDatesByAthlete.entries
        .where((e) => e.value.contains(date))
        .map((e) => e.key)
        .toList();
    if (ids.isEmpty) {
      return Center(
          child: Text('No data found for '
              '${date.toLocal().toIso8601String().split('T').first}'));
    }
    final aid      = ids.first;
    final name     = _resolveAthleteName(aid);
    final isLoaded = _athleteAllRows.containsKey(aid);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _selectedAthleteId == aid
              ? AppColors.primary.withOpacity(0.2)
              : AppColors.gray3,
          borderRadius: BorderRadius.circular(8),
          border: _selectedAthleteId == aid
              ? Border.all(color: AppColors.primary, width: 2)
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.primary,
              child: Text(
                name.split(' ').where((s) => s.isNotEmpty)
                    .map((s) => s[0]).take(2).join(),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
            ),
            const SizedBox(height: 12),
            Text(name,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            if (_loadingAthleteData && !isLoaded)
              const CircularProgressIndicator()
            else if (!isLoaded)
              ElevatedButton(
                onPressed: () async {
                  await _loadSessionForDateAndAthlete(date, aid);
                  setState(() => _selectedAthleteId = aid);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white),
                child: const Text('Load Data'),
              )
            else
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, color: Colors.green, size: 20),
                  SizedBox(width: 8),
                  Text('Data Loaded', style: TextStyle(color: Colors.green)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // MOBILE VIEW
  // ===========================================================================
  Widget _buildMobileView(BuildContext context) {
    final isLoading = _loadingRawDates || _loadingAthleteData;
    if (isLoading && _athleteAllRows.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 24),
            Text('Fetching athlete data…',
                style: TextStyle(fontSize: 18, color: Colors.black,
                    fontWeight: FontWeight.w500),
                textAlign: TextAlign.center),
          ],
        ),
      );
    }

    final orientation = MediaQuery.of(context).orientation;
    if (_isEditMode && orientation == Orientation.landscape) {
      return _buildMobileLandscapeEditView(context);
    }

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      appBar: AppBar(
        backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
        title: const Text('Manual Trim Session',
            style: TextStyle(color: Colors.black)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isEditMode ? Icons.edit_off_outlined : Icons.edit_square,
              color: _isEditMode ? AppColors.primary : Colors.black,
            ),
            onPressed: _toggleEditMode,
          ),
        ],
      ),
      body: Column(
        children: [Expanded(child: _buildMobileMainContent())],
      ),
      floatingActionButton: _currentDrills.isNotEmpty && !_isSaving
          ? FloatingActionButton.extended(
              onPressed: _saveSession,
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.save, color: Colors.white),
              label: const Text('Save', style: TextStyle(color: Colors.white)),
            )
          : _isSaving
              ? FloatingActionButton(
                  onPressed: null,
                  backgroundColor: AppColors.gray3,
                  child: const SizedBox(
                    width: 24, height: 24,
                    child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white)),
                  ),
                )
              : null,
    );
  }

  Widget _buildMobileMainContent() {
    final aid = _selectedAthleteId;
    if (aid == null || !_athleteAllRows.containsKey(aid)) {
      return const Center(
        child: Text('No athlete selected or no data loaded.',
            style: TextStyle(color: Colors.grey, fontSize: 16)),
      );
    }
    final rows        = _athleteAllRows[aid]!;
    final athleteName = widget.athleteName ?? _resolveAthleteName(aid);

    return Column(
      children: [
        Expanded(
          flex: 3,
          child: SmallCenteredPanel(
            margin: const EdgeInsets.all(8),
            color: AppColors.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          athleteName.split(' ').where((s) => s.isNotEmpty)
                              .map((s) => s[0]).take(2).join(),
                          style: const TextStyle(
                              fontSize: 10, color: Colors.black)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(athleteName,
                            style: const TextStyle(
                                color: Colors.black,
                                fontSize: 14,
                                fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis),
                      ),
                      if (_isEditMode)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.primary),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.edit, size: 12, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text('Edit Mode',
                                style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Colors.grey),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _isEditMode
                        ? VelocityGraphWidget(
                            athleteId: aid, athleteName: athleteName,
                            data: rows, periods: _currentDrills, segments: null,
                            isEditMode: true,
                            globalMinSeconds: _globalMinSeconds,
                            globalMaxSeconds: _globalMaxSeconds,
                            selectedPeriod: _selectedPeriod,
                            teamCutPeriodId: null,
                            onPeriodCreated: (s, e) =>
                                _onPeriodCreated(aid, s, e),
                            onPeriodUpdated: _onPeriodUpdated,
                            onPeriodTapped : (p) =>
                                setState(() => _selectedPeriod = p),
                          )
                        : _buildViewModeChart(
                            athleteId: aid, data: rows, periods: _currentDrills),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_currentDrills.isNotEmpty)
          Expanded(
            flex: 3,
            child: SmallCenteredPanel(
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.list_alt, size: 18, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Drills (${_currentDrills.where((p) {
                            final ids = p['athleteIds'] as List?;
                            return ids != null && ids.contains(aid);
                          }).length})',
                          style: const TextStyle(
                              color: Colors.black,
                              fontSize: 14,
                              fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        if (_isEditMode)
                          const Text('Drag on graph to create',
                              style: TextStyle(
                                  color: Colors.white, fontSize: 11)),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Colors.grey),
                  Expanded(child: _buildMobileDrillList(aid)),
                ],
              ),
            ),
          )
        else
          Container(
            margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: AppColors.gray1,
                borderRadius: BorderRadius.circular(8)),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.grey, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _isEditMode
                        ? 'Drag on the graph to create a drill'
                        : 'No drills created yet. Enable edit mode to create drills.',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ),
                if (!_isEditMode)
                  TextButton(
                    onPressed: _toggleEditMode,
                    child: Text('Edit',
                        style: TextStyle(color: AppColors.primary)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMobileLandscapeEditView(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: SmallCenteredPanel(
        width : MediaQuery.of(context).size.width,
        height: MediaQuery.of(context).size.height,
        margin: const EdgeInsets.all(2),
        child: Column(
          children: [
            Container(
              height: 48, color: AppColors.card,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back,
                        color: Colors.black, size: 20),
                    onPressed: _toggleEditMode,
                  ),
                  const SizedBox(width: 8),
                  const Text('Drill Editor',
                      style: TextStyle(
                          color: Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.muted.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.edit, size: 12, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text('Edit Mode',
                          style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _onEditModeCancel,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Cancel'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                  if (_currentDrills.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.black)))
                          : const Icon(Icons.save,
                              color: Colors.green, size: 20),
                      onPressed: _isSaving ? null : _onEditModeSave,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SmallCenteredPanel(
                width : MediaQuery.of(context).size.width,
                margin: const EdgeInsets.all(4),
                color : AppColors.muted,
                borderRadius: BorderRadius.circular(12),
                child: _selectedAthleteId == null ||
                        !_athleteAllRows.containsKey(_selectedAthleteId)
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.touch_app,
                                size: 48,
                                color: Colors.grey.withOpacity(0.5)),
                            const SizedBox(height: 12),
                            const Text('Select an athlete to edit drills',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 14)),
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 12,
                                  backgroundColor: AppColors.primary,
                                  child: Text(
                                    (widget.athleteName ?? '')
                                        .split(' ')
                                        .where((s) => s.isNotEmpty)
                                        .map((s) => s[0])
                                        .take(2)
                                        .join(),
                                    style: const TextStyle(
                                        fontSize: 8, color: Colors.white)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(widget.athleteName ?? '',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600),
                                      overflow: TextOverflow.ellipsis),
                                ),
                                Text('Drag to select drill region',
                                    style: TextStyle(
                                        color: Colors.grey.withOpacity(0.8),
                                        fontSize: 11)),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(4, 0, 4, 4),
                              child: VelocityGraphWidget(
                                athleteId: _selectedAthleteId!,
                                data: _athleteAllRows[_selectedAthleteId!] ?? [],
                                periods: _currentDrills, segments: null,
                                isEditMode: true,
                                globalMinSeconds: _globalMinSeconds,
                                globalMaxSeconds: _globalMaxSeconds,
                                selectedPeriod: _selectedPeriod,
                                teamCutPeriodId: null,
                                onPeriodCreated: (s, e) =>
                                    _onPeriodCreated(_selectedAthleteId!, s, e),
                                onPeriodUpdated: _onPeriodUpdated,
                                onPeriodTapped : (p) =>
                                    setState(() => _selectedPeriod = p),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            SmallCenteredPanel(
              width : MediaQuery.of(context).size.width,
              height: 60,
              color : AppColors.muted,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              margin: const EdgeInsets.all(4),
              borderRadius: BorderRadius.circular(12),
              child: _currentDrills.isEmpty
                  ? Center(
                      child: Text('Drag on graph to create drills',
                          style: TextStyle(color: Colors.grey, fontSize: 12)))
                  : Row(
                      children: [
                        Icon(Icons.list_alt,
                            size: 16, color: AppColors.primary),
                        const SizedBox(width: 8),
                        const Text('Drills:',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _currentDrills.length,
                            itemBuilder: (ctx, i) {
                              final p     = _currentDrills[i];
                              final pName = (p['name'] ?? 'Drill ${i + 1}').toString();
                              final isSel = _selectedPeriod?['id'] == p['id'];
                              final color = getSegmentColor(i);
                              String dur  = '';
                              if (_selectedAthleteId != null) {
                                final a = (p['athletes']
                                        as Map<String, dynamic>?)?[
                                    _selectedAthleteId] as Map<String, dynamic>?;
                                if (a != null) {
                                  final s =
                                      (a['startSeconds'] as num?)?.toDouble() ??
                                          0;
                                  final e =
                                      (a['endSeconds'] as num?)?.toDouble() ?? 0;
                                  dur = _formatSeconds(e - s);
                                }
                              }
                              return GestureDetector(
                                onTap: () => setState(() => _selectedPeriod = p),
                                onLongPress: () => _showPeriodEditDialog(p),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isSel
                                        ? color.withOpacity(0.3)
                                        : AppColors.muted,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: isSel
                                            ? color
                                            : Colors.transparent,
                                        width: 2),
                                  ),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 8, height: 8,
                                          decoration: BoxDecoration(
                                              color: color,
                                              shape: BoxShape.circle),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(pName,
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: isSel
                                                    ? FontWeight.bold
                                                    : FontWeight.normal)),
                                        if (dur.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Text(dur,
                                              style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 10)),
                                        ],
                                      ]),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileDrillList(String athleteId) {
    final list = _currentDrills.where((p) {
      final ids = p['athleteIds'] as List?;
      return ids != null && ids.contains(athleteId);
    }).toList();

    if (list.isEmpty) {
      return const Center(
          child: Text('No drills for this athlete',
              style: TextStyle(color: Colors.grey)));
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      itemCount: list.length,
      itemBuilder: (ctx, i) {
        final p      = list[i];
        final pName  = (p['name'] ?? 'Drill ${i + 1}').toString();
        final isSel  = _selectedPeriod?['id'] == p['id'];
        final a      = (p['athletes'] as Map<String, dynamic>?)?[athleteId]
            as Map<String, dynamic>?;
        final s      = (a?['startSeconds'] as num?)?.toDouble() ?? 0;
        final e      = (a?['endSeconds']   as num?)?.toDouble() ?? 0;
        final color  = getSegmentColor(i);

        return Dismissible(
          key: Key(p['id']?.toString() ?? 'period_$i'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            color: Colors.red,
            child: const Icon(Icons.delete, color: Colors.black),
          ),
          confirmDismiss: (_) => showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppColors.gray1,
              title: const Text('Delete Drill',
                  style: TextStyle(color: Colors.white)),
              content: Text('Are you sure you want to delete "$pName"?',
                  style: const TextStyle(color: Colors.white70)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ),
          onDismissed: (_) => _onPeriodDeleted(p),
          child: Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            color: isSel ? color.withOpacity(0.2) : AppColors.gray3,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                  color: isSel ? color : Colors.transparent, width: 2),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                if (_isEditMode) {
                  setState(() => _selectedPeriod = p);
                } else {
                  _showPeriodEditDialog(p);
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 4, height: 40,
                      decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(pName,
                              style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 14,
                                  fontWeight: isSel
                                      ? FontWeight.bold
                                      : FontWeight.w500)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.access_time,
                                  size: 12, color: Colors.black),
                              const SizedBox(width: 4),
                              Text(
                                '${_formatSeconds(s)} – ${_formatSeconds(e)}',
                                style: const TextStyle(
                                    color: Colors.black, fontSize: 12)),
                              const SizedBox(width: 12),
                              const Icon(Icons.timer_outlined,
                                  size: 12, color: Colors.black),
                              const SizedBox(width: 4),
                              Text(_formatSeconds(e - s),
                                  style: const TextStyle(
                                      color: Colors.black, fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit,
                          size: 18, color: Colors.black),
                      onPressed: () => _showPeriodEditDialog(p),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}