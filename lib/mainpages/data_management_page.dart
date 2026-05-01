import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../widgets/kivo_logo.dart';
import '../global_data.dart';
import 'data_management_pages/manual_trim_insight_session_page.dart';
import 'data_management_pages/upload_page.dart';
import 'data_management_pages/view_data_page.dart';
import 'home_page.dart';
import '../widgets/custom_nav_bar.dart';

class DataManagementPage extends StatefulWidget {
  const DataManagementPage({super.key});

  @override
  State<DataManagementPage> createState() => _DataManagementPageState();
}

class DataManButton {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  DataManButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}

void smoothPush(BuildContext context, Widget page) {
  Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(0.0, 0.08);
        const end = Offset.zero;
        const curve = Curves.easeInOutCubic;
        final tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
        final fadeTween = Tween<double>(begin: 0.0, end: 1.0).chain(CurveTween(curve: curve));
        return SlideTransition(
          position: animation.drive(tween),
          child: FadeTransition(
            opacity: animation.drive(fadeTween),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 500),
    ),
  );
}

class _DataManagementPageState extends State<DataManagementPage> with WidgetsBindingObserver {
  String? userId;
  String? userType;
  String? userSport;
  String? userPermissionLevel;
  String? distanceUnit;
  String? timeUnit;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    _getSessionData().then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // todo: start summary computation
      });
    });
  }

  Future<void> _getSessionData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {});
    final cachedProfile = prefs.getString('userProfile');
    if (cachedProfile != null) {
      final data = jsonDecode(cachedProfile);
      setState(() {
        userId = data['userId'] ?? '';
        userType = data['userType'] ?? '';
        userSport = data['userSport'] ?? '';
        userPermissionLevel = data['userPermissionLevel'] ?? '';
        distanceUnit = data['distanceUnit'] ?? '';
        timeUnit = data['timeUnit'] ?? '';
      });
    }
  }

  Future<void> _openTrimPage() async {
    // Allow and force landscape for trim page
    // await SystemChrome.setPreferredOrientations([
    //   DeviceOrientation.landscapeLeft,
    //   DeviceOrientation.landscapeRight,
    // // ]);
    await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => ManualTrimInsightSessionPage(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 0.08);
          const end = Offset.zero;
          const curve = Curves.easeInOutCubic;
          final tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
          final fadeTween = Tween<double>(begin: 0.0, end: 1.0).chain(CurveTween(curve: curve));
          return SlideTransition(
            position: animation.drive(tween),
            child: FadeTransition(
              opacity: animation.drive(fadeTween),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
    // Restore portrait lock when returning
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final List<DataManButton> menuButtons = [
      DataManButton(
        icon: Icons.file_upload,
        label: 'Upload',
        color: const Color(0xFF0093FF),
        onTap: () {
          smoothPush(context, const UploadPage());
        },
      ),
      if (userPermissionLevel == 'Tier One' && (userType == 'Athlete' || userType == 'Coach'|| userType == 'Team'))
        DataManButton(
          icon: Icons.content_cut,
          label: 'Trim',
          color: const Color(0xFF0093FF),
          onTap: _openTrimPage,
        ),
      DataManButton(
        icon: Icons.remove_red_eye,
        label: 'View',
        color: const Color(0xFF0093FF),
        onTap: () {
          smoothPush(context, const ViewDataPage());
        },
      ),
      if (userPermissionLevel == 'Tier Two' && (userType == 'Athlete' || userType == 'Coach'))
        DataManButton(
          icon: Icons.table_chart,
          label: 'Export',
          color: const Color(0xFF0093FF),
          onTap: () {},
        ),
    ];
    // final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.all(0.0),
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          // Center(child: KivoLogo(width: 100, height: 56)),
                          const SizedBox(height: 8),
                          Text(
                            'Data Management',
                            style: TextStyle(
                              fontSize: 22.sp.clamp(22, 28),
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).textTheme.bodyLarge?.color,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          // Card(
                          //   margin: EdgeInsets.symmetric(horizontal: kIsWeb ? 32.0 : 16.0, vertical: 8.0),
                          //   shape: RoundedRectangleBorder(
                          //     borderRadius: BorderRadius.circular(AppSizes.mediumBorderRadius),
                          //   ),
                          //   elevation: 4,
                          //   child: Padding(
                          //     padding: const EdgeInsets.all(16.0),
                          //     child: Column(
                          //       crossAxisAlignment: CrossAxisAlignment.start,
                          //       children: [
                          //         Text(
                          //           'Welcome, ${userId ?? 'User'}',
                          //           style: TextStyle(
                          //             fontSize: 18.sp.clamp(18, 24),
                          //             fontWeight: FontWeight.w600,
                          //           ),
                          //         ),
                          //         const SizedBox(height: 8),
                          //         Text(
                          //           'Use the menu to manage your data including uploading, trimming, viewing, and exporting sessions.',
                          //           style: TextStyle(
                          //             fontSize: 14.sp.clamp(14, 20),
                          //           ),
                          //         ),
                          //       ],
                          //     ),
                          //   ),
                          // ),
                          // SizedBox(height: 12),
                          SmallCenteredPanel(
                            width: 360.w.clamp(360, 1090),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Welcome, ${userId ?? 'User'}',
                                  style: TextStyle(
                                    fontSize: 18.sp.clamp(18, 24),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Use the menu to manage your data including uploading, trimming, viewing, and exporting sessions.',
                                  style: TextStyle(
                                    fontSize: 14.sp.clamp(14, 20),
                                  ),
                                ),
                              ],
                            ),
                          )
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Floating pill nav bar
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color.fromARGB(0, 255, 255, 255).withOpacity(0),
                ),
                child: CustomNavBar(selectedIndex: 3),
              ),
            ),
            Positioned(
              right: 32,
              bottom: 75.h.clamp(75, 120),
              child: _ExpandableFab(menuButtons: menuButtons),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpandableFab extends StatefulWidget {
  final List<DataManButton> menuButtons;
  const _ExpandableFab({required this.menuButtons});

  @override
  State<_ExpandableFab> createState() => _ExpandableFabState();
}

class _ExpandableFabState extends State<_ExpandableFab> with SingleTickerProviderStateMixin {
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
      if (_expanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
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
          ...List.generate(widget.menuButtons.length, (i) {
            final offset = 70.0 * (i + 1);
            return AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              right: _expanded ? 0 : 0,
              bottom: _expanded ? offset : 50,
              curve: Curves.easeInOut,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _expanded ? 1 : 0,
                child: SizedBox(
                  height: 56,
                  child: FloatingActionButton.extended(
                    heroTag: 'fab_${widget.menuButtons[i].label}',
                    backgroundColor: widget.menuButtons[i].color,
                    icon: Icon(widget.menuButtons[i].icon, color: Colors.white),
                    label: Text(widget.menuButtons[i].label, style: TextStyle(fontSize: 12.sp.clamp(12, 22), color: Colors.white)),
                    onPressed: () {
                      _toggle();
                      widget.menuButtons[i].onTap();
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
                heroTag: 'fab_main',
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
