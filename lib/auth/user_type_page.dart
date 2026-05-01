import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../widgets/kivo_logo.dart';
import '../global_data.dart';
import '../mainpages/setup_journey_page.dart';

class UserTypePage extends StatefulWidget {
  const UserTypePage({super.key});

  @override
  State<UserTypePage> createState() => _UserTypePageState();
}

class _UserTypePageState extends State<UserTypePage> {
  bool _isLoading = false;
  String? _statusText;
  String userInviteCode = '';

  Future<void> _updateUserType(BuildContext context, String? userType, String? inviteCode) async {
    setState(() {
      _isLoading = true;
      _statusText = null;
    });
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) {
      setState(() {
        _isLoading = false;
        _statusText = 'User ID not found.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('User ID not found.'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 80),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
    final body = {
      'userID': userId,
      'userType': (userType != null && userType.isNotEmpty) ? userType : '',
      'userPermissionLevel': (inviteCode != null && inviteCode.isNotEmpty) ? 'Tier Two' : 'Tier One',
      'userInviteCode': (inviteCode != null && inviteCode.isNotEmpty) ? inviteCode : '',
      'action':'createUserData',
      'actionType': (inviteCode != null && inviteCode.isNotEmpty) ? 'userInviteCode' : 'generateInviteCode',
    };

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      final success = response.statusCode == 200 || response.statusCode == 201;

      debugPrint('user type check response: \nStatus: ${response.statusCode} Body: ${response.body}');
      
      setState(() {
        _isLoading = false;
        _statusText = success ? 'User type updated to $userType!' : 'Failed to update user type.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'User type updated to $userType!' : 'Failed to update user type.  ${response.body}'),
          backgroundColor: success ? Colors.green : Colors.red,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 80),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      if (success) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (context.mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const SetupJourneyPage()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusText = 'An error occurred.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('An error occurred.'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 80),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget logoBar = Padding(
      padding: const EdgeInsets.only(top: 8.0, left: 24.0, right: 24.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          KivoLogo(width: 100, height: 56),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      body: SafeArea(
        top: true,
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                logoBar,
                const SizedBox(height: 8),
                Text(
                  'Select User Type',
                  style: TextStyle(
                    fontSize: 22.sp.clamp(22, 28),
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (_isLoading) ...[
                  const SizedBox(height: 32),
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(_statusText ?? 'Updating user type...', style: const TextStyle(fontSize: 18, color: Color(0xFF4f4f4f))),
                ] else ...[
                  if (_statusText != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Text(_statusText!, style: TextStyle(fontSize: 16, color: Colors.green)),
                    ),
                  ],
                  wirePanel(
                    width: kIsWeb ? MediaQuery.of(context).size.width * 0.7 : double.infinity,
                    height: 600.h.clamp(600, 980),
                    padding: kIsWeb ? EdgeInsets.all(24) : EdgeInsets.all(4),
                    border: Border.all(color: Colors.transparent, width: 0),
                    color: Colors.transparent,
                    borderRadius: BorderRadius.zero,
                    child: PageView(
                      controller: PageController(viewportFraction: 0.9),
                      children: [
                        Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 6,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.sports_basketball, size: 48, color: AppColors.primary),
                                const SizedBox(height: 16),
                                Text('Athlete Experience',
                                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text('Track your performance, view insights, and manage your training data.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.person, size: 28),
                                  label: const Text('Athlete', style: TextStyle(fontSize: 20)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 56),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : () => _updateUserType(context, 'Athlete', ''),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 6,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.group, size: 48, color: AppColors.primary),
                                const SizedBox(height: 16),
                                Text('Coach & Admin Tools',
                                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text('Manage teams, analyze athlete data, and access advanced features.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.group, size: 28),
                                  label: const Text('Coach', style: TextStyle(fontSize: 20)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 56),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : () => _updateUserType(context, 'Coach', ''),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 6,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.sports_basketball, size: 48, color: AppColors.primary),
                                const SizedBox(height: 16),
                                Text('Team Experience',
                                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text('Track your Teams performance, view insights, and manage your Team training data.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.person, size: 28),
                                  label: const Text('Team', style: TextStyle(fontSize: 20)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 56),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : () => _updateUserType(context, 'Team', ''),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          elevation: 6,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.group, size: 48, color: AppColors.primary),
                                const SizedBox(height: 16),
                                Text('Enter Invite Code',
                                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text('Manage teams, analyze athlete data, and access advanced features.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                                const SizedBox(height: 8),
                                // Invite code textbox
                                TextField(
                                  decoration: InputDecoration(
                                    labelText: 'Invite Code',
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  ),
                                  onChanged: (value) {
                                    setState(() {
                                      userInviteCode = value;
                                    });
                                  },
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.group, size: 28),
                                  label: const Text('Submit', style: TextStyle(fontSize: 20)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 56),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : () => _updateUserType(context, '', userInviteCode),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
