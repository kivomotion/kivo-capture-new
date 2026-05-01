import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:kivomotion/mainpages/home_page.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../widgets/kivo_logo.dart';

class SetupJourneyPage extends StatefulWidget {
  const SetupJourneyPage({super.key});

  @override
  State<SetupJourneyPage> createState() => _SetupJourneyPageState();
}

class _SetupJourneyPageState extends State<SetupJourneyPage> {
  bool _isLoading = false;
  final TextEditingController firstNameController = TextEditingController();
  final TextEditingController lastNameController = TextEditingController();
  final TextEditingController sexController = TextEditingController();
  // Removed clubController and addressController

  List<String> sportsList = [];
  String? selectedSport;
  String? userId;

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    sexController.dispose();
    // Removed clubController.dispose(); and addressController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _fetchAndPrefillUserData();
    _fetchSportsList();
  }

  Future<void> _fetchSportsList() async {
    try {
      final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoSportsList';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getSports'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<String> list;
        if (data is List) {
          list = data
              .map<String>((e) => (e is Map && e.containsKey('sportsID')) ? e['sportsID'].toString().trim() : '')
              .where((s) => s.isNotEmpty)
              .toList();
        } else if (data is Map && data['sports'] is List) {
          list = (data['sports'] as List)
              .map<String>((e) => (e is Map && e.containsKey('sportsID')) ? e['sportsID'].toString().trim() : '')
              .where((s) => s.isNotEmpty)
              .toList();
        } else {
          list = [];
        }
        setState(() {
          sportsList = list;
        });
      } else {
        setState(() {
          sportsList = [];
        });
      }
    } catch (_) {
      setState(() {
        sportsList = [];
      });
    }
  }

  Future<void> _fetchAndPrefillUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (userId == null) return;
    try {
      final url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userID': userId, 'action': 'getUserData'}),
      );
      debugPrint('setup journey check response: \nUserId: $userId');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data != null && data is Map<String, dynamic>) {
          if (data['userFirstName'] != null) firstNameController.text = data['userFirstName'];
          if (data['userLastName'] != null) lastNameController.text = data['userLastName'];
          if (data['userSex'] != null) sexController.text = data['userSex'];
          // Prefill sport (prefer new uniform key; fallback to legacy keys and prefs)
          selectedSport = (data['userPrimarySport'] ?? data['userSport'] ?? data['userSportPrimary'] ?? data['primarySport'])?.toString();
          selectedSport ??= prefs.getString('userSport');
          if (data['userType'] != null) await prefs.setString('userType', data['userType']);
          if (data['userPermissionLevel'] != null) await prefs.setString('userPermissionLevel', data['userPermissionLevel']);
          setState(() {});
        }
      }
    } catch (e) {
      // Optionally handle error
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
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24.0),
                        child: KivoLogo(
                          width: 80.w,
                          height: 45.h,
                        ),
                      ),
                      const CircularProgressIndicator(),
                    ],
                  )
                : SizedBox(
                    width: (280.w).clamp(0, 480.0),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(vertical: 24.h),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 400),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: 16.h, bottom: 16.h),
                              child: KivoLogo(
                                width: 100.w,
                                height: 56.h,
                              ),
                            ),
                            Text(
                              'Setup Journey',
                              style: TextStyle(
                                fontSize: 24.sp.clamp(18.0, 32.0),
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0093FF),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(8.w),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16.r),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.15),
                                    blurRadius: 16,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'First Name',
                                    style: TextStyle(
                                      fontSize: (23.sp).clamp(14.0, 28.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  TextField(
                                    controller: firstNameController,
                                    decoration: const InputDecoration(
                                      labelText: 'First Name',
                                      border: OutlineInputBorder(),
                                    ),
                                    textInputAction: TextInputAction.done,
                                    onChanged: (value) {
                                      final upper = value.toUpperCase();
                                      if (value != upper) {
                                        firstNameController.value = firstNameController.value.copyWith(
                                          text: upper,
                                          selection: TextSelection.collapsed(offset: upper.length),
                                        );
                                      }
                                    },
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Last Name',
                                    style: TextStyle(
                                      fontSize: (23.sp).clamp(14.0, 28.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  TextField(
                                    controller: lastNameController,
                                    decoration: const InputDecoration(
                                      labelText: 'Last Name',
                                      border: OutlineInputBorder(),
                                    ),
                                    textInputAction: TextInputAction.done,
                                    onChanged: (value) {
                                      final upper = value.toUpperCase();
                                      if (value != upper) {
                                        lastNameController.value = lastNameController.value.copyWith(
                                          text: upper,
                                          selection: TextSelection.collapsed(offset: upper.length),
                                        );
                                      }
                                    },
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Sex',
                                    style: TextStyle(
                                      fontSize: (23.sp).clamp(14.0, 28.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  DropdownButtonFormField<String>(
                                    value: sexController.text.isNotEmpty ? sexController.text : null,
                                    items: const [
                                      DropdownMenuItem(value: 'Male', child: Text('Male')),
                                      DropdownMenuItem(value: 'Female', child: Text('Female')),
                                    ],
                                    onChanged: (value) {
                                      setState(() {
                                        sexController.text = value ?? '';
                                      });
                                    },
                                    decoration: const InputDecoration(
                                      labelText: 'Select your Sex',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  SizedBox(height: 16),
                                  // Sport selection
                                  Text(
                                    'Sport',
                                    style: TextStyle(
                                      fontSize: (23.sp).clamp(14.0, 28.0),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  DropdownButtonFormField<String>(
                                    value: (selectedSport != null && sportsList.contains(selectedSport)) ? selectedSport : null,
                                    items: sportsList
                                        .map((sport) => DropdownMenuItem<String>(
                                              value: sport,
                                              child: Text(sport),
                                            ))
                                        .toList(),
                                    onChanged: (value) {
                                      setState(() {
                                        selectedSport = value;
                                      });
                                    },
                                    decoration: const InputDecoration(
                                      labelText: 'Select your Sport',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  SizedBox(height: 16),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0093FF),
                                      foregroundColor: Colors.white,
                                      minimumSize: Size(double.infinity, 57.4.h),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10.r),
                                      ),
                                    ),
                                    onPressed: _isLoading
                                        ? null
                                        : () async {
                                            if (_isLoading) return;
                                            setState(() {
                                              _isLoading = true;
                                            });
                                            try {
                                              final prefs = await SharedPreferences.getInstance();
                                              if (firstNameController.text.trim().isEmpty ||
                                                  lastNameController.text.trim().isEmpty ||
                                                  sexController.text.trim().isEmpty ||
                                                  (selectedSport == null || selectedSport!.isEmpty)) {
                                                setState(() {
                                                  _isLoading = false;
                                                });
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Please fill in all required fields.',
                                                      textAlign: TextAlign.center,
                                                    ),
                                                    backgroundColor: Colors.red,
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                                return;
                                              }
                                              final userId = prefs.getString('userId');
                                              if (userId == null) {
                                                setState(() {
                                                  _isLoading = false;
                                                });
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'User ID not found. Please log in again.',
                                                      textAlign: TextAlign.center,
                                                    ),
                                                    backgroundColor: Colors.red,
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                                return;
                                              }
                                              final url =
                                                  'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
                                              final body = {
                                                'userID': userId,
                                                'userFirstName': firstNameController.text.trim().toUpperCase(),
                                                'userLastName': lastNameController.text.trim().toUpperCase(),
                                                'userSex': sexController.text.trim().toUpperCase(),
                                                // standardized primary sport key
                                                'userPrimarySport': selectedSport,
                                                'action': 'fromUpdate',
                                              };
                                              final response = await http.post(
                                                Uri.parse(url),
                                                headers: {'Content-Type': 'application/json'},
                                                body: jsonEncode(body),
                                              );
                                              debugPrint('setup journey check response: \nStatus: ${response.statusCode} Body: ${response.body}');

                                              if (response.statusCode == 200 ||
                                                  response.statusCode == 201) {
                                                final updateUrl =
                                                    'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoRegistrationAdmin';
                                                final updateBody = {
                                                  'userID': userId, 
                                                  'setupJourney': true,
                                                };
                                                final updateResponse = await http.post(
                                                  Uri.parse(updateUrl),
                                                  headers: {'Content-Type': 'application/json'},
                                                  body: jsonEncode(updateBody),
                                                );

                                                debugPrint('setup journey check response: \nStatus: ${updateResponse.statusCode} Body: ${updateResponse.body} UserId: $userId');

                                                final prefs =
                                                    await SharedPreferences.getInstance();
                                                await prefs.setBool('setupJourney', true);
                                                await prefs.setString('userId', userId);
                                                // Save only primary sport in SharedPreferences under 'userSport'
                                                if (selectedSport != null && selectedSport!.isNotEmpty) {
                                                  await prefs.setString('userSport', selectedSport!);
                                                }

                                                if (updateResponse.statusCode == 200 ||
                                                    updateResponse.statusCode == 201) {
                                                  final snackBar = SnackBar(
                                                    content: const Text(
                                                      'Registration successful!',
                                                      textAlign: TextAlign.center,
                                                    ),
                                                    backgroundColor: Colors.green,
                                                    duration: const Duration(seconds: 2),
                                                    behavior: SnackBarBehavior.floating,
                                                  );
                                                  await ScaffoldMessenger.of(context).showSnackBar(snackBar).closed;
                                                  if (mounted) {
                                                    Navigator.of(context).pushAndRemoveUntil(
                                                      MaterialPageRoute(
                                                        builder: (context) => const HomePage(),
                                                      ),
                                                      (Route<dynamic> route) => false,
                                                    );
                                                  }
                                                } else {
                                                  setState(() {
                                                    _isLoading = false;
                                                  });
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Registration saved, but failed to update setupJourney in database: \\${updateResponse.body}',
                                                        textAlign: TextAlign.center,
                                                      ),
                                                      backgroundColor: Colors.red,
                                                      behavior: SnackBarBehavior.floating,
                                                    ),
                                                  );
                                                }
                                              } else {
                                                setState(() {
                                                  _isLoading = false;
                                                });
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Failed to save registration: \\${response.body}',
                                                      textAlign: TextAlign.center,
                                                    ),
                                                    backgroundColor: Colors.red,
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              setState(() {
                                                _isLoading = false;
                                              });
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'An error occurred: \\${e.toString()}',
                                                    textAlign: TextAlign.center,
                                                  ),
                                                  backgroundColor: Colors.red,
                                                  behavior: SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                          },
                                    child: const Text(
                                      'Complete Registration',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 20),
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
          ),
        ),
      ),
    );
  }
}

