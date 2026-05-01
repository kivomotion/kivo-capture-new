import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'signup_page.dart';
import 'reset_page.dart';
import '../mainpages/home_page.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'user_type_page.dart';
import '../providers/providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  String statusText = '';

  @override
  void initState() {
    super.initState();
    _autoLogin();
  }

  Future<String?> loginUser(String email, String password) async {
    try {
      setState(() {
        statusText = 'Checking authentication session...';
      });
      final session = await Amplify.Auth.fetchAuthSession();
      if (session.isSignedIn) {
        setState(() {
          statusText = 'Signing out previous session...';
        });
        await Amplify.Auth.signOut();
      }

      setState(() {
        statusText = 'Signing in...';
      });
      final signInRes = await Amplify.Auth.signIn(
        username: email.trim(),
        password: password,
      );
      // Check sign-in result for confirmation status
      if (signInRes.isSignedIn) {
        final attributes = await Amplify.Auth.fetchUserAttributes();
        final emailVerifiedAttr = attributes.firstWhere(
          (attr) => attr.userAttributeKey.key == 'email_verified',
          orElse: () => const AuthUserAttribute(userAttributeKey: CognitoUserAttributeKey.custom('email_verified'), value: 'false'),
        );
        if (emailVerifiedAttr.value != 'true') {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Account not confirmed. Email verified: ${emailVerifiedAttr.value}'),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 3),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return 'not_confirmed';
        }
        final sub = attributes.firstWhere((attr) => attr.userAttributeKey == CognitoUserAttributeKey.sub).value;
        final userEmail = attributes.firstWhere((attr) => attr.userAttributeKey == CognitoUserAttributeKey.email).value;
        setState(() {
          statusText = 'Checking user from database...';
        });
        final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
        final response = await http.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'userEmail': userEmail}),
        );
        print('API response: \nStatus: ${response.statusCode}\nBody: ${response.body}');

        if (response.statusCode == 200) {
          print("========= response start =========");
          final data = jsonDecode(response.body);
          final setupJourney = data['setupJourney'] == true;
          final isAdmin = data['isAdmin'] == true;

          // Persist identity into Riverpod + SharedPreferences
          await ref.read(authProvider.notifier).login(
            userId: sub,
            isAdmin: isAdmin,
          );

          // Also persist the remaining prefs not covered by authProvider
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('userEmail', userEmail);
          await prefs.setBool('setupJourney', setupJourney);

          setState(() {
            statusText = setupJourney
                ? 'Login successful! Redirecting...'
                : 'Setup not complete. Redirecting...';
          });
          await Future.delayed(const Duration(seconds: 2));
          return setupJourney ? 'home' : 'user_type';
        } else if (response.statusCode == 404) {
          setState(() {
            statusText = 'User profile not yet created. Creating user profile...';
          });
          final createResponse = await http.post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userID': sub,
              'userEmail': userEmail,
              'isAdmin': true,
            }),
          );
          print('API create user response: \nStatus: ${createResponse.statusCode}\nBody: ${createResponse.body}');
          if (createResponse.statusCode == 200 || createResponse.statusCode == 201) {
            // Persist identity into Riverpod + SharedPreferences
            await ref.read(authProvider.notifier).login(
              userId: sub,
              isAdmin: false,
            );

            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('userEmail', userEmail);
            await prefs.setBool('setupJourney', false);
            setState(() {
              statusText = 'User profile created. Redirecting...';
            });
            await Future.delayed(const Duration(seconds: 2));
            return 'setup';
          } else {
            throw Exception('Failed to create user in backend: \\${createResponse.body}');
          }
        } else {
          throw Exception('Failed to check user in backend: \\${response.body}');
        }
      } else if (signInRes.nextStep.signInStep == AuthSignInStep.confirmSignUp) {
        // Email not verified, prompt for confirmation code
        final codeController = TextEditingController();
        String? localError;
        bool confirmed = false;
        while (!confirmed && mounted) {
          final code = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (context) {
              return StatefulBuilder(
                builder: (context, setState) {
                  return AlertDialog(
                    title: const Text('Email Confirmation'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your account is not confirmed. Please enter the confirmation code sent to your email.',
                          style: TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: codeController,
                          decoration: InputDecoration(
                            labelText: 'Confirmation Code',
                            border: OutlineInputBorder(),
                            errorText: localError,
                          ),
                          textInputAction: TextInputAction.done,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () async {
                            try {
                              await Amplify.Auth.resendSignUpCode(username: email.trim());
                              setState(() {
                                localError = 'A new code has been sent.';
                              });
                            } catch (e) {
                              setState(() {
                                localError = 'Failed to resend code.';
                              });
                            }
                          },
                          child: const Text('Resend code'),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          if (codeController.text.trim().isEmpty) {
                            setState(() {
                              localError = 'Code is required.';
                            });
                          } else {
                            Navigator.of(context).pop(codeController.text.trim());
                          }
                        },
                        child: const Text('Confirm'),
                      ),
                    ],
                  );
                },
              );
            },
          );
          if (code == null || code.isEmpty) break;
          try {
            final confirmRes = await Amplify.Auth.confirmSignUp(
              username: email.trim(),
              confirmationCode: code,
            );
            if (confirmRes.isSignUpComplete) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Account confirmed! Please log in.'),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
              confirmed = true;
              // Retry login after confirmation
              return await loginUser(email, password);
            } else {
              localError = 'Invalid or expired code. Please try again.';
            }
          } catch (err) {
            localError = 'Invalid or expired code. Please try again.';
          }
        }
        if (!confirmed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Confirmation failed. Please try logging in again.'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return null;
      } 
    } on AuthException catch (e) {
      if (e is UserNotConfirmedException) {

        final codeController = TextEditingController();
        String? localError;
        bool confirmed = false;
        while (!confirmed && mounted) {
          final code = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (context) {
              return StatefulBuilder(
                builder: (context, setState) {
                  return AlertDialog(
                    title: const Text('Email Confirmation'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your account is not confirmed. Please enter the confirmation code sent to your email.',
                          style: TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: codeController,
                          decoration: InputDecoration(
                            labelText: 'Confirmation Code',
                            border: OutlineInputBorder(),
                            errorText: localError,
                          ),
                          textInputAction: TextInputAction.done,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () async {
                            try {
                              await Amplify.Auth.resendSignUpCode(username: emailController.text.trim());

                              print('user auth check response: ${emailController.text.trim()}');

                              setState(() {
                                localError = 'A new code has been sent.';
                              });
                            } catch (e) {
                              setState(() {
                                localError = 'Failed to resend code.';
                              });
                            }
                          },
                          child: const Text('Resend code'),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          if (codeController.text.trim().isEmpty) {
                            setState(() {
                              localError = 'Code is required.';
                            });
                          } else {
                            Navigator.of(context).pop(codeController.text.trim());
                          }
                        },
                        child: const Text('Confirm'),
                      ),
                    ],
                  );
                },
              );
            },
          );
          if (code == null || code.isEmpty) break;
          try {
            final confirmRes = await Amplify.Auth.confirmSignUp(
              username: emailController.text.trim(),
              confirmationCode: code,
            );
            if (confirmRes.isSignUpComplete) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Account confirmed! Please log in.'),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
              confirmed = true;

              return null;
            } else {
              localError = 'Invalid or expired code. Please try again.';
            }
          } catch (err) {
            localError = 'Invalid or expired code. Please try again.';
          }
        }
        if (!confirmed && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Confirmation failed. Please try logging in again.'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return null;
      }

      if (mounted) {
        print('Login error: ${e.message}');
        setState(() {
          statusText = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Login error: ${e.message}', textAlign: TextAlign.center),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    } catch (e) {
      if (mounted) {
        print('Login error: ${e.toString()}');

        setState(() {
          statusText = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Login error: $e', textAlign: TextAlign.center),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    }
    return null;
  }

  Future<bool> checkIfUserIsAdmin(String userId) async {
    final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'isUserAdmin',
          'userID': userId,
        }),
      );
      if (response.statusCode == 205) {
        print('admin check response: \nStatus: ${response.statusCode} Body: ${response.body}');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isAdmin', true);
        return true;
      }
    } catch (e) {
      print('Error checking admin status: $e');
    }
    return false;
  }

  Future<void> logoutUser(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await Amplify.Auth.signOut();
    // Only remove session-specific keys — preserve user preferences
    await Future.wait([
      prefs.remove('userId'),
      prefs.remove('userEmail'),
      prefs.remove('setupJourney'),
      prefs.remove('isAdmin'),
      prefs.remove('userProfile'),
      prefs.remove('userType'),
      prefs.remove('isCloudSyncEnabled'),
      prefs.remove('lastSyncMillis'),
      prefs.remove('lastShowcaseVersion'),
      prefs.remove('showOnboarding'),
      prefs.remove('hasShownShowcase'),
    ]);
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }

  /// Removes only session-scoped keys, leaving user preferences
  /// (homeWidgets, webWidgets, distanceUnit, timeUnit, userSport, etc.) intact.
  Future<void> _clearSessionPrefs(SharedPreferences prefs) async {
    await Future.wait([
      prefs.remove('userId'),
      prefs.remove('userEmail'),
      prefs.remove('setupJourney'),
      prefs.remove('isAdmin'),
      prefs.remove('userProfile'),
      prefs.remove('userType'),
      prefs.remove('isCloudSyncEnabled'),
      prefs.remove('lastSyncMillis'),
      prefs.remove('lastShowcaseVersion'),
      prefs.remove('showOnboarding'),
      prefs.remove('hasShownShowcase'),
    ]);
  }

  Future<void> _autoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final userEmail = prefs.getString('userEmail');
    final setupJourney = prefs.getBool('setupJourney');
    if (userId != null && userEmail != null) {
      try {
        final session = await Amplify.Auth.fetchAuthSession();
        if (session.isSignedIn) {
          if (mounted) {
            if (setupJourney == true) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => const HomePage(),
                ),
              );
            } else {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => const UserTypePage(),
                ),
              );
            }
          }
        } else {
          await _clearSessionPrefs(prefs);
        }
      } catch (e) {
        await _clearSessionPrefs(prefs);
      }
    }
  }

  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  String? errorText;
  bool isLogoSmall = false;
  String largeLogo = 'assets/images/kivo-stacked-invert.png';
  String smallLogo = 'assets/images/kivo-stacked-invert-small.png';
  bool isLoggingIn = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  double scaleValue(double value) {
    if (kIsWeb) {
      return value;
    } else {
      return value;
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

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ScreenUtilInit(
        designSize: Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) {
          return Scaffold(
            backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
            body: SafeArea(
              child: Center(
                child: isLoggingIn
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.max,
                        children: [
                          SizedBox(height: 60),
                          Image.asset(
                            smallLogo,
                            width: 160,
                            height: 120,
                            fit: BoxFit.contain,
                          ),
                          SizedBox(height: 32),
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0093FF)),
                          ),
                          SizedBox(height: 32),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32.0),
                            child: Text(
                              statusText.isNotEmpty ? statusText : 'Loading... Please wait.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 18, color: Color(0xFF4f4f4f)),
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        padding: EdgeInsets.symmetric(vertical: 24.h),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 400),
                          child: SizedBox(
                            width: (280.w).clamp(0, 480.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 400),
                                  width: isLogoSmall ? (100.w).clamp(0, 200.0) : (270.w).clamp(0, 350.0),
                                  height: isLogoSmall ? (56.h).clamp(0, 120.0) : (225.h).clamp(0, 300.0),
                                  child: Image.asset(
                                    isLogoSmall ? smallLogo : largeLogo,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                                Text(
                                  'Login',
                                  style: TextStyle(
                                    fontSize: (kIsWeb ? 16.sp : 18.sp).clamp(16.0, 28.0),
                                    color: Color(0xFF4f4f4f),
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'Inter',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text('Email', style: TextStyle(fontSize: (kIsWeb ? 16.sp : 16.sp).clamp(14.0, 22.0))),
                                ),
                                SizedBox(height: (8.h).clamp(0, 20.0)),
                                SizedBox(
                                  height: (40.h).clamp(0, 60.0),
                                  child: TextField(
                                    controller: emailController,
                                    decoration: InputDecoration(border: OutlineInputBorder()),
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                                  ),
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text('Password', style: TextStyle(fontSize: (kIsWeb ? 16.sp : 16.sp).clamp(14.0, 22.0))),
                                ),
                                SizedBox(height: (8.h).clamp(0, 20.0)),
                                SizedBox(
                                  height: (40.h).clamp(0, 60.0),
                                  child: TextField(
                                    controller: passwordController,
                                    decoration: InputDecoration(border: OutlineInputBorder()),
                                    obscureText: true,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) async {
                                      if (isLoggingIn) return;
                                      setState(() { isLoggingIn = true; });
                                      String email = emailController.text;
                                      String password = passwordController.text;
                                      String? result = await loginUser(email, password);
                                      if (result == 'home') {
                                        setState(() { isLogoSmall = true; });
                                        await Future.delayed(const Duration(milliseconds: 400));
                                        if (!mounted) return;
                                        Navigator.of(context).pushAndRemoveUntil(
                                          MaterialPageRoute(builder: (_) => const HomePage()),
                                          (Route<dynamic> route) => false,
                                        );
                                      } else if (result == 'user_type' || result == 'setup') {
                                        setState(() { isLogoSmall = true; });
                                        await Future.delayed(const Duration(milliseconds: 400));
                                        if (!mounted) return;
                                        Navigator.of(context).pushAndRemoveUntil(
                                          MaterialPageRoute(builder: (_) => const UserTypePage()),
                                          (Route<dynamic> route) => false,
                                        );
                                      }
                                      if (mounted) setState(() { isLoggingIn = false; });
                                    },
                                  ),
                                ),
                                SizedBox(height: (8.h).clamp(0, 20.0)),
                                GestureDetector(
                                  onTap: () {
                                    smoothPush(context, const ResetPage());
                                  },
                                  child: Text(
                                    'Forgot password?',
                                    style: TextStyle(
                                      color: Color(0xFF0093FF),
                                      fontSize: (18.sp).clamp(16.0, 22.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                SizedBox(height: (16.h).clamp(0, 26.0)),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0093FF),
                                    foregroundColor: Colors.white,
                                    minimumSize: Size((270.w).clamp(0, 400.0), (40.h).clamp(0, 60.0)),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular((kIsWeb ? 10.r : 10.r).clamp(0, 20.0)),
                                    ),
                                  ),
                                  onPressed: isLoggingIn ? null : () async {
                                    if (isLoggingIn) return;
                                    setState(() { isLoggingIn = true; });
                                    String email = emailController.text;
                                    String password = passwordController.text;
                                    String? result = await loginUser(email, password);
                                    debugPrint('Login result: ${result ?? 'null'}');
                                    if (result == 'home') {
                                      setState(() { isLogoSmall = true; });
                                      await Future.delayed(const Duration(milliseconds: 400));
                                      if (!mounted) return;
                                      Navigator.of(context).pushAndRemoveUntil(
                                        MaterialPageRoute(builder: (_) => const HomePage()),
                                        (Route<dynamic> route) => false,
                                      );
                                    } else if (result == 'user_type' || result == 'setup') {
                                      setState(() { isLogoSmall = true; });
                                      await Future.delayed(const Duration(milliseconds: 400));
                                      if (!mounted) return;
                                      Navigator.of(context).pushAndRemoveUntil(
                                        MaterialPageRoute(builder: (_) => const UserTypePage()),
                                        (Route<dynamic> route) => false,
                                      );
                                    }
                                    if (mounted) setState(() { isLoggingIn = false; });
                                  },
                                  child: Text('Login', style: TextStyle(fontSize: (kIsWeb ? 16.sp : 16.sp).clamp(14.0, 22.0))),
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                                GestureDetector(
                                  onTap: () {
                                    smoothPush(context, const SignUpPage());
                                  },
                                  child: Text(
                                    'Sign-up',
                                    style: TextStyle(
                                      color: Color(0xFF0093FF),
                                      fontSize: (kIsWeb ? 16.sp : 16.sp).clamp(14.0, 22.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                                ElevatedButton(
                                  onPressed: () async {
                                    final emailController = TextEditingController();
                                    final codeController = TextEditingController();
                                    String? localError;
                                    await showDialog(
                                      context: context,
                                      barrierDismissible: true,
                                      builder: (context) {
                                        return StatefulBuilder(
                                          builder: (context, setState) {
                                            return AlertDialog(
                                              title: const Text('Confirm Email'),
                                              content: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  TextField(
                                                    controller: emailController,
                                                    decoration: const InputDecoration(
                                                      labelText: 'Email',
                                                      border: OutlineInputBorder(),
                                                    ),
                                                    keyboardType: TextInputType.emailAddress,
                                                  ),
                                                  const SizedBox(height: 16),
                                                  TextField(
                                                    controller: codeController,
                                                    decoration: InputDecoration(
                                                      labelText: 'Confirmation Code',
                                                      border: OutlineInputBorder(),
                                                      errorText: localError,
                                                    ),
                                                    textInputAction: TextInputAction.done,
                                                  ),
                                                  const SizedBox(height: 8),
                                                  TextButton(
                                                    onPressed: () async {
                                                      try {
                                                        await Amplify.Auth.resendSignUpCode(username: emailController.text.trim());
                                                        setState(() {
                                                          localError = 'A new code has been sent.';
                                                        });
                                                      } catch (e) {
                                                        setState(() {
                                                          localError = 'Failed to resend code.';
                                                        });
                                                      }
                                                    },
                                                    child: const Text('Resend code'),
                                                  ),
                                                ],
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () async {
                                                    if (emailController.text.trim().isEmpty || codeController.text.trim().isEmpty) {
                                                      setState(() {
                                                        localError = 'Email and code are required.';
                                                      });
                                                    } else {
                                                      try {
                                                        final confirmRes = await Amplify.Auth.confirmSignUp(
                                                          username: emailController.text.trim(),
                                                          confirmationCode: codeController.text.trim(),
                                                        );
                                                        if (confirmRes.isSignUpComplete) {
                                                          if (mounted) {
                                                            Navigator.of(context).pop();
                                                            ScaffoldMessenger.of(context).showSnackBar(
                                                              const SnackBar(
                                                                content: Text('Email confirmed! You can now login or change your password.'),
                                                                backgroundColor: Colors.green,
                                                                duration: Duration(seconds: 2),
                                                                behavior: SnackBarBehavior.floating,
                                                              ),
                                                            );
                                                          }
                                                        } else {
                                                          setState(() {
                                                            localError = 'Invalid or expired code. Please try again.';
                                                          });
                                                        }
                                                      } catch (e) {
                                                        setState(() {
                                                          localError = 'Invalid or expired code. Please try again.';
                                                        });
                                                      }
                                                    }
                                                  },
                                                  child: const Text('Confirm'),
                                                ),
                                                TextButton(
                                                  onPressed: () {
                                                    Navigator.of(context).pop();
                                                  },
                                                  child: const Text('Cancel'),
                                                ),
                                              ],
                                            );
                                          },
                                        );
                                      },
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Color(0xFF0093FF),
                                    minimumSize: Size((270.w).clamp(0, 400.0), (40.h).clamp(0, 60.0)),
                                    side: BorderSide(color: Color(0xFF0093FF)),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular((kIsWeb ? 10.r : 10.r).clamp(0, 20.0)),
                                    ),
                                  ),
                                  child: Text('Confirm Email', style: TextStyle(fontSize: (kIsWeb ? 16.sp : 16.sp).clamp(14.0, 22.0))),
                                ),
                                SizedBox(height: (16.h).clamp(0, 32.0)),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}