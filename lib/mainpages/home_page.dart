import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:amplify_flutter/amplify_flutter.dart' hide UserProfile;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kivomotion/admin/admin_home_page.dart';
import 'package:kivomotion/auth/login_page.dart';
import 'package:kivomotion/feedback/feedback_home_page.dart';
import 'package:kivomotion/providers/providers.dart';
import 'package:kivomotion/widgets/radialchart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:kivomotion/mainpages/settings_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kivomotion/widgets/kivo_logo.dart';
import '../widgets/custom_nav_bar.dart';
import '../utils/summary_stats.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Constants
// ─────────────────────────────────────────────────────────────────────────────

// const int _kGridCols     = 3;
// const double _kRowHeight = 220.0;
// const double _kGridGap   = 16.0;
// const double _kGridPad   = 24.0;

const List<Map<String, dynamic>> kWidgetCatalogue = [
  {'id': 'quickStats',        'title': 'Quick Stats',        'icon': Icons.bar_chart,             'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1.75},
  {'id': 'trainingIntensity', 'title': 'Training Intensity', 'icon': Icons.local_fire_department, 'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
  {'id': 'personalBest',      'title': 'Personal Best',      'icon': Icons.emoji_events,          'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
  {'id': 'recoveryStatus',    'title': 'Recovery Status',    'icon': Icons.favorite,              'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
  {'id': 'customWidget1',     'title': 'Custom Widget 1',    'icon': Icons.widgets_outlined,      'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
  {'id': 'customWidget2',     'title': 'Custom Widget 2',    'icon': Icons.widgets_outlined,      'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
  {'id': 'customWidget3',     'title': 'Custom Widget 3',    'icon': Icons.widgets_outlined,      'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
];

Map<String, dynamic> _catalogueFor(String id) => kWidgetCatalogue.firstWhere(
      (c) => c['id'] == id,
      orElse: () => {'id': id, 'title': id, 'icon': Icons.dashboard_customize, 'minWidth': 1, 'maxWidth': 3, 'rowSpan': 1},
    );

// ─────────────────────────────────────────────────────────────────────────────
// HomePage
// ─────────────────────────────────────────────────────────────────────────────

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  // ── User data — now sourced from userProfileProvider ─────────────────────
  // Keep these local fields only for data not yet in providers
  // (widget config, carousel, training metrics, sync time).
  bool isAdmin = false;

  // ── Shared widget list  {id, name, enabled} ──────────────────────────────
  List<Map<String, dynamic>> _homeWidgets = [];

  // ── Web edit mode ─────────────────────────────────────────────────────────
  // _webEditMode  : whether edit overlay is shown on web
  // _draggedWebId : the widget id being dragged in the web edit mode
  bool _webEditMode      = false;
  String? _draggedWebId;

  // ── Web grid with grid-based positioning ──────────────────────────────────
  List<Map<String, dynamic>> _webWidgets = [];
  
  // Grid constants
  static const int _kGridCols = 3;
  static const double _kCellHeight = 190.0;  // Base cell height

  // Get widget-specific height based on rowSpan in catalogue
  double _getWidgetHeight(String widgetId) {
    final config = _catalogueFor(widgetId);
    final rowSpan = config['rowSpan'] as num? ?? 1.0;
    return _kCellHeight * rowSpan;
  }

  // ── Time-of-day greeting ─────────────────────────────────────────────────
  Timer? _timeOfDayTimer;
  String _currentTimeOfDay = '';
  String get timeOfDay => _currentTimeOfDay;

  // ── S3 GPS summary cache (kept for fetchLatestRawGpsCsvAndSummaryFromS3) ──
  Map<String, dynamic>? _latestSummaryCache;
  List<Map<String, dynamic>>? _latestRowsCache;
  DateTime? _latestFetchedDate;

  // ── Training metrics ──────────────────────────────────────────────────────
  double? trainingLoad  = 60;
  double? heartRateLoad = 65;
  double? physicalLoad  = 70;
  double? monotony      = 50;
  double? strain        = 55;

  // ── Last sync tracking ──────────────────────────────────────────────────
  String _lastSyncText = '';

  // ─────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _updateTimeOfDay();
    _timeOfDayTimer =
        Timer.periodic(const Duration(minutes: 1), (_) => _updateTimeOfDay());
    // GPS and user data now driven by providers; only widget config needs
    // explicit loading here.
    _loadWidgetConfigFromS3().then((_) => _initHomeWidgets());
    _loadLastSync();
    _loadAdminFlag();
  }

  Future<void> _loadAdminFlag() async {
    final prefs = await SharedPreferences.getInstance();
    final admin = prefs.getBool('isAdmin') ?? false;
    if (mounted) setState(() => isAdmin = admin);
    print('Loaded admin flag: $admin');
  }

  @override
  void dispose() {
    _timeOfDayTimer?.cancel();
    super.dispose();
  }

  Future<void> _logout(BuildContext context) async {
    await ref.read(authProvider.notifier).logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginPage()),
      (Route<dynamic> route) => false,
    );
  }

  Future<void> _loadLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMillis = prefs.getInt('lastSyncMillis');
    if (lastMillis != null) {
      final last = DateTime.fromMillisecondsSinceEpoch(lastMillis);
      if (mounted) setState(() => _lastSyncText = _formatLastSync(last));
    } else {
      if (mounted) setState(() => _lastSyncText = '');
    }
  }

  String _formatLastSync(DateTime last) {
    final now = DateTime.now();
    final diff = now.difference(last);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Time of day
  // ─────────────────────────────────────────────────────────────────────────

  void _updateTimeOfDay() {
    final hour = DateTime.now().hour;
    final t = hour < 12 ? 'Morning' : (hour < 17 ? 'Afternoon' : 'Evening');
    if (_currentTimeOfDay != t) setState(() => _currentTimeOfDay = t);
  }

  String _monthName(int month) {
    const months = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return months[month];
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Pull-to-refresh
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _refreshData() async {
    // refresh() busts the API cache, re-generates a fresh presigned S3 URL
    // for the profile image, and re-fetches all profile data in one pass.
    await ref.read(userProfileProvider.notifier).refresh();
    await ref.read(gpsDataProvider.notifier).refresh();
    await ref.read(athleteRosterProvider.notifier).refresh();

    // Save last sync time.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastSyncMillis', DateTime.now().millisecondsSinceEpoch);
    await _loadLastSync();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // S3 GPS CSV — kept for coach/team carousel fetching per-athlete data.
  // GPS summary for the home cards is now served by gpsDataProvider.
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchLatestRawGpsCsvAndSummaryFromS3({
    String? athleteId,
  }) async {
    final prefs       = await SharedPreferences.getInstance();
    final fetchUserId = athleteId ?? prefs.getString('userId');
    if (fetchUserId == null) return {'rows': [], 'summary': {}, 'date': null};

    final listOperation = await Amplify.Storage.list(
      path: StoragePath.fromString('public/$fetchUserId/'),
    );
    final listResult = await listOperation.result;
    final files = listResult.items
        .where((item) => item.path.contains('RAW_GPSData.csv'))
        .toList();
    if (files.isEmpty) return {'rows': [], 'summary': {}, 'date': null};

    files.sort((a, b) =>
        b.lastModified?.compareTo(a.lastModified ?? DateTime(1970)) ?? 0);
    final latestFile     = files.first;
    final RegExp dateExp = RegExp(r'(\d{4}-\d{2}-\d{2})');
    final String? foundDateStr =
        dateExp.firstMatch(latestFile.path)?.group(1);
    final DateTime? foundDate =
        foundDateStr != null ? DateTime.tryParse(foundDateStr) : null;
    final DateTime fileDate =
        foundDate ?? latestFile.lastModified ?? DateTime.now();

    if (_latestFetchedDate != null &&
        fileDate == _latestFetchedDate &&
        _latestRowsCache != null &&
        _latestSummaryCache != null) {
      return {
        'rows':    _latestRowsCache,
        'summary': _latestSummaryCache,
        'date':    _latestFetchedDate,
      };
    }

    final downloadOperation = await Amplify.Storage.downloadData(
      path: StoragePath.fromString(latestFile.path),
    );
    final downloadResult = await downloadOperation.result;
    final fileBytes      = downloadResult.bytes;
    final fileString     = String.fromCharCodes(fileBytes);
    final lines =
        fileString.split('\n').where((l) => l.trim().isNotEmpty).toList();

    if (lines.isEmpty) {
      _latestFetchedDate  = fileDate;
      _latestRowsCache    = [];
      _latestSummaryCache = {};
      if (!mounted) return {'rows': [], 'summary': {}, 'date': fileDate};
      setState(() => _latestFetchedDate = fileDate);
      return {'rows': [], 'summary': {}, 'date': fileDate};
    }

    int headerLine      = -1;
    List<String> header = [];
    for (int i = 0; i < lines.length; i++) {
      final cols =
          lines[i].split(',').map((e) => e.trim().toLowerCase()).toList();
      if (cols.contains('timestamp') &&
          cols.contains('seconds') &&
          cols.contains('velocity') &&
          cols.contains('acceleration') &&
          cols.contains('odometer')) {
        headerLine = i;
        header     = cols;
        break;
      }
    }

    if (headerLine == -1) {
      _latestFetchedDate  = fileDate;
      _latestRowsCache    = [];
      _latestSummaryCache = {};
      if (!mounted) return {'rows': [], 'summary': {}, 'date': fileDate};
      setState(() => _latestFetchedDate = fileDate);
      return {'rows': [], 'summary': {}, 'date': fileDate};
    }

    final timeIdx = header.indexOf('timestamp');
    final secIdx  = header.indexOf('seconds');
    final velIdx  = header.indexOf('velocity');
    final accIdx  = header.indexOf('acceleration');
    final odoIdx  = header.indexOf('odometer');

    if (timeIdx == -1 || secIdx == -1 || velIdx == -1 ||
        accIdx  == -1 || odoIdx == -1) {
      _latestFetchedDate  = fileDate;
      _latestRowsCache    = [];
      _latestSummaryCache = {};
      if (!mounted) return {'rows': [], 'summary': {}, 'date': fileDate};
      setState(() => _latestFetchedDate = fileDate);
      return {'rows': [], 'summary': {}, 'date': fileDate};
    }

    final List<Map<String, dynamic>> allRows = [];
    for (var i = headerLine + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final parts = lines[i].split(',');
      if (parts.length >
          [timeIdx, secIdx, velIdx, accIdx, odoIdx]
              .reduce((a, b) => a > b ? a : b)) {
        final timestamp    = parts[timeIdx].trim();
        final seconds      = double.tryParse(parts[secIdx].trim());
        final velocity     = double.tryParse(parts[velIdx].trim());
        final acceleration = double.tryParse(parts[accIdx].trim());
        final odometer     = double.tryParse(parts[odoIdx].trim());
        if (seconds != null && velocity != null && acceleration != null) {
          allRows.add({
            'timestamp':    timestamp,
            'seconds':      seconds,
            'velocity':     velocity,
            'acceleration': acceleration,
            'odometer':     odometer,
          });
        }
      }
    }

    final Map<String, dynamic> summary =
        allRows.isNotEmpty ? SummaryStats.getSummaryStats(allRows) : {};
    _latestFetchedDate  = fileDate;
    _latestRowsCache    = allRows;
    _latestSummaryCache = summary;
    if (!mounted)
      return {'rows': allRows, 'summary': summary, 'date': fileDate};
    setState(() => _latestFetchedDate = fileDate);
    return {'rows': allRows, 'summary': summary, 'date': fileDate};
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Widget persistence
  // ─────────────────────────────────────────────────────────────────────────

  void _initHomeWidgets() async {
    // If _loadWidgetConfigFromS3 already populated both lists, just assign
    // builders and return — don't overwrite with stale local prefs.
    if (_homeWidgets.isNotEmpty) {
      _assignBuilders(_homeWidgets);
      if (mounted) setState(() {});
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    // 1. Try the unified S3-mirrored key first (written by _saveWidgetConfigToS3AndLocal)
    final unifiedJson = prefs.getString('widgetConfig');
    if (unifiedJson != null) {
      final config = jsonDecode(unifiedJson) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        if (config['homeWidgets'] != null) {
          _homeWidgets = List<Map<String, dynamic>>.from(config['homeWidgets']);
          _assignBuilders(_homeWidgets);
        }
        if (config['webWidgets'] != null) {
          _webWidgets = List<Map<String, dynamic>>.from(config['webWidgets']);
        }
      });
      return;
    }

    // 2. Fall back to the legacy separate keys
    final widgetsJson = prefs.getString('homeWidgets');
    if (widgetsJson != null) {
      final loaded = jsonDecode(widgetsJson);
      if (!mounted) return;
      setState(() {
        _homeWidgets = List<Map<String, dynamic>>.from(loaded);
        _assignBuilders(_homeWidgets);
      });
    } else {
      // 3. First-ever launch — write defaults and push to S3
      if (!mounted) return;
      setState(() {
        _homeWidgets = [
          {'id': 'quickStats',        'name': 'Quick Stats',        'enabled': true},
          {'id': 'trainingIntensity', 'name': 'Training Intensity', 'enabled': true},
          {'id': 'personalBest',      'name': 'Personal Best',      'enabled': true},
          {'id': 'recoveryStatus',    'name': 'Recovery Status',    'enabled': true},
          {'id': 'customWidget1',     'name': 'Custom Widget 1',    'enabled': true},
          {'id': 'customWidget2',     'name': 'Custom Widget 2',    'enabled': true},
          {'id': 'customWidget3',     'name': 'Custom Widget 3',    'enabled': true},
        ];
        _assignBuilders(_homeWidgets);
      });
    }

    final webJson = prefs.getString('webWidgets');
    if (webJson != null) {
      if (!mounted) return;
      setState(() =>
          _webWidgets = List<Map<String, dynamic>>.from(jsonDecode(webJson)));
    } else {
      if (!mounted) return;
      setState(() {
        _webWidgets = [
          {'id': 'quickStats',        'width': 3, 'row': 0, 'col': 1, 'enabled': true},
          {'id': 'trainingIntensity', 'width': 1, 'row': 1, 'col': 0, 'enabled': true},
          {'id': 'personalBest',      'width': 1, 'row': 1, 'col': 1, 'enabled': true},
          {'id': 'recoveryStatus',    'width': 1, 'row': 1, 'col': 2, 'enabled': true},
        ];
      });
    }

    // Persist whatever we ended up with as the unified key + S3
    await _saveWidgetConfigToS3AndLocal();
  }

  void _assignBuilders(List<Map<String, dynamic>> list) {
    for (final w in list) {
      switch (w['id']) {
        case 'quickStats':        w['builder'] = _buildQuickStatsWidget;        break;
        case 'trainingIntensity': w['builder'] = _buildTrainingIntensityWidget; break;
        case 'personalBest':      w['builder'] = _buildPersonalBestWidget;      break;
        case 'recoveryStatus':    w['builder'] = _buildRecoveryStatusWidget;    break;
        case 'customWidget1':     w['builder'] = _buildCustomWidget1;           break;
        case 'customWidget2':     w['builder'] = _buildCustomWidget2;           break;
        case 'customWidget3':     w['builder'] = _buildCustomWidget3;           break;
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Widget config S3 sync
  // ─────────────────────────────────────────────────────────────────────────

  String _widgetConfigS3Path(String userId) =>
      'public/$userId/widget_config.json';

  Future<void> _saveWidgetConfigToS3AndLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) return;
    final config = {
      'homeWidgets': _homeWidgets
          .map((w) => {'id': w['id'], 'name': w['name'], 'enabled': w['enabled']})
          .toList(),
      'webWidgets': _webWidgets
          .map((w) => {
                'id':      w['id'],
                'width':   w['width'],
                'row':     w['row'],
                'col':     w['col'],
                'enabled': w['enabled'] ?? true,
              })
          .toList(),
    };
    final jsonString = jsonEncode(config);
    try {
      await Amplify.Storage.uploadData(
        path: StoragePath.fromString(_widgetConfigS3Path(userId)),
        data: StorageDataPayload.bytes(
          Uint8List.fromList(utf8.encode(jsonString)),
          contentType: 'application/json',
        ),
      ).result;
    } catch (e) {
      debugPrint('Failed to upload widget config to S3: $e');
    }
    await prefs.setString('widgetConfig', jsonString);
  }

  Future<void> _loadWidgetConfigFromS3() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) return;
    try {
      final result = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(_widgetConfigS3Path(userId)),
      ).result;
      final bytes = result.bytes;
      final jsonString = utf8.decode(bytes);
      await prefs.setString('widgetConfig', jsonString);
      final config = jsonDecode(jsonString) as Map<String, dynamic>;
      if (config['homeWidgets'] != null) {
        _homeWidgets =
            List<Map<String, dynamic>>.from(config['homeWidgets']);
        _assignBuilders(_homeWidgets);
      }
      if (config['webWidgets'] != null) {
        _webWidgets =
            List<Map<String, dynamic>>.from(config['webWidgets']);
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('No widget config found in S3 or failed to load: $e');
    }
  }

  void _saveHomeWidgets() async {
    final prefs  = await SharedPreferences.getInstance();
    final toSave = _homeWidgets
        .map((w) => {'id': w['id'], 'name': w['name'], 'enabled': w['enabled']})
        .toList();
    await prefs.setString('homeWidgets', jsonEncode(toSave));
    await _saveWidgetConfigToS3AndLocal();
  }

  void _saveWebWidgets() async {
    final prefs  = await SharedPreferences.getInstance();
    final toSave = _webWidgets
        .map((w) => {
              'id':      w['id'],
              'width':   w['width'],
              'row':     w['row'],
              'col':     w['col'],
              'enabled': w['enabled'] ?? true,
            })
        .toList();
    await prefs.setString('webWidgets', jsonEncode(toSave));
    await _saveWidgetConfigToS3AndLocal();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Mobile edit bottom sheet
  // ─────────────────────────────────────────────────────────────────────────

  void _showEditHomeWidgetsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        List<Map<String, dynamic>> tempWidgets =
            List<Map<String, dynamic>>.from(_homeWidgets);
        return StatefulBuilder(
          builder: (context, setModalState) {
            _assignBuilders(tempWidgets);
            return SizedBox(
              height: MediaQuery.of(context).size.height * 0.7,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Edit Home Widgets',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView(
                      onReorder: (oldIndex, newIndex) {
                        if (newIndex > oldIndex) newIndex--;
                        final item = tempWidgets.removeAt(oldIndex);
                        tempWidgets.insert(newIndex, item);
                        setModalState(() {});
                        setState(() {
                          _homeWidgets =
                              List<Map<String, dynamic>>.from(tempWidgets);
                        });
                        _saveHomeWidgets();
                      },
                      children: [
                        for (int i = 0; i < tempWidgets.length; i++)
                          Card(
                            key: ValueKey(tempWidgets[i]['id']),
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              leading: ReorderableDragStartListener(
                                index: i,
                                child: const Icon(Icons.drag_handle),
                              ),
                              title: Text(tempWidgets[i]['name'] ?? ''),
                              trailing: Switch(
                                value: tempWidgets[i]['enabled'] ?? true,
                                onChanged: (val) {
                                  tempWidgets[i]['enabled'] = val;
                                  setModalState(() {});
                                  setState(() {
                                    _homeWidgets =
                                        List<Map<String, dynamic>>.from(
                                            tempWidgets);
                                  });
                                  _saveHomeWidgets();
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Web grid management (reference implementation)
  // ─────────────────────────────────────────────────────────────────────────

  /// Build grid map to track occupied cells
  Map<String, int> _buildGridMap({int? excludeIdx}) {
    final map = <String, int>{};
    for (int i = 0; i < _webWidgets.length; i++) {
      if (i == excludeIdx) continue;
      final w = _webWidgets[i];
      if (w['enabled'] != true) continue; // Skip disabled widgets
      
      final width = w['width'] as int? ?? 1;
      final row = w['row'] as int? ?? 0;
      final col = w['col'] as int? ?? 0;
      final rowSpan = 1; // All widgets are single row height
      
      for (int r = row; r < row + rowSpan; r++) {
        for (int c = col; c < col + width; c++) {
          map['$r-$c'] = i;
        }
      }
    }
    return map;
  }

  /// Get the maximum row number in use
  int _getMaxRow() {
    int maxRow = 0;
    for (final w in _webWidgets) {
      if (w['enabled'] != true) continue;
      final row = w['row'] as int? ?? 0;
      maxRow = row > maxRow ? row : maxRow;
    }
    return maxRow;
  }

  /// Check if a widget can be placed at the given position
  bool _canPlaceWidget(int row, int col, int width, {int excludeIdx = -1}) {
    if (col < 0 || row < 0) return false;
    if (col + width > _kGridCols) return false;
    
    final map = _buildGridMap(excludeIdx: excludeIdx);
    for (int c = col; c < col + width; c++) {
      if (map.containsKey('$row-$c')) return false;
    }
    return true;
  }

  /// Swap two widgets' positions
  void _swapWebWidgets(int idx1, int idx2) {
    final w1 = _webWidgets[idx1];
    final w2 = _webWidgets[idx2];
    
    final row1 = w1['row'] as int;
    final col1 = w1['col'] as int;
    final row2 = w2['row'] as int;
    final col2 = w2['col'] as int;
    
    setState(() {
      w1['row'] = row2;
      w1['col'] = col2;
      w2['row'] = row1;
      w2['col'] = col1;
    });
    _saveWebWidgets();
  }

  /// Move widget to an empty position
  void _moveWidgetToEmpty(int idx, int newRow, int newCol) {
    final w = _webWidgets[idx];
    final width = w['width'] as int? ?? 1;
    
    if (_canPlaceWidget(newRow, newCol, width, excludeIdx: idx)) {
      setState(() {
        w['row'] = newRow;
        w['col'] = newCol;
      });
      _saveWebWidgets();
    }
  }

  /// Shrink widget width
  void _shrinkWebWidget(int idx) {
    final w = _webWidgets[idx];
    final config = _catalogueFor(w['id'] as String);
    final minWidth = config['minWidth'] as int? ?? 1;
    final currentWidth = w['width'] as int? ?? 1;
    
    if (currentWidth > minWidth) {
      setState(() => w['width'] = currentWidth - 1);
      _saveWebWidgets();
    }
  }

  /// Check if widget can expand
  bool _canExpandWebWidget(int idx) {
    final w = _webWidgets[idx];
    final config = _catalogueFor(w['id'] as String);
    final maxWidth = config['maxWidth'] as int? ?? 3;
    final currentWidth = w['width'] as int? ?? 1;
    final col = w['col'] as int? ?? 0;
    
    return currentWidth < maxWidth && (col + currentWidth + 1) <= _kGridCols;
  }

  /// Expand widget width with smart reflow
  void _expandWebWidget(int idx) {
    final w = _webWidgets[idx];
    final currentWidth = w['width'] as int? ?? 1;
    
    if (!_canExpandWebWidget(idx)) return;
    
    final newWidth = currentWidth + 1;
    final row = w['row'] as int;
    final col = w['col'] as int;
    
    // Find widgets that would be displaced by the expansion
    final displacedWidgets = <int>[];
    final map = _buildGridMap(excludeIdx: idx);
    
    for (int c = col + currentWidth; c < col + newWidth; c++) {
      final key = '$row-$c';
      if (map.containsKey(key) && !displacedWidgets.contains(map[key])) {
        displacedWidgets.add(map[key]!);
      }
    }
    
    setState(() {
      // Expand the widget
      w['width'] = newWidth;
      
      // Push displaced widgets to next available slot
      for (final displacedIdx in displacedWidgets) {
        _pushWidgetToNextAvailableSlot(displacedIdx, idx);
      }
    });
    _saveWebWidgets();
  }

  /// Find next available slot for a widget and move it there
  void _pushWidgetToNextAvailableSlot(int widgetIdx, int excludeIdx) {
    final w = _webWidgets[widgetIdx];
    final width = w['width'] as int? ?? 1;
    final currentRow = w['row'] as int;
    final currentCol = w['col'] as int;
    
    // Try to find a slot starting from current position, moving right then down
    int searchRow = currentRow;
    int searchCol = currentCol + 1;
    
    while (searchRow < 20) { // Safety limit
      // Wrap to next row if past grid edge
      if (searchCol + width > _kGridCols) {
        searchCol = 0;
        searchRow++;
      }
      
      // Check if this position works
      if (_canPlaceExcluding(searchRow, searchCol, width, [excludeIdx, widgetIdx])) {
        w['row'] = searchRow;
        w['col'] = searchCol;
        return;
      }
      
      searchCol++;
    }
  }

  /// Check placement excluding multiple widgets
  bool _canPlaceExcluding(int row, int col, int width, List<int> excludeIndices) {
    if (col < 0 || row < 0) return false;
    if (col + width > _kGridCols) return false;
    
    final map = <String, int>{};
    for (int i = 0; i < _webWidgets.length; i++) {
      if (excludeIndices.contains(i)) continue;
      if (_webWidgets[i]['enabled'] != true) continue;
      
      final widget = _webWidgets[i];
      final w = widget['width'] as int? ?? 1;
      final r = widget['row'] as int? ?? 0;
      final c = widget['col'] as int? ?? 0;
      
      for (int rc = c; rc < c + w; rc++) {
        map['$r-$rc'] = i;
      }
    }
    
    for (int c = col; c < col + width; c++) {
      if (map.containsKey('$row-$c')) return false;
    }
    return true;
  }

  /// Remove widget from grid
  void _removeWebWidget(int idx) {
    setState(() => _webWidgets[idx]['enabled'] = false);
    _saveWebWidgets();
  }

  /// Add widget to grid at position
  void _addWebWidget(String id, int row, int col) {
    final config = _catalogueFor(id);
    final width = config['minWidth'] as int? ?? 1;
    
    if (_canPlaceWidget(row, col, width)) {
      setState(() {
        // Check if widget already exists but is disabled
        final existingIdx = _webWidgets.indexWhere((w) => w['id'] == id);
        if (existingIdx != -1) {
          _webWidgets[existingIdx]['enabled'] = true;
          _webWidgets[existingIdx]['width'] = width;
          _webWidgets[existingIdx]['row'] = row;
          _webWidgets[existingIdx]['col'] = col;
        } else {
          _webWidgets.add({
            'id': id,
            'width': width,
            'row': row,
            'col': col,
            'enabled': true,
          });
        }
      });
      _saveWebWidgets();
    }
  }

  /// Show dialog to add a widget at position
  void _showAddWidgetDialog(int row, int col) {
    final existingIds = _webWidgets
        .where((w) => w['enabled'] == true)
        .map((w) => w['id'] as String)
        .toSet();
    
    final available = kWidgetCatalogue
        .where((c) => !existingIds.contains(c['id']))
        .where((c) {
          final minWidth = c['minWidth'] as int? ?? 1;
          return _canPlaceWidget(row, col, minWidth);
        })
        .toList();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Widget'),
        content: available.isEmpty
            ? const Text('No widgets available for this position.')
            : SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: available.map((config) {
                    return ListTile(
                      leading: Icon(
                        config['icon'] as IconData,
                        size: 24,
                        color: AppColors.primary2,
                      ),
                      title: Text(config['title'] as String),
                      subtitle: Text(
                        'Width: ${config['minWidth']}-${config['maxWidth']} columns',
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        _addWebWidget(config['id'] as String, row, col);
                      },
                    );
                  }).toList(),
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Web drag-reorder helpers
  // ─────────────────────────────────────────────────────────────────────────

  // /// Move the widget with [draggedId] so it sits before the widget currently
  // /// at list-index [targetIndex].
  // void _webReorderTo(String draggedId, int targetIndex) {
  //   final fromIndex = _homeWidgets.indexWhere((w) => w['id'] == draggedId);
  //   if (fromIndex == -1 || fromIndex == targetIndex) return;

  //   setState(() {
  //     final item = _homeWidgets.removeAt(fromIndex);
  //     // After removal the target index may shift by one
  //     final adjustedTarget =
  //         targetIndex > fromIndex ? targetIndex - 1 : targetIndex;
  //     _homeWidgets.insert(adjustedTarget, item);
  //     _draggedWebId    = null;
  //     _dropTargetIndex = null;
  //   });
  //   _saveHomeWidgets();
  // }

  // ─────────────────────────────────────────────────────────────────────────
  // Widget content builders
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildWidgetById(String id) {
    switch (id) {
      case 'quickStats':        return _buildQuickStatsWidget();
      case 'trainingIntensity': return _buildTrainingIntensityWidget();
      case 'personalBest':      return _buildPersonalBestWidget();
      case 'recoveryStatus':    return _buildRecoveryStatusWidget();
      case 'customWidget1':     return _buildCustomWidget1();
      case 'customWidget2':     return _buildCustomWidget2();
      case 'customWidget3':     return _buildCustomWidget3();
      default:                  return const SizedBox.shrink();
    }
  }

  // ── Quick Stats ────────────────────────────────────────────────────────────
  Widget _buildQuickStatsWidget() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Quick Stats',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(
              _monthName(DateTime.now().month),
              style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[700],
                  fontWeight: FontWeight.w500),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRect(
          child: SizedBox(
            height: kIsWeb ? _webEditMode? 200 : 215 : 155,
            width: kIsWeb ? MediaQuery.of(context).size.width * 0.25 : MediaQuery.of(context).size.width * 0.9,
            child: Carousel(
              children: [
                RadialChart(label: 'Speed',        value: 72, colorIndex: 1),
                RadialChart(label: 'Power',        value: 88, colorIndex: 4),
                RadialChart(label: 'Fatigue',      value: 88, colorIndex: 2),
                RadialChart(label: 'Distance',     value: 55, colorIndex: 3),
                RadialChart(label: 'Acceleration', value: 88, colorIndex: 2),
              ],
            ),
          ),
        ),
        const Divider(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.circle, size: 12, color: Colors.green),
            Text('+12% vs Last Month ',
                style: TextStyle(
                    fontSize: 14,
                    color: AppColors.gray2,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 16),
            const Icon(Icons.military_tech_outlined,
                size: 16, color: Colors.amber),
            Text('Top 15%',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.gray2,
                  fontWeight: FontWeight.w600)),
          ],
        ),
      ],
    );
  }

  // ── Training Intensity ─────────────────────────────────────────────────────
  Widget _buildTrainingIntensityWidget() {
    final currentIntensity =
        ((trainingLoad ?? 0) + (heartRateLoad ?? 0) + (physicalLoad ?? 0)) / 3;
    final intensityLevel = currentIntensity > 70
        ? 'High'
        : (currentIntensity > 40 ? 'Moderate' : 'Low');
    final intensityColor = currentIntensity > 70
        ? Colors.red
        : (currentIntensity > 40 ? Colors.orange : Colors.green);

    final List<double> weeklyValues = [
      (trainingLoad  ?? 0) / 100.0,
      (heartRateLoad ?? 0) / 100.0,
      0.0,
      (physicalLoad  ?? 0) / 100.0,
      (monotony      ?? 0) / 100.0,
      (strain        ?? 0) / 100.0,
      0.3,
    ];

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Training Intensity',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const Icon(Icons.local_fire_department, size: 20, color: Colors.deepOrange),
          ],
        ),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Icon(Icons.local_fire_department,
                  size: 16, color: intensityColor),
              const SizedBox(width: 4),
              Text('Current: $intensityLevel',
                  style: const TextStyle(fontSize: 13, color: Colors.black)),
            ]),
            Text('${currentIntensity.toInt()}%',
                style: TextStyle(
                    fontSize: 13,
                    color: intensityColor,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: weeklyValues.map((h) {
            final barColor = h > 0.7
                ? Colors.red
                : (h > 0.4 ? Colors.orange : Colors.green);
            return Container(
              width: 24,
              height: h > 0 ? 50.0 * h : 4.0,
              decoration: BoxDecoration(
                color: h > 0 ? barColor.withOpacity(0.9) : Colors.black,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
              .map((d) => SizedBox(
                    width: 24,
                    child: Text(d,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 10, color: Colors.black)),
                  ))
              .toList(),
        ),
      ],
    );
  }

  // ── Personal Best ──────────────────────────────────────────────────────────
  Widget _buildPersonalBestWidget() {
    () async {
      if (_latestSummaryCache != null) {
        final prefs = await SharedPreferences.getInstance();
        for (final entry in _latestSummaryCache!.entries) {
          final key        = entry.key;
          final cacheValue = entry.value;
          if (cacheValue is num) {
            final prefsValue = prefs.get(key);
            num? prefsNum;
            if (prefsValue is int || prefsValue is double) {
              prefsNum = prefsValue as num;
            }
            if (prefsNum == null || cacheValue > prefsNum) {
              if (cacheValue is double) {
                await prefs.setDouble(key, cacheValue);
              } else if (cacheValue is int) {
                await prefs.setInt(key, cacheValue);
              }
            }
          }
        }
      }
    }();

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Personal Best',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const Icon(Icons.emoji_events, size: 20, color: Colors.amber),
          ],
        ),
        Row(children: [
          Icon(Icons.emoji_events, size: 20, color: Colors.amber[700]),
          const SizedBox(width: 8),
          Text('Top Records All Time !',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.amber[800])),
        ]),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              const Icon(Icons.speed, size: 20, color: Colors.green),
              const SizedBox(width: 4),
              Text('Top Speed',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700])),
            ]),
            const Text('31.2 km/h',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              const Icon(Icons.timer, size: 20, color: Colors.red),
              const SizedBox(width: 4),
              Text('100m Sprint',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700])),
            ]),
            const Text('12.3s',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.red)),
          ],
        ),
      ],
    );
  }

  // ── Recovery Status ────────────────────────────────────────────────────────
  Widget _buildRecoveryStatusWidget() {
    final recoveryScore =
        ((trainingLoad ?? 0) + (heartRateLoad ?? 0) + (physicalLoad ?? 0)) / 3;
    final status = recoveryScore > 70
        ? 'Good'
        : (recoveryScore > 40 ? 'Moderate' : 'Low');
    final statusColor = recoveryScore > 70
        ? Colors.green
        : (recoveryScore > 40 ? Colors.orange : Colors.red);

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Recovery Status',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const Icon(Icons.favorite, size: 20, color: Colors.purple),
          ],
        ),
        Row(children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: CircularProgressIndicator(
                  value: recoveryScore / 100.0,
                  strokeWidth: 6,
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                ),
              ),
              Text('${recoveryScore.toInt()}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recovery: $status',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: statusColor)),
                const SizedBox(height: 4),
                const Text('Based on training load & readiness metrics',
                    style: TextStyle(fontSize: 12, color: Colors.black)),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  // ── Custom widgets ─────────────────────────────────────────────────────────
  Widget _buildCustomWidget1() => Center(
        child: const Text('Custom Widget 1',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple)),
      );

  Widget _buildCustomWidget2() => Center(
        child: const Text('Custom Widget 2',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.teal)),
      );

  Widget _buildCustomWidget3() => Center(
        child: const Text('Custom Widget 3',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.orange)),
      );

  /// Build a single row of the grid
  Widget _buildGridRow(int row, double cellWidth, double gap) {
    final List<Widget> rowCells = [];
    int col = 0;
    final Set<int> renderedWidgets = {};
    final map = _buildGridMap();
    
    while (col < _kGridCols) {
      final widgetIdx = map['$row-$col'];
      
      // Widget starts at this position
      if (widgetIdx != null && !renderedWidgets.contains(widgetIdx)) {
        final w = _webWidgets[widgetIdx];
        if (w['row'] == row && w['col'] == col) {
          renderedWidgets.add(widgetIdx);
          final width = w['width'] as int? ?? 1;
          
          // Add spacing if not first cell
          if (rowCells.isNotEmpty) {
            rowCells.add(SizedBox(width: gap));
          }
          
          rowCells.add(
            Expanded(
              flex: width,
              child: _buildDraggableWebWidget(widgetIdx, cellWidth),
            ),
          );
          col += width;
          continue;
        }
      }
      
      // Empty cell in edit mode
      if (widgetIdx == null && _webEditMode) {
        if (rowCells.isNotEmpty) {
          rowCells.add(SizedBox(width: gap));
        }
        rowCells.add(
          Expanded(
            flex: 1,
            child: _buildDropTarget(row, col, cellWidth),
          ),
        );
      }
      col++;
    }
    
    if (rowCells.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rowCells,
    );
  }

  /// Build a draggable widget card with edit controls  
  Widget _buildDraggableWebWidget(int idx, double cellWidth) {
    final w = _webWidgets[idx];
    final id = w['id'] as String;
    final width = w['width'] as int? ?? 1;
    final isDragging = _draggedWebId == id;
    
    // Get widget-specific height
    final widgetHeight = _getWidgetHeight(id);

    final card = _buildWidgetCard(idx, cellWidth);

    if (!_webEditMode) return card;

    // Draggable with drop target
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != idx,
      onAccept: (draggedIdx) => _swapWebWidgets(draggedIdx, idx),
      builder: (context, candidateData, rejectedData) {
        return Draggable<int>(
          data: idx,
          feedback: Material(
            color: Colors.transparent,
            child: Opacity(
              opacity: 0.8,
              child: Container(
                width: cellWidth * width,
                height: widgetHeight,
                child: card,
              ),
            ),
          ),
          childWhenDragging: Container(
            width: cellWidth * width,
            height: widgetHeight,
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue, width: 2, style: BorderStyle.solid),
            ),
            child: const Center(
              child: Icon(Icons.swap_horiz, color: Colors.blue, size: 48),
            ),
          ),
          onDragStarted: () => setState(() => _draggedWebId = id),
          onDragEnd: (_) => setState(() => _draggedWebId = null),
          child: isDragging ? const SizedBox.shrink() : card,
        );
      },
    );
  }

  /// Build drop target for empty cells
  Widget _buildDropTarget(int row, int col, double cellWidth) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) {
        final idx = details.data;
        final w = _webWidgets[idx];
        final wWidth = w['width'] as int? ?? 1;
        return _canPlaceWidget(row, col, wWidth, excludeIdx: idx);
      },
      onAccept: (idx) => _moveWidgetToEmpty(idx, row, col),
      builder: (context, candidateData, rejectedData) {
        final canAccept = candidateData.isNotEmpty;
        // Use base height for drop targets
        return GestureDetector(
          onTap: () => _showAddWidgetDialog(row, col),
          child: Container(
            height: _kCellHeight,
            decoration: BoxDecoration(
              color: canAccept 
                  ? Colors.green.withOpacity(0.1)
                  : Colors.grey.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: canAccept ? Colors.green : Colors.grey.shade300,
                width: 2,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    canAccept ? Icons.arrow_downward : Icons.add_circle_outline,
                    color: canAccept ? Colors.green : Colors.grey.shade400,
                    size: 32,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canAccept ? 'Drop here' : 'Add widget',
                    style: TextStyle(
                      color: canAccept ? Colors.green : Colors.grey.shade500,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Build widget card with edit controls
  Widget _buildWidgetCard(int idx, double cellWidth) {
    final w = _webWidgets[idx];
    final id = w['id'] as String;
    final width = w['width'] as int? ?? 1;
    final config = _catalogueFor(id);
    
    final canShrink = width > (config['minWidth'] as int? ?? 1);
    final canExpand = _canExpandWebWidget(idx);
    
    // Get widget-specific height
    final widgetHeight = _getWidgetHeight(id);

    return SmallCenteredPanel(
      height: widgetHeight,
      // decoration: BoxDecoration(
      //   color: Colors.white,
      //   borderRadius: BorderRadius.circular(12),
      //   boxShadow: [
      //     BoxShadow(
      //       color: Colors.black.withOpacity(0.08),
      //       blurRadius: 8,
      //       offset: const Offset(0, 2),
      //     ),
      //   ],
      // ),
      child: Stack(
        children: [
          // Widget content
          Padding(
            padding: EdgeInsets.only(
              top: _webEditMode ? 28 : 12,
              left: 16,
              right: 16,
              bottom: _webEditMode ? 12 : 12,
            ),
            child: _buildWidgetById(id),
          ),

          // Edit controls overlay
          if (_webEditMode) ...[
            // Top bar with drag handle
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    const Icon(Icons.drag_indicator, color: AppColors.gray1, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        config['title'] as String? ?? id,
                        style: const TextStyle(
                          color: AppColors.gray1,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Width indicator dots
                    // Padding(
                    //   padding: const EdgeInsets.only(left: 8),
                    //   child: Text(
                    //     'R${row + 1} C${col + 1}',
                    //     style: TextStyle(
                    //       fontSize: 10,
                    //       color: Colors.grey.shade600,
                    //       fontWeight: FontWeight.w500,
                    //     ),
                    //   ),
                    // ),
                    Row(
                      children: [
                        _controlBtn(
                          '−',
                          canShrink ? () => _shrinkWebWidget(idx) : null,
                          Colors.orange,
                        ),
                        const SizedBox(width: 4),
                        _controlBtn(
                          '+',
                          canExpand ? () => _expandWebWidget(idx) : null,
                          Colors.green,
                        ),
                        const SizedBox(width: 4),
                        _controlBtn(
                          '×',
                          () => _removeWebWidget(idx),
                          Colors.red,
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Helper for control buttons
  Widget _controlBtn(String label, VoidCallback? onTap, Color color) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 24,
        height: 20,
        decoration: BoxDecoration(
          color: enabled ? color : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: enabled ? Colors.white : Colors.grey.shade500,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // ── Pull from providers ───────────────────────────────────────────────
    final profile  = ref.watch(userProfileProvider);
    final gpsData  = ref.watch(gpsDataProvider);
    final roster   = ref.watch(athleteRosterProvider);

    return Scaffold(
      // backgroundColor: AppColors.card,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            kIsWeb
                ? _buildWebView(context, profile: profile, gpsData: gpsData, roster: roster)
                : _buildMobileView(context, profile: profile, gpsData: gpsData, roster: roster),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // MOBILE VIEW
  // =========================================================================

  Widget _buildMobileView(
    BuildContext context, {
    required UserProfile profile,
    required GpsDataState gpsData,
    required AthleteRosterState roster,
  }) {
    final profileImageUrl = profile.profileImageUrl;
    final firstName       = profile.firstName;
    final userType        = profile.userType;
    final carouselUsers   = roster.athletes;
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).size.height * 0.05),
      child: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshData,
            color: AppColors.primary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      if(isAdmin) ...[ Positioned(
                      left: 0,
                      child: Row(
                        children: [
                          IconButton(
                          icon: const Icon(Icons.person_outline,
                              size: 30, color: AppColors.primary2),
                          tooltip: 'Admin',
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const AdminHomePage()),
                            );
                            setState(() {}); // Refresh after returning from settings
                          },
                        ),
                        
                        ]
                      ),
                    )],
                      wirePanel(
                        border:
                            Border.all(color: AppColors.transparent, width: 0),
                        child: KivoLogo(),
                      ),
                    Positioned(
                      right: 0,
                      child: Row(
                        children: [
                          IconButton(
                          icon: const Icon(Icons.settings_outlined,
                              size: 30, color: AppColors.primary2),
                          tooltip: 'Settings',
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const SettingsPage()),
                            );
                            setState(() {}); // Refresh after returning from settings
                          },
                        ),
                        IconButton(
                            icon: const Icon(Icons.logout_outlined,
                                color: Colors.red, size: 22),
                            tooltip: 'Logout',
                            onPressed: () => _logout(context),
                          ),
                        ]
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () {},
                  child: SmallCenteredPanel(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    padding: const EdgeInsets.all(8),
                    height: MediaQuery.of(context).size.height * 0.085,
                    child: Stack(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 36,
                              backgroundImage: profileImageUrl != null
                                  ? NetworkImage(profileImageUrl)
                                      as ImageProvider
                                  : const AssetImage(
                                      'assets/images/default-photo.png'),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Good $timeOfDay, ',
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black54),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                Text(firstName,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                              ],
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.feedback,
                                  color: Colors.blue, size: 24),
                              tooltip: 'Send Feedback',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const FeedbackHomePage()),
                              ),
                            ),
                          ],
                        ),
                        Positioned(
                          bottom: 4,
                          right: 8,
                          child: Text(
                            _lastSyncText.isNotEmpty ? 'Last sync: $_lastSyncText' : '',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                wirePanel(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8,),
                  border: Border.all(color: AppColors.transparent, width: 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: Icon(Icons.edit_note_rounded,
                            color: AppColors.black1, size: 32),
                        tooltip: 'Edit Home Widgets',
                        onPressed: _showEditHomeWidgetsSheet,
                      ),
                    ],
                  ),
                ),
                wirePanel(
                  border: Border.all(color: AppColors.transparent, width: 0),
                  child: Column(
                    children: [
                      for (final w in _homeWidgets)
                        if (w['enabled'] == true)
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(vertical: 6),
                            child: Builder(builder: (context) {
                              switch (w['id']) {
                                case 'quickStats':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    width: MediaQuery.of(context).size.width,
                                    child: _buildQuickStatsWidget(),
                                  );
                                case 'trainingIntensity':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildTrainingIntensityWidget(),
                                  );
                                case 'personalBest':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildPersonalBestWidget(),
                                  );
                                case 'recoveryStatus':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildRecoveryStatusWidget(),
                                  );
                                case 'customWidget1':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildCustomWidget1(),
                                  );
                                case 'customWidget2':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildCustomWidget2(),
                                  );
                                case 'customWidget3':
                                  return SmallCenteredPanel(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: _buildCustomWidget3(),
                                  );
                                default:
                                  return const SizedBox.shrink();
                              }
                            }),
                          ),
                    ],
                  ),
                ),
                if (userType == 'Athlete' &&
                    (gpsData.isLoadingFresh || gpsData.summary.isNotEmpty))
                  SmallCenteredPanel(
                    padding: const EdgeInsets.all(8),
                    width: MediaQuery.of(context).size.width * 0.95,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Text(
                              gpsData.date != null
                                  ? gpsData.date!.toString().split(' ')[0]
                                  : 'No date',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.color),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Center(
                            child: Text('Latest Session Summary Stats',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color),
                                textAlign: TextAlign.center),
                          ),
                          const SizedBox(height: 12),
                          Builder(
                            builder: (context) {
                              // Show spinner while loading fresh data
                              if (gpsData.summary.isEmpty && gpsData.isLoadingFresh) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              }
                              // Empty but not loading — container is already hidden above
                              if (gpsData.summary.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              final entries = gpsData.summary.entries.toList();
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12),
                                child: Table(
                                  defaultVerticalAlignment:
                                      TableCellVerticalAlignment.middle,
                                  columnWidths: const {
                                    0: FlexColumnWidth(1),
                                    1: FlexColumnWidth(1),
                                  },
                                  children: [
                                    for (int i = 0; i < entries.length; i += 2)
                                      TableRow(children: [
                                        wirePanel(
                                          color: AppColors.gray2.withOpacity(0.1),
                                          margin: EdgeInsets.all(8),
                                          padding: const EdgeInsets.all(8),
                                          border: Border.all(color: AppColors.transparent, width: 0),
                                            child: StatCell(
                                                label: entries[i].key,
                                                value: entries[i].value)),
                                        if (i + 1 < entries.length)
                                          wirePanel(
                                            color: AppColors.gray2.withOpacity(0.1),
                                            margin: EdgeInsets.all(8),
                                            padding: const EdgeInsets.all(8),
                                            border: Border.all(color: AppColors.transparent, width: 0),
                                              child: StatCell(
                                                  label: entries[i + 1].key,
                                                  value: entries[i + 1].value))
                                        else
                                          const SizedBox.shrink(),
                                      ]),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  )
                else if ((userType == 'Team' || userType == 'Coach') &&
                    carouselUsers.isNotEmpty)
                  SmallCenteredPanel(
                    width: MediaQuery.of(context).size.width * 0.95,
                    height: MediaQuery.of(context).size.height * 0.58,
                    padding: const EdgeInsets.all(8),
                    child: PageView.builder(
                      itemCount: carouselUsers.length,
                      itemBuilder: (context, index) {
                        final athlete = carouselUsers[index];
                        final name = athlete.name;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                                child: Text(
                                    name.isNotEmpty ? name : 'Unnamed User',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.color),
                                    textAlign: TextAlign.center)),
                            Center(
                                child: Text(
                                    gpsData.date?.toString().split(' ')[0] ?? '',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.normal,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.color),
                                    textAlign: TextAlign.center)),
                            Center(
                                child: Text('Latest Session Summary Stats',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w500,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.color),
                                    textAlign: TextAlign.center)),
                            const SizedBox(height: 12),
                            Expanded(
                              child: FutureBuilder<Map<String, dynamic>>(
                                future:
                                    fetchLatestRawGpsCsvAndSummaryFromS3(
                                        athleteId: athlete.id),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const Center(
                                        child: CircularProgressIndicator());
                                  }
                                  if (snapshot.hasError) {
                                    return Center(
                                        child: Text(
                                            'Session Data is currently unavailable',
                                            style: TextStyle(
                                                color: const Color.fromARGB(
                                                    255, 233, 85, 85),
                                                fontSize: 14)));
                                  }
                                  final data = snapshot.data?['rows'] ?? [];
                                  final summary =
                                      snapshot.data?['summary'] ?? {};
                                  if ((data as List).isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  final entries =
                                      (summary as Map).entries.toList();
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      child: Table(
                                        defaultVerticalAlignment:
                                            TableCellVerticalAlignment.middle,
                                        columnWidths: const {
                                          0: FlexColumnWidth(1),
                                          1: FlexColumnWidth(1),
                                        },
                                        children: [
                                          for (int i = 0;
                                              i < entries.length;
                                              i += 2)
                                            TableRow(children: [
                                              wirePanel(
                                                  color: AppColors.gray2.withOpacity(0.1),
                                                  margin: EdgeInsets.all(8),
                                                  padding: const EdgeInsets.all(8),
                                                  border: Border.all(color: AppColors.transparent, width: 0),
                                                  child: StatCell(
                                                      label: entries[i].key,
                                                      value: entries[i].value)),
                                              if (i + 1 < entries.length)
                                                wirePanel(
                                                  color: AppColors.gray2.withOpacity(0.1),
                                                  margin: EdgeInsets.all(8),
                                                  padding: const EdgeInsets.all(8),
                                                  border: Border.all(color: AppColors.transparent, width: 0),
                                                  child: StatCell(
                                                      label:
                                                            entries[i + 1].key,
                                                        value: entries[i + 1]
                                                            .value))
                                              else
                                                const SizedBox.shrink(),
                                            ]),
                                        ],
                                      ),
                                    );
                                  }
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                SizedBox(height: MediaQuery.of(context).size.height * 0.1),
              ],
            ),
          ),
          ), // RefreshIndicator
          Positioned(
            left: 24,
            bottom: 10,
            right: 24,
            child: Container(
              decoration: BoxDecoration(
                color: const Color.fromARGB(0, 255, 255, 255).withOpacity(0),
              ),
              child: CustomNavBar(selectedIndex: 2),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // WEB VIEW
  // =========================================================================

  Widget _buildWebView(
    BuildContext context, {
    required UserProfile profile,
    required GpsDataState gpsData,
    required AthleteRosterState roster,
  }) {
    final profileImageUrl = profile.profileImageUrl;
    final firstName       = profile.firstName;
    final userType        = profile.userType;
    final carouselUsers   = roster.athletes;
    final screenWidth = MediaQuery.of(context).size.width;
    final maxW = screenWidth * 0.75;
    const gap = 8.0;
    
    // Calculate cell width for grid
    final cellWidth = (maxW - (gap * (_kGridCols - 1))) / _kGridCols;
    
    // Determine max rows for grid
    final maxRows = _webEditMode ? _getMaxRow() + 2 : _getMaxRow() + 1;
    
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 100),
            child: Column(
              children: [
                // ── Greeting card ──────────────────────────────────────────
                GestureDetector(
                  onTap: () {},
                  child: SmallCenteredPanel(
                    width: maxW,
                    height: MediaQuery.of(context).size.height * 0.1,
                    margin: const EdgeInsets.only(top: 24),
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundImage: profileImageUrl != null
                              ? NetworkImage(profileImageUrl) as ImageProvider
                              : const AssetImage('assets/images/default-photo.png'),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Good $timeOfDay, ',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.black54,
                              ),
                            ),
                            Text(
                              firstName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (_lastSyncText.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: Text(
                              'Last sync: $_lastSyncText',
                              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                            ),
                          ),
                        //   if(isAdmin) ...[
                        //     IconButton(
                        //     icon: const Icon(Icons.person_outline,
                        //         size: 30, color: AppColors.primary2),
                        //     tooltip: 'Admin',
                        //     onPressed: () async {
                        //       await Navigator.push(
                        //         context,
                        //         MaterialPageRoute(
                        //             builder: (_) => const AdminHomePage()),
                        //       );
                        //       setState(() {}); // Refresh after returning from settings
                        //     },
                        // )],
                        IconButton(
                          icon: const Icon(Icons.feedback, color: Colors.blue, size: 24),
                          tooltip: 'Send Feedback',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const FeedbackHomePage()),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.logout_outlined, color: Colors.red, size: 24),
                          tooltip: 'Logout',
                          onPressed: () => _logout(context),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // ── Edit button ────────────────────────────────────────────
                SizedBox(
                  width: maxW,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => setState(() {
                          _webEditMode = !_webEditMode;
                          _draggedWebId = null;
                        }),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _webEditMode ? AppColors.primary2 : const Color(0xFF334155),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: Icon(_webEditMode ? Icons.check : Icons.edit),
                        label: Text(_webEditMode ? 'Done' : 'Edit Layout'),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // ── Edit mode instructions ─────────────────────────────────
                if (_webEditMode)
                  Container(
                    width: maxW,
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFCD34D)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Color(0xFFD97706)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Drag to swap widgets or move to empty slots. Use +/− to resize.',
                            style: TextStyle(color: Colors.amber.shade900, fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                
                // ── Grid Container with Edit Mode Styling ──────────────────
                Container(
                  width: maxW,
                  padding: _webEditMode ? const EdgeInsets.all(12) : EdgeInsets.zero,
                  decoration: _webEditMode
                      ? BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFCBD5E1), width: 2),
                        )
                      : null,
                  child: Column(
                    children: [
                      // Build grid rows
                      for (int row = 0; row < maxRows; row++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildGridRow(row, cellWidth, gap),
                        ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 4),
                
                // // ── Grid Guide (bottom indicator) ──────────────────────────
                // if (_webEditMode)
                //   Container(
                //     margin: const EdgeInsets.all(16),
                //     padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                //     decoration: BoxDecoration(
                //       color: const Color(0xFF0F172A),
                //       borderRadius: BorderRadius.circular(30),
                //     ),
                //     child: Row(
                //       mainAxisSize: MainAxisSize.min,
                //       children: [
                //         _guideItem(1),
                //         const SizedBox(width: 16),
                //         _guideItem(2),
                //         const SizedBox(width: 16),
                //         _guideItem(3),
                //         const SizedBox(width: 12),
                //         Text('|', style: TextStyle(color: Colors.grey.shade600)),
                //         const SizedBox(width: 12),
                //         const Text(
                //           'Swap or fill empty',
                //           style: TextStyle(color: Colors.white, fontSize: 12),
                //         ),
                //       ],
                //     ),
                //   ),
                
                // const SizedBox(height: 24),
                
                // ── Athlete/Coach Session Data ─────────────────────────────
                if (userType == 'Athlete' &&
                    (gpsData.isLoadingFresh || gpsData.summary.isNotEmpty))
                  SmallCenteredPanel(
                    padding: const EdgeInsets.all(16),
                    width: maxW,
                    height: MediaQuery.of(context).size.height * 0.32,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Text(
                              gpsData.date != null
                                  ? gpsData.date!.toString().split(' ')[0]
                                  : 'No date',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                          ),
                          const Center(
                            child: Text(
                              'Latest Session Summary Stats',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Builder(
                            builder: (context) {
                              if (gpsData.summary.isEmpty && gpsData.isLoadingFresh) {
                                return const Center(child: CircularProgressIndicator());
                              }
                              if (gpsData.summary.isEmpty) {
                                return const Text('No session data found.');
                              }
                              final entries = gpsData.summary.entries.toList();
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Table(
                                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                                  columnWidths: const {
                                    0: FlexColumnWidth(1),
                                    1: FlexColumnWidth(1),
                                  },
                                  children: [
                                    for (int i = 0; i < entries.length; i += 2)
                                      TableRow(
                                        children: [
                                          wirePanel(
                                            color: AppColors.gray2.withOpacity(0.1),
                                            margin: const EdgeInsets.all(8),
                                            padding: const EdgeInsets.all(8),
                                            border: Border.all(
                                              color: AppColors.transparent,
                                              width: 0,
                                            ),
                                            child: StatCell(
                                              label: entries[i].key,
                                              value: entries[i].value,
                                            ),
                                          ),
                                          if (i + 1 < entries.length)
                                            wirePanel(
                                              color: AppColors.gray2.withOpacity(0.1),
                                              margin: const EdgeInsets.all(8),
                                              padding: const EdgeInsets.all(8),
                                              border: Border.all(
                                                color: AppColors.transparent,
                                                width: 0,
                                              ),
                                              child: StatCell(
                                                label: entries[i + 1].key,
                                                value: entries[i + 1].value,
                                              ),
                                            )
                                          else
                                            const SizedBox.shrink(),
                                        ],
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  )
                else if ((userType == 'Team' || userType == 'Coach') &&
                    carouselUsers.isNotEmpty)
                  SmallCenteredPanel(
                    width: maxW,
                    height: MediaQuery.of(context).size.height * 0.4,
                    padding: const EdgeInsets.all(16),
                    child: PageView.builder(
                      itemCount: carouselUsers.length,
                      itemBuilder: (context, index) {
                        final athlete = carouselUsers[index];
                        final name = athlete.name;
                        return Column(
                          children: [
                            Text(
                              name.isNotEmpty ? name : 'Unnamed User',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              gpsData.date?.toString().split(' ')[0] ?? '',
                              style: const TextStyle(fontSize: 14),
                            ),
                            const Text(
                              'Latest Session Summary Stats',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: FutureBuilder<Map<String, dynamic>>(
                                future: fetchLatestRawGpsCsvAndSummaryFromS3(
                                  athleteId: athlete.id,
                                ),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState == ConnectionState.waiting) {
                                    return const Center(child: CircularProgressIndicator());
                                  }
                                  if (snapshot.hasError) {
                                    return const Center(
                                      child: Text('Session Data is currently unavailable'),
                                    );
                                  }
                                  final summary = snapshot.data?['summary'] ?? {};
                                  if (summary.isEmpty) {
                                    return const Text('No session data found.');
                                  }
                                  final entries = (summary as Map).entries.toList();
                                  final List<Widget> rows = [];
                                  for (int i = 0; i < entries.length; i += 4) {
                                    rows.add(
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                        children: [
                                          for (int j = 0; j < 4; j++)
                                            if (i + j < entries.length)
                                              Expanded(
                                                child: wirePanel(
                                                  color: AppColors.gray2.withOpacity(0.1),
                                                  border: Border.all(
                                                    color: Colors.transparent,
                                                  ),
                                                  borderRadius: BorderRadius.circular(12),
                                                  padding: const EdgeInsets.all(4),
                                                  margin: const EdgeInsets.all(12),
                                                  child: StatCell(
                                                    label: entries[i + j].key,
                                                    value: entries[i + j].value,
                                                  ),
                                                ),
                                              )
                                            else
                                              const Expanded(child: SizedBox.shrink()),
                                        ],
                                      ),
                                    );
                                  }
                                  return Column(children: rows);
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          
          // ── Floating nav bar ─────────────────────────────────────────────
          Positioned(
            left: 0,
            top: 0,
            child: CustomNavBar(selectedIndex: 2),
          ),
          // if(isAdmin)...[
          //   Positioned(
          //     right: 0,
          //     top: 0,
          //     child: IconButton(
          //       icon: const Icon(Icons.settings_outlined, size: 34),
          //       tooltip: 'Admin',
          //       onPressed: () async {
          //         await Navigator.push(
          //           context,
          //           MaterialPageRoute(builder: (context) => const AdminHomePage()),
          //         );
          //         setState(() {});
          //       },
          //     ),
          //   ),
          // ],
        ],
      ),
    );
  }
}