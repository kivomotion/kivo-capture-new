import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kivomotion/mainpages/boxing_dashboard/boxing_dashboard.dart';
import 'package:kivomotion/mainpages/gps_dashboard/gps_dashboard.dart';
import 'package:kivomotion/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import '../global_data.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../widgets/custom_nav_bar.dart';
import '../../utils/summary_stats.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:kivomotion/mainpages/insights_pages/detailedInsight.dart';
import 'data_management_pages/manual_trim_insight_session_page.dart';

DateTime? selectedInsightsDate;

class InsightsPage extends ConsumerStatefulWidget {
  const InsightsPage({super.key});

  @override
  ConsumerState<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends ConsumerState<InsightsPage> {
  bool simpleView = true;
  bool insightView = true;

  List<Map<String, dynamic>>?
  sessionJsonDataList; // Holds loaded session data for all files
  List<String>?
  sessionJsonFileNames; // Holds file names for all loaded session files

  // Add this map to track which dates have files
  Set<DateTime> _fileDates = {};

  // --- Data containers for summary views ---
  List<Map<String, dynamic>>? last7DaysSummaryData;
  List<String>? last7DaysFileNames;
  List<Map<String, dynamic>>? calendarDateSummaryData;
  List<String>? calendarDateFileNames;

  bool isLoadingSummary = false;
  bool isLoadingCalendar = false;

  // Athlete picker state — only the selected ID is kept locally; the roster
  // itself comes from athleteRosterProvider.
  String? _selectedAthleteId;
  final GlobalKey _athleteIconKey = GlobalKey();

  // Helper method to create synthetic data points (fallback for old session files)
  List<Map<String, dynamic>> _createSyntheticDataPoints(
    Map<String, dynamic> athleteData,
  ) {
    final startSeconds =
        (athleteData['startSeconds'] as num?)?.toDouble() ?? 0.0;
    final duration = (athleteData['duration'] as num?)?.toDouble() ?? 0.0;

    final dataPoints = <Map<String, dynamic>>[];
    final numPoints = 10; // Create 10 points for smooth visualization
    for (int i = 0; i <= numPoints; i++) {
      final t = i / numPoints;
      final seconds = startSeconds + (duration * t);
      // Synthetic velocity (peak in middle)
      final velocity = 15.0 + (5.0 * (1 - (2 * t - 1).abs()));
      final acceleration = i == 0 ? 0.0 : (i == numPoints ? 0.0 : 2.0);

      dataPoints.add({
        'timestamp': '',
        'seconds': seconds,
        'velocity': velocity,
        'acceleration': acceleration,
        'odometer': null,
        'latitude': null,
        'longitude': null,
      });
    }
    return dataPoints;
  }

  // Helper method to parse session file and convert to summary format
  Map<String, dynamic> _parseSessionFileToSummary(
    Map<String, dynamic> sessionData,
  ) {
    // If file has 'periods', convert to 'tracks' format
    if (sessionData.containsKey('periods') && sessionData['periods'] is List) {
      final periods = sessionData['periods'] as List;
      final tracks = <Map<String, dynamic>>[];
      for (final period in periods) {
        if (period is! Map<String, dynamic>) continue;
        final periodName = period['name'] as String? ?? 'Drill';
        final athletes = period['athletes'] as Map<String, dynamic>? ?? {};
        for (final athleteEntry in athletes.entries) {
          final athleteData = athleteEntry.value as Map<String, dynamic>?;
          if (athleteData == null) continue;
          final athleteName = athleteData['name'] as String? ?? 'Unknown';
          List<Map<String, dynamic>> dataPoints;
          if (athleteData.containsKey('data') && athleteData['data'] is List) {
            final rawData = athleteData['data'] as List;
            if (rawData.isNotEmpty) {
              dataPoints = List<Map<String, dynamic>>.from(rawData);
            } else {
              dataPoints = _createSyntheticDataPoints(athleteData);
            }
          } else {
            dataPoints = _createSyntheticDataPoints(athleteData);
          }
          tracks.add({
            'track_id': '$periodName - $athleteName',
            'name': '$periodName - $athleteName',
            'data': dataPoints,
          });
        }
      }
      return {'tracks': tracks};
    }
    // If file already has 'tracks', return as is
    if (sessionData.containsKey('tracks') && sessionData['tracks'] is List) {
      return sessionData;
    }
    // Fallback: empty summary
    return {'tracks': []};
  }

  Future<void> loadSessionDataForDate(DateTime date) async {
    // Commented out local file scanning
  }

  Future<void> loadSessionDataForDateFromS3(DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');

    if (userId == null) {
      debugPrint('User ID is null, cannot load S3 session data.');
      return;
    }
    final dateStr = date.toIso8601String().substring(0, 10); // yyyy-MM-dd
    debugPrint('Loading session data for date: $dateStr');
    debugPrint('Listing files in: public/$userId/trim_export');
    try {
      final result =
          await Amplify.Storage.list(
            path: StoragePath.fromString('public/$userId/trim_export'),
          ).result;
      final items = result.items;
      debugPrint('Found ${items.length} items in trim_export folder');

      // Debug: print all found items
      for (final item in items) {
        debugPrint('  - ${item.path}');
      }

      // Find JSON session files for the selected date
      // Supports both old format (session_YYYY-MM-DD_timestamp.json)
      // and new format (TeamName_Sport_YYYY-MM-DD_session_timestamp.json)
      final matchingFiles =
          items.where((item) {
            final name = item.path.split('/').last;
            // Match if filename contains the date string and ends with .json
            // This works for both old and new formats
            final matches = name.endsWith('.json') && name.contains(dateStr);
            if (matches) {
              debugPrint('Matched file: $name for date $dateStr');
            }
            return matches;
          }).toList();

      if (matchingFiles.isEmpty) {
        debugPrint('No S3 session files found for date: $dateStr');
        setState(() {
          sessionJsonDataList = [];
          sessionJsonFileNames = [];
        });
        return;
      }

      // debugPrint('Loading ${matchingFiles.length} matching files');

      sessionJsonDataList = [];
      sessionJsonFileNames = [];
      // removed debug separator
      for (final file in matchingFiles) {
        debugPrint('Downloading file: ${file.path}');
        final downloadResult =
            await Amplify.Storage.downloadData(
              path: StoragePath.fromString(file.path),
            ).result;
        final content = String.fromCharCodes(downloadResult.bytes);
        // debugPrint('Downloaded ${content.length} characters');

        // Parse JSON session file
        final sessionData = jsonDecode(content) as Map<String, dynamic>;

        // Extract periods from the session
        final periods = sessionData['periods'] as List<dynamic>? ?? [];

        // Convert periods to tracks format for compatibility with existing UI
        final tracks = <Map<String, dynamic>>[];

        for (final period in periods) {
          if (period is! Map<String, dynamic>) continue;

          final periodName = period['name'] as String? ?? 'Drill';
          final athletes = period['athletes'] as Map<String, dynamic>? ?? {};

          // For each athlete in the period, create a track
          for (final athleteEntry in athletes.entries) {
            final athleteData = athleteEntry.value as Map<String, dynamic>?;
            if (athleteData == null) continue;

            final athleteName = athleteData['name'] as String? ?? 'Unknown';

            // Check if real GPS data exists (exported from manual trim)
            List<Map<String, dynamic>> dataPoints;

            if (athleteData.containsKey('data') &&
                athleteData['data'] is List) {
              final rawData = athleteData['data'] as List;
              if (rawData.isNotEmpty) {
                // Use the real GPS data rows from the saved session
                dataPoints = List<Map<String, dynamic>>.from(rawData);
                debugPrint(
                  '✓ Using ${dataPoints.length} real GPS data points for $athleteName in $periodName',
                );
              } else {
                // Empty data array - use synthetic fallback
                debugPrint(
                  '⚠ Empty data array for $athleteName in $periodName - using synthetic data',
                );
                dataPoints = _createSyntheticDataPoints(athleteData);
              }
            } else {
              // No data field - old format, use synthetic fallback
              debugPrint(
                '⚠ No data field found for $athleteName in $periodName - using synthetic data (old format)',
              );
              dataPoints = _createSyntheticDataPoints(athleteData);
            }

            tracks.add({
              'track_id': '$periodName - $athleteName',
              'name': '$periodName - $athleteName',
              'data': dataPoints,
            });
          }
        }

        if (tracks.isNotEmpty) {
          sessionJsonDataList!.add({'tracks': tracks});
          sessionJsonFileNames!.add(file.path.split('/').last);
        }
      }
      // removed debug separator
      setState(() {});
    } catch (e, stack) {
      debugPrint('Error loading S3 session data: $e');
      debugPrint('Stack trace: $stack');
      setState(() {
        sessionJsonDataList = [];
        sessionJsonFileNames = [];
      });
    }
  }

  // --- S3 scan for JSON session files ---
  Future<void> _scanS3FilesForCalendar() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) {
      debugPrint('User ID is null, cannot scan S3 files.');
      return;
    }
    debugPrint('Scanning S3 files for calendar markers. User ID: $userId');
    try {
      final result =
          await Amplify.Storage.list(
            path: StoragePath.fromString('public/$userId/trim_export'),
          ).result;
      final items = result.items;
      debugPrint('S3 session files found: ${items.length} total items');
      // Match session files: TeamName_Sport_YYYY-MM-DD_session_timestamp.json
      // More lenient regex that handles team/sport names with underscores
      // Pattern: {anything}_YYYY-MM-DD_session_{timestamp}.json
      final sessionDateRegex = RegExp(
        r'^.+_(\d{4}-\d{2}-\d{2})_session_\d+\.json$',
        caseSensitive: false,
      );
      Set<DateTime> foundDates = {};
      for (final item in items) {
        debugPrint('  - ${item.path}');
        final name = item.path.split('/').last;
        final match = sessionDateRegex.firstMatch(name);
        if (match != null) {
          final dateStr = match.group(1)!;
          debugPrint('    ✓ Matched date: $dateStr');
          try {
            final date = DateTime.parse(dateStr);
            final normalizedDate = DateTime(date.year, date.month, date.day);
            foundDates.add(normalizedDate);
            debugPrint('    ✓ Added normalized date: $normalizedDate');
          } catch (e) {
            debugPrint('    ✗ Failed to parse date: $e');
          }
        } else {
          debugPrint('    ✗ No regex match for: $name');
        }
      }
      debugPrint(
        '📅 Found ${foundDates.length} unique dates with session files: $foundDates',
      );
      setState(() {
        _fileDates = foundDates;
        debugPrint(
          '📅 _fileDates updated with ${_fileDates.length} dates: $_fileDates',
        );
      });
    } catch (e, stack) {
      debugPrint('Error listing S3 session files: $e');
      debugPrint('Stack trace: $stack');
    }
  }

  // --- Caching helpers for last 7 days summary ---
  // Bump this whenever the cache schema changes so old stale caches are ignored.
  static const String _kCacheVersion = 'v2';

  Future<void> _cacheLast7DaysSummary(
    List<Map<String, dynamic>> summaryData,
    List<String> fileNames,
    String athleteId,
    String latestDate,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('last7DaysSummaryData_$athleteId', jsonEncode(summaryData));
    prefs.setStringList('last7DaysFileNames_$athleteId', fileNames);
    // Store the most recent session date (not today) so we can detect new sessions
    prefs.setString('last7DaysSummaryDate_$athleteId', latestDate);
    prefs.setString('last7DaysCacheVersion_$athleteId', _kCacheVersion);
  }

  /// Returns the cached data and the latest session date string it was built from,
  /// or null if no valid cache exists.
  Future<({List<Map<String, dynamic>> summaryData, List<String> fileNames, String latestDate})?> _readCache(String athleteId) async {
    final prefs = await SharedPreferences.getInstance();
    // Invalidate if the cache was written by an older code version
    final version = prefs.getString('last7DaysCacheVersion_$athleteId');
    if (version != _kCacheVersion) {
      debugPrint('[Insights] Cache version mismatch ($version != $_kCacheVersion). Invalidating.');
      return null;
    }
    final cachedDate = prefs.getString('last7DaysSummaryDate_$athleteId');
    final summaryJson = prefs.getString('last7DaysSummaryData_$athleteId');
    final fileNames = prefs.getStringList('last7DaysFileNames_$athleteId');
    if (cachedDate != null && summaryJson != null && fileNames != null) {
      return (
        summaryData: List<Map<String, dynamic>>.from(jsonDecode(summaryJson)),
        fileNames: fileNames,
        latestDate: cachedDate,
      );
    }
    return null;
  }

  Future<void> _loadLast7DaysSummary(String athId) async {
    setState(() { isLoadingSummary = true; });
    // Clear stale in-memory data before anything else
    last7DaysSummaryData = null;
    last7DaysFileNames = null;

    // Resolve athleteId — for an athlete user, always use their own userId
    final userType = ref.read(userProfileProvider).userType;
    final authUserId = ref.read(authProvider).userId;
    final athleteId = userType == 'athlete' ? authUserId : athId;
    if (athleteId == null || athleteId.isEmpty) {
      debugPrint('[Insights] athleteId is null, aborting summary load.');
      setState(() { isLoadingSummary = false; });
      return;
    }

    // --- 1. Cheap S3 list to discover available session dates ---
    debugPrint('[Insights] Listing S3 files for $athleteId...');
    final result = await Amplify.Storage.list(
      path: StoragePath.fromString('public/$athleteId/trim_export'),
    ).result;
    final items = result.items;
    // Use the same strict regex as the calendar scan so we only pick up real
    // session files: {anything}_YYYY-MM-DD_session_{timestamp}.json
    final sessionFileRegex = RegExp(
      r'^.+_(\d{4}-\d{2}-\d{2})_session_(\d+)\.json$',
      caseSensitive: false,
    );
    // date → list of all matching S3 paths on that date (keeps all sessions per day)
    final Map<String, List<String>> dateToFiles = {};
    for (final item in items) {
      final name = item.path.split('/').last;
      final match = sessionFileRegex.firstMatch(name);
      if (match != null) {
        final dateStr = match.group(1)!;
        dateToFiles.putIfAbsent(dateStr, () => []).add(item.path);
        debugPrint('[Insights] Found session file: $name (date=$dateStr)');
      }
    }

    // Sort each date's files by timestamp descending so [0] is the latest
    for (final paths in dateToFiles.values) {
      paths.sort((a, b) => b.compareTo(a));
    }

    final sortedDates = dateToFiles.keys.toList()..sort((a, b) => b.compareTo(a));
    final last7Dates = sortedDates.take(7).toList();

    debugPrint('[Insights] Found ${sortedDates.length} unique session dates, taking up to 7.');

    if (last7Dates.isEmpty) {
      debugPrint('[Insights] No session files found on S3.');
      setState(() { isLoadingSummary = false; });
      return;
    }

    final latestS3Date = last7Dates.first; // most recent session date on S3

    // --- 2. Read existing cache and build a set of already-cached filenames ---
    final cached = await _readCache(athleteId);
    final cachedFileSet = cached != null ? cached.fileNames.toSet() : <String>{};

    // --- 3. Diff: find every S3 file in the last 7 dates that isn't cached yet ---
    // Start result from the cache, then append anything missing.
    // We rebuild in date-descending order so the final list is always sorted.
    List<Map<String, dynamic>> newSummaryData = [];
    List<String> newFileNames = [];

    // Helper: download one S3 file and append parsed result to the output lists.
    Future<void> downloadFile(String filePath) async {
      final fileName = filePath.split('/').last;
      debugPrint('[Insights]   ↓ downloading $fileName');
      final dl = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(filePath),
      ).result;
      final sessionData = jsonDecode(String.fromCharCodes(dl.bytes)) as Map<String, dynamic>;
      newSummaryData.add(_parseSessionFileToSummary(sessionData));
      newFileNames.add(fileName);
    }

    // Walk the 7 most-recent S3 dates newest-first.
    // For each date, use cached entries if all its files are already cached,
    // otherwise re-download that date's files fresh.
    for (final date in last7Dates) {
      final s3Paths = dateToFiles[date]!; // already sorted newest-first
      final s3FileNames = s3Paths.map((p) => p.split('/').last).toSet();

      // Check if every S3 file for this date is already in the cache
      final allCached = s3FileNames.every((fn) => cachedFileSet.contains(fn));

      if (allCached && cached != null) {
        // Reuse the cached entries for this date (in original order)
        for (int i = 0; i < cached.fileNames.length; i++) {
          final cachedDate = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(cached.fileNames[i])?.group(1);
          if (cachedDate == date) {
            newSummaryData.add(cached.summaryData[i]);
            newFileNames.add(cached.fileNames[i]);
          }
        }
        debugPrint('[Insights] Date $date: all ${s3FileNames.length} file(s) served from cache.');
      } else {
        // At least one file for this date is new — re-download the whole date
        debugPrint('[Insights] Date $date: ${s3FileNames.difference(cachedFileSet).length} new file(s), downloading...');
        for (final filePath in s3Paths) {
          await downloadFile(filePath);
        }
      }
    }

    // --- 4. Update state and persist cache ---
    last7DaysSummaryData = newSummaryData;
    last7DaysFileNames = newFileNames;
    await _cacheLast7DaysSummary(newSummaryData, newFileNames, athleteId, latestS3Date);
    debugPrint('[Insights] Finished loading last 7 days summary (${newSummaryData.length} sessions).');
    setState(() { isLoadingSummary = false; });
  }

  Future<void> _loadCalendarDateSummary(DateTime date) async {
    setState(() {
      isLoadingCalendar = true;
    });
    print('[Insights] Loading calendar date summary for $date...');
    final userId = ref.read(authProvider).userId;
    if (userId == null || userId.isEmpty) {
      debugPrint('[Insights] User ID is null, aborting calendar summary load.');
      setState(() {
        isLoadingCalendar = false;
      });
      return;
    }
    final dateStr = date.toIso8601String().substring(0, 10);
    final result =
        await Amplify.Storage.list(
          path: StoragePath.fromString('public/$userId/trim_export'),
        ).result;
    final items = result.items;
    final matchingFiles =
        items.where((item) {
          final name = item.path.split('/').last;
          return name.endsWith('.json') && name.contains(dateStr);
        }).toList();
    calendarDateSummaryData = [];
    calendarDateFileNames = [];
    int fileCount = 0;
    for (final file in matchingFiles) {
      debugPrint(
        '[Insights] Downloading calendar file ($fileCount/${matchingFiles.length}): ${file.path.split('/').last}',
      );
      final downloadResult =
          await Amplify.Storage.downloadData(
            path: StoragePath.fromString(file.path),
          ).result;
      final content = String.fromCharCodes(downloadResult.bytes);
      debugPrint(
        '[Insights] Downloaded calendar file: ${file.path.split('/').last}',
      );
      final sessionData = jsonDecode(content) as Map<String, dynamic>;
      final summaryData = _parseSessionFileToSummary(sessionData);
      calendarDateSummaryData!.add(summaryData);
      calendarDateFileNames!.add(file.path.split('/').last);
      fileCount++;
    }
    print('[Insights] Finished loading calendar date summary.');
    setState(() {
      isLoadingCalendar = false;
    });
  }

  // Helper to get athlete full name
  String getAthleteFullNameSync() {
    final userType = ref.read(userProfileProvider).userType;
    final athletes = ref.read(athleteRosterProvider).athletes;
    if (userType == 'athlete') {
      final athlete = athletes.isNotEmpty ? athletes.first : null;
      return athlete?.name ?? 'My Data';
    } else {
      final selected = athletes.where((a) => a.id == _selectedAthleteId).firstOrNull;
      return selected?.name ?? '';
    }
  }

  @override
  void initState() {
    super.initState();
    _scanS3FilesForCalendar();
    // Defer the first data load until after the first frame so ref is available
    WidgetsBinding.instance.addPostFrameCallback((_) => _initFromProviders());
  }

  /// Replaces _initAthletePicker — reads userId / userType from providers.
  Future<void> _initFromProviders() async {
    final profile  = ref.read(userProfileProvider);
    final authState = ref.read(authProvider);
    final userId   = authState.userId;
    if (userId == null || userId.isEmpty) return;

    final userType = profile.userType;
    if (userType == 'athlete') {
      setState(() => _selectedAthleteId = userId);
      await _loadLast7DaysSummary(userId);
    } else {
      // Wait for roster to load, then pick the first athlete
      final rosterState = ref.read(athleteRosterProvider);
      final athletes    = rosterState.athletes;
      if (athletes.isNotEmpty) {
        final firstId = athletes.first.id;
        setState(() => _selectedAthleteId = firstId);
        await _loadLast7DaysSummary(firstId);
      }
    }
  }

  // Future<void> _loadLast7DaysSummaryForAthlete(String athleteId) async {
  //   setState(() { isLoadingSummary = true; });
  //   final result = await Amplify.Storage.list(
  //     path: StoragePath.fromString('public/$athleteId/trim_export'),
  //   ).result;
  //   final items = result.items;
  //   final sessionDateRegex = RegExp(r'(\d{4}-\d{2}-\d{2})');
  //   final Map<String, String> dateToFile = {};
  //   for (final item in items) {
  //     final name = item.path.split('/').last;
  //     final match = sessionDateRegex.firstMatch(name);
  //     if (match != null) {
  //       dateToFile[match.group(1)!] = item.path;
  //     }
  //   }
  //   final sortedDates = dateToFile.keys.toList()..sort((a, b) => b.compareTo(a));
  //   final last7Dates = sortedDates.take(7);
  //   last7DaysSummaryData = [];
  //   last7DaysFileNames = [];
  //   for (final date in last7Dates) {
  //     final filePath = dateToFile[date]!;
  //     final downloadResult = await Amplify.Storage.downloadData(
  //       path: StoragePath.fromString(filePath),
  //     ).result;
  //     final content = String.fromCharCodes(downloadResult.bytes);
  //     final sessionData = jsonDecode(content) as Map<String, dynamic>;
  //     final summaryData = _parseSessionFileToSummary(sessionData);
  //     last7DaysSummaryData!.add(summaryData);
  //     last7DaysFileNames!.add(filePath.split('/').last);
  //   }
  //   setState(() { isLoadingSummary = false; });
  // }

  void _onSelectAthlete(String athleteId) async {
    setState(() {
      _selectedAthleteId = athleteId;
    });
    await _loadLast7DaysSummary(athleteId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.all(0.0),
              child: Column(
                children: [
                  wirePanel(
                    width:
                        !kIsWeb
                            ? MediaQuery.of(context).size.width
                            : MediaQuery.of(context).size.width * 0.7,
                    height: MediaQuery.of(context).size.height * 0.06,
                    border: Border.all(color: Colors.transparent, width: 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        const SizedBox(width: 12),
                        Text(
                          'Insights',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Spacer(),
                        if (insightView)
                          wirePanel(
                            padding: EdgeInsets.all(4),
                            border: Border.all(
                              color: Colors.transparent,
                              width: 0,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            color: AppColors.gray3.withOpacity(0.7),
                            child: Row(
                              children: [
                                wirePanel(
                                  color:
                                      simpleView
                                          ? Colors.white
                                          : AppColors.gray3.withOpacity(0.5),
                                  border: Border.all(
                                    color: Colors.transparent,
                                    width: 0,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  child: IconButton(
                                    onPressed:
                                        () => setState(() => simpleView = true),
                                    icon: Icon(
                                      Icons.line_weight_outlined,
                                      color:
                                          simpleView
                                              ? Colors.blue
                                              : AppColors.gray1,
                                      size: 28,
                                    ),
                                    tooltip: 'Simple View',
                                  ),
                                ),
                                const SizedBox(width: 2),
                                wirePanel(
                                  color:
                                      !simpleView
                                          ? Colors.white
                                          : AppColors.gray3.withOpacity(0.5),
                                  border: Border.all(
                                    color: Colors.transparent,
                                    width: 0,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  child: IconButton(
                                    onPressed:
                                        () =>
                                            setState(() => simpleView = false),
                                    icon: Icon(
                                      Icons.calendar_month_outlined,
                                      color:
                                          !simpleView
                                              ? Colors.blue
                                              : AppColors.gray1,
                                      size: 28,
                                    ),
                                    tooltip: 'Calendar View',
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      wirePanel(
                        width:
                            kIsWeb
                                ? MediaQuery.of(context).size.width * 0.4
                                : MediaQuery.of(context).size.width * 0.8,
                        padding: EdgeInsets.all(4),
                        border: Border.all(color: Colors.transparent, width: 0),
                        borderRadius: BorderRadius.circular(22),
                        color: AppColors.transparent,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Expanded(
                              child: wirePanel(
                                width:
                                    kIsWeb
                                        ? MediaQuery.of(context).size.width *
                                            0.2
                                        : MediaQuery.of(context).size.width *
                                            0.4,
                                color: AppColors.gray3.withOpacity(0.0),
                                border: Border.all(
                                  color: Colors.transparent,
                                  width: 0,
                                ),
                                borderRadius: BorderRadius.circular(0),
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    backgroundColor:
                                        insightView
                                            ? Colors.white
                                            : AppColors.gray3,
                                  ),
                                  onPressed:
                                      () => setState(() => insightView = true),
                                  child: Text(
                                    'Recent Activity',
                                    style: TextStyle(
                                      color:
                                          insightView
                                              ? Colors.blue
                                              : AppColors.gray1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: wirePanel(
                                width:
                                    kIsWeb
                                        ? MediaQuery.of(context).size.width *
                                            0.2
                                        : MediaQuery.of(context).size.width *
                                            0.4,
                                border: Border.all(
                                  color: Colors.transparent,
                                  width: 0,
                                ),
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    backgroundColor:
                                        !insightView
                                            ? Colors.white
                                            : AppColors.gray3,
                                  ),
                                  onPressed:
                                      () => setState(() => insightView = false),
                                  child: Text(
                                    'Drills',
                                    style: TextStyle(
                                      color:
                                          !insightView
                                              ? Colors.blue
                                              : AppColors.gray1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child:
                          insightView
                              ? simpleView
                                  ? _buildSummaryView(context) // Last 7 days
                                  : _buildCalendarView(
                                    context,
                                  ) // Calendar-picked date
                              : _buildDrillsView(context),
                    ),
                  ),
                ],
              ),
            ),
            // Expandable FAB
            Positioned(
              right: 32,
              bottom: 75.h.clamp(75, 120),
              child: _InsightsFab(
                buttons: [
                  InsightsFabButton(
                    icon: Icons.content_cut,
                    label: 'Trim',
                    color: const Color(0xFF0093FF),
                    onTap: () async {
                      await Navigator.of(context).push(
                        PageRouteBuilder(
                          pageBuilder: (context, animation, secondaryAnimation) =>
                              ManualTrimInsightSessionPage(),
                          transitionsBuilder: (context, animation, secondaryAnimation, child) {
                            const begin = Offset(0.0, 0.08);
                            const end = Offset.zero;
                            const curve = Curves.easeInOutCubic;
                            final tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
                            final fadeTween = Tween<double>(begin: 0.0, end: 1.0).chain(CurveTween(curve: curve));
                            return SlideTransition(
                              position: animation.drive(tween),
                              child: FadeTransition(opacity: animation.drive(fadeTween), child: child),
                            );
                          },
                          transitionDuration: const Duration(milliseconds: 500),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            // Floating pill nav bar (bottom on mobile, left on web)
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color.fromARGB(0, 255, 255, 255).withOpacity(0),
                ),
                child: CustomNavBar(selectedIndex: 0),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryView(BuildContext context) {
    final Map<String, List<Map<String, dynamic>>> dateToSessions = {};
    final Map<String, String> dateToFileName = {};
    if (last7DaysSummaryData != null && last7DaysFileNames != null) {
      for (int i = 0; i < last7DaysSummaryData!.length; i++) {
        final fileName = last7DaysFileNames![i];
        final dateMatch = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(fileName);
        if (dateMatch != null) {
          final dateStr = dateMatch.group(1)!;
          dateToSessions
              .putIfAbsent(dateStr, () => [])
              .add(last7DaysSummaryData![i]);
          dateToFileName[dateStr] = fileName;
        }
      }
    }
    final sortedDates =
        dateToSessions.keys.toList()..sort((a, b) => b.compareTo(a));
    final last7Dates = sortedDates.take(7).toList();
    return wirePanel(
      border: Border.all(color: Colors.transparent, width: 0),
      width:
          !kIsWeb
              ? MediaQuery.of(context).size.width
              : MediaQuery.of(context).size.width * 0.7,
      height: MediaQuery.of(context).size.height,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Athlete picker UI
            Builder(builder: (context) {
              final rosterState = ref.watch(athleteRosterProvider);
              final athletes    = rosterState.athletes;
              final userType    = ref.watch(userProfileProvider).userType;
              final isCoach     = userType == 'coach' || userType == 'team';
              if (athletes.isEmpty || !isCoach) return const SizedBox.shrink();
              final selectedName = athletes
                  .where((a) => a.id == _selectedAthleteId)
                  .firstOrNull
                  ?.name ?? '';
              return Row(
                children: [
                  IconButton(
                    key: _athleteIconKey,
                    tooltip: 'Select Athlete',
                    icon: const Icon(
                      Icons.person,
                      color: Colors.amber,
                      size: 26,
                    ),
                    onPressed: () async {
                      final RenderBox button =
                          _athleteIconKey.currentContext!.findRenderObject()
                              as RenderBox;
                      final RenderBox overlay =
                          Overlay.of(context).context.findRenderObject()
                              as RenderBox;
                      final Offset buttonPosition = button.localToGlobal(
                        Offset.zero,
                        ancestor: overlay,
                      );
                      final Size buttonSize = button.size;
                      final RelativeRect position = RelativeRect.fromRect(
                        Rect.fromLTWH(
                          buttonPosition.dx,
                          buttonPosition.dy + buttonSize.height,
                          buttonSize.width,
                          0,
                        ),
                        Offset.zero & overlay.size,
                      );
                      final selected = await showMenu<String>(
                        context: context,
                        position: position,
                        items: athletes
                            .map(
                              (athlete) => PopupMenuItem<String>(
                                value: athlete.id,
                                child: Text(athlete.name),
                              ),
                            )
                            .toList(),
                      );
                      if (selected != null) _onSelectAthlete(selected);
                    },
                  ),
                  Text(
                    selectedName,
                    style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
                  ),
                ],
              );
            }),
            if (isLoadingSummary) ...[
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Downloading 7 days session summary...'),
                  ],
                ),
              ),
            ] else ...[
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  'Past 7 Days',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.purple,
                  ),
                ),
              ),
              for (final dateStr in last7Dates)
                Builder(
                  builder: (context) {
                    final sessions = dateToSessions[dateStr]!;
                    final randomIndex =
                        sessions.length > 1
                            ? (DateTime.now().millisecondsSinceEpoch %
                                sessions.length)
                            : 0;
                    final sessionData = sessions[randomIndex];
                    final fileName = dateToFileName[dateStr];
                    return _SessionDataContainer(
                      sessionJsonData: sessionData,
                      fileIndex: randomIndex,
                      fileName: fileName,
                      athleteId: _selectedAthleteId,
                    );
                  },
                ),
              if (last7Dates.isEmpty)
                const Center(
                  child: Text('Session data is currently unavailable'),
                ),
              SizedBox(height: MediaQuery.of(context).size.height * 0.3),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarPicker(BuildContext context) {
    return GestureDetector(
      onTap: _showInsightsCalendarPopup,
      child: wirePanel(
        width: MediaQuery.of(context).size.width * 0.6,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderRadius: BorderRadius.circular(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today, size: 22, color: AppColors.primary2),
            const SizedBox(width: 8),
            Text(
              selectedInsightsDate != null
                  ? selectedInsightsDate!
                      .toLocal()
                      .toIso8601String()
                      .split('T')
                      .first
                  : 'Select Date',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color:
                    selectedInsightsDate != null
                        ? AppColors.primary2
                        : Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showInsightsCalendarPopup() async {
    final int currentYear = DateTime.now().year;
    DateTime focusedDay =
        selectedInsightsDate ??
        DateTime(currentYear, DateTime.now().month, DateTime.now().day);

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: AppColors.gray1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Container(
            padding: const EdgeInsets.all(16),
            constraints: BoxConstraints(maxWidth: 400, maxHeight: 500),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Select Session Date',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: TableCalendar(
                      firstDay: DateTime(currentYear - 5, 1, 1),
                      lastDay: DateTime(currentYear + 1, 12, 31),
                      focusedDay: focusedDay,
                      calendarFormat: CalendarFormat.month,
                      daysOfWeekHeight: 24,
                      selectedDayPredicate:
                          (day) =>
                              selectedInsightsDate != null &&
                              day.year == selectedInsightsDate!.year &&
                              day.month == selectedInsightsDate!.month &&
                              day.day == selectedInsightsDate!.day,
                      onDaySelected: (selectedDay, focusedDay) async {
                        final normalizedDate = DateTime(
                          selectedDay.year,
                          selectedDay.month,
                          selectedDay.day,
                        );
                        if (_fileDates.contains(normalizedDate)) {
                          setState(() {
                            selectedInsightsDate = selectedDay;
                          });
                          await _loadCalendarDateSummary(selectedDay);
                          Navigator.of(context).pop();
                        }
                      },
                      calendarStyle: CalendarStyle(
                        todayDecoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        selectedDecoration: BoxDecoration(
                          border: Border.all(
                            color: AppColors.primary,
                            width: 2,
                          ),
                          color: Colors.blue,
                          shape: BoxShape.circle,
                        ),
                        selectedTextStyle: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        defaultTextStyle: TextStyle(color: Colors.white),
                        weekendTextStyle: TextStyle(color: AppColors.primary),
                        outsideTextStyle: TextStyle(color: Colors.grey),
                        disabledTextStyle: TextStyle(
                          color: Colors.grey.withOpacity(0.5),
                        ),
                      ),
                      daysOfWeekStyle: DaysOfWeekStyle(
                        weekendStyle: TextStyle(
                          color: AppColors.primary,
                          fontSize: 14,
                        ),
                        weekdayStyle: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      headerStyle: HeaderStyle(
                        formatButtonVisible: false,
                        titleCentered: true,
                        titleTextStyle: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                        leftChevronIcon: Icon(
                          Icons.chevron_left,
                          color: AppColors.primary,
                        ),
                        rightChevronIcon: Icon(
                          Icons.chevron_right,
                          color: AppColors.primary,
                        ),
                      ),
                      calendarBuilders: CalendarBuilders(
                        markerBuilder: (context, date, events) {
                          final normalizedDate = DateTime(
                            date.year,
                            date.month,
                            date.day,
                          );
                          final hasSession = _fileDates.contains(
                            normalizedDate,
                          );
                          if (hasSession) {
                            return Positioned(
                              bottom: 4,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: Colors.blue,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            );
                          }
                          return null;
                        },
                      ),
                      enabledDayPredicate: (day) {
                        final normalizedDate = DateTime(
                          day.year,
                          day.month,
                          day.day,
                        );
                        return _fileDates.contains(normalizedDate);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCalendarView(BuildContext context) {
    if (isLoadingCalendar) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Loading calendar session summaries...'),
          ],
        ),
      );
    }
    return wirePanel(
      border: Border.all(color: Colors.transparent, width: 0),
      width:
          !kIsWeb
              ? MediaQuery.of(context).size.width
              : MediaQuery.of(context).size.width * 0.7,
      height: MediaQuery.of(context).size.height * 0.837,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 12.0,
                horizontal: 8.0,
              ),
              child: _buildCalendarPicker(context),
            ),
            SizedBox(height: 16),
            if (selectedInsightsDate != null &&
                calendarDateSummaryData != null &&
                calendarDateSummaryData!.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Session Summary - ${selectedInsightsDate!.toLocal().toIso8601String().split('T').first}',
                    style: TextStyle(
                      fontSize: 18.sp.clamp(18, 22),
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  SizedBox(height: 8),
                  for (int i = 0; i < calendarDateSummaryData!.length; i++)
                    _SessionDataContainer(
                      sessionJsonData: calendarDateSummaryData![i],
                      fileIndex: i,
                      fileName:
                          calendarDateFileNames != null &&
                                  i < calendarDateFileNames!.length
                              ? calendarDateFileNames![i]
                              : null,
                      athleteId: _selectedAthleteId,
                    ),
                ],
              )
            else if (selectedInsightsDate != null &&
                (calendarDateSummaryData == null ||
                    calendarDateSummaryData!.isEmpty))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(
                  'No sessions for selected date.',
                  style: TextStyle(
                    fontSize: 16.sp.clamp(16, 20),
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(221, 144, 144, 144),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrillsView(BuildContext context) {
    return wirePanel(
      border: Border.all(color: Colors.transparent, width: 0),
      width:
          !kIsWeb
              ? MediaQuery.of(context).size.width
              : MediaQuery.of(context).size.width * 0.7,
      height: MediaQuery.of(context).size.height * 0.837,
      child: Column(
        children: [
          wirePanel(
            width:
                kIsWeb
                    ? MediaQuery.of(context).size.width * 0.4
                    : MediaQuery.of(context).size.width * 0.98,
            border: Border.all(color: AppColors.transparent, width: 0),
            padding:
                kIsWeb ? const EdgeInsets.all(12) : const EdgeInsets.all(0),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.wblue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(0),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => GpsDashboardPage(),
                  ),
                );
              },
              child: Text(
                "GPS 3.0",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          wirePanel(
            width:
                kIsWeb
                    ? MediaQuery.of(context).size.width * 0.4
                    : MediaQuery.of(context).size.width * 0.98,
            border: Border.all(color: AppColors.transparent, width: 0),
            padding:
                kIsWeb ? const EdgeInsets.all(12) : const EdgeInsets.all(0),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.wblue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(0),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => BoxingsDashboardPage(),
                  ),
                );
              },
              child: Text(
                "Boxing Dashboard",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    selectedInsightsDate = null;
    sessionJsonDataList = null;
    super.dispose();
  }
}

// --- New widget for per-file session data container ---
class _SessionDataContainer extends ConsumerStatefulWidget {
  final Map<String, dynamic> sessionJsonData;
  final int fileIndex;
  final String? fileName;
  final String? athleteId;
  const _SessionDataContainer({
    required this.sessionJsonData,
    required this.fileIndex,
    this.fileName,
    this.athleteId,
    Key? key,
  }) : super(key: key);

  @override
  ConsumerState<_SessionDataContainer> createState() => _SessionDataContainerState();
}

class _SessionDataContainerState extends ConsumerState<_SessionDataContainer> {
  // Helper to get athlete full name — reads directly from providers.
  String getAthleteFullNameSync() {
    final parentState = context.findAncestorStateOfType<_InsightsPageState>();
    final selectedId  = parentState?._selectedAthleteId;
    final userType    = ref.read(userProfileProvider).userType;
    final athletes    = ref.read(athleteRosterProvider).athletes;
    if (userType == 'athlete') {
      return athletes.isNotEmpty ? athletes.first.name : 'My Data';
    } else {
      return athletes.where((a) => a.id == selectedId).firstOrNull?.name ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionJsonData = widget.sessionJsonData;
    final fileName = widget.fileName;
    final athleteId = widget.athleteId;
    print('------------- Building session container for file -------------');
    if (fileName != null) {
      debugPrint('Loaded session file: ' + fileName);
      // print('Session JSON structure: ' + jsonEncode(sessionJsonData));
    }
    // Extract sport name from fileName
    String sportName = '';
    String dateStr = '';
    if (fileName != null) {
      final fileMatch = RegExp(
        r'^[^_]+_([^_]+)_\d{4}-\d{2}-\d{2}_session_\d+\.json$',
      ).firstMatch(fileName);
      final dateMatch = RegExp(
        r'_(\d{4}-\d{2}-\d{2})_session_\d+\.json$',
      ).firstMatch(fileName);
      if (fileMatch != null) {
        sportName = fileMatch.group(1) ?? '';
      }
      if (dateMatch != null) {
        dateStr = dateMatch.group(1) ?? '';
      }
      debugPrint('Extracted sport name: $sportName, date: $dateStr from file name');
    }
    String sportLabel = '';
    if (sessionJsonData['tracks'] is List &&
        (sessionJsonData['tracks'] as List).isNotEmpty) {
      final tracks = sessionJsonData['tracks'] as List;
      for (final track in tracks) {
        if (track is Map<String, dynamic> &&
            track['data'] is List &&
            (track['data'] as List).isNotEmpty) {
          final firstRow = (track['data'] as List).first;
          if (firstRow is Map<String, dynamic> &&
              firstRow.containsKey('sport') &&
              (firstRow['sport'] as String?)?.trim().isNotEmpty == true) {
            sportLabel = (firstRow['sport'] as String).trim();
            break;
          }
        }
      }
    }
    if (sportLabel.isEmpty && fileName != null) {
      final match = RegExp(r'^([a-zA-Z0-9_-]+)_').firstMatch(fileName);
      if (match != null) {
        sportLabel = match.group(1) ?? '';
      }
    }
    if (sessionJsonData.containsKey('tracks') &&
        sessionJsonData['tracks'] is List) {
      final List<dynamic> tracks = sessionJsonData['tracks'];
      // Flatten all data
      final List<Map<String, dynamic>> allRows = [
        for (final track in tracks)
          if (track is Map<String, dynamic> && track['data'] is List)
            ...List<Map<String, dynamic>>.from(track['data']),
      ];
      if (allRows.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            'No valid session data found in file.',
            style: TextStyle(color: Colors.grey),
          ),
        );
      }

      // Sort combined rows and compute combined summary
      allRows.sort((a, b) {
        final sa =
            (a['seconds'] is num) ? (a['seconds'] as num).toDouble() : 0.0;
        final sb =
            (b['seconds'] is num) ? (b['seconds'] as num).toDouble() : 0.0;
        return sa.compareTo(sb);
      });
      final coreStats = SummaryStats.getCoreStats(allRows);

      // Valid tracks list for the carousel
      final validTracks =
          tracks
              .where(
                (t) =>
                    t is Map<String, dynamic> &&
                    (t['data'] is List) &&
                    (t['data'] as List).isNotEmpty,
              )
              .toList();

      return SmallCenteredPanel(
        width: kIsWeb ? MediaQuery.of(context).size.width * 0.6: MediaQuery.of(context).size.width * 0.95,
        height: kIsWeb ? MediaQuery.of(context).size.height * 0.16 : MediaQuery.of(context).size.height * 0.17,
        margin: EdgeInsets.all(8),
        padding: EdgeInsets.all(8),
        // boxShadow: BoxShadow(
        //   color: AppColors.orange.withOpacity(0.6),
        //   blurRadius: 0,
        //   offset: Offset(-5, 0), // vertical offset
        // ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () {
                final athleteFullName = getAthleteFullNameSync();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) => DetailedinsightPage(
                          tracks: validTracks.cast<Map<String, dynamic>>(),
                          summaryStats: coreStats,
                          fileName: fileName,
                          athleteId: athleteId,
                          athleteFullName: athleteFullName,
                        ),
                  ),
                );
              },
              child: wirePanel(
                margin: const EdgeInsets.all(0),
                padding: const EdgeInsets.all(0),
                border: Border.all(color: Colors.transparent, width: 0),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (fileName != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '• $sportName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                    color: Colors.black87,
                                    fontSize: 13,
                                  ),
                                  softWrap: true,
                                  overflow: TextOverflow.visible,
                                ),
                                Text(
                                  '  $dateStr',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w400,
                                    color: Colors.grey[800],
                                    fontSize: 13,
                                  ),
                                  softWrap: true,
                                  overflow: TextOverflow.visible,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_outward_outlined,
                          size: 18,
                          color: Colors.grey[700],
                        ),
                      ],
                    ),
                    // Divider(),
                    SizedBox(height: 8),
                    Padding(
                      padding:  EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (
                            int i = 0;
                            i < coreStats.entries.length - 1;
                            i += 1
                          )
                            wirePanel(
                              margin: const EdgeInsets.all(0),
                              border: Border.all(
                                color: Colors.transparent,
                                width: 0,
                              ),
                              width:
                                  kIsWeb
                                      ? MediaQuery.of(context).size.width * 0.15
                                      : MediaQuery.of(context).size.width *
                                          0.280,
                              child: StatCell(
                                label: coreStats.entries.elementAt(i).key,
                                value: coreStats.entries.elementAt(i).value,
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
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Text(
        'No valid session data found in file.',
        style: TextStyle(color: Colors.grey),
      ),
    );
  }
}

// Reusable chart widget to deduplicate chart rendering between dropdown and dialog
class _TrimChart extends StatefulWidget {
  final List<Map<String, dynamic>> data;
  const _TrimChart({required this.data});

  @override
  State<_TrimChart> createState() => _TrimChartState();
}

class _TrimChartState extends State<_TrimChart> {
  bool _showVelocity = true;
  bool _showAcceleration = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter buttons
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilterChip(
              label: const Text('Velocity'),
              selected: _showVelocity,
              onSelected: (value) => setState(() => _showVelocity = value),
              selectedColor: const Color.fromARGB(
                255,
                0,
                145,
                255,
              ).withOpacity(0.3),
              checkmarkColor: Colors.white,
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('Acceleration'),
              selected: _showAcceleration,
              onSelected: (value) => setState(() => _showAcceleration = value),
              selectedColor: const Color.fromARGB(
                255,
                255,
                0,
                0,
              ).withOpacity(0.3),
              checkmarkColor: Colors.white,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Custom painted chart
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.black3,
              borderRadius: BorderRadius.circular(6),
            ),
            padding: const EdgeInsets.all(16),
            child: CustomPaint(
              size: const Size(double.infinity, double.infinity),
              painter: InsightsChartPainter(
                data: widget.data,
                showVelocity: _showVelocity,
                showAcceleration: _showAcceleration,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class InsightsChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> data;
  final bool showVelocity;
  final bool showAcceleration;

  InsightsChartPainter({
    required this.data,
    required this.showVelocity,
    required this.showAcceleration,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    // Calculate bounds
    double minSeconds = double.infinity;
    double maxSeconds = double.negativeInfinity;
    double maxVelocity = 0;
    double maxAcceleration = 0;
    double minAcceleration = 0;

    for (final point in data) {
      final seconds = (point['seconds'] as num?)?.toDouble() ?? 0.0;
      final velocity = (point['velocity'] as num?)?.toDouble() ?? 0.0;
      final acceleration = (point['acceleration'] as num?)?.toDouble() ?? 0.0;

      if (seconds < minSeconds) minSeconds = seconds;
      if (seconds > maxSeconds) maxSeconds = seconds;
      if (velocity > maxVelocity) maxVelocity = velocity;
      if (acceleration > maxAcceleration) maxAcceleration = acceleration;
      if (acceleration < minAcceleration) minAcceleration = acceleration;
    }

    // Clamp velocity range
    maxVelocity = maxVelocity.clamp(10.0, 35.0);

    // Use absolute max for acceleration to keep zero centered
    final absMaxAccel = [
      maxAcceleration.abs(),
      minAcceleration.abs(),
    ].reduce((a, b) => a > b ? a : b);
    maxAcceleration = absMaxAccel;
    minAcceleration = -absMaxAccel;

    final range = maxSeconds - minSeconds;
    if (range <= 0) return;

    // Draw area for axes and labels
    const leftMargin = 50.0;
    const rightMargin = 50.0;
    const bottomMargin = 30.0;
    const topMargin = 10.0;

    final chartWidth = size.width - leftMargin - rightMargin;
    final chartHeight = size.height - topMargin - bottomMargin;
    final chartLeft = leftMargin;
    final chartTop = topMargin;

    // When both are enabled, use different vertical regions
    // Velocity uses top 45% of chart, acceleration uses bottom 45% (with 10% gap in middle)
    final bothEnabled = showVelocity && showAcceleration;

    // Draw velocity data if enabled
    if (showVelocity) {
      final velocityPath = Path();
      bool pathStarted = false;

      for (int i = 0; i < data.length; i++) {
        final point = data[i];
        final seconds = (point['seconds'] as num?)?.toDouble() ?? 0.0;
        final velocity = (point['velocity'] as num?)?.toDouble() ?? 0.0;

        final x = chartLeft + ((seconds - minSeconds) / range) * chartWidth;

        double y;
        if (bothEnabled) {
          // Use top 45% of the chart for velocity
          final velocityHeight = chartHeight * 0.45;
          y =
              chartTop +
              velocityHeight -
              (velocity / maxVelocity) * velocityHeight;
        } else {
          // Use full height when alone
          y = chartTop + chartHeight - (velocity / maxVelocity) * chartHeight;
        }

        if (!pathStarted) {
          if (bothEnabled) {
            velocityPath.moveTo(x, chartTop + chartHeight * 0.45);
          } else {
            velocityPath.moveTo(x, chartTop + chartHeight);
          }
          velocityPath.lineTo(x, y);
          pathStarted = true;
        } else {
          velocityPath.lineTo(x, y);
        }
      }

      // Close the path
      if (pathStarted && data.isNotEmpty) {
        final lastSeconds = (data.last['seconds'] as num?)?.toDouble() ?? 0.0;
        final lastX =
            chartLeft + ((lastSeconds - minSeconds) / range) * chartWidth;
        if (bothEnabled) {
          velocityPath.lineTo(lastX, chartTop + chartHeight * 0.45);
        } else {
          velocityPath.lineTo(lastX, chartTop + chartHeight);
        }
        velocityPath.close();
      }

      final velocityPaint =
          Paint()
            ..color = const Color.fromARGB(255, 0, 145, 255).withOpacity(0.6)
            ..style = PaintingStyle.fill;
      canvas.drawPath(velocityPath, velocityPaint);
    }

    // Draw acceleration data if enabled
    if (showAcceleration) {
      final accelPath = Path();
      final accelPositivePath = Path();
      final accelNegativePath = Path();
      bool pathStarted = false;
      bool posPathStarted = false;
      bool negPathStarted = false;

      // Zero line position
      final zeroY =
          bothEnabled
              ? chartTop +
                  chartHeight * 0.55 +
                  (chartHeight * 0.45 / 2) // Middle of bottom 45%
              : chartTop + chartHeight / 2; // Middle of full height

      for (int i = 0; i < data.length; i++) {
        final point = data[i];
        final seconds = (point['seconds'] as num?)?.toDouble() ?? 0.0;
        final acceleration = (point['acceleration'] as num?)?.toDouble() ?? 0.0;

        final x = chartLeft + ((seconds - minSeconds) / range) * chartWidth;

        double y;
        if (bothEnabled) {
          // Use bottom 45% of the chart for acceleration, centered at zero
          final accelHeight = chartHeight * 0.45;
          final accelTop = chartTop + chartHeight * 0.55;
          final normalizedAccel = acceleration / maxAcceleration; // -1 to 1
          y =
              accelTop +
              (accelHeight / 2) -
              (normalizedAccel * accelHeight / 2);
        } else {
          // Use full height when alone, centered at zero
          final normalizedAccel = acceleration / maxAcceleration; // -1 to 1
          y =
              chartTop +
              (chartHeight / 2) -
              (normalizedAccel * chartHeight / 2);
        }

        if (!pathStarted) {
          accelPath.moveTo(x, zeroY);
          accelPath.lineTo(x, y);
          pathStarted = true;
        } else {
          accelPath.lineTo(x, y);
        }

        // Separate positive and negative for different colors
        if (acceleration >= 0) {
          if (!posPathStarted) {
            accelPositivePath.moveTo(x, zeroY);
            accelPositivePath.lineTo(x, y);
            posPathStarted = true;
          } else {
            accelPositivePath.lineTo(x, y);
          }
          if (negPathStarted) {
            // Close negative path at zero line
            accelNegativePath.lineTo(x, zeroY);
            negPathStarted = false;
          }
        } else {
          if (!negPathStarted) {
            accelNegativePath.moveTo(x, zeroY);
            accelNegativePath.lineTo(x, y);
            negPathStarted = true;
          } else {
            accelNegativePath.lineTo(x, y);
          }
          if (posPathStarted) {
            // Close positive path at zero line
            accelPositivePath.lineTo(x, zeroY);
            posPathStarted = false;
          }
        }
      }

      // Close the paths
      if (data.isNotEmpty) {
        final lastSeconds = (data.last['seconds'] as num?)?.toDouble() ?? 0.0;
        final lastX =
            chartLeft + ((lastSeconds - minSeconds) / range) * chartWidth;

        if (pathStarted) {
          accelPath.lineTo(lastX, zeroY);
          accelPath.close();
        }
        if (posPathStarted) {
          accelPositivePath.lineTo(lastX, zeroY);
          accelPositivePath.close();
        }
        if (negPathStarted) {
          accelNegativePath.lineTo(lastX, zeroY);
          accelNegativePath.close();
        }
      }

      // Draw positive acceleration (green/red)
      final accelPositivePaint =
          Paint()
            ..color = const Color.fromARGB(255, 0, 255, 0).withOpacity(0.5)
            ..style = PaintingStyle.fill;
      canvas.drawPath(accelPositivePath, accelPositivePaint);

      // Draw negative acceleration (deceleration - orange)
      final accelNegativePaint =
          Paint()
            ..color = const Color.fromARGB(255, 255, 165, 0).withOpacity(0.5)
            ..style = PaintingStyle.fill;
      canvas.drawPath(accelNegativePath, accelNegativePaint);
    }

    // Draw axes
    final axisPaint =
        Paint()
          ..color = Colors.white.withOpacity(0.3)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;

    // X axis (always at bottom)
    canvas.drawLine(
      Offset(chartLeft, chartTop + chartHeight),
      Offset(chartLeft + chartWidth, chartTop + chartHeight),
      axisPaint,
    );

    // Y axis (left side)
    canvas.drawLine(
      Offset(chartLeft, chartTop),
      Offset(chartLeft, chartTop + chartHeight),
      axisPaint,
    );

    // Draw separator line when both are enabled
    if (bothEnabled) {
      final separatorPaint =
          Paint()
            ..color = Colors.white.withOpacity(0.2)
            ..strokeWidth = 1
            ..style = PaintingStyle.stroke;

      // Horizontal line at 45% (between velocity and acceleration)
      canvas.drawLine(
        Offset(chartLeft, chartTop + chartHeight * 0.45),
        Offset(chartLeft + chartWidth, chartTop + chartHeight * 0.45),
        separatorPaint,
      );

      // Zero line for acceleration (middle of bottom 45%)
      final zeroY = chartTop + chartHeight * 0.55 + (chartHeight * 0.45 / 2);
      final zeroPaint =
          Paint()
            ..color = Colors.white.withOpacity(0.4)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(chartLeft, zeroY),
        Offset(chartLeft + chartWidth, zeroY),
        zeroPaint,
      );
    } else if (showAcceleration) {
      // Draw zero line in the middle when only acceleration is shown
      final zeroY = chartTop + chartHeight / 2;
      final zeroPaint =
          Paint()
            ..color = Colors.white.withOpacity(0.4)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(chartLeft, zeroY),
        Offset(chartLeft + chartWidth, zeroY),
        zeroPaint,
      );
    }

    // Draw X axis labels (time in minutes)
    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    final numXLabels = 5;
    for (int i = 0; i <= numXLabels; i++) {
      final seconds = minSeconds + (range * i / numXLabels);
      final minutes = seconds / 60.0;
      final x = chartLeft + (chartWidth * i / numXLabels);

      textPainter.text = TextSpan(
        text: minutes.toStringAsFixed(1),
        style: const TextStyle(color: Colors.white70, fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, chartTop + chartHeight + 5),
      );
    }

    // X axis label
    textPainter.text = const TextSpan(
      text: 'Minutes',
      style: TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.bold,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        chartLeft + chartWidth / 2 - textPainter.width / 2,
        size.height - 10,
      ),
    );

    // Draw Y axis labels
    if (showVelocity) {
      final numYLabels = 5;
      for (int i = 0; i <= numYLabels; i++) {
        final velocity = maxVelocity * i / numYLabels;

        double y;
        if (bothEnabled) {
          // Labels in top 45% region
          final velocityHeight = chartHeight * 0.45;
          y = chartTop + velocityHeight - (velocityHeight * i / numYLabels);
        } else {
          // Labels in full height
          y = chartTop + chartHeight - (chartHeight * i / numYLabels);
        }

        textPainter.text = TextSpan(
          text: velocity.toStringAsFixed(0),
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(chartLeft - textPainter.width - 5, y - textPainter.height / 2),
        );
      }

      // Y axis label (velocity)
      textPainter.text = const TextSpan(
        text: 'km/h',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      );
      textPainter.layout();
      canvas.save();
      if (bothEnabled) {
        // Position in top 45% region
        canvas.translate(
          10,
          chartTop + (chartHeight * 0.45) / 2 + textPainter.width / 2,
        );
      } else {
        canvas.translate(
          10,
          chartTop + chartHeight / 2 + textPainter.width / 2,
        );
      }
      canvas.rotate(-3.14159 / 2);
      textPainter.paint(canvas, Offset.zero);
      canvas.restore();
    }

    // Draw right Y axis labels for acceleration
    if (showAcceleration) {
      final numYLabels = 5;

      for (int i = 0; i <= numYLabels; i++) {
        final accel =
            minAcceleration +
            (maxAcceleration - minAcceleration) * i / numYLabels;

        double y;
        if (bothEnabled) {
          // Labels in bottom 45% region
          final accelHeight = chartHeight * 0.45;
          final accelTop = chartTop + chartHeight * 0.55;
          y = accelTop + accelHeight - (accelHeight * i / numYLabels);
        } else {
          // Labels in full height, centered at zero
          y = chartTop + chartHeight - (chartHeight * i / numYLabels);
        }

        textPainter.text = TextSpan(
          text: accel.toStringAsFixed(1),
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(chartLeft + chartWidth + 5, y - textPainter.height / 2),
        );
      }

      // Right Y axis label (acceleration)
      textPainter.text = const TextSpan(
        text: 'm/s²',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      );
      textPainter.layout();
      canvas.save();
      if (bothEnabled) {
        // Position in bottom 45% region
        final accelTop = chartTop + chartHeight * 0.55;
        final accelHeight = chartHeight * 0.45;
        canvas.translate(
          size.width - 10,
          accelTop + accelHeight / 2 - textPainter.width / 2,
        );
      } else {
        canvas.translate(
          size.width - 10,
          chartTop + chartHeight / 2 - textPainter.width / 2,
        );
      }
      canvas.rotate(3.14159 / 2);
      textPainter.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant InsightsChartPainter oldDelegate) {
    return oldDelegate.data != data ||
        oldDelegate.showVelocity != showVelocity ||
        oldDelegate.showAcceleration != showAcceleration;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Expandable FAB
// ─────────────────────────────────────────────────────────────────────────────

class InsightsFabButton {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  InsightsFabButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}

class _InsightsFab extends StatefulWidget {
  final List<InsightsFabButton> buttons;
  const _InsightsFab({required this.buttons});

  @override
  State<_InsightsFab> createState() => _InsightsFabState();
}

class _InsightsFabState extends State<_InsightsFab> with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      _expanded ? _controller.forward() : _controller.reverse();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 500,
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          ...List.generate(widget.buttons.length, (i) {
            final offset = 70.0 * (i + 1);
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              right: 0,
              bottom: _expanded ? offset : 50,
              curve: Curves.easeInOut,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _expanded ? 1 : 0,
                child: SizedBox(
                  height: 56,
                  child: FloatingActionButton.extended(
                    heroTag: 'insights_fab_${widget.buttons[i].label}',
                    backgroundColor: widget.buttons[i].color,
                    icon: Icon(widget.buttons[i].icon, color: Colors.white),
                    label: Text(
                      widget.buttons[i].label,
                      style: TextStyle(fontSize: 12.sp.clamp(12, 22), color: Colors.white),
                    ),
                    onPressed: () {
                      _toggle();
                      widget.buttons[i].onTap();
                    },
                  ),
                ),
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: SizedBox(
              height: 46.h.clamp(46, 56),
              width: 46.w.clamp(46, 56),
              child: FloatingActionButton(
                heroTag: 'insights_fab_main',
                onPressed: _toggle,
                child: AnimatedRotation(
                  turns: _expanded ? 0.125 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(Icons.add, size: 32),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
