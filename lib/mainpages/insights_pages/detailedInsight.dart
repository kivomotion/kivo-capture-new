import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kivomotion/global_data.dart';
import '../../utils/summary_stats.dart';
import '../data_management_pages/manual_trim_insight_session_page.dart';

class DetailedinsightPage extends StatefulWidget {
  final List<Map<String, dynamic>> tracks;
  final Map<String, dynamic> summaryStats;
  final String? fileName;
  final String? athleteId;
  final String? athleteFullName;

  const DetailedinsightPage({
    Key? key,
    required this.tracks,
    required this.summaryStats,
    this.fileName,
    this.athleteId,
    this.athleteFullName,
  }) : super(key: key);

  @override
  State<DetailedinsightPage> createState() => _DetailedinsightPageState();
}

class _DetailedinsightPageState extends State<DetailedinsightPage> {
  @override
  Widget build(BuildContext context) {
    // // Debug print the data passed to this page
    // print('[DetailedinsightPage] tracks: ' + widget.tracks.toString());

    // print('[DetailedinsightPage] fileName: ' + widget.fileName.toString());

    // Extract sport name from fileName
    String sportName = '';
    String dateStr = '';
    String? fileName = widget.fileName;
    String? athleteId = widget.athleteId;
    String? athleteFullName = widget.athleteFullName;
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
      print('Extracted sport name: $sportName, date: $dateStr from file name');
    }

    print('Navigating to ManualTrimSessionPage with fileName: ${widget.fileName} and athleteId: $athleteId');
    
    final bool isWeb = kIsWeb;
    const double kMaxContentWidth = 1200.0;

    // Shared header bar
    final headerBar = wirePanel(
      width: double.infinity,
      height: MediaQuery.of(context).size.height * 0.06,
      border: Border.all(color: Colors.transparent, width: 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          IconButton(
            tooltip: 'Return Home',
            icon: const Icon(
              Icons.arrow_back_ios_new_outlined,
              color: Color.fromARGB(255, 1, 1, 1),
              size: 26,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                sportName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (dateStr.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  dateStr,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ],
          ),
          const Spacer(),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              backgroundColor: Colors.deepPurpleAccent,
            ),
            onPressed: () {
              if (widget.fileName != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => ManualTrimInsightSessionPage(
                      fileName: widget.fileName,
                      athleteId: athleteId,
                      athleteName: athleteFullName,
                    ),
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No session file available for trim.')),
                );
              }
            },
            child: const Text('Trim Session', style: TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 239, 239, 239),
      body: SafeArea(
        bottom: false,
        child: isWeb
            // ── Web layout ────────────────────────────────────────────────
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Centered header
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                      child: headerBar,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Athlete name
                  if (athleteFullName?.isNotEmpty == true)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Athlete: ${athleteFullName ?? ''}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Main content area — expands to fill remaining height
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _buildSummaryViewWeb(widget.summaryStats, widget.tracks),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            // ── Mobile layout (unchanged) ─────────────────────────────────
            : SingleChildScrollView(
                child: Column(
                  children: [
                    headerBar,
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        wirePanel(
                          width: MediaQuery.of(context).size.width,
                          padding: const EdgeInsets.all(6),
                          border: Border.all(color: Colors.transparent, width: 0),
                          borderRadius: BorderRadius.circular(22),
                          color: AppColors.card,
                          child: Column(
                            children: [
                              if (athleteFullName?.isNotEmpty == true)
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Text(
                                    'Athlete: ${athleteFullName ?? ''}',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              _buildSummaryView(widget.summaryStats, widget.tracks),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class ChartRow {
  final double x;
  final double y;
  ChartRow(this.x, this.y);
}

Color getSegmentColor(int i) {
  // Cycle through a palette for plot bands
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

/// Web-specific two-column layout: chart on the left, stats on the right.
/// Fills the available height without scrolling.
Widget _buildSummaryViewWeb(
  Map<String, dynamic> summaryStats,
  List<Map<String, dynamic>> tracks,
) {
  // Re-use the same data-preparation logic
  final List<Map<String, dynamic>> fullGraphData = [
    for (final t in tracks)
      if (t['data'] is List && (t['data'] as List).isNotEmpty)
        ...List<Map<String, dynamic>>.from(t['data']),
  ];
  fullGraphData.sort((a, b) {
    final sa = (a['seconds'] is num) ? (a['seconds'] as num).toDouble() : 0.0;
    final sb = (b['seconds'] is num) ? (b['seconds'] as num).toDouble() : 0.0;
    return sa.compareTo(sb);
  });

  final List<Map<String, dynamic>> allPeriods = [];
  for (int i = 0; i < tracks.length; i++) {
    final t = tracks[i];
    final data = t['data'];
    if (data is! List || data.isEmpty) continue;
    final rows = List<Map<String, dynamic>>.from(data);
    final startSec = (rows.first['seconds'] as num?)?.toDouble() ?? 0.0;
    final endSec   = (rows.last['seconds']  as num?)?.toDouble() ?? 0.0;
    if (endSec <= startSec) continue;
    final rawName = t['name'] as String? ?? t['track_id'] as String? ?? '';
    final periodMeta = t['period'] as Map<String, dynamic>?;
    final name = rawName.isNotEmpty
        ? rawName.contains(' - ')
            ? rawName.split(' - ').first.trim()
            : rawName
        : periodMeta?['name'] as String? ??
          periodMeta?['label'] as String? ??
          'Period ${i + 1}';
    allPeriods.add({
      'name': name,
      'athletes': {
        '': {'startSeconds': startSec, 'endSeconds': endSec},
      },
    });
  }

  final coreStats  = SummaryStats.getCoreStats(fullGraphData);
  final extraStats = SummaryStats.getExtraStats(fullGraphData);

  return Builder(builder: (context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Left column: Session Timeline chart ───────────────────────────
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (fullGraphData.isNotEmpty)
                Expanded(
                  child: SmallCenteredPanel(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(0, 0, 8, 0),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Session Timeline',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            if (allPeriods.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (int i = 0; i < allPeriods.length; i++)
                                        Container(
                                          margin: const EdgeInsets.only(right: 6),
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: getSegmentColor(i).withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: getSegmentColor(i), width: 1),
                                          ),
                                          child: Text(
                                            allPeriods[i]['name'] as String,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.black,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: buildSummaryStatsChart(
                            data: fullGraphData,
                            periods: allPeriods,
                            athleteId: '',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                const Expanded(
                  child: Center(child: Text('No data available', style: TextStyle(color: Colors.grey))),
                ),
            ],
          ),
        ),

        // ── Right column: Core stats + More Stats ─────────────────────────
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Core stats — 2-per-row grid
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in coreStats.entries)
                      SizedBox(
                        width: 160,
                        child: SmallCenteredPanel(
                          padding: const EdgeInsets.all(14),
                          child: StatCell(label: entry.key, value: entry.value),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                // More stats table
                SmallCenteredPanel(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'More Stats',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Table(
                        columnWidths: const {
                          0: FlexColumnWidth(1),
                          1: FlexColumnWidth(1),
                        },
                        children: [
                          for (int i = 0; i < extraStats.entries.length; i += 2)
                            TableRow(
                              children: [
                                wirePanel(
                                  margin: const EdgeInsets.all(4),
                                  padding: const EdgeInsets.all(6),
                                  border: Border.all(color: AppColors.transparent, width: 0),
                                  child: StatCell(
                                    label: extraStats.entries.elementAt(i).key,
                                    value: extraStats.entries.elementAt(i).value,
                                  ),
                                ),
                                if (i + 1 < extraStats.entries.length)
                                  wirePanel(
                                    margin: const EdgeInsets.all(4),
                                    padding: const EdgeInsets.all(6),
                                    border: Border.all(color: AppColors.transparent, width: 0),
                                    child: StatCell(
                                      label: extraStats.entries.elementAt(i + 1).key,
                                      value: extraStats.entries.elementAt(i + 1).value,
                                    ),
                                  )
                                else
                                  const SizedBox.shrink(),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  });
}

Widget _buildSummaryView(
  Map<String, dynamic> summaryStats,
  List<Map<String, dynamic>> tracks,
) {
  // Combine all track data for a full session graph
  final List<Map<String, dynamic>> fullGraphData = [
    for (final t in tracks)
      if (t['data'] is List && (t['data'] as List).isNotEmpty)
        ...List<Map<String, dynamic>>.from(t['data']),
  ];
  fullGraphData.sort((a, b) {
    final sa = (a['seconds'] is num) ? (a['seconds'] as num).toDouble() : 0.0;
    final sb = (b['seconds'] is num) ? (b['seconds'] as num).toDouble() : 0.0;
    return sa.compareTo(sb);
  });

  // Build periods in the format buildSummaryStatsChart expects,
  // deriving startSeconds/endSeconds from each track's own data.
  final List<Map<String, dynamic>> allPeriods = [];
  for (int i = 0; i < tracks.length; i++) {
    final t = tracks[i];
    final data = t['data'];
    if (data is! List || data.isEmpty) continue;
    final rows = List<Map<String, dynamic>>.from(data);
    final startSec = (rows.first['seconds'] as num?)?.toDouble() ?? 0.0;
    final endSec   = (rows.last['seconds']  as num?)?.toDouble() ?? 0.0;
    if (endSec <= startSec) continue;

    // Derive the drill name from t['name'] (stored as "DrillName - AthleteName")
    // Fall back to t['period']['name'], then a generic label.
    final rawName = t['name'] as String? ?? t['track_id'] as String? ?? '';
    final periodMeta = t['period'] as Map<String, dynamic>?;
    final name = rawName.isNotEmpty
        ? rawName.contains(' - ')
            ? rawName.split(' - ').first.trim()  // strip " - AthleteName" suffix
            : rawName
        : periodMeta?['name'] as String? ??
          periodMeta?['label'] as String? ??
          'Period ${i + 1}';

    allPeriods.add({
      'name': name,
      // buildSummaryStatsChart looks up athletes[athleteId]; we use '' as the key
      'athletes': {
        '': {
          'startSeconds': startSec,
          'endSeconds':   endSec,
        },
      },
    });
  }

  final coreStats = SummaryStats.getCoreStats(fullGraphData);
  final extraStats = SummaryStats.getExtraStats(fullGraphData);

  return Builder(
    builder:
        (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (fullGraphData.isNotEmpty)
              SmallCenteredPanel(
                height: MediaQuery.of(context).size.height * 0.25,
                width: kIsWeb ? MediaQuery.of(context).size.width * 0.53 : MediaQuery.of(context).size.width,
                margin: const EdgeInsets.all(4),
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header + period legend chips
                    Row(
                      children: [
                        const Text(
                          'Session Timeline',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        if (allPeriods.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (int i = 0; i < allPeriods.length; i++)
                                    Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: getSegmentColor(i).withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: getSegmentColor(i), width: 1),
                                      ),
                                      child: Text(
                                        allPeriods[i]['name'] as String,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: Colors.black,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: buildSummaryStatsChart(
                        data: fullGraphData,
                        periods: allPeriods,
                        athleteId: '',
                      ),
                    ),
                  ],
                ),
              ),
            // Core stats container
            wirePanel(
              padding: const EdgeInsets.all(0),
              border: Border.all(color: Colors.transparent, width: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      if (kIsWeb)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final entry in coreStats.entries)
                              SmallCenteredPanel(
                                margin: const EdgeInsets.all(8),
                                padding: const EdgeInsets.all(12),
                                width: MediaQuery.of(context).size.width * 0.128,
                                child: StatCell(
                                  label: entry.key,
                                  value: entry.value,
                                ),
                              ),
                          ],
                        )
                      else
                        for (int i = 0; i < coreStats.entries.length; i += 2)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SmallCenteredPanel(
                                margin: const EdgeInsets.all(8),
                                padding: const EdgeInsets.all(12),
                                width: MediaQuery.of(context).size.width * 0.42,
                                child: StatCell(
                                  label: coreStats.entries.elementAt(i).key,
                                  value: coreStats.entries.elementAt(i).value,
                                ),
                              ),
                              if (i + 1 < coreStats.entries.length)
                                SmallCenteredPanel(
                                  margin: const EdgeInsets.all(4),
                                  padding: const EdgeInsets.all(12),
                                  width: MediaQuery.of(context).size.width * 0.42,
                                  child: StatCell(
                                    label: coreStats.entries.elementAt(i + 1).key,
                                    value: coreStats.entries.elementAt(i + 1).value,
                                  ),
                                )
                              else
                                const Spacer(),
                            ],
                          ),
                    ],
                  ),
                ],
              ),
            ),
            // Extra stats container
            SmallCenteredPanel(
              height: kIsWeb ? MediaQuery.of(context).size.height * 0.33 : MediaQuery.of(context).size.height * 0.25,
              width: kIsWeb ? MediaQuery.of(context).size.width * 0.53 : MediaQuery.of(context).size.width,
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'More Stats',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Table(
                    columnWidths: const {
                      0: FlexColumnWidth(2),
                      1: FlexColumnWidth(2),
                    },
                    children: [
                      for (int i = 0; i < extraStats.entries.length; i += 2)
                        TableRow(
                          children: [
                            wirePanel(
                              margin: const EdgeInsets.all(4),
                              padding: const EdgeInsets.all(4),
                              border: Border.all(
                                color: AppColors.transparent,
                                width: 0,
                              ),
                              child: StatCell(
                                label: extraStats.entries.elementAt(i).key,
                                value: extraStats.entries.elementAt(i).value,
                              ),
                            ),
                            if (i + 1 < extraStats.entries.length)
                              wirePanel(
                                margin: const EdgeInsets.all(4),
                                padding: const EdgeInsets.all(4),
                                border: Border.all(
                                  color: AppColors.transparent,
                                  width: 0,
                                ),
                                child: StatCell(
                                  label:
                                      extraStats.entries.elementAt(i + 1).key,
                                  value:
                                      extraStats.entries.elementAt(i + 1).value,
                                ),
                              )
                            else
                              const SizedBox.shrink(),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
  );
}
