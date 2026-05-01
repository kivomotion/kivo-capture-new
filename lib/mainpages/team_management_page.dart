import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:kivomotion/global_data.dart';
import '../widgets/custom_nav_bar.dart';
import 'dart:ui';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:math';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:file_picker/file_picker.dart';

// ── Design tokens (mirrors kivomotion-settings.html) ──────────────────────
const _kTmAccentBlue      = Color(0xFF4A90E2);
const _kTmAccentBlueLight = Color(0x264A90E2);
const _kTmTextDark        = Color(0xFF1F2937);
const _kTmTextMuted       = Color(0xFF9CA3AF);
const _kTmBorderLight     = Color(0xFFE5E7EB);
const _kTmBgContent       = Color(0xFFF9FAFB);
const _kTmBgWhite         = Colors.white;

class TeamManagementPage extends StatefulWidget {
  const TeamManagementPage({super.key});

  @override
  State<TeamManagementPage> createState() => _TeamManagementPageState();
}

class _TeamManagementPageState extends State<TeamManagementPage> {
  int _selectedIndex = 0; // 0: Athletes, 1: Teams
  Future<List<Map<String, dynamic>>>? _athleteFuture;
  Future<List<Map<String, dynamic>>>? _teamFuture;

  int? _expandedAthleteIndex;
  Map<String, dynamic>? _expandedAthlete;

  List<String> _sportsList = [];
  List<Map<String, dynamic>> _teamList = [];
  String? _selectedSport;
  TextEditingController? _teamController;
  bool _isLoadingUpdate = false;
  String? _userType;

  final TextEditingController emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _teamController = TextEditingController(); // Persistent controller
    _loadDataForTab(_selectedIndex);
    _fetchSportsList();
    _fetchTeams();
    _fetchUserType();
  }

  Future<void> _fetchUserType() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _userType = prefs.getString('userType');
    });
  }

  Future<List<Map<String, dynamic>>> _fetchAthletes() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    debugPrint('Fetching athletes for userId: $userId');
    if (userId == null) return [];
    final url =
        'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';
    final body = jsonEncode({'userID': userId, 'action': 'getTeamData'});
    final response = await http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: body,
    );

    if (response.statusCode == 200) {
      debugPrint('Succeded to get athletes: \nStatus: ${response.statusCode} \nBody: ${response.body} ');

      final data = jsonDecode(response.body);
      if (data is List) {
        return List<Map<String, dynamic>>.from(data);
      } else if (data is Map && data['athletes'] is List) {
        return List<Map<String, dynamic>>.from(data['athletes']);
      }
    }
    else {
      debugPrint('Failed to get athletes: \nStatus: ${response.statusCode} \nBody: ${response.body} ');
    }
    return [];
  }

  Future<void> _fetchSportsList() async {
    setState(() {
      _sportsList = [];
    });
    try {
      final url =
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoSportsList';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getSports'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<String> sportsList;
        if (data is List) {
          sportsList =
              data
                  .map<String>((e) {
                    if (e is Map && e.containsKey('sportsID')) {
                      return e['sportsID'].toString().trim();
                    } else {
                      return '';
                    }
                  })
                  .where((s) => s.isNotEmpty)
                  .toList();
        } else if (data is Map && data['sports'] is List) {
          sportsList =
              (data['sports'] as List)
                  .map<String>((e) {
                    if (e is Map && e.containsKey('sportsID')) {
                      return e['sportsID'].toString().trim();
                    } else {
                      return '';
                    }
                  })
                  .where((s) => s.isNotEmpty)
                  .toList();
        } else {
          throw Exception('Unexpected sports list format');
        }
        setState(() {
          _sportsList = sportsList;
          _selectedSport = _expandedAthlete?['userSport']?.toString() ?? '';
        });
      } else {
        throw Exception('Failed to fetch sports list: ${response.body}');
      }
    } catch (e) {
      setState(() {
        _sportsList = [];
      });
    }
  }

  void _loadDataForTab(int tabIndex) {
    if (tabIndex == 0) {
      setState(() {
        _athleteFuture = _fetchAthletes();
      });
    } else {
      setState(() {
        _teamFuture = _fetchTeams();
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchTeams() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) return [];
    final url =
        'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';
    final body = jsonEncode({'userID': userId, 'action': 'getTeams'});
    final response = await http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: body,
    );
    if (response.statusCode == 200) {
      debugPrint('Succeded to get team: \nStatus: ${response.statusCode} \nBody: ${response.body} ');
      final data = jsonDecode(response.body);
      List<Map<String, dynamic>> teamList;
      if (data is List) {
        teamList = List<Map<String, dynamic>>.from(data);
      } else if (data is Map && data['teamName'] is List) {
        teamList = List<Map<String, dynamic>>.from(data['teamName']);
      } else {
        teamList = [];
      }
      setState(() {
        _teamList = teamList;
      });
      return teamList;
    }
     debugPrint('Failed to get team: \nStatus: ${response.statusCode} \nBody: ${response.body} ');
    return [];
  }

  void _showExpanded(int index, int buttonType, Map<String, dynamic> athlete) {
    setState(() {
      _expandedAthleteIndex = index;
      _expandedAthlete = athlete;
      // Pre-pick the sport for the dropdown
      final athleteSport = athlete['userSport']?.toString() ?? '';
      if (_sportsList.contains(athleteSport)) {
        _selectedSport = athleteSport;
      } else {
        _selectedSport = null;
      }
      _teamController = TextEditingController(text: athlete['userTeam'] ?? '');
    });
  }

  void _closeExpanded() {
    setState(() {
      _expandedAthleteIndex = null;
      _expandedAthlete = null;
      _teamController = null;
    });
  }

  Future<void> _bulkRegisterAthletesFromCSV(BuildContext context) async {
    // Pick CSV file — withData:true makes bytes available on web too
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true,
    );
    if (result == null || result.files.single.bytes == null) return;

    final rawBytes = result.files.single.bytes!;
    final content = String.fromCharCodes(rawBytes);
    final lines = content.split('\n');
    // Assume each line is an email (skip header if present)
    final emails = lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l.contains('@'))
        .toList();
    if (emails.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No valid emails found in CSV.')),
      );
      return;
    }
    int success = 0;
    int failed = 0;
    int skipped = 0;
    List<String> failedEmails = [];
    List<String> skippedEmails = [];
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            Future(() async {
              for (int i = 0; i < emails.length; i++) {
                final email = emails[i];
                String generateRandomPassword({int length = 12}) {
                  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*()_-+=';
                  final rand = Random.secure();
                  return List.generate(length, (index) => chars[rand.nextInt(chars.length)]).join();
                }
                final randomPassword = generateRandomPassword();
                try {
                  await Amplify.Auth.signUp(
                    username: email,
                    password: randomPassword,
                    options: SignUpOptions(
                      userAttributes: {
                        CognitoUserAttributeKey.email: email,
                      },
                    ),
                  );
                  success++;
                } catch (e) {
                  final errorString = e.toString();
                  if (errorString.contains('UsernameExistsException')) {
                    skipped++;
                    skippedEmails.add(email);
                  } else {
                    failed++;
                    failedEmails.add(email);
                  }
                }
                setState(() {});
              }
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Bulk registration complete: $success success, $skipped skipped (already exists), $failed failed.')),
              );
              if (failed > 0 || skipped > 0) {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('Some registrations not added'),
                    content: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (skipped > 0) ...[
                            Text('Skipped (already exists):'),
                            Text(skippedEmails.join('\n'), style: TextStyle(color: Colors.orange)),
                            SizedBox(height: 12),
                          ],
                          if (failed > 0) ...[
                            Text('Failed:'),
                            Text(failedEmails.join('\n'), style: TextStyle(color: Colors.red)),
                          ],
                        ],
                      ),
                    ),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('OK'))],
                  ),
                );
              }
            });
            return AlertDialog(
              title: Text('Registering Athletes...'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(value: (success + failed + skipped) / emails.length),
                  SizedBox(height: 16),
                  Text('Processed: \\${success + failed + skipped} / \\${emails.length}'),
                  if (skipped > 0) Text('Skipped: $skipped', style: TextStyle(color: Colors.orange)),
                  if (failed > 0) Text('Failed: $failed', style: TextStyle(color: Colors.red)),
                ],
              ),
            );
          },
        );
      },
    );
  }


  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: kIsWeb ? Colors.transparent : _kTmBgContent,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              // ── Scrollable content ──────────────────────────────────────
              SingleChildScrollView(
                padding: EdgeInsets.only(
                  bottom: kIsWeb ? 32 : 100,
                  left: kIsWeb ? 32 : 16,
                  right: kIsWeb ? 32 : 16,
                  top: kIsWeb ? 0 : 8,
                ),
                child: Center(
                  child: wirePanel(
                    border: Border.all(color: Colors.transparent),
                    height: MediaQuery.of(context).size.height,
                    width: kIsWeb ? 900 : MediaQuery.of(context).size.width * 0.95,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Inline page header ──────────────────────────
                        wirePanel(
                          border: Border.all(color: Colors.transparent),
                          width: MediaQuery.of(context).size.width * 0.95,
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                            
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _userType?.toLowerCase() == 'team'
                                          ? 'Team Management'
                                          : 'User Management',
                                      style: TextStyle(
                                        fontSize: 20.sp.clamp(18, 24),
                                        fontWeight: FontWeight.w600,
                                        color: _kTmTextDark,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Manage athletes, coaches and team assignments',
                                      style: TextStyle(
                                        fontSize: 12.sp.clamp(11, 14),
                                        color: _kTmTextMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // ── Tab row (pill style) ────────────────────────
                        _TmCard(
                          title: _userType?.toLowerCase() == 'athlete'
                              ? 'Coach & Team View'
                              : 'Roster Management',
                          subtitle: _selectedIndex == 0
                              ? 'View and assign athletes to teams'
                              : 'Create and manage your team groups',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Tab pills
                              Wrap(
                                spacing: 8,
                                children: [
                                  _TmTab(
                                    label: _userType?.toLowerCase() == 'athlete'
                                        ? 'Coach'
                                        : 'Athletes',
                                    active: _selectedIndex == 0,
                                    onTap: () => setState(() {
                                      _selectedIndex = 0;
                                      _loadDataForTab(0);
                                    }),
                                  ),
                                  _TmTab(
                                    label: 'Teams',
                                    active: _selectedIndex == 1,
                                    onTap: () => setState(() {
                                      _selectedIndex = 1;
                                      _loadDataForTab(1);
                                    }),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),

                              // ── Athletes tab content ──────────────────
                              if (_selectedIndex == 0) ...[
                                _buildAthletesSection(context),
                              ] else ...[
                                _buildTeamsSection(context),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),

              // ── FAB ────────────────────────────────────────────────────
              if (_userType?.toUpperCase() == 'COACH' ||
                  _userType?.toUpperCase() == 'TEAM')
                Positioned(
                  bottom: kIsWeb ? 24 : 90,
                  right: kIsWeb ? 32 : 24,
                  child: FloatingActionButton.extended(
                    backgroundColor: _kTmAccentBlue,
                    foregroundColor: Colors.white,
                    elevation: 2,
                    icon: const Icon(Icons.person_add_outlined, size: 20),
                    label: const Text('Add',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w500)),
                    onPressed: () => _showAddSheet(context),
                  ),
                ),

              // ── Athlete detail overlay ──────────────────────────────────
              if (_expandedAthleteIndex != null && _selectedIndex == 0) ...[
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(color: Colors.black.withValues(alpha: 0.25)),
                  ),
                ),
                Center(child: _buildDetailCard()),
              ],

              // ── Nav bar overlay ─────────────────────────────────────────
              Positioned(
                left: kIsWeb ? 0 : 24,
                top: kIsWeb ? 0 : null,
                bottom: kIsWeb ? 0 : 10,
                right: kIsWeb ? null : 24,
                child: CustomNavBar(selectedIndex: 5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Athletes section ──────────────────────────────────────────────────────
  Widget _buildAthletesSection(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _athleteFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return _emptyState(Icons.error_outline, 'Error loading athletes');
        }
        final athletes = snapshot.data ?? [];
        if (athletes.isEmpty) {
          return _emptyState(Icons.people_outline, 'No athletes found');
        }

        final teamNames = _teamList
            .map((t) => t['teamName']?.toString() ?? '')
            .where((t) => t.isNotEmpty)
            .toSet()
            .toList();

        return Column(
          children: athletes.asMap().entries.map((entry) {
            final i = entry.key;
            final athlete = entry.value;
            final firstName = (athlete['userFirstName'] ?? '').toString();
            final lastName  = (athlete['userLastName']  ?? '').toString();
            final team      = (athlete['userTeam']      ?? '').toString();
            final validTeam = teamNames.contains(team)
                ? team
                : (teamNames.isNotEmpty ? teamNames.first : null);

            return _AthleteRow(
              firstName: firstName,
              lastName: lastName,
              validTeam: validTeam,
              teamNames: teamNames,
              onNameTap: () => _showExpanded(i, 0, athlete),
              onInfoTap: () => _showExpanded(i, 1, athlete),
              onTeamChanged: (val) async {
                setState(() => _expandedAthlete?['userTeam'] = val);
                final teamObj = _teamList.firstWhere(
                  (t) => t['teamName']?.toString() == val,
                  orElse: () => {},
                );
                final sport  = teamObj['teamSportName']?.toString() ?? '';
                final userId = athlete['userDataId'] ?? '';
                final response = await http.post(
                  Uri.parse(
                      'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({
                    'userID': userId,
                    'userTeam': val ?? '',
                    'userSport': sport,
                    'action': 'fromUpdate',
                  }),
                );
                if (!context.mounted) return;
                final ok = response.statusCode == 200 || response.statusCode == 201;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? 'Team updated!' : 'Failed: ${response.body}'),
                  backgroundColor: ok ? const Color(0xFF059669) : Colors.red,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  duration: const Duration(seconds: 2),
                ));
                if (ok) _loadDataForTab(_selectedIndex);
              },
            );
          }).toList(),
        );
      },
    );
  }

  // ── Teams section ─────────────────────────────────────────────────────────
  Widget _buildTeamsSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Add team form ──────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: _kTmBgContent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kTmBorderLight),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Create a new team',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kTmTextDark)),
              const SizedBox(height: 12),
              TextField(
                controller: _teamController,
                style: const TextStyle(fontSize: 14, color: _kTmTextDark),
                decoration: InputDecoration(
                  hintText: 'Team name',
                  hintStyle: const TextStyle(color: _kTmTextMuted, fontSize: 13),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmAccentBlue)),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: (_selectedSport != null &&
                        _sportsList.contains(_selectedSport))
                    ? _selectedSport
                    : null,
                dropdownColor: _kTmBgWhite,
                style: const TextStyle(fontSize: 13, color: _kTmTextDark),
                decoration: InputDecoration(
                  hintText: 'Select sport',
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: _kTmAccentBlue)),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('Select sport',
                        style: TextStyle(color: _kTmTextMuted, fontSize: 13)),
                  ),
                  ..._sportsList.toSet().map((s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.toUpperCase(),
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: _kTmTextDark)),
                      )),
                ],
                onChanged: (val) => setState(() => _selectedSport = val),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Team',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w500)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kTmAccentBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    final userId = prefs.getString('userId') ?? '';
                    final rawName  = (_teamController?.text ?? '').trim();
                    final rawSport = (_selectedSport ?? '').trim();
                    if (rawName.isEmpty || rawSport.isEmpty) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Team name and sport are required')));
                      return;
                    }
                    final teamName = rawName.toUpperCase();
                    final response = await http.post(
                      Uri.parse(
                          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement'),
                      headers: {'Content-Type': 'application/json'},
                      body: jsonEncode({
                        'userID': userId,
                        'teamName': teamName,
                        'teamSportName': rawSport,
                        'action': 'addTeam',
                      }),
                    );
                    if (!context.mounted) return;
                    final ok = response.statusCode == 200 || response.statusCode == 201;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ok
                          ? 'Team "$teamName" added!'
                          : 'Failed: ${response.body}'),
                      backgroundColor: ok ? const Color(0xFF059669) : Colors.red,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      duration: const Duration(seconds: 2),
                    ));
                    if (ok) {
                      setState(() {
                        _teamController?.clear();
                        _selectedSport = rawSport;
                      });
                      _loadDataForTab(1);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Team list ──────────────────────────────────────────────
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _teamFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final teams = snapshot.data ?? [];
            if (teams.isEmpty) {
              return _emptyState(Icons.group_outlined, 'No teams yet');
            }
            return Column(
              children: teams.map((team) {
                final teamId       = team['teamId']       ?? '';
                final teamName     = team['teamName']     ?? '';
                final teamSport    = team['teamSportName'] ?? '';
                return _TeamRow(
                  teamName: teamName,
                  sportName: teamSport,
                  onDelete: () async {
                    final response = await http.post(
                      Uri.parse(
                          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement'),
                      headers: {'Content-Type': 'application/json'},
                      body: jsonEncode({
                        'teamId': teamId,
                        'action': 'deleteTeam',
                      }),
                    );
                    if (!context.mounted) return;
                    final ok = response.statusCode == 200 || response.statusCode == 201;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(ok
                          ? 'Team "$teamName" deleted!'
                          : 'Failed: ${response.body}'),
                      backgroundColor: ok ? const Color(0xFF059669) : Colors.red,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      duration: const Duration(seconds: 2),
                    ));
                    if (ok) _loadDataForTab(1);
                  },
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  // ── Athlete detail card overlay ───────────────────────────────────────────
  Widget _buildDetailCard() {
    return Container(
      width: 360,
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kTmBgWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kTmBorderLight),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, 6))
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _kTmAccentBlueLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.person_outline,
                        color: _kTmAccentBlue, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_expandedAthlete?['userFirstName'] ?? ''} ${_expandedAthlete?['userLastName'] ?? ''}',
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _kTmTextDark),
                        ),
                        Text(
                          _expandedAthlete?['userSport'] ?? '',
                          style: const TextStyle(
                              fontSize: 12, color: _kTmTextMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(color: _kTmBorderLight, height: 1),
              const SizedBox(height: 16),
              _detailRow(Icons.groups_outlined, 'Team',
                  _expandedAthlete?['userTeam'] ?? '—'),
              const SizedBox(height: 10),
              _detailRow(Icons.sports_outlined, 'Sport',
                  _expandedAthlete?['userSport'] ?? '—'),
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _closeExpanded,
                  style: TextButton.styleFrom(
                    foregroundColor: _kTmAccentBlue,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Close',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w500)),
                ),
              ),
            ],
          ),
          if (_isLoadingUpdate)
            Positioned.fill(
              child: Container(
                color: Colors.white.withValues(alpha: 0.85),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _kTmTextMuted),
        const SizedBox(width: 8),
        Text('$label: ',
            style: const TextStyle(
                fontSize: 13,
                color: _kTmTextMuted,
                fontWeight: FontWeight.w500)),
        Expanded(
          child: Text(value,
              style: const TextStyle(
                  fontSize: 13,
                  color: _kTmTextDark,
                  fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────
  Widget _emptyState(IconData icon, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 40, color: _kTmBorderLight),
            const SizedBox(height: 12),
            Text(message,
                style: const TextStyle(fontSize: 13, color: _kTmTextMuted)),
          ],
        ),
      ),
    );
  }

  // ── Add-athlete bottom sheet ──────────────────────────────────────────────
  void _showAddSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _kTmBgWhite,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Add Athletes',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: _kTmTextDark)),
            const SizedBox(height: 4),
            const Text('Register new athletes individually or in bulk',
                style: TextStyle(fontSize: 12, color: _kTmTextMuted)),
            const SizedBox(height: 20),
            _sheetButton(
              ctx,
              icon: Icons.person_add_outlined,
              label: 'Add Single Athlete',
              color: _kTmAccentBlue,
              onTap: () {
                Navigator.pop(ctx);
                _showSingleAthleteDialog(context);
              },
            ),
            const SizedBox(height: 10),
            _sheetButton(
              ctx,
              icon: Icons.upload_file_outlined,
              label: 'Bulk Add via CSV',
              color: const Color(0xFF059669),
              onTap: () {
                Navigator.pop(ctx);
                _bulkRegisterAthletesFromCSV(context);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _sheetButton(BuildContext ctx,
      {required IconData icon,
      required String label,
      required Color color,
      required VoidCallback onTap}) {
    return SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        icon: Icon(icon, size: 18),
        label: Text(label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: onTap,
      ),
    );
  }

  void _showSingleAthleteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kTmBgWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add an Athlete',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _kTmTextDark)),
        content: SizedBox(
          width: 320,
          child: TextField(
            controller: emailController,
            style: const TextStyle(fontSize: 14, color: _kTmTextDark),
            decoration: InputDecoration(
              hintText: 'athlete@email.com',
              hintStyle: const TextStyle(color: _kTmTextMuted, fontSize: 13),
              labelText: 'Email',
              labelStyle: const TextStyle(color: _kTmTextMuted),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kTmBorderLight)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kTmBorderLight)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kTmAccentBlue)),
            ),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: _kTmTextMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kTmAccentBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isEmpty) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Email is required')));
                return;
              }
              String randomPwd({int length = 12}) {
                const chars =
                    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*()_-+=';
                final rand = Random.secure();
                return List.generate(
                    length, (_) => chars[rand.nextInt(chars.length)]).join();
              }

              try {
                await Amplify.Auth.signUp(
                  username: email,
                  password: randomPwd(),
                  options: SignUpOptions(userAttributes: {
                    CognitoUserAttributeKey.email: email,
                  }),
                );
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                    content: Text(
                        'Athlete registered! They must confirm their email and reset their password.')));
                Navigator.pop(ctx);
              } on AuthException catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Failed: ${e.message}')));
              }
            },
            child: const Text('Add Athlete'),
          ),
        ],
      ),
    );
  }
}

// ── Card wrapper (mirrors _SettingsCard from sport_settings_page) ──────────
class _TmCard extends StatelessWidget {
  const _TmCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _kTmBgWhite,
        border: Border.all(color: _kTmBorderLight),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _kTmTextDark)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: const TextStyle(fontSize: 12, color: _kTmTextMuted)),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

// ── Tab pill button (mirrors _MetricTab from sport_settings_page) ──────────
class _TmTab extends StatelessWidget {
  const _TmTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _kTmAccentBlueLight : _kTmBgWhite,
          border: Border.all(
              color: active ? _kTmAccentBlue : _kTmBorderLight),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: active ? _kTmAccentBlue : _kTmTextDark,
          ),
        ),
      ),
    );
  }
}

// ── Single athlete row ─────────────────────────────────────────────────────
class _AthleteRow extends StatelessWidget {
  const _AthleteRow({
    required this.firstName,
    required this.lastName,
    required this.validTeam,
    required this.teamNames,
    required this.onNameTap,
    required this.onInfoTap,
    required this.onTeamChanged,
  });

  final String firstName;
  final String lastName;
  final String? validTeam;
  final List<String> teamNames;
  final VoidCallback onNameTap;
  final VoidCallback onInfoTap;
  final void Function(String?) onTeamChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _kTmBgContent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kTmBorderLight),
      ),
      child: Row(
        children: [
          // Avatar circle
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _kTmAccentBlueLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person_outline,
                size: 18, color: _kTmAccentBlue),
          ),
          const SizedBox(width: 12),

          // Name (tappable)
          Expanded(
            child: GestureDetector(
              onTap: onNameTap,
              child: Text(
                '$firstName $lastName',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _kTmTextDark),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Team dropdown
          if (teamNames.isNotEmpty)
            SizedBox(
              width: 130,
              child: DropdownButtonFormField<String>(
                initialValue: validTeam,
                isDense: true,
                isExpanded: true,
                dropdownColor: _kTmBgWhite,
                icon: const Icon(Icons.expand_more,
                    size: 16, color: _kTmTextMuted),
                style: const TextStyle(fontSize: 12, color: _kTmTextDark),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: _kTmBorderLight)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: _kTmAccentBlue)),
                ),
                items: teamNames
                    .map((n) => DropdownMenuItem(
                          value: n,
                          child: Text(n,
                              style: const TextStyle(
                                  fontSize: 12, color: _kTmTextDark)),
                        ))
                    .toList(),
                onChanged: onTeamChanged,
              ),
            ),
          const SizedBox(width: 8),

          // Info button
          InkWell(
            onTap: onInfoTap,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                border: Border.all(color: _kTmBorderLight),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.info_outline,
                  size: 16, color: _kTmTextMuted),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Single team row ────────────────────────────────────────────────────────
class _TeamRow extends StatelessWidget {
  const _TeamRow({
    required this.teamName,
    required this.sportName,
    required this.onDelete,
  });

  final String teamName;
  final String sportName;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _kTmBgContent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kTmBorderLight),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _kTmAccentBlueLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.groups_outlined,
                size: 18, color: _kTmAccentBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(teamName,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _kTmTextDark)),
                if (sportName.isNotEmpty)
                  Text(sportName,
                      style: const TextStyle(
                          fontSize: 11, color: _kTmTextMuted)),
              ],
            ),
          ),
          // Delete
          InkWell(
            onTap: onDelete,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.delete_outline,
                  size: 16, color: Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );
  }
}
