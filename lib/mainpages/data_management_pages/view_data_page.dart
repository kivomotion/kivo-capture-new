import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import '../../widgets/kivo_logo.dart';
import '../../global_data.dart';
import 'package:to_words/to_words.dart';
import '../../utils/readiness_calculator.dart';
import '../../widgets/readiness_chart.dart';

class ViewDataPage extends StatefulWidget {
  const ViewDataPage({super.key});

  @override
  State<ViewDataPage> createState() => _ViewDataPageState();
}

class _ViewDataPageState extends State<ViewDataPage> {
  static List<List<dynamic>>? _persistedColumns;
  static List<String>? _persistedColumnNames;
  static String? _persistedFilePath;

  List<List<dynamic>> columns = [];
  List<String> columnNames = [];
  bool isLoading = false;
  String error = '';
  String? lastFilePath;

  List<String> playerNames = [];
  Map<String, String> playerRenameMap = {};
  List<String> expandedPlayers = [];
  // Track expanded/collapsed state for per-session data blocks
  final Set<String> expandedSessionKeys = {};

  // Store parsed CSV header and rows
  List<String> csvHeader = [];
  List<List<String>> csvRows = [];

  // Normalized header detection
 
  static const List<String> _hrLoadHeaderCandidates = [
    'hrload','hr_load','hr load','heartrateload','heart rate load'
  ];
  static const List<String> _totalDistanceHeaderCandidates = [
    'totaldistance','distance','dist','total distance','distancetotal','distanceTotal'
  ];
  static const List<String> _hsrHeaderCandidates = [
    'highspeedrunningabs','highspeedrunning','high speed running abs','hsr','hsrabs'
  ];
  static const List<String> _hmldHeaderCandidates = [
    'hmld','highmetabolicloaddistance','high metabolic load distance','hml','hml distance'
  ];
  static const List<String> _totalTimeHeaderCandidates = [
    'totaltime','total time','sessiontime','duration','duration_total','time'
  ];
  static const List<String> _durationMinHeaderCandidates = [
    'duration_min','durationmin','duration (min)','minutes','mins'
  ];
  static const List<String> _sRpeHeaderCandidates = [
    'srpe','sessionrpe','rpe','session rpe'
  ];

  // Helpers to normalize header labels and find column indexes by candidate names
  String _normalizeLabel(String s) {
    return s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  }

  int _findHeaderIndexByCandidates(List<String> headers, List<String> candidates) {
    final normalizedHeaders = headers.map(_normalizeLabel).toList(growable: false);
    final normalizedCandidates = candidates.map(_normalizeLabel).toSet();
    for (int i = 0; i < normalizedHeaders.length; i++) {
      if (normalizedCandidates.contains(normalizedHeaders[i])) return i;
    }
    return -1;
  }

  @override
  void initState() {
    super.initState();
    if (_persistedColumns != null && _persistedColumnNames != null) {
      columns = List<List<dynamic>>.from(_persistedColumns!);
      columnNames = List<String>.from(_persistedColumnNames!);
      lastFilePath = _persistedFilePath;
    }
  }

  void _handleFileUpload() async {
    if (Platform.isAndroid) {
      final status = await Permission.storage.request();
      if (!status.isGranted) {
        setState(() { error = 'Storage permission denied.'; });
        return;
      }
    }
    FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result != null && result.files.single.path != null) {
      setState(() { isLoading = true; error = ''; });
      final file = File(result.files.single.path!);
      final lines = await file.readAsLines();
      if (lines.isEmpty) {
        setState(() {
          error = 'File is empty.';
          isLoading = false;
        });
        return;
      }
      int headerLine = -1;
      List<String> header = [];
      for (int i = 0; i < lines.length; i++) {
        final cols = lines[i].split(',').map((e) => e.trim()).toList();
        if (cols.map((e) => e.toLowerCase()).contains('playername')) {
          headerLine = i;
          header = cols;
          break;
        }
      }
      if (headerLine == -1) {
        setState(() {
          error = 'No playerName column found.';
          isLoading = false;
        });
        return;
      }
      final playerNameIdx = header.indexWhere((e) => e.toLowerCase() == 'playername');
      if (playerNameIdx == -1) {
        setState(() {
          error = 'No playerName column found.';
          isLoading = false;
        });
        return;
      }
      final allPlayerNames = <String>[];
      List<List<String>> allRows = [];
      for (int i = headerLine + 1; i < lines.length; i++) {
        if (lines[i].trim().isEmpty) continue;
        final row = lines[i].split(',');
        if (row.length > playerNameIdx) {
          final name = row[playerNameIdx].trim();
          if (name.isNotEmpty) allPlayerNames.add(name);
          allRows.add(row);
        }
      }
      final uniquePlayerNames = <String>{};
      for (final name in allPlayerNames) {
        uniquePlayerNames.add(name);
      }
      final sortedPlayers = uniquePlayerNames.toList()..sort();
      playerRenameMap = {};
      for (int i = 0; i < sortedPlayers.length; i++) {
        playerRenameMap[sortedPlayers[i]] = 'Player ${toWords(i+1)}';
      }
      setState(() {
        playerNames = sortedPlayers;
        isLoading = false;
        error = '';
        expandedPlayers = [];
        csvHeader = header;
        csvRows = allRows;
      });
    }
  }

  Widget _buildPlayerDataPanel(String origName, String renamed) {
    // Use in-memory csvHeader and csvRows
    if (csvHeader.isEmpty || csvRows.isEmpty) {
      return Text('No data loaded.');
    }
    final playerNameIdx = csvHeader.indexWhere((e) => e.toLowerCase() == 'playername');
    final sessionDateIdx = csvHeader.indexWhere((e) => e.toLowerCase() == 'sessiondate');
    final drillTitleIdx = csvHeader.indexWhere((e) => e.toLowerCase() == 'drilltitle');
    if (playerNameIdx == -1 || sessionDateIdx == -1 || drillTitleIdx == -1) {
      return Text('Required columns missing.');
    }
    // Collect all rows for this player (only drillTitle == "Entire Session")
    final playerRows = <List<String>>[];
    for (final row in csvRows) {
      if (row.length > playerNameIdx && row[playerNameIdx].trim() == origName) {
        final drillRaw = row.length > drillTitleIdx ? row[drillTitleIdx] : '';
        var drillNorm = drillRaw.trim();
        // Strip surrounding quotes if present
        if ((drillNorm.startsWith('"') && drillNorm.endsWith('"')) ||
            (drillNorm.startsWith("'") && drillNorm.endsWith("'"))) {
          drillNorm = drillNorm.substring(1, drillNorm.length - 1);
        }
        final drillLower = drillNorm.toLowerCase();
        // Match ONLY exact "entire session"
        if (drillLower == 'entire session') {
          playerRows.add(row);
        }
      }
    }
    if (playerRows.isEmpty) return Text('No data for this player.');
    // Get sessionDate (assume first row's value)
    final sessionDate = playerRows.first.length > sessionDateIdx ? playerRows.first[sessionDateIdx] : '';

    // Build readiness sessions from playerRows
    final hrLoadIdx = _findHeaderIndexByCandidates(csvHeader, _hrLoadHeaderCandidates);
    final totalDistanceIdx = _findHeaderIndexByCandidates(csvHeader, _totalDistanceHeaderCandidates);
    final hsrIdx = _findHeaderIndexByCandidates(csvHeader, _hsrHeaderCandidates);
    final hmldIdx = _findHeaderIndexByCandidates(csvHeader, _hmldHeaderCandidates);
    final totalTimeIdx = _findHeaderIndexByCandidates(csvHeader, _totalTimeHeaderCandidates);
    final durationMinIdx = _findHeaderIndexByCandidates(csvHeader, _durationMinHeaderCandidates);
    final sRpeIdx = _findHeaderIndexByCandidates(csvHeader, _sRpeHeaderCandidates);

    List<Map<String, dynamic>> sessions = [];
    for (final r in playerRows) {
      final Map<String, dynamic> m = {};
      // required/important fields
      if (sessionDateIdx != -1 && sessionDateIdx < r.length) m['sessionDate'] = r[sessionDateIdx];
      // ensure drillTitle passes filter
      m['drillTitle'] = 'Entire Session';
      // optional fields
      if (hrLoadIdx != -1 && hrLoadIdx < r.length) m['hrLoad'] = r[hrLoadIdx];
      if (totalDistanceIdx != -1 && totalDistanceIdx < r.length) m['totalDistance'] = r[totalDistanceIdx];
      if (hsrIdx != -1 && hsrIdx < r.length) m['highSpeedRunningAbs'] = r[hsrIdx];
      if (hmldIdx != -1 && hmldIdx < r.length) m['hmld'] = r[hmldIdx];
      if (totalTimeIdx != -1 && totalTimeIdx < r.length) m['totalTime'] = r[totalTimeIdx];
      if (durationMinIdx != -1 && durationMinIdx < r.length) m['duration_min'] = r[durationMinIdx];
      if (sRpeIdx != -1 && sRpeIdx < r.length) m['sRPE'] = r[sRpeIdx];
      // Use the renamed alias as the playerName to match athlete filter
      m['playerName'] = renamed;
      sessions.add(m);
    }

    final readiness = ReadinessCalculator.calculateReadinessTimeline(
      sessions: sessions,
      athlete: renamed,
      filterDrillTitle: 'Entire Session',
      generatePseudoRpe: true,
    );

    final readinessKey = 'RDY|$origName|$sessionDate';
    final rdyExpanded = expandedSessionKeys.contains(readinessKey);

    // Prepare chart values from readiness summary
    final rawChartVals = (readiness['chart_values'] as List?)?.toList() ?? const [];
    // Map to doubles (default 0.0 for non-numerics) and pad/truncate to 7
    List<double> readinessChartValues = rawChartVals
        .map<double>((e) => e is num ? e.toDouble() : 0.0)
        .toList();
    if (readinessChartValues.length < ReadinessChart.metricLabels.length) {
      readinessChartValues = [
        ...readinessChartValues,
        ...List<double>.filled(
          ReadinessChart.metricLabels.length - readinessChartValues.length,
          0.0,
        )
      ];
    } else if (readinessChartValues.length > ReadinessChart.metricLabels.length) {
      readinessChartValues = readinessChartValues.sublist(0, ReadinessChart.metricLabels.length);
    }

    // Group player's rows by drillTitle
    final Map<String, List<List<String>>> rowsByDrill = {};
    for (final row in playerRows) {
      final drill = (row.length > drillTitleIdx ? row[drillTitleIdx] : '').trim();
      final key = drill.isEmpty ? '(Untitled Drill)' : drill;
      rowsByDrill.putIfAbsent(key, () => []).add(row);
    }
    final drillNames = rowsByDrill.keys.toList()..sort();

    // Build JSON-style sections per drill, stacked vertically with expand/collapse
    final List<Widget> drillSections = [];
    for (final drill in drillNames) {
      final rows = rowsByDrill[drill]!;
      // Convert rows to list of {header: value} maps, only columns AFTER drillTitle
      final startIdx = drillTitleIdx + 1;
      final mapped = rows.map<Map<String, String>>((r) {
        final m = <String, String>{};
        for (int i = startIdx; i < csvHeader.length; i++) {
          final key = csvHeader[i];
          final val = i < r.length ? r[i] : '';
          m[key] = val;
        }
        return m;
      }).toList();
      final encoder = const JsonEncoder.withIndent('  ');
      final pretty = mapped.length == 1 ? encoder.convert(mapped.first) : encoder.convert(mapped);

      // Unique key per session block to track expansion
      final blockKey = '$origName|$drill|$sessionDate';
      final isExpanded = expandedSessionKeys.contains(blockKey);

      drillSections.addAll([
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('session data:', style: TextStyle(decoration: TextDecoration.underline)),
          trailing: Icon(isExpanded ? Icons.expand_less : Icons.expand_more),
          onTap: () {
            setState(() {
              if (isExpanded) {
                expandedSessionKeys.remove(blockKey);
              } else {
                expandedSessionKeys.add(blockKey);
              }
            });
          },
        ),
        const SizedBox(height: 4),
        if (isExpanded)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(pretty, style: const TextStyle(fontFamily: 'monospace')),
          ),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('player name: ', style: const TextStyle(fontWeight: FontWeight.w300, color: AppColors.black1)),
            Text(renamed, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.white)),
          ],
        ),
        Row(
          children: [
            Text('drill title: ', style: const TextStyle(fontWeight: FontWeight.w300, color: AppColors.black1)),
            Text('Entire Session', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.white)),
          ],
        ),
        Text('Session Date: $sessionDate'),
        const Divider(height: 24),
        // Readiness summary toggle
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('readiness summary:', style: TextStyle(fontSize: 12.sp.clamp(12, 20))),
          trailing: Icon(rdyExpanded ? Icons.expand_less : Icons.expand_more),
          onTap: () {
            setState(() {
              if (rdyExpanded) {
                expandedSessionKeys.remove(readinessKey);
              } else {
                expandedSessionKeys.add(readinessKey);
              }
            });
          },
        ),
        if (rdyExpanded)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(8),
            ),
            child: readinessChartValues.isNotEmpty
                ? ReadinessChart(values: readinessChartValues)
                : const Center(child: Text('No readiness chart data')),
          ),
        Text('Note: Some data may return zero or null because there isnt enough history data', style: TextStyle(fontSize: 12.sp.clamp(12, 20))),
        const Divider(height: 12),
        // ...drillSections,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 320.w.clamp(320, double.infinity),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: EdgeInsets.all(16.h.clamp(16, 22)),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: IconButton(
                                  icon: Icon(
                                    Icons.arrow_back,
                                    color: Theme.of(context).iconTheme.color,
                                    size: 18.w.clamp(18, 32),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ),
                              // Center(child: KivoLogo()),
                            ],
                          ),
                        ),
                        SizedBox(height: 16.h.clamp(16, 22)),
                        Text(
                          'View Data',
                          style: TextStyle(
                            fontSize: 22.sp.clamp(22, 28),
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).textTheme.bodyLarge?.color,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                      SizedBox(height: 16.h),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.upload_file, color: Color(0xFF0093FF)),
                        label: const Text('Upload CSV File', style: TextStyle(color: Color(0xFF0093FF))),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          shadowColor: Colors.black.withOpacity(0.10),
                          elevation: 2,
                          side: const BorderSide(color: Color(0xFF0093FF)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 12.h),
                        ),
                        onPressed: _handleFileUpload,
                      ),
                      SizedBox(height: 16.h),
                      if (isLoading)
                        const CircularProgressIndicator()
                      else if (error.isNotEmpty)
                        Text(error, style: const TextStyle(color: Colors.red))
                      else if (playerNames.isNotEmpty)
                        SmallCenteredPanel(
                          width: 360.w.clamp(360, 1080),
                          color: AppColors.black2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text('Players', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp.clamp(12, 32), color: Colors.white)),
                                SizedBox(height: 12),
                                ...List.generate(playerNames.length, (idx) {
                                  final origName = playerNames[idx];
                                  final renamed = playerRenameMap[origName] ?? origName;
                                  final isExpanded = expandedPlayers.contains(origName);
                                  return Column(
                                    children: [
                                      ListTile(
                                        leading: Icon(Icons.person, color: Colors.blue),
                                        title: Text(renamed, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp.clamp(12, 20), color: Colors.white)),
                                        //subtitle: Text(origName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.sp.clamp(12, 20), color: Colors.white)),
                                        trailing: Icon(isExpanded ? Icons.expand_less : Icons.expand_more),
                                        onTap: () {
                                          setState(() {
                                            if (isExpanded) {
                                              expandedPlayers.remove(origName);
                                            } else {
                                              expandedPlayers.add(origName);
                                            }
                                          });
                                        },
                                      ),
                                      if (isExpanded)
                                        SmallCenteredPanel(
                                          child: _buildPlayerDataPanel(origName, renamed),
                                        ),
                                    ],
                                  );
                                }),
                              ],
                          ),
                        )
                      else if (columns.isEmpty || columnNames.isEmpty)
                        _FileManagerSection()
                      else
                        _FileManagerSection(),
                    ],
                  ),
                ),
              ),
          ),
      // Nav bar removed on View Data page
     );
  }
}

class _FileManagerSection extends StatefulWidget {
  @override
  State<_FileManagerSection> createState() => _FileManagerSectionState();
}

class _FileManagerSectionState extends State<_FileManagerSection> {
  bool showFileManager = false;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text('Please upload a CSV file to view data.', style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color)),
        SizedBox(height: 16),
        ElevatedButton.icon(
          icon: const Icon(Icons.folder, color: Color(0xFF0093FF)),
          label: const Text('Manage Files', style: TextStyle(color: Color(0xFF0093FF))),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            shadowColor: Colors.black.withOpacity(0.10),
            elevation: 2,
            side: const BorderSide(color: Color(0xFF0093FF)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          onPressed: () {
            setState(() {
              showFileManager = !showFileManager;
            });
          },
        ),
        if (showFileManager) ...[
          SizedBox(height: 16),
          FutureBuilder<Directory>(
            future: getApplicationDocumentsDirectory(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return SizedBox.shrink();
              final dir = snapshot.data!;
              final files = dir.listSync().whereType<File>().toList();
              if (files.isEmpty) return SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Files in app document folder:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    SizedBox(height: 8),
                    ...List.generate(files.length, (idx) {
                      final file = files[idx];
                      final fileName = file.path.split(Platform.pathSeparator).last;
                      return ListTile(
                        leading: Icon(Icons.insert_drive_file, color: Colors.blue),
                        title: Text(fileName),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.edit, color: Colors.orange),
                              onPressed: () async {
                                final TextEditingController dialogController = TextEditingController(text: fileName);
                                await showDialog(
                                  context: context,
                                  builder: (context) {
                                    return AlertDialog(
                                      title: Text('Rename File'),
                                      content: TextField(
                                        controller: dialogController,
                                        autofocus: true,
                                        decoration: InputDecoration(hintText: 'Enter new file name'),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(context).pop(),
                                          child: Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () async {
                                            final newName = dialogController.text.trim();
                                            if (newName.isNotEmpty && newName != fileName) {
                                              final newPath = file.parent.path + Platform.pathSeparator + newName;
                                              await file.rename(newPath);
                                              setState(() {}); // Refresh file list
                                            }
                                            Navigator.of(context).pop();
                                          },
                                          child: Text('Rename'),
                                        ),
                                      ],
                                    );
                                  },
                                );
                              },
                            ),
                            IconButton(
                              icon: Icon(Icons.delete, color: Colors.red),
                              onPressed: () async {
                                await file.delete();
                                setState(() {}); // Refresh file list
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
