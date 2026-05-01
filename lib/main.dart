// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kivomotion/mainpages/home_page.dart';
import 'package:kivomotion/utils/insights_session_service.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_storage_s3/amplify_storage_s3.dart';
import 'amplifyconfiguration.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:showcaseview/showcaseview.dart';
import 'widgets/kivo_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mainpages/connection_status_page.dart';
import 'admin/admin_home_page.dart';
import 'providers/providers.dart';
import 'auth/login_page.dart';
import 'mainpages/setup_journey_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _configureAmplify();
  await InsightsSessionService.instance.init();
  runApp(
    const ProviderScope(
      child: KivoApp(),
    ),
  );
}

/// Root widget — consumes [themeProvider] so the whole tree reacts to theme
/// changes without a file-level ValueNotifier.
class KivoApp extends ConsumerWidget {
  const KivoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    return ShowCaseWidget(
      builder: (context) => MaterialApp(
        theme: ThemeData(
          brightness: Brightness.light,
          scaffoldBackgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
          cardColor: Colors.white,
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF0093FF),
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: Colors.black87,
          ),
          iconTheme: const IconThemeData(color: Colors.black87),
          textTheme: ThemeData.light().textTheme.apply(
            bodyColor: Colors.black87,
            displayColor: Colors.black87,
          ),
        ),
        darkTheme: ThemeData.dark(),
        themeMode: themeMode,
        builder: kIsWeb
            ? (context, child) => Stack(
                  fit: StackFit.expand,
                  children: [
                    // Background image
                    Image.asset('assets/images/bg.png', fit: BoxFit.cover),
                    // Frosted-glass blur overlay
                    BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    // Page content
                    child!,
                  ],
                )
            : null,
        home: const LandingPage(),
        routes: {
          '/connections': (context) => const ConnectionStatusPage(),
        },
      ),
    );
  }
}

Future<void> _configureAmplify() async {
  if (!Amplify.isConfigured) {
    await Amplify.addPlugin(AmplifyAuthCognito());
    await Amplify.addPlugin(AmplifyStorageS3());
    await Amplify.configure(amplifyconfig);
  }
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

class LandingPage extends ConsumerStatefulWidget {
  const LandingPage({super.key});

  @override
  ConsumerState<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends ConsumerState<LandingPage> {
  bool _checkingSession = true;
  bool _sessionChecked = false;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final setupJourney = prefs.getBool('setupJourney') ?? false;
    final isAdmin = prefs.getBool('isAdmin') ?? false;
    await Future.delayed(const Duration(milliseconds: 400));

    // Seed the authProvider so downstream providers have the identity immediately.
    if (userId != null && userId.isNotEmpty) {
      await ref.read(authProvider.notifier).login(
            userId: userId,
            isAdmin: isAdmin,
          );
    }

    if (userId != null && userId.isNotEmpty && setupJourney) {
      if (mounted) {
        setState(() { _checkingSession = false; _sessionChecked = true; });
        smoothPush(context, const HomePage());
      }
    } else if (userId != null && userId.isNotEmpty && !setupJourney) {
      // Authenticated but setup not complete — go straight to setup journey
      if (mounted) {
        setState(() { _checkingSession = false; _sessionChecked = true; });
        smoothPush(context, const SetupJourneyPage());
      }
    } else {
      // No session at all — send to login
      if (mounted) {
        setState(() { _checkingSession = false; _sessionChecked = true; });
        smoothPush(context, const LoginPage());
      }
    }
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            KivoLogo(width: 180, height: 120, useSmallLogo: true),
            SizedBox(height: 32),
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Checking session...', style: TextStyle(fontSize: 18, color: Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
      body: Center(
        child: SizedBox(

          width: 350,
          height: 538.4,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_sessionChecked)...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 206.0),
                  child: KivoLogo(
                    width: 330,
                    height: 275,
                    useSmallLogo: false,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                      SizedBox(
                        width: 330,
                        height: 57.4,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context).colorScheme.primary,
                            foregroundColor: Theme.of(context).colorScheme.onPrimary,
                            minimumSize: const Size(330, 57.4),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            _checkSession();
                          },
                          child: const Text('Login', style: TextStyle(fontSize: 20)),
                        ),
                      ),
                  ],
                ),
              ]
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return ShowCaseWidget(
          builder: (context) => child!,
        );
      },
      child: MaterialApp(
        theme: ThemeData(
          brightness: Brightness.light,
          scaffoldBackgroundColor: kIsWeb ? Colors.transparent : Colors.white,
          cardColor: Colors.white,
          colorScheme: ColorScheme.light(
            primary: const Color(0xFF0093FF),
            onPrimary: Colors.white,
            background: Colors.white,
            surface: Colors.white,
            onSurface: Colors.black87,
          ),
          iconTheme: const IconThemeData(color: Colors.black87),
          textTheme: ThemeData.light().textTheme.apply(
            bodyColor: Colors.black87,
            displayColor: Colors.black87,
          ),
        ),
        darkTheme: ThemeData.dark(),
        themeMode: ref.watch(themeProvider),
        home: _checkingSession ? _buildLoadingScreen() : _buildLoginScaffold(context),
      ),
    );
  }
}
