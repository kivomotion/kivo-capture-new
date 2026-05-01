import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../widgets/kivo_logo.dart';

class AdminUserCreationPage extends StatefulWidget {
  const AdminUserCreationPage({super.key});

  @override
  State<AdminUserCreationPage> createState() => _AdminUserCreationPageState();
}

class _AdminUserCreationPageState extends State<AdminUserCreationPage> {
  bool _isLoading = false;

  bool rememberMe = false;
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPassController = TextEditingController();

  String? errorText;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmPassController.dispose();
    super.dispose();
  }

  Future<void> sendSignUpData() async {
    setState(() {
      _isLoading = true;
    });
    final email = emailController.text.trim();
    if (await emailExists(email)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This email is already registered.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() {
        _isLoading = false;
      });
      return;
    }
    try {
      final res = await Amplify.Auth.signUp(
        username: emailController.text.trim(),
        password: passwordController.text,
        options: SignUpOptions(
          userAttributes: {
            CognitoUserAttributeKey.email: emailController.text.trim(),
          },
        ),
      );
      if (res.isSignUpComplete) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Sign up successful! Please check your email for a confirmation code.',
                textAlign: TextAlign.center,
              ),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
          await Future.delayed(const Duration(seconds: 2));
        }
      } else {
        String? code = await showDialog<String>(
          context: context,
          builder: (context) {
            final codeController = TextEditingController();
            return StatefulBuilder(
              builder: (context, setState) {
                String? localError;
                return AlertDialog(
                  title: const Text('Email Confirmation'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'An email has been sent to your account.\nPlease enter the confirmation code below:',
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
                          Navigator.of(context).pop(codeController.text);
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
        if (code != null && code.isNotEmpty) {
          await confirmSignUp(emailController.text.trim(), code);
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to sign up: ${e.message}',
              textAlign: TextAlign.center,
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() {
        errorText = 'Failed to sign up: ${e.message}';
      });
    }
    setState(() {
      _isLoading = false;
    });
  }

  Future<bool> confirmSignUp(String username, String confirmationCode) async {
    try {
      final res = await Amplify.Auth.confirmSignUp(
        username: username,
        confirmationCode: confirmationCode,
      );
      if (res.isSignUpComplete) {
        try {
          await Amplify.Auth.signOut();
          final signInRes = await Amplify.Auth.signIn(
            username: username,
            password: passwordController.text,
          );
          if (signInRes.isSignedIn) {
            final attributes = await Amplify.Auth.fetchUserAttributes();
            final sub = attributes.firstWhere((attr) => attr.userAttributeKey.key == 'sub', orElse: () => const AuthUserAttribute(userAttributeKey: CognitoUserAttributeKey.custom('sub'), value: ''));
            final userSub = sub.value;
            final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
            final response = await http.post(
              Uri.parse(url),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'userID': userSub, // Use Cognito sub as userID
                'userEmail': username,
                'isAdmin': true,
                'action': 'adminCreate',
              }),
            );
            if (response.statusCode == 200 || response.statusCode == 201) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Account confirmed and saved! You can now log in.'),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );

                Navigator.of(context).pop();
              }
            } else {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Account confirmed, but failed to save admin: ${response.body}'),
                    backgroundColor: Colors.orange,
                    duration: const Duration(seconds: 3),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              }
            }
            return true;
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Account confirmed, but failed to sign in to fetch userID.'),
                  backgroundColor: Colors.orange,
                  duration: Duration(seconds: 3),
                  behavior: SnackBarBehavior.floating,
                ),
              );
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            }
            return true;
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Account confirmed, but failed to fetch userID: $e'),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 3),
                behavior: SnackBarBehavior.floating,
              ),
            );
            Navigator.of(context).pop();
            Navigator.of(context).pop();
          }
          return true;
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Confirmation failed: ${e.message}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
    return false;
  }

  Future<bool> emailExists(String email) async {
    final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
    final response = await http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['exists'] == true;
    }
    return false;
  }

  Future<void> createAdminUser() async {
    setState(() {
      _isLoading = true;
    });
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPassController.text;

    final emailRegex = RegExp(r'^[\w\-\.]+@([\w\-]+\.)+[\w\-]{2,4}$');
    final passwordRegex = RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[!@#\$&*~_\-\^%\(\)\[\]\{\}:;,.<>\/\\|+=]).{8,}');

    if (email.isEmpty) {
      setState(() {
        _isLoading = false;
        errorText = "Email is required.";
      });
      _showError('Email is required.');
      return;
    }
    if (!emailRegex.hasMatch(email)) {
      setState(() {
        _isLoading = false;
        errorText = "Please enter a valid email address.";
      });
      _showError('Please enter a valid email address.');
      return;
    }

    final checkUrl = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
    final checkResponse = await http.post(
      Uri.parse(checkUrl),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );
    if (checkResponse.statusCode == 200) {
      final data = jsonDecode(checkResponse.body);
      if (data['exists'] == true) {
        setState(() {
          _isLoading = false;
          errorText = 'This email is already registered.';
        });
        _showError('This email is already registered.');
        return;
      }
    }
    if (password.isEmpty) {
      setState(() {
        _isLoading = false;
        errorText = "Password is required.";
      });
      _showError('Password is required.');
      return;
    }
    if (!passwordRegex.hasMatch(password)) {
      setState(() {
        _isLoading = false;
        errorText = "Password must be at least 8 characters and include 1 uppercase, 1 lowercase, 1 number, and 1 symbol.";
      });
      _showError('Password must be at least 8 characters and include 1 uppercase, 1 lowercase, 1 number, and 1 symbol.');
      return;
    }
    if (confirmPassword.isEmpty) {
      setState(() {
        _isLoading = false;
        errorText = "Please confirm your password.";
      });
      _showError('Please confirm your password.');
      return;
    }
    if (password != confirmPassword) {
      setState(() {
        _isLoading = false;
        errorText = "Passwords do not match.";
      });
      _showError('Passwords do not match.');
      return;
    }

    setState(() {
      errorText = null;
    });
    try {
      final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'adminCreate',
          'userEmail': email,
          'password': password,
          'isAdmin': true,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        setState(() {
          errorText = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Admin user created successfully!', textAlign: TextAlign.center),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) Navigator.pop(context);
      } else {
        setState(() {
          errorText = 'Failed to create admin: \\${response.body}';
        });
        _showError('Failed to create admin: \\${response.body}');
      }
    } catch (e) {
      setState(() {
        errorText = 'Error: $e';
      });
      _showError('Error: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, textAlign: TextAlign.center),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
        body: SafeArea(
          child: Center(
            child: _isLoading
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(height: 60),
                      KivoLogo(
                        width: 160,
                        height: 120,
                        fit: BoxFit.contain,
                        useSmallLogo: false,
                      ),
                      SizedBox(height: 32),
                      const CircularProgressIndicator(),
                      SizedBox(height: 16),
                      const Text(
                        'Processing...',
                        style: TextStyle(fontSize: 18, color: Color(0xFF4f4f4f)),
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
                              width: (270.w).clamp(0, 350.0),
                              height: (225.h).clamp(0, 300.0),
                              child: KivoLogo(
                                width: (270.w).clamp(0, 350.0),
                                height: (225.h).clamp(0, 300.0),
                                fit: BoxFit.contain,
                                useSmallLogo: false,
                              ),
                            ),
                            SizedBox(height: (16.h).clamp(0, 32.0)),
                            const Text(
                              'Sign-Up',
                              style: TextStyle(
                                fontSize: 24,
                                color: Color(0xFF4f4f4f),
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Email', style: TextStyle(fontSize: (16.sp).clamp(14.0, 22.0))),
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            SizedBox(
                              height: (40.h).clamp(0, 60.0),
                              child: TextField(
                                controller: emailController,
                                decoration: InputDecoration(border: OutlineInputBorder()),
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.done,
                              ),
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Password', style: TextStyle(fontSize: (16.sp).clamp(14.0, 22.0))),
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            SizedBox(
                              height: (40.h).clamp(0, 60.0),
                              child: TextField(
                                controller: passwordController,
                                decoration: InputDecoration(border: OutlineInputBorder()),
                                obscureText: true,
                                textInputAction: TextInputAction.done,
                              ),
                            ),
                            SizedBox(height: (16.h).clamp(0, 26.0)),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Confirm Password', style: TextStyle(fontSize: (16.sp).clamp(14.0, 22.0))),
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            SizedBox(
                              height: (40.h).clamp(0, 60.0),
                              child: TextField(
                                controller: confirmPassController,
                                decoration: InputDecoration(border: OutlineInputBorder()),
                                obscureText: true,
                                textInputAction: TextInputAction.done,
                              ),
                            ),
                            SizedBox(height: (8.h).clamp(0, 20.0)),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0093FF),
                                foregroundColor: Colors.white,
                                minimumSize: Size((270.w).clamp(0, 400.0), (40.h).clamp(0, 60.0)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular((10.r).clamp(0, 20.0)),
                                ),
                              ),
                              onPressed: () async {
                                setState(() {
                                  _isLoading = true;
                                });
                                String email = emailController.text;
                                String password = passwordController.text;
                                String confirmPassword = confirmPassController.text;

                                final emailRegex = RegExp(r'^[\w\-\.]+@([\w\-]+\.)+[\w\-]{2,4}$');
                                final passwordRegex = RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[!@#\$&*~_\-\^%\(\)\[\]\{\}:;,.<>\/\\|+=]).{8,}');

                                if (email.isEmpty) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Email is required.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Email is required.', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (!emailRegex.hasMatch(email)) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Please enter a valid email address.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Please enter a valid email address.', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (password.isEmpty) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Password is required.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Password is required.', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (!passwordRegex.hasMatch(password)) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Password must be at least 8 characters and include 1 uppercase, 1 lowercase, 1 number, and 1 symbol.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Password must be at least 8 characters and include 1 uppercase, 1 lowercase, 1 number, and 1 symbol.', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 3),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (confirmPassword.isEmpty) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Please confirm your password.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Please confirm your password.', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (password != confirmPassword) {
                                  setState(() {
                                    _isLoading = false;
                                    errorText = "Passwords do not match.";
                                  });
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Passwords do not match', textAlign: TextAlign.center),
                                        backgroundColor: Colors.red,
                                        duration: Duration(seconds: 2),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  return;
                                }

                                setState(() {
                                  errorText = null;
                                });
                                await sendSignUpData();
                              },
                              child: Text('Submit', style: TextStyle(fontSize: (16.sp).clamp(14.0, 22.0))),
                            ),
                            if (errorText != null) ...[
                              SizedBox(height: 12),
                              Text(
                                errorText!,
                                style: const TextStyle(color: Colors.red, fontSize: 15, fontWeight: FontWeight.w500),
                                textAlign: TextAlign.center,
                              ),
                            ],
                            SizedBox(height: (16.h).clamp(0, 32.0)),
                            GestureDetector(
                              onTap: () {
                                Navigator.pop(context);
                              },
                              child: Text(
                                'Login',
                                style: TextStyle(
                                  color: Color(0xFF0093FF),
                                  fontSize: (16.sp).clamp(14.0, 22.0),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
