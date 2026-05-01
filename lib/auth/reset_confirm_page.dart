import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'login_page.dart';
import '../mainpages/home_page.dart';
import '../widgets/kivo_logo.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

enum ResetConfirmType { verificationSent, passwordReset }

class ResetConfirmPage extends StatefulWidget {
  final ResetConfirmType type;
  final String? email;

  const ResetConfirmPage({super.key, required this.type, this.email});

  @override
  State<ResetConfirmPage> createState() => _ResetConfirmPageState();
}

class _ResetConfirmPageState extends State<ResetConfirmPage> {
  final TextEditingController codeController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool loading = false;
  String? errorText;

  @override
  void dispose() {
    codeController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _confirmReset() async {
    setState(() { loading = true; errorText = null; });
    try {
      await Amplify.Auth.confirmResetPassword(
        username: widget.email ?? '',
        newPassword: passwordController.text.trim(),
        confirmationCode: codeController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset successful!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    } on AuthException catch (e) {
      setState(() { errorText = e.message; });
    } finally {
      setState(() { loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVerification = widget.type == ResetConfirmType.verificationSent;
    return ScreenUtilInit(
      designSize: const Size(393, 852),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return Scaffold(
          backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 400.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    KivoLogo(
                      width: 160,
                      height: 120,
                      useSmallLogo: false,
                    ),
                    SizedBox(height: 40.h),
                    Center(
                      child: Stack(
                        children: [
                          Container(
                            width: 330.w,
                            padding: EdgeInsets.fromLTRB(24.w, 32.h, 24.w, 24.h),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16.r),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.07),
                                  blurRadius: 16,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 64.w,
                                  height: 64.h,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0E0E0),
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  child: const Icon(Icons.email_outlined, size: 36, color: Colors.grey),
                                ),
                                SizedBox(height: 24.h),
                                Text(
                                  isVerification ? 'Verification sent' : 'Password reset',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF4F4F4F),
                                  ),
                                ),
                                if (isVerification) ...[
                                  SizedBox(height: 8.h),
                                  const Text(
                                    'Check your email for the verification code.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 15, color: Color(0xFF888888)),
                                  ),
                                  SizedBox(height: 24.h),
                                  TextField(
                                    controller: codeController,
                                    decoration: const InputDecoration(
                                      labelText: 'Verification Code',
                                      border: OutlineInputBorder(),
                                    ),
                                    keyboardType: TextInputType.number,
                                  ),
                                  SizedBox(height: 16.h),
                                  TextField(
                                    controller: passwordController,
                                    decoration: const InputDecoration(
                                      labelText: 'New Password',
                                      border: OutlineInputBorder(),
                                    ),
                                    obscureText: true,
                                  ),
                                  SizedBox(height: 16.h),
                                  if (errorText != null) ...[
                                    Text(errorText!, style: const TextStyle(color: Colors.red)),
                                    SizedBox(height: 8.h),
                                  ],
                                  SizedBox(
                                    width: double.infinity,
                                    height: 48.h,
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0093FF),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8.r),
                                        ),
                                        elevation: 2,
                                      ),
                                      onPressed: loading ? null : _confirmReset,
                                      child: loading
                                          ? const CircularProgressIndicator(color: Colors.white)
                                          : const Text('Set New Password', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ] else ...[
                                  SizedBox(height: 24.h),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 48.h,
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0093FF),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8.r),
                                        ),
                                        elevation: 2,
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).pushAndRemoveUntil(
                                          MaterialPageRoute(
                                              builder: (_) => const HomePage()),
                                          (route) => false,
                                        );
                                      },
                                      child: const Text(
                                        'Go to homescreen',
                                        style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Positioned(
                            top: 8.h,
                            right: 8.w,
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.08),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.close, color: Color(0xFF0093FF)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}