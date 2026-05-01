import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'reset_confirm_page.dart';

class ResetPage extends StatefulWidget {
  const ResetPage({super.key});

  @override
  State<ResetPage> createState() => _ResetPageState();
}

class _ResetPageState extends State<ResetPage> {
  bool rememberMe = false;
  final TextEditingController emailController = TextEditingController();
  String? errorText;

  @override
  void dispose() {
    emailController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    String email = emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        errorText = "Email is required";
      });
      return;
    }
    setState(() {
      errorText = null;
    });
    try {
      final res = await Amplify.Auth.resetPassword(username: email);
      if (res.isPasswordReset) {

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Password reset complete. You can now log in.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.pop(context);
        }
      } else {

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ResetConfirmPage(
              type: ResetConfirmType.verificationSent,
              email: email,
            ),
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reset failed: ${e.message}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) {
          return Scaffold(
            backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(vertical: 24.h),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 400),
                    child: SizedBox(
                      width: (280.w).clamp(0, 480.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'assets/images/kivo-stacked-invert.png',
                            width: (270.w).clamp(0, 350.0),
                            height: (225.h).clamp(0, 300.0),
                            fit: BoxFit.contain,
                          ),
                          SizedBox(height: (16.h).clamp(0, 32.0)),
                          const Text(
                            'Reset Password',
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
                          Row(
                            children: [
                              Checkbox(
                                value: rememberMe,
                                onChanged: (bool? value) {
                                  setState(() {
                                    rememberMe = value ?? false;
                                  });
                                },
                                activeColor: Color(0xFF0093FF),
                                checkColor: Colors.white,
                              ),
                              const Text('Remember me', style: TextStyle(fontSize: 16)),
                            ],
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
                            onPressed: _resetPassword,
                            child: const Text('Submit', style: TextStyle(fontSize: 20)),
                          ),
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
          );
        },
      ),
    );
  }
}
