import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../global_data.dart';
import '../widgets/custom_nav_bar.dart';

// ── Design tokens (mirrors kivomotion-settings.html) ──────────────────────
const _kAccentBlue      = Color(0xFF4A90E2);
const _kAccentBlueLight = Color(0x264A90E2); // rgba(74,144,226,0.15)
const _kTextDark        = Color(0xFF1F2937);
const _kTextMuted       = Color(0xFF9CA3AF);
const _kBorderLight     = Color(0xFFE5E7EB);
const _kBgContent       = Color(0xFFF9FAFB);
const _kBgWhite         = Colors.white;

const List<Color> _kZoneColors = [
  Color(0xFFC0DD97), // Z1
  Color(0xFF97C459), // Z2
  Color(0xFF5DCAA5), // Z3
  Color(0xFFFAC775), // Z4
  Color(0xFFEF9F27), // Z5
  Color(0xFFE24B4A), // Z6
];

const List<String> _kZoneLabels = [
  'Very Low', 'Low', 'Moderate', 'High', 'Very High', 'Maximum',
];

// ── Entry point ───────────────────────────────────────────────────────────
class SportSettingsPage extends StatefulWidget {
  const SportSettingsPage({super.key});

  @override
  State<SportSettingsPage> createState() => _SportSettingsPageState();
}

class _SportSettingsPageState extends State<SportSettingsPage> {
  // ── State ────────────────────────────────────────────────────────────────
  List<String> _sportsList = [];
  String? _selectedSport;
  String _userType = '';
  bool _saving = false;

  /// One of: 'velocity' | 'acceleration' | 'deceleration'
  String _selectedMetric = 'velocity';

  // Controllers: [zone 0..5]
  // velocity
  final List<TextEditingController> _velLow =
      List.generate(6, (_) => TextEditingController());
  final List<TextEditingController> _velHigh =
      List.generate(6, (_) => TextEditingController());
  // acceleration
  final List<TextEditingController> _accLow =
      List.generate(6, (_) => TextEditingController());
  final List<TextEditingController> _accHigh =
      List.generate(6, (_) => TextEditingController());
  // deceleration
  final List<TextEditingController> _decLow =
      List.generate(6, (_) => TextEditingController());
  final List<TextEditingController> _decHigh =
      List.generate(6, (_) => TextEditingController());

  // ── Lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadPrefsAndFetchSports();
  }

  @override
  void dispose() {
    for (final c in [
      ..._velLow, ..._velHigh,
      ..._accLow, ..._accHigh,
      ..._decLow, ..._decHigh,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Data loading ─────────────────────────────────────────────────────────
  Future<void> _loadPrefsAndFetchSports() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _selectedSport = prefs.getString('userSport');
      _userType = prefs.getString('userType') ?? '';
    });
    await _fetchSportsList();
    await _prefillAllControllers();
  }

  Future<void> _fetchSportsList() async {
    try {
      final response = await http.post(
        Uri.parse(
            'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoSportsList'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getSports'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<String> list;
        if (data is List) {
          list = data
              .map<String>((e) => (e is Map && e.containsKey('sportsID'))
                  ? e['sportsID'].toString().trim()
                  : '')
              .where((s) => s.isNotEmpty)
              .toList();
        } else if (data is Map && data['sports'] is List) {
          list = (data['sports'] as List)
              .map<String>((e) => (e is Map && e.containsKey('sportsID'))
                  ? e['sportsID'].toString().trim()
                  : '')
              .where((s) => s.isNotEmpty)
              .toList();
        } else {
          list = [];
        }
        if (mounted) setState(() => _sportsList = list);
      }
    } catch (_) {
      if (mounted) setState(() => _sportsList = []);
    }
  }

  // ── SharedPreferences threshold helpers ──────────────────────────────────
  String _prefKey(String sport, String metric, String band, int zoneIndex) =>
      'threshold_${sport.toLowerCase()}_${metric}_${band}_$zoneIndex';

  Future<void> _prefillAllControllers() async {
    final prefs = await SharedPreferences.getInstance();
    final sport = (prefs.getString('userSport') ?? '').toLowerCase();

    void fill(List<TextEditingController> low,
        List<TextEditingController> high, String metric, String band) {
      for (int i = 0; i < 6; i++) {
        final raw = prefs.getString(_prefKey(sport, metric, band, i + 1));
        if (raw != null) {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          low[i].text = m['low']?.toString() ?? '';
          high[i].text = m['high']?.toString() ?? '';
        } else {
          low[i].text = '';
          high[i].text = '';
        }
      }
    }

    fill(_velLow, _velHigh, 'velocity', 'velocity');
    fill(_accLow, _accHigh, 'acceleration', 'acceleration');
    fill(_decLow, _decHigh, 'deceleration', 'deceleration');
    if (mounted) setState(() {});
  }

  Future<void> _saveThresholds() async {
    setState(() => _saving = true);
    final prefs = await SharedPreferences.getInstance();
    final sport = (prefs.getString('userSport') ?? 'default').toLowerCase();
    final now = DateTime.now().toIso8601String();

    Future<void> write(List<TextEditingController> low,
        List<TextEditingController> high, String metric, String band) async {
      for (int i = 0; i < 6; i++) {
        await prefs.setString(
          _prefKey(sport, metric, band, i + 1),
          jsonEncode({'low': low[i].text, 'high': high[i].text, 'updatedAt': now}),
        );
      }
    }

    await write(_velLow, _velHigh, 'velocity', 'velocity');
    await write(_accLow, _accHigh, 'acceleration', 'acceleration');
    await write(_decLow, _decHigh, 'deceleration', 'deceleration');

    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Thresholds saved!'),
        backgroundColor: const Color(0xFF059669),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Future<void> _updateSport(String sport) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId') ?? '';
    final response = await http.post(
      Uri.parse(
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
          {'userID': userId, 'userSport': sport, 'action': 'fromUpdate'}),
    );
    if (response.statusCode == 200) {
      await prefs.setString('userSport', sport);
      if (mounted) setState(() => _selectedSport = sport);
      await _prefillAllControllers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sport updated to $sport'),
            backgroundColor: const Color(0xFF059669),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Update error: ${response.statusCode}'),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // ── Controller accessors ──────────────────────────────────────────────────
  List<TextEditingController> get _currentLow {
    switch (_selectedMetric) {
      case 'acceleration':
        return _accLow;
      case 'deceleration':
        return _decLow;
      default:
        return _velLow;
    }
  }

  List<TextEditingController> get _currentHigh {
    switch (_selectedMetric) {
      case 'acceleration':
        return _accHigh;
      case 'deceleration':
        return _decHigh;
      default:
        return _velHigh;
    }
  }

  String get _bandLabel =>
      _selectedMetric == 'velocity' ? 'Absolute (km/h)' : 'Absolute (m/s\u00b2)';

  String get _unitLabel =>
      _selectedMetric == 'velocity' ? 'km/h' : 'm/s\u00b2';

  String get _maxRefLabel {
    switch (_selectedMetric) {
      case 'velocity':
        return 'Max reference: 32.0 km/h';
      case 'acceleration':
        return 'Max reference: 5.0 m/s\u00b2';
      case 'deceleration':
        return 'Max reference: 6.0 m/s\u00b2';
      default:
        return '';
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final uniqueSports =
        _sportsList.toSet().where((s) => s.isNotEmpty).toList();
    final validSport = uniqueSports.contains(_selectedSport)
        ? _selectedSport
        : (uniqueSports.isNotEmpty ? uniqueSports.first : null);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : _kBgContent,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // ── Scrollable content ─────────────────────────────────
            SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: kIsWeb ? 32 : 100,
                left: kIsWeb ? 32 : 16,
                right: kIsWeb ? 32 : 16,
                top: kIsWeb ? 0 : 8,
              ),
              child: wirePanel(
                border: Border.all(color: Colors.transparent),
                width: MediaQuery.of(context).size.width * 0.95,
                height: kIsWeb ? MediaQuery.of(context).size.height : null,
                  child: Column(
                    mainAxisSize: MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      wirePanel(
                        border: Border.all(color: Colors.transparent),
                        width: kIsWeb ? 900 : MediaQuery.of(context).size.width * 0.95,
                        child: Row(
                          children: [ 
                          IconButton(
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: Colors.black87,
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                                tooltip: 'Back',
                              ),
                          Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sport Settings',
                              style: TextStyle(
                                fontSize: 20.sp.clamp(18, 24),
                                fontWeight: FontWeight.w600,
                                color: _kTextDark,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Configure zones for velocity and acceleration',
                              style: TextStyle(
                                fontSize: 12,
                                color: _kTextMuted,
                              ),
                            ),
                          ],
                        ),
                          ]
                        )
                      ),
                      const SizedBox(height: 20),
                       wirePanel(
                        border: Border.all(color: Colors.transparent),
                        width: kIsWeb ? 900 : MediaQuery.of(context).size.width * 0.95,
                        child: _buildSportCard(uniqueSports, validSport),
                      ),
                      if (_userType.toUpperCase() == 'TEAM') ...[

                        const SizedBox(height: 20),
                      ],
                      wirePanel(
                        border: Border.all(color: Colors.transparent),
                        width: kIsWeb ? 900 : MediaQuery.of(context).size.width * 0.95,
                        child: _buildThresholdCard()
                      )
                      
                    ],
                  ),
              // child: Center(
              //   child: ConstrainedBox(
              //     constraints: const BoxConstraints(maxWidth: 900, ),
              //     child: Column(
              //       crossAxisAlignment: CrossAxisAlignment.start,
              //       children: [
              //         wirePanel(
              //           child: Column(
              //             crossAxisAlignment: CrossAxisAlignment.start,
              //             children: [
              //               Text(
              //                 'Sport Settings',
              //                 style: TextStyle(
              //                   fontSize: 20.sp.clamp(18, 24),
              //                   fontWeight: FontWeight.w600,
              //                   color: _kTextDark,
              //                   letterSpacing: -0.3,
              //                 ),
              //               ),
              //               const SizedBox(height: 2),
              //               Text(
              //                 'Configure zones for velocity, acceleration and deceleration',
              //                 style: TextStyle(
              //                   fontSize: 12.sp.clamp(11, 14),
              //                   color: _kTextMuted,
              //                 ),
              //               ),
              //             ],
              //           ),
              //         ),
              //         const SizedBox(height: 20),
              //         if (_userType.toUpperCase() == 'COACH') ...[
              //           _buildSportCard(uniqueSports, validSport),
              //           const SizedBox(height: 20),
              //         ],
              //         _buildThresholdCard(),
              //       ],
              //     ),
              //   ),
              // ),
              )
            ),

            // ── Nav bar overlay ────────────────────────────────────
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
    ), // Scaffold
    ); // GestureDetector
  }

  // ── Sport selector card ───────────────────────────────────────────────────
  Widget _buildSportCard(List<String> sports, String? validSport) {
    return _SettingsCard(
      title: 'Primary Sport',
      subtitle: 'The sport used for threshold calculations and data upload.',
      child: DropdownButtonFormField<String>(
        value: validSport,
        isExpanded: true,
        items: sports
            .map((s) => DropdownMenuItem(
                  value: s,
                  child: Text(
                    s.toUpperCase(),
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: _kTextDark),
                  ),
                ))
            .toList(),
        onChanged: (v) {
          if (v != null) _updateSport(v);
        },
        decoration: InputDecoration(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorderLight),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorderLight),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kAccentBlue),
          ),
        ),
        dropdownColor: _kBgWhite,
        style: const TextStyle(fontSize: 14, color: _kTextDark),
      ),
    );
  }

  // ── Threshold card ────────────────────────────────────────────────────────
  Widget _buildThresholdCard() {
    return _SettingsCard(
      title: 'Threshold Settings',
      subtitle: 'Configure zones for velocity, acceleration, and deceleration',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMetricTabs(),
          const SizedBox(height: 16),
          if (_selectedMetric == 'acceleration') ...[
            _InfoBanner(
              color: const Color(0xFFECFDF5),
              textColor: const Color(0xFF065F46),
              icon: Icons.info_outline,
              text:
                  'Research note: Peak acceleration typically 4.5\u20135.5 m/s\u00b2 in elite football.',
            ),
            const SizedBox(height: 16),
          ] else if (_selectedMetric == 'deceleration') ...[
            _InfoBanner(
              color: const Color(0xFFEFF6FF),
              textColor: const Color(0xFF1E40AF),
              icon: Icons.info_outline,
              text:
                  'Research note: Peak deceleration typically 5.7\u20136.3 m/s\u00b2 \u2014 higher than acceleration.',
            ),
            const SizedBox(height: 16),
          ],
          _buildZoneBand(),
          const SizedBox(height: 16),
          _buildZoneEditor(),
          const SizedBox(height: 24),
          _buildSaveRow(),
        ],
      ),
    );
  }

  // ── Metric tabs ───────────────────────────────────────────────────────────
  Widget _buildMetricTabs() {
    const tabs = [
      ('velocity', 'Velocity'),
      ('acceleration', 'Acceleration'),
      ('deceleration', 'Deceleration'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: tabs
          .map((t) => _MetricTab(
                label: t.$2,
                active: _selectedMetric == t.$1,
                onTap: () => setState(() => _selectedMetric = t.$1),
              ))
          .toList(),
    );
  }

  // ── Zone band visual ──────────────────────────────────────────────────────
  Widget _buildZoneBand() {
    final lows = _currentLow;
    final highs = _currentHigh;
    final labels = List.generate(6, (i) {
      final lo = lows[i].text.isEmpty ? '?' : lows[i].text;
      final hi = highs[i].text.isEmpty ? '?' : highs[i].text;
      return '$lo\u2013$hi';
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _bandLabel,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _kTextMuted),
            ),
            const Text(
              'Editing \u2193',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _kAccentBlue),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 40,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: _kAccentBlue.withOpacity(0.3),
                blurRadius: 0,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Row(
            children: List.generate(6, (i) {
              return Expanded(
                child: Container(
                  color: _kZoneColors[i],
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: i < 4
                              ? const Color(0xFF1B4332)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  // ── Zone editor grid ──────────────────────────────────────────────────────
  Widget _buildZoneEditor() {
    final lows = _currentLow;
    final highs = _currentHigh;
    final unit = _unitLabel;

    return Container(
      decoration: BoxDecoration(
        color: _kBgContent,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Edit zones ($unit)',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _kTextDark),
              ),
              Text(
                _maxRefLabel,
                style: const TextStyle(fontSize: 11, color: _kTextMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (ctx, constraints) {
              final narrow = constraints.maxWidth < 480;
              if (narrow) {
                return Column(
                  children: [
                    _zoneInputRow(0, 3, lows, highs, unit),
                    const SizedBox(height: 12),
                    _zoneInputRow(3, 6, lows, highs, unit),
                  ],
                );
              }
              return _zoneInputRow(0, 6, lows, highs, unit);
            },
          ),
        ],
      ),
    );
  }

  Widget _zoneInputRow(int from, int to, List<TextEditingController> lows,
      List<TextEditingController> highs, String unit) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(to - from, (idx) {
        final i = from + idx;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: idx < (to - from - 1) ? 12.0 : 0),
            child: _ZoneInputGroup(
              color: _kZoneColors[i],
              label: _kZoneLabels[i],
              lowCtrl: lows[i],
              highCtrl: highs[i],
              unit: unit,
              isDecel: _selectedMetric == 'deceleration',
            ),
          ),
        );
      }),
    );
  }

  // ── Save button row ───────────────────────────────────────────────────────
  Widget _buildSaveRow() {
    return Row(
      children: [
        SizedBox(
          height: 40,
          child: ElevatedButton.icon(
            icon: _saving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save, size: 16),
            label: const Text('Save thresholds'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kAccentBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              textStyle: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w500),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            onPressed: _saving ? null : _saveThresholds,
          ),
        ),
      ],
    );
  }
}

// ── Reusable card wrapper ──────────────────────────────────────────────────
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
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
        color: _kBgWhite,
        border: Border.all(color: _kBorderLight),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _kTextDark)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: const TextStyle(fontSize: 13, color: _kTextMuted)),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

// ── Metric tab pill button ─────────────────────────────────────────────────
class _MetricTab extends StatelessWidget {
  const _MetricTab({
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
          color: active ? _kAccentBlueLight : _kBgWhite,
          border: Border.all(
              color: active ? _kAccentBlue : _kBorderLight),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: active ? _kAccentBlue : _kTextDark,
          ),
        ),
      ),
    );
  }
}

// ── Info banner ────────────────────────────────────────────────────────────
class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.color,
    required this.textColor,
    required this.icon,
    required this.text,
  });

  final Color color;
  final Color textColor;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: textColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 12, color: textColor)),
          ),
        ],
      ),
    );
  }
}

// ── Per-zone input group (color dot + label + low-high inputs) ─────────────
class _ZoneInputGroup extends StatelessWidget {
  const _ZoneInputGroup({
    required this.color,
    required this.label,
    required this.lowCtrl,
    required this.highCtrl,
    required this.unit,
    required this.isDecel,
  });

  final Color color;
  final String label;
  final TextEditingController lowCtrl;
  final TextEditingController highCtrl;
  final String unit;
  final bool isDecel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Color bar
        Container(
          width: double.infinity,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: _kTextDark),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SmallInput(controller: lowCtrl, isDecel: isDecel),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: Text('\u2013',
                  style: TextStyle(fontSize: 10, color: _kTextMuted)),
            ),
            _SmallInput(controller: highCtrl, isDecel: isDecel),
          ],
        ),
        const SizedBox(height: 4),
        Text(unit,
            style: const TextStyle(fontSize: 10, color: _kTextMuted)),
      ],
    );
  }
}

// ── Small numeric text field ───────────────────────────────────────────────
class _SmallInput extends StatelessWidget {
  const _SmallInput({required this.controller, required this.isDecel});

  final TextEditingController controller;
  final bool isDecel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      child: TextField(
        controller: controller,
        textAlign: TextAlign.center,
        keyboardType:
            const TextInputType.numberWithOptions(decimal: true, signed: true),
        inputFormatters: isDecel
            ? [const _NegativeNumberFormatter()]
            : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        textInputAction: TextInputAction.done,
        style: const TextStyle(fontSize: 11, color: _kTextDark),
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: const BorderSide(color: _kBorderLight),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: const BorderSide(color: _kBorderLight),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: const BorderSide(color: _kAccentBlue),
          ),
        ),
      ),
    );
  }
}

// ── Formatter: forces negative sign for deceleration fields ───────────────
class _NegativeNumberFormatter extends TextInputFormatter {
  const _NegativeNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (text.isEmpty || text == '-') return newValue;
    final base = text.replaceAll(RegExp(r'^[-+]+'), '');
    if (!RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(base)) return newValue;
    final neg = '-$base';
    return newValue.copyWith(
      text: neg,
      selection: TextSelection.collapsed(offset: neg.length),
      composing: TextRange.empty,
    );
  }
}
