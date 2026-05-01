import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'reset_confirm_page.dart';

class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key});

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  bool rememberMe = false;
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPassController = TextEditingController();
  String? errorText;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ScreenUtilInit(
        designSize: const Size(393, 852),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) {
          return Scaffold(
            backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
            body: SafeArea(
              child: Center(
                child: SizedBox(
                  width: 350.w,
                  height: 700.h,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 400.w),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/kivo-stacked-invert.png',
                          width: 270.w,
                          height: 225.h,
                        ),
                        SizedBox(height: 30.h),
                        const Text(
                          'New Password',
                          style: TextStyle(
                            fontSize: 24,
                            color: Color(0xFF4f4f4f),
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: 16.h),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Email', style: TextStyle(fontSize: 16.sp)),
                        ),
                        SizedBox(height: 8.h),
                        SizedBox(
                          height: 40.h,
                          child: TextField(
                            controller: emailController,
                            decoration:
                                InputDecoration(border: OutlineInputBorder()),
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        SizedBox(height: 16.h),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Password', style: TextStyle(fontSize: 16.sp)),
                        ),
                        SizedBox(height: 8.h),
                        SizedBox(
                          height: 40.h,
                          child: TextField(
                            controller: passwordController,
                            decoration:
                                InputDecoration(border: OutlineInputBorder()),
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        SizedBox(height: 16.h),
                        Align(
                          alignment: Alignment.centerLeft,
                          child:
                              Text('Confirm Password', style: TextStyle(fontSize: 16.sp)),
                        ),
                        SizedBox(height: 8.h),
                        SizedBox(
                          height: 40.h,
                          child: TextField(
                            controller: confirmPassController,
                            decoration:
                                InputDecoration(border: OutlineInputBorder()),
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Row(
                          children: [
                            Checkbox(
                              value:
                                  rememberMe, // Set to a variable if you want to manage state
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
                        SizedBox(height: 16.h),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0093FF),
                            foregroundColor: Colors.white,
                            minimumSize: Size(275.w, 55.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10.r),
                            ),
                          ),
                          onPressed: () {
                            String email = emailController.text;
                            String password = passwordController.text;
                            if (password != confirmPassController.text) {
                              setState(() {
                                errorText = "Passwords do not match";
                              });
                              return;
                            }
                            setState(() {
                              errorText = null;
                            });

                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ResetConfirmPage(type: ResetConfirmType.passwordReset),
                              ),
                            );
                          },
                          child: const Text('Submit', style: TextStyle(fontSize: 20)),
                        ),
                        GestureDetector(
                          onTap: () {






                          },
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: Color(0xFF0093FF),

                              fontSize: 16,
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
          );
        },
      ),
    );
  }
}
