import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:kivomotion/global_data.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:kivomotion/widgets/custom_nav_bar.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({Key? key}) : super(key: key);

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  List<dynamic> userData = [];
  List<String> _sportsList = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _getUserCount();
    _fetchSportsList();
  }

  Future<void> _getUserCount() async {
    try {
      const url =
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getAllUser'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          userData = data['items'] ?? [];
        });
        if (userData.isNotEmpty) {
          // Print all column names (keys) from the first user
        }
      } else {
        // Handle error response
      }
    } catch (e) {
      // Handle errors
    }
  }

  Future<void> _fetchSportsList() async {
    try {
      final url =
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoSportsList';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getSports'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<String> sportsList;
        if (data is List) {
          sportsList = data
              .map<String>((e) {
                if (e is Map && e.containsKey('sportsID')) {
                  return e['sportsID'].toString().trim();
                } else {
                  return '';
                }
              })
              .where((s) => s.isNotEmpty)
              .toList();
        } else if (data is Map && data['sports'] is List) {
          sportsList = (data['sports'] as List)
              .map<String>((e) {
                if (e is Map && e.containsKey('sportsID')) {
                  return e['sportsID'].toString().trim();
                } else {
                  return '';
                }
              })
              .where((s) => s.isNotEmpty)
              .toList();
        } else {
          sportsList = [];
        }
        setState(() {
          _sportsList = sportsList;
        });
      } else {
        setState(() {
          _sportsList = [];
        });
      }
    } catch (e) {
      setState(() {
        _sportsList = [];
      });
    }
  }

  // ── Cognito helpers ────────────────────────────────────────────────────────

  Future<void> _adminSetPassword(String userId, BuildContext ctx) async {
    final passwordCtrl = TextEditingController();
    bool isPermanent = true;
    String? passwordError;

    await showDialog(
      context: ctx,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setS) => AlertDialog(
          title: const Text('Set New Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Set a new password for this user.\nNo email or verification code required.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordCtrl,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'New Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  errorText: passwordError,
                  border: const OutlineInputBorder(),
                  helperText: 'Min 8 chars, upper + lower + number + symbol',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Switch(
                    value: isPermanent,
                    onChanged: (v) => setS(() => isPermanent = v),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isPermanent
                          ? 'Permanent — user keeps this password'
                          : 'Temporary — user must reset on next login',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600),
              onPressed: () async {
                final newPassword = passwordCtrl.text.trim();
                if (newPassword.length < 8) {
                  setS(() => passwordError = 'Password must be at least 8 characters.');
                  return;
                }
                Navigator.of(dCtx).pop();
                try {
                  final response = await http.post(
                    Uri.parse('https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData'),
                    headers: {'Content-Type': 'application/json'},
                    body: jsonEncode({
                      'action': 'adminSetPassword',
                      'userID': userId,
                      'newPassword': newPassword,
                      'permanent': isPermanent,
                    }),
                  );
                  if (ctx.mounted) {
                    if (response.statusCode == 200 || response.statusCode == 201) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                        content: Text(isPermanent
                            ? 'Password updated successfully.'
                            : 'Temporary password set. User must reset on next login.'),
                        backgroundColor: Colors.green,
                      ));
                    } else {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                        content: Text('Failed: ${response.body}'),
                        backgroundColor: Colors.red,
                      ));
                    }
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                      content: Text('Error: $e'),
                      backgroundColor: Colors.red,
                    ));
                  }
                }
              },
              child: const Text('Set Password', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeUserEmail(String userId, BuildContext ctx) async {
    final emailCtrl = TextEditingController();
    String? emailError;

    await showDialog(
      context: ctx,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setS) => AlertDialog(
          title: const Text('Change Email'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Enter the new email address for this user.\nThis updates both Cognito and the user record.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'New Email',
                  prefixIcon: const Icon(Icons.email_outlined),
                  errorText: emailError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newEmail = emailCtrl.text.trim();
                if (newEmail.isEmpty || !newEmail.contains('@')) {
                  setS(() => emailError = 'Enter a valid email address.');
                  return;
                }
                Navigator.of(dCtx).pop();
                try {
                  final response = await http.post(
                    Uri.parse('https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData'),
                    headers: {'Content-Type': 'application/json'},
                    body: jsonEncode({
                      'action': 'updateEmail',
                      'userID': userId,
                      'userEmail': newEmail,
                    }),
                  );
                  if (ctx.mounted) {
                    if (response.statusCode == 200 || response.statusCode == 201) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                        content: Text('Email updated to $newEmail'),
                        backgroundColor: Colors.green,
                      ));
                      _getUserCount();
                    } else {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                        content: Text('Failed to update email: ${response.body}'),
                        backgroundColor: Colors.red,
                      ));
                    }
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                      content: Text('Error: $e'),
                      backgroundColor: Colors.red,
                    ));
                  }
                }
              },
              child: const Text('Update Email'),
            ),
          ],
        ),
      ),
    );
  }

  List<dynamic> get _filteredUserData {
    if (_searchQuery.isEmpty) return userData;
    final q = _searchQuery.toLowerCase();
    return userData.where((user) {
      return (user['userFirstName'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userLastName'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userSex'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userSport'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userClub'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userTeam'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userSpecialty'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userPermissionLevel'] ?? '').toString().toLowerCase().contains(q) ||
             (user['userDataId'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            kIsWeb ? _buildWebView(context) : _buildMobileView(context),
          ],
        ),
      ),
    );
  }

  Widget _buildWebView(BuildContext context) {
    return wirePanel(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Text('Admin Overview', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          SizedBox(height: 20),
          Text('This is the admin overview page. Here you can see a summary of all your data and activities.'),
        ],
      ),
    );
  }

  Widget _buildMobileView(BuildContext context) {
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.transparent, width: 0),
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).size.height * 0.05, left: 12, right: 12),
      child: Stack(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('User Management', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  Spacer(),
                  IconButton(
                      icon: Icon(Icons.person_add),
                      tooltip: 'Invite User',
                      onPressed: () async {
                        final emailController = TextEditingController();
                        bool isLoading = false;
                        String? errorMessage;
                        await showDialog(
                          context: context,
                          barrierDismissible: !isLoading,
                          builder: (context) {
                            return StatefulBuilder(
                              builder: (context, setState) {
                                return AlertDialog(
                                  title: Text('Invite User'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextField(
                                        controller: emailController,
                                        decoration: InputDecoration(
                                          labelText: 'Email',
                                          errorText: errorMessage,
                                        ),
                                        keyboardType: TextInputType.emailAddress,
                                        enabled: !isLoading,
                                      ),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: isLoading ? null : () => Navigator.of(context).pop(),
                                      child: Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      onPressed: isLoading
                                          ? null
                                          : () async {
                                              final email = emailController.text.trim();
                                              if (email.isEmpty || !email.contains('@')) {
                                                setState(() {
                                                  errorMessage = 'Enter a valid email.';
                                                });
                                                return;
                                              }
                                              setState(() {
                                                isLoading = true;
                                                errorMessage = null;
                                              });
                                              String generateRandomPassword({int length = 12}) {
                                                const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*()_-+=';
                                                final rand = Random.secure();
                                                return List.generate(length, (index) => chars[rand.nextInt(chars.length)]).join();
                                              }
                                              final randomPassword = generateRandomPassword();
                                              try {
                                                await Amplify.Auth.signUp(
                                                  username: email,
                                                  password: randomPassword,
                                                  options: SignUpOptions(
                                                    userAttributes: {
                                                      CognitoUserAttributeKey.email: email,
                                                    },
                                                  ),
                                                );
                                                if (context.mounted) {
                                                  Navigator.of(context).pop();
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(content: Text('Invite sent to $email')),
                                                  );
                                                  _getUserCount();
                                                }
                                              } on AuthException catch (e) {
                                                setState(() {
                                                  isLoading = false;
                                                  errorMessage = e.message;
                                                });
                                              } catch (e) {
                                                setState(() {
                                                  isLoading = false;
                                                  errorMessage = 'Failed to invite user.';
                                                });
                                              }
                                            },
                                      child: isLoading ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Invite'),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        );
                      },
                    ),
                    IconButton(
                      icon: Icon(Icons.download),
                      tooltip: 'Export Users as PDF',
                      onPressed: () async {
                        final pdf = pw.Document();
                        final headers = [
                          'First Name', 'Last Name', 'Sex', 'Sport', 'Club', 'Team', 'Specialty', 'Permission', 'ID'
                        ];
                        final data = _filteredUserData.map((user) => [
                          user['userFirstName']?.toString() ?? '-',
                          user['userLastName']?.toString() ?? '-',
                          user['userSex']?.toString() ?? '-',
                          user['userSport']?.toString() ?? '-',
                          user['userClub']?.toString() ?? '-',
                          user['userTeam']?.toString() ?? '-',
                          user['userSpecialty']?.toString() ?? '-',
                          user['userPermissionLevel']?.toString() ?? '-',
                          user['userDataId']?.toString() ?? '-',
                        ]).toList();
                        pdf.addPage(
                          pw.Page(
                            pageFormat: PdfPageFormat.a4,
                            build: (pw.Context context) {
                              return pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text('User Export', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                                  pw.SizedBox(height: 16),
                                  pw.Table.fromTextArray(
                                    headers: headers,
                                    data: data,
                                    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                                    cellAlignment: pw.Alignment.centerLeft,
                                    headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
                                    cellHeight: 24,
                                    cellAlignments: {
                                      for (var i = 0; i < headers.length; i++) i: pw.Alignment.centerLeft
                                    },
                                  ),
                                ],
                              );
                            },
                          ),
                        );
                        final pdfBytes = await pdf.save();
                        await Printing.sharePdf(bytes: pdfBytes, filename: 'users_export.pdf');
                      },
                    ),
                ]
              ),
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    
                  ],
                )
              ),
              SmallCenteredPanel(
                margin: const EdgeInsets.all(0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search Name, Sport, Team, or Permission',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) {
                          setState(() {
                            _searchQuery = value;
                          });
                        },
                      ),
                    ),
                    if (_filteredUserData.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: MaterialStateProperty.all<Color>(AppColors.card),
                          dataRowHeight: MediaQuery.of(context).size.height * 0.07,
                          dividerThickness: 0.2,
                          showCheckboxColumn: false, // Hide the selection checkbox
                          columns: const [
                            DataColumn(label: Text('First Name')),
                            DataColumn(label: Text('Last Name')),
                            DataColumn(label: Text('Sex')),
                            DataColumn(label: Text('Sport')),
                            DataColumn(label: Text('Club')),
                            DataColumn(label: Text('Team')),
                            DataColumn(label: Text('Specialty')),
                            DataColumn(label: Text('Permission')),
                            DataColumn(label: Text('ID')),
                          ],
                          rows: _filteredUserData.map<DataRow>((user) => DataRow(
                            onSelectChanged: (selected) {
                              if (selected == true) {
                                showDialog(
                                  context: context,
                                  builder: (dialogContext) {
                                    final firstNameController  = TextEditingController(text: user['userFirstName'] ?? '');
                                    final lastNameController   = TextEditingController(text: user['userLastName'] ?? '');
                                    final sexController        = TextEditingController(text: user['userSex'] ?? '');
                                    final clubController       = TextEditingController(text: user['userClub'] ?? '');
                                    final teamController       = TextEditingController(text: user['userTeam'] ?? '');
                                    final specialtyController  = TextEditingController(text: user['userSpecialty'] ?? '');
                                    final permissionController = TextEditingController(text: user['userPermissionLevel'] ?? '');
                                    final idController         = TextEditingController(text: user['userDataId'] ?? '');
                                    String? selectedSport      = user['userSport'];
                                    bool isSaving              = false;
                                    bool isSendingReset        = false;

                                    return StatefulBuilder(
                                      builder: (dialogContext, setDialogState) {
                                        return AlertDialog(
                                          title: const Text('Edit User'),
                                          content: SingleChildScrollView(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                // ── Profile fields ──────────────────────
                                                TextField(controller: firstNameController, decoration: const InputDecoration(labelText: 'First Name')),
                                                TextField(controller: lastNameController, decoration: const InputDecoration(labelText: 'Last Name')),
                                                TextField(controller: sexController, decoration: const InputDecoration(labelText: 'Sex')),
                                                DropdownButtonFormField<String>(
                                                  value: (_sportsList.contains(selectedSport)) ? selectedSport : null,
                                                  items: _sportsList.map((sport) => DropdownMenuItem(value: sport, child: Text(sport))).toList(),
                                                  onChanged: (val) => selectedSport = val,
                                                  decoration: const InputDecoration(labelText: 'Sport'),
                                                ),
                                                TextField(controller: clubController, decoration: const InputDecoration(labelText: 'Club')),
                                                TextField(controller: teamController, decoration: const InputDecoration(labelText: 'Team')),
                                                TextField(controller: specialtyController, decoration: const InputDecoration(labelText: 'Specialty')),
                                                TextField(controller: permissionController, decoration: const InputDecoration(labelText: 'Permission'), enabled: false),
                                                TextField(controller: idController, decoration: const InputDecoration(labelText: 'ID'), enabled: false),

                                                // ── Cognito section ──────────────────────
                                                const SizedBox(height: 16),
                                                const Divider(),
                                                const Text(
                                                  'Cognito Account',
                                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87),
                                                ),
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'Actions below use the user ID to match their Cognito account.',
                                                  style: TextStyle(fontSize: 11, color: Colors.black45),
                                                ),
                                                const SizedBox(height: 12),
                                                SizedBox(
                                                  width: double.infinity,
                                                  child: OutlinedButton.icon(
                                                    icon: const Icon(Icons.email_outlined, size: 16),
                                                    label: const Text('Change Email'),
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: Colors.blue.shade700,
                                                      side: BorderSide(color: Colors.blue.shade300),
                                                    ),
                                                    onPressed: () async {
                                                      final userId = idController.text.trim();
                                                      if (userId.isEmpty) return;
                                                      Navigator.of(dialogContext).pop();
                                                      await _changeUserEmail(userId, context);
                                                    },
                                                  ),
                                                ),
                                                const SizedBox(height: 8),
                                                SizedBox(
                                                  width: double.infinity,
                                                  child: OutlinedButton.icon(
                                                    icon: isSendingReset
                                                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                                        : const Icon(Icons.lock_reset_outlined, size: 16),
                                                    label: const Text('Set Password (Admin)'),
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: Colors.orange.shade800,
                                                      side: BorderSide(color: Colors.orange.shade300),
                                                    ),
                                                    onPressed: isSendingReset
                                                        ? null
                                                        : () async {
                                                            final userId = idController.text.trim();
                                                            if (userId.isEmpty) return;
                                                            setDialogState(() => isSendingReset = true);
                                                            await _adminSetPassword(userId, context);
                                                            if (dialogContext.mounted) {
                                                              setDialogState(() => isSendingReset = false);
                                                            }
                                                          },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.of(dialogContext).pop(),
                                              child: const Text('Cancel'),
                                            ),
                                            ElevatedButton(
                                              onPressed: isSaving
                                                  ? null
                                                  : () async {
                                                      setDialogState(() => isSaving = true);
                                                      final updatedUser = {
                                                        'userID': idController.text.trim(),
                                                        'userFirstName': firstNameController.text.trim().toUpperCase(),
                                                        'userLastName': lastNameController.text.trim().toUpperCase(),
                                                        'userSex': sexController.text.trim(),
                                                        'userSport': selectedSport ?? '',
                                                        'userClub': clubController.text.trim(),
                                                        'userTeam': teamController.text.trim(),
                                                        'userSpecialty': specialtyController.text.trim(),
                                                        'userPermissionLevel': permissionController.text.trim(),
                                                        'action': 'fromUpdate',
                                                      };
                                                      const url = 'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
                                                      final response = await http.post(
                                                        Uri.parse(url),
                                                        headers: {'Content-Type': 'application/json'},
                                                        body: jsonEncode(updatedUser),
                                                      );
                                                      if (dialogContext.mounted) setDialogState(() => isSaving = false);
                                                      if (response.statusCode == 200 || response.statusCode == 201) {
                                                        if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(context).showSnackBar(
                                                            const SnackBar(content: Text('User updated successfully')),
                                                          );
                                                        }
                                                        _getUserCount();
                                                      } else {
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(context).showSnackBar(
                                                            SnackBar(content: Text('Failed to update user: ${response.body}')),
                                                          );
                                                        }
                                                      }
                                                    },
                                              child: isSaving
                                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                                  : const Text('Save'),
                                            ),
                                          ],
                                        );
                                      },
                                    );
                                  },
                                );
                              }
                            },
                            cells: [
                              DataCell(Text(user['userFirstName'] ?? '-')),
                              DataCell(Text(user['userLastName'] ?? '-')),
                              DataCell(Text(user['userSex'] ?? '-')),
                              DataCell(Text(user['userSport'] ?? '-')),
                              DataCell(Text(user['userClub'] ?? '-')),
                              DataCell(Text(user['userTeam'] ?? '-')),
                              DataCell(Text(user['userSpecialty'] ?? '-')),
                              DataCell(Text(user['userPermissionLevel'] ?? '-')),
                              DataCell(Text(user['userDataId'] ?? '-')),
                            ],
                          )).toList(),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
           Positioned(
            left: 24,
            right: 24,
            bottom: 0,
            child: AdminCustomNavBar(selectedIndex: 1),
          ),
        ]
      )
    );
  }
  
}
