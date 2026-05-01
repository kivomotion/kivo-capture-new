import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:kivomotion/utils/gps3_analysis.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'gps_overview_page.dart';
import 'gps_speed_power_page.dart';
import 'gps_mechanical_work_page.dart';
import 'gps_movement_signature_page.dart';
import 'gps_mip_iet_page.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;


class GpsDashboardPage extends StatefulWidget {
  final String? athleteId;
  final double? bodyMass;
  final double? masKmh;
  final double? mssKmh;

  const GpsDashboardPage({
    Key? key,
    this.athleteId,
    this.bodyMass,
    this.masKmh,
    this.mssKmh,
  }) : super(key: key);

  @override
  State<GpsDashboardPage> createState() => _GpsDashboardPageState();
}

class _GpsDashboardPageState extends State<GpsDashboardPage> {
  final GlobalKey _athleteIconKey = GlobalKey();
  int _selectedIndex = 0;
  Gps3Analysis? _analysis;
  bool _isLoading = true;
  String? _errorMessage;
  String? _athleteName;
  DateTime? _sessionDate;

  // Default player profile values
  double _bodyMass = 75.0;
  double _masKmh = 16.0;
  double _mssKmh = 33.0;

  // Athlete list loaded from backend (replaces placeholder)
  List<Map<String, dynamic>> _athletes = [];
  String? _selectedAthleteId;

  @override
  void initState() {
    super.initState();
    _bodyMass = widget.bodyMass ?? 75.0;
    _masKmh = widget.masKmh ?? 16.0;
    _mssKmh = widget.mssKmh ?? 33.0;
    _fetchAthleteListAndInit();
  }

  Future<void> _fetchAthleteListAndInit() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final userType = prefs.getString('userType')?.toLowerCase() ?? '';
    
    if (userId == null) {
      if (mounted) {
        setState(() {
          _athletes = [];
        });
      }
      return;
    }
    
    List<Map<String, dynamic>> athletes = [];
    
    if (userType == 'athlete') {
      debugPrint('GPS Dashboard: Athlete user detected, loading only own data for $userId');
      
      // Only self - athlete user
      final firstName = prefs.getString('userFirstName') ?? '';
      final lastName = prefs.getString('userLastName') ?? '';
      final name = ('$firstName $lastName').trim();
      athletes = [
        {
          'id': userId,
          'name': name.isNotEmpty ? name : 'My Data',
        }
      ];
    } else {
      // Coach/team: fetch from API (same as manual trim session)
      try {
        final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';
        final response = await http.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'userID': userId, 'action': 'getTeamData'}),
        );
        
        debugPrint('GPS Dashboard: API response status: ${response.statusCode}');
        
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          List<Map<String, dynamic>> rawAthletes = [];
          
          if (data is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data);
          } else if (data is Map && data['athletes'] is List) {
            rawAthletes = List<Map<String, dynamic>>.from(data['athletes']);
          }
          
          // Normalize athlete data
          final normalized = rawAthletes.map((ath) {
            final id = (ath['userId'] ?? ath['userID'] ?? ath['id'] ?? ath['athleteId'] ?? ath['userDataId'])?.toString() ?? '';
            final first = (ath['userFirstName'] ?? ath['firstName'] ?? '')?.toString() ?? '';
            final last = (ath['userLastName'] ?? ath['lastName'] ?? '')?.toString() ?? '';
            final name = ('$first $last').trim();
            return {
              'id': id,
              'name': name.isNotEmpty ? name : (ath['displayName'] ?? ath['name'] ?? 'Unnamed User'),
            };
          }).toList();
          
          // Exclude the signed-in user from athlete list
          athletes = normalized.where((a) {
            final aid = (a['id'] ?? '').toString();
            if (aid.isEmpty) return false;
            return aid != userId;
          }).toList();
          
          debugPrint('GPS Dashboard: Loaded ${athletes.length} athletes');
        }
      } catch (e, st) {
        debugPrint('GPS Dashboard: Error fetching athlete list: $e\n$st');
      }
    }
    
    if (mounted) {
      setState(() {
        _athletes = athletes;
        // Default to first athlete if available
        if (_athletes.isNotEmpty) {
          _selectedAthleteId = _athletes.first['id'];
          _loadGpsData(athleteIdOverride: _selectedAthleteId);
        } else {
          _loadGpsData();
        }
      });
    }
  }

  void _onSelectAthlete(String? userId) {
    if (userId == null || userId == _selectedAthleteId) return;
    setState(() {
      _selectedAthleteId = userId;
      _isLoading = true;
      _errorMessage = null;
    });
    _loadGpsData(athleteIdOverride: userId);
  }

  Future<void> _loadGpsData({String? athleteIdOverride}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Get athlete ID (passed in or from current user)
      final prefs = await SharedPreferences.getInstance();
      final athleteId = athleteIdOverride ?? _selectedAthleteId ?? widget.athleteId ?? prefs.getString('userId');
      print('Loading GPS data for athlete ID: $athleteId');
      if (athleteId == null) {
        setState(() {
          _errorMessage = 'No athlete ID found';
          _isLoading = false;
        });
        return;
      }

      // Fetch athlete name for display
      _athleteName = prefs.getString('userFirstName') ?? 'Athlete';

      // Fetch latest GPS data from S3
      final rows = await _fetchLatestGpsData(athleteId);
      
      if (rows.isEmpty) {
        setState(() {
          _errorMessage = 'No GPS session data found';
          _isLoading = false;
        });
        return;
      }

      // Create GPS 3.0 Analysis instance
      final analysis = Gps3Analysis(
        bodyMass: _bodyMass,
        masKmh: _masKmh,
        mssKmh: _mssKmh,
      );

      // Convert rows to GpsSample objects
      final samples = rows.map((row) => GpsSample(
        seconds: (row['seconds'] as num?)?.toDouble() ?? 0,
        velocity: (row['velocity'] as num?)?.toDouble() ?? 0,
        acceleration: (row['acceleration'] as num?)?.toDouble() ?? 0,
        odometer: (row['odometer'] as num?)?.toDouble() ?? 0,
        latitude: (row['latitude'] as num?)?.toDouble() ?? 0,
        longitude: (row['longitude'] as num?)?.toDouble() ?? 0,
        heartRate: (row['heart_rate'] as num?)?.toDouble() ?? 0,
        playerLoad: (row['player_load'] as num?)?.toDouble() ?? 0,
      )).toList();

      // Load samples into analysis engine
      analysis.loadSamples(samples);

      setState(() {
        _analysis = analysis;
        _isLoading = false;
      });
    } catch (e, st) {
      debugPrint('Error loading GPS data: $e\n$st');
      setState(() {
        _errorMessage = 'Error loading GPS data: $e';
        _isLoading = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchLatestGpsData(String athleteId) async {
    try {
      final listOperation = await Amplify.Storage.list(
        path: StoragePath.fromString('public/$athleteId/'),
      );
      final listResult = await listOperation.result;
      final files = listResult.items
          .where((item) => item.path.contains('RAW_GPSData.csv'))
          .toList();
      
      if (files.isEmpty) return [];
      
      // Sort by last modified to get the latest
      files.sort((a, b) => 
          b.lastModified?.compareTo(a.lastModified ?? DateTime(1970)) ?? 0);
      
      final latestFile = files.first;
      _sessionDate = latestFile.lastModified;
      
      // Download the file
      final downloadOperation = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(latestFile.path),
      );
      final downloadResult = await downloadOperation.result;
      final fileString = String.fromCharCodes(downloadResult.bytes);
      final lines = fileString.split('\n').where((l) => l.trim().isNotEmpty).toList();
      
      if (lines.isEmpty) return [];
      
      // Parse CSV
      return _parseCsvLines(lines);
    } catch (e) {
      debugPrint('Error fetching GPS data from S3: $e');
      return [];
    }
  }

  List<Map<String, dynamic>> _parseCsvLines(List<String> lines) {
    if (lines.isEmpty) return [];
    
    // Find header line
    int headerLine = -1;
    List<String> header = [];
    for (int i = 0; i < lines.length; i++) {
      final cols = lines[i].split(',').map((e) => e.trim().toLowerCase()).toList();
      if (cols.contains('seconds') && cols.contains('velocity')) {
        headerLine = i;
        header = cols;
        break;
      }
    }
    
    if (headerLine == -1) return [];
    
    // Get column indices
    final indices = <String, int>{};
    for (final col in ['timestamp', 'seconds', 'velocity', 'acceleration', 
                        'odometer', 'latitude', 'longitude', 'heart rate', 'player load']) {
      final idx = header.indexOf(col);
      if (idx >= 0) indices[col] = idx;
    }
    
    if (!indices.containsKey('seconds') || !indices.containsKey('velocity')) {
      return [];
    }
    
    List<Map<String, dynamic>> allRows = [];
    for (var i = headerLine + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final parts = lines[i].split(',');
      
      final row = <String, dynamic>{};
      indices.forEach((col, idx) {
        if (idx < parts.length) {
          final value = parts[idx].trim();
          if (col == 'timestamp') {
            row[col] = value;
          } else {
            row[col.replaceAll(' ', '_')] = double.tryParse(value) ?? 0;
          }
        }
      });
      
      if (row.containsKey('seconds') && row.containsKey('velocity')) {
        allRows.add(row);
      }
    }
    
    return allRows;
  }

  final List<String> _navLabels = [
    'Overview',
    'Speed & Power',
    'Mechanical Work',
    'Movement Signature',
    'MIP & IET',
  ];

  Widget _buildNavButton(String label, int index) {
    final isSelected = _selectedIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedIndex = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected ? Colors.lightBlue[400] : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              color: isSelected ? Colors.black : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.cyan),
            SizedBox(height: 16),
            Text('Loading GPS data...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }

    if (_errorMessage != null || _analysis == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.orange, size: 48),
            const SizedBox(height: 16),
            Text(
              _errorMessage ?? 'No GPS data available',
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadGpsData,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyan,
              ),
            ),
          ],
        ),
      );
    }

    switch (_selectedIndex) {
      case 0:
        return GpsOverviewPage(analysis: _analysis!);
      case 1:
        return GpsSpeedPowerPage(analysis: _analysis!);
      case 2:
        return GpsMechanicalWorkPage(analysis: _analysis!);
      case 3:
        return GpsMovementSignaturePage(analysis: _analysis!);
      case 4:
        return GpsMipIetPage(analysis: _analysis!);
      default:
        return Container();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        top: true,
        bottom: false,
        child: SmallCenteredPanel(
          color: AppColors.white,
          height: MediaQuery.of(context).size.height,
          width: kIsWeb ? MediaQuery.of(context).size.width * 0.85 : MediaQuery.of(context).size.width,
          margin: const EdgeInsets.all(0),
          padding: const EdgeInsets.all(4),
          boxShadow: 
            BoxShadow(
              color: Colors.transparent,
              blurRadius: 0,
              offset: const Offset(0, 4),
            ),
          child: Column(
            children: [
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "GPS 3.0",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.lightBlue[400],
                            ),
                          ),
                          Text(
                            _athleteName != null 
                                ? "$_athleteName - Session Analysis"
                                : _selectedAthleteId != null
                                    ? "${_athletes.firstWhere((a) => a['id'] == _selectedAthleteId, orElse: () => {'name': 'Athlete'})['name']} - Session Analysis"
                                    : "Session Analysis Dashboard",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          if (_sessionDate != null)
                            Text(
                              "${_sessionDate!.year}-${_sessionDate!.month.toString().padLeft(2, '0')}-${_sessionDate!.day.toString().padLeft(2, '0')}",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black,
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      if (_athletes.isNotEmpty)
                    IconButton(
                      key: _athleteIconKey,
                      tooltip: 'Select Athlete',
                      icon: const Icon(Icons.person, color: Colors.amber, size: 26),
                      onPressed: () async {
                        final RenderBox button = _athleteIconKey.currentContext!.findRenderObject() as RenderBox;
                        final RenderBox overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
                        final Offset buttonPosition = button.localToGlobal(Offset.zero, ancestor: overlay);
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
                          items: _athletes.map((athlete) => PopupMenuItem<String>(
                            value: athlete['id'],
                            child: Text(athlete['name'] ?? ''),
                          )).toList(),
                        );
                        if (selected != null) {
                          _onSelectAthlete(selected);
                        }
                      },
                    ),
                        IconButton(
                          tooltip: 'Refresh Data',
                          icon: Icon(Icons.refresh, color: Colors.cyan, size: 24),
                          onPressed: _loadGpsData,
                        ),
                        IconButton(
                          tooltip: 'Return Home',
                          icon: const Icon(Icons.keyboard_return, color: Colors.black, size: 26),
                          onPressed: () {
                            Navigator.of(context).pop();
                          },
                        ),
                    ],
                  ),
                ],
              ),
              const Divider(),
              wirePanel(
                margin: const EdgeInsets.all(0.0),
                padding: const EdgeInsets.all(2.0),
                border: Border.all(color: Colors.transparent, width: 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (int i = 0; i < _navLabels.length; i++)
                      _buildNavButton(_navLabels[i], i),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _buildMainContent(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
