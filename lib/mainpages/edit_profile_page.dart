// import 'dart:ffi';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kivomotion/global_data.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../widgets/custom_nav_bar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_storage_s3/amplify_storage_s3.dart';

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  File? _profileImage;
  File? _pickedProfileImage; // temp image for preview before save (mobile only)
  Uint8List? _pickedImageBytes; // temp image bytes for preview before save (web)
  String? userId;
  String? userType;
  String? userPermissionLevel;
  String? mapDistanceUnit;
  String? mapTimeUnit;
  
  // New sport selections
  String? primarySport;
  String? secondarySport;
  String? tertiarySport;
  // Visibility controls for Secondary and Tertiary sport dropdowns
  bool showSecondary = false;
  bool showTertiary = false;

  final TextEditingController firstNameController = TextEditingController();
  final TextEditingController lastNameController = TextEditingController();
  final TextEditingController sexController = TextEditingController();
  // Removed clubController and specialtyController

  bool _isLoading = true;

  final Map<String, String> _distanceMap = {
    'Meter': 'M',
    'Kilometer': 'Km',
    'Miles': 'Mi',
    'Inches': 'In',
    'Yards': 'Yd',
    'Feet': 'Ft',
  };
  String? distanceUnit;

  final Map<String, String> _timeMap = {
    'Hours': 'Hr',
    'Minutes': 'Min',
    'Seconds': 'S',
  };
  String? timeUnit;

  final List<String> _dateFormats = [
    'MM/dd/yyyy', // US
    'dd/MM/yyyy', // EU
    'yyyy-MM-dd', // ISO
    'yyyy/MM/dd', // Japan
    'dd.MM.yyyy', // Germany
  ];

  final List<String> _sportsList = [
  // Team Sports
    'Cricket',
    'Rugby League (NRL)',
    'Rugby Union',
    'Football',
    'Netball',
    'Baseball',
    'Field Hockey',
    'Touch Football',
    'Volleyball',
    'Water Polo',
    'Handball',
    'Softball',
    'Lacrosse',

    // Individual / Racquet Sports
    'Tennis',
    'Badminton',
    'Squash',
    'Table Tennis',

    // Aquatic Sports
    'Swimming',
    'Surfing',
    'Sailing',
    'Rowing',
    'Kayaking',
    'Diving',
    'Triathlon',
    'Open Water Swimming',

    // Athletics & Running
    'Track and Field',
    'Cross Country Running',
    'Marathon Running',
    'Orienteering',

    // Combat Sports
    'Boxing',
    'Wrestling',
    'Judo',
    'Karate',
    'Taekwondo',
    'Mixed Martial Arts',
    'Fencing',

    // Wheel & Motor Sports
    'Formula 1 (F1)',
    'Supercars Championship',
    'MotoGP',
    'Cycling',
    'BMX',
    'Skateboarding',

    // Outdoor & Adventure Sports
    'Golf',
    'Surfing',
    'Horse Racing',
    'Equestrian',
    'Rock Climbing',
    'Mountain Biking',
    'Snowboarding',
    'Archery',

    // Other / Recreational
    'Gymnastics',
    'Weightlifting',
    'Shooting',
    'Lawn Bowls',
    'Bocce',
    'Darts',
    'Billiards',
    'Esports',
  ];

  String? dateFormat;

  bool isCloudSyncEnabled = false;

  @override
  void initState() {
    super.initState();
    _fetchProfileData();
  }

  Future<void> _fetchProfileData() async {
    setState(() {
      _isLoading = true;
    });
    userId = await _getUserId();
    if (userId == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString('profileImagePath');
    // Restore dropdowns using reverse mapping from mapped value to label
    String? savedDistance = prefs.getString('distanceUnit');
    String? savedTime = prefs.getString('timeUnit');
    distanceUnit = savedDistance != null ? _distanceMap.entries.firstWhere(
      (e) => e.value == savedDistance,
      orElse: () => _distanceMap.entries.first,
    ).key : null;
    timeUnit = savedTime != null ? _timeMap.entries.firstWhere(
      (e) => e.value == savedTime,
      orElse: () => _timeMap.entries.first,
    ).key : null;
    String? savedDateFormat = prefs.getString('dateFormat');
    dateFormat = savedDateFormat != null && _dateFormats.contains(savedDateFormat)
      ? savedDateFormat
      : null;

    // Prefer saved path; else fallback to app-docs/<userId>-profile.png if present
    // On web, local File access is unavailable — profile avatar comes from the
    // provider (presigned S3 URL) via the CircleAvatar in the build method.
    if (!kIsWeb) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final fallbackPath = '${dir.path}/${userId}-profile.png';
        if (savedPath != null && File(savedPath).existsSync()) {
          setState(() {
            _profileImage = File(savedPath);
          });
        } else if (File(fallbackPath).existsSync()) {
          await prefs.setString('profileImagePath', fallbackPath);
          setState(() {
            _profileImage = File(fallbackPath);
          });
        } else {
          setState(() {
            _profileImage = null;
          });
        }
      } catch (_) {
        setState(() {
          _profileImage = null;
        });
      }
    }
    final url =
        'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
    final response = await http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userID': userId, 'action': 'getUserData'}),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      setState(() {
        if (data['userFirstName'] != null) firstNameController.text = data['userFirstName'];
        if (data['userLastName'] != null) lastNameController.text = data['userLastName'];
        if (data['userSex'] != null) sexController.text = data['userSex'];
        // Sports selections (prefer new uniform keys; fallback to legacy keys)
        primarySport = (data['userPrimarySport'] ?? data['userSport'] ?? data['userSportPrimary'] ?? data['primarySport'])?.toString();
        secondarySport = (data['userSecondarySport'] ?? data['userSportSecondary'] ?? data['secondarySport'])?.toString();
        tertiarySport = (data['userTertiarySport'] ?? data['userSportTertiary'] ?? data['tertiarySport'])?.toString();
        // Initialize visibility based on existing values
        showSecondary = (secondarySport != null && secondarySport!.isNotEmpty) || (tertiarySport != null && tertiarySport!.isNotEmpty);
        showTertiary = (tertiarySport != null && tertiarySport!.isNotEmpty);
        if (data['userType'] != null) userType = data['userType'];
        if (data['userPermissionLevel'] != null) userPermissionLevel = data['userPermissionLevel'];
        if (data['isCloudSyncEnabled'] != null) {
          isCloudSyncEnabled = data['isCloudSyncEnabled'].toString() == 'true';
        }
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<String?> _getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('userId');
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      if (kIsWeb) {
        // On web, File() is not supported — read bytes for preview & upload.
        final bytes = await picked.readAsBytes();
        setState(() {
          _pickedImageBytes = bytes;
          _pickedProfileImage = null; // not used on web
        });
      } else {
        setState(() {
          _pickedProfileImage = File(picked.path);
          _pickedImageBytes = null;
        });
      }
    }
  }

  /// Builds the correct [ImageProvider] for the profile avatar:
  ///  • newly-picked image (bytes on web, File on mobile) takes priority
  ///  • falls back to the presigned S3 URL already in the provider
  ///  • returns null (shows icon placeholder) if nothing is available
  ImageProvider? _buildAvatarImage(String? existingUrl) {
    if (kIsWeb) {
      if (_pickedImageBytes != null) return MemoryImage(_pickedImageBytes!);
      if (existingUrl != null) return NetworkImage(existingUrl);
      return null;
    } else {
      if (_pickedProfileImage != null) return FileImage(_pickedProfileImage!);
      if (_profileImage != null) return FileImage(_profileImage!);
      if (existingUrl != null) return NetworkImage(existingUrl);
      return null;
    }
  }

  /// Returns true when neither a newly-picked image nor an existing image URL
  /// is available — i.e. the placeholder icon should be shown.
  bool _hasNoPickedOrSavedImage(String? existingUrl) {
    if (kIsWeb) return _pickedImageBytes == null && existingUrl == null;
    return _pickedProfileImage == null && _profileImage == null && existingUrl == null;
  }

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    sexController.dispose();
    // Removed clubController.dispose();
    // Removed specialtyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : const Color.fromARGB(255, 255, 255, 255),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // ── Main scrollable content ────────────────────────────
            _isLoading
                ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      //KivoLogo(),
                      SizedBox(height: 32.h),
                      const CircularProgressIndicator(),
                      SizedBox(height: 24.h),
                      const Text(
                        'Fetching user data',
                        style: TextStyle(fontSize: 16, color: Colors.black54),
                      ),
                    ],
                  ),
                )
                : SingleChildScrollView(
                  child: wirePanel(
                    height: MediaQuery.of(context).size.height, // leave space for nav bar on mobile
                  border: Border.all(color: Colors.transparent, width: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          top: 8.0,
                          left: 24.0,
                          right: 24.0,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: Colors.black87,
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                                tooltip: 'Back',
                              ),
                            ),
                            Text('Edit Profile', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87)),
                            // Center(child: KivoLogo()),
                          ],
                        ),
                      ),
                      SizedBox(height: 12),
                      Center(
                        child: GestureDetector(
                          onTap: _pickImage,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              CircleAvatar(
                                radius: kIsWeb
                                    ? MediaQuery.of(context).size.width * 0.04
                                    : MediaQuery.of(context).size.width * 0.14,
                                backgroundColor: Colors.grey[200],
                                backgroundImage: _buildAvatarImage(
                                  ref.watch(userProfileProvider).profileImageUrl,
                                ),
                                child: _hasNoPickedOrSavedImage(
                                  ref.watch(userProfileProvider).profileImageUrl,
                                )
                                    ? Icon(
                                        Icons.person,
                                        size: kIsWeb
                                            ? MediaQuery.of(context).size.width * 0.03
                                            : MediaQuery.of(context).size.width * 0.1,
                                        color: Colors.grey[500],
                                      )
                                    : null,
                              ),
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: AppColors.primary2,
                                child: const Icon(
                                  Icons.camera_alt,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Text(
                        userType ?? '',
                        style: TextStyle(
                          fontSize: 18.sp.clamp(18, 26),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                        Text(
                        '($userPermissionLevel)',
                        style: TextStyle(
                          fontSize: 12.sp.clamp(12, 20),
                          fontWeight: FontWeight.normal,
                        ),
                      ),  
                      SizedBox(height: 8),
                      SmallCenteredPanel(
                        width: kIsWeb ? MediaQuery.of(context).size.width * 0.4 : null,
                        padding: EdgeInsets.all(12),
                        borderRadius: BorderRadius.circular(20.r.clamp(20, 32)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(height: 16),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Profile Details',
                                style: TextStyle(
                                  fontSize: 18.sp.clamp(18, 26),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            SizedBox(height: 16),
                            TextField(
                              controller: firstNameController,
                              decoration: const InputDecoration(
                                labelText: 'First Name',
                                border: OutlineInputBorder(),
                              ),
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
                            TextField(
                              controller: lastNameController,
                              decoration: const InputDecoration(
                                labelText: 'Last Name',
                                border: OutlineInputBorder(),
                              ),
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
                            TextField(
                              controller: sexController,
                              decoration: const InputDecoration(
                                labelText: 'Sex',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (value) {
                                final upper = value.toUpperCase();
                                if (value != upper) {
                                  sexController.value = sexController.value.copyWith(
                                    text: upper,
                                    selection: TextSelection.collapsed(offset: upper.length),
                                  );
                                }
                              },
                            ),
                            SizedBox(height: 16),
                            // --- Primary / Secondary / Tertiary Sport dropdowns with add/remove controls ---
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: (primarySport != null && _sportsList.contains(primarySport)) ? primarySport : null,
                                    items: _sportsList
                                        .map((sport) => DropdownMenuItem<String>(
                                              value: sport,
                                              child: Text(sport, style: TextStyle(fontSize: 14)),
                                            ))
                                        .toList(),
                                    onChanged: (val) {
                                      setState(() {
                                        primarySport = val;
                                      });
                                    },
                                    decoration: const InputDecoration(
                                      labelText: 'Primary Sport',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  tooltip: !showSecondary
                                      ? 'Add Secondary Sport'
                                      : !showTertiary
                                          ? 'Add Tertiary Sport'
                                          : 'Maximum sports added',
                                  onPressed: () {
                                    setState(() {
                                      if (!showSecondary) {
                                        showSecondary = true;
                                      } else if (!showTertiary) {
                                        showTertiary = true;
                                      }
                                    });
                                  },
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ],
                            ),
                            SizedBox(height: showSecondary ? 16 : 0),
                            if (showSecondary)
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      value: (secondarySport != null && _sportsList.contains(secondarySport)) ? secondarySport : null,
                                      items: _sportsList
                                          .map((sport) => DropdownMenuItem<String>(
                                                value: sport,
                                                child: Text(sport),
                                              ))
                                          .toList(),
                                      onChanged: (val) {
                                        setState(() {
                                          secondarySport = val;
                                        });
                                      },
                                      decoration: const InputDecoration(
                                        labelText: 'Secondary Sport',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Remove Secondary Sport',
                                    onPressed: () {
                                      setState(() {
                                        if (showTertiary && (tertiarySport != null && tertiarySport!.isNotEmpty)) {
                                          // Shift tertiary up to secondary when removing secondary
                                          secondarySport = tertiarySport;
                                          tertiarySport = null;
                                          showTertiary = false;
                                        } else {
                                          secondarySport = null;
                                          showSecondary = false;
                                        }
                                      });
                                    },
                                    icon: const Icon(Icons.remove_circle_outline),
                                  ),
                                ],
                              ),
                            SizedBox(height: showTertiary ? 16 : 0),
                            if (showTertiary)
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      value: (tertiarySport != null && _sportsList.contains(tertiarySport)) ? tertiarySport : null,
                                      items: _sportsList
                                          .map((sport) => DropdownMenuItem<String>(
                                                value: sport,
                                                child: Text(sport),
                                              ))
                                          .toList(),
                                      onChanged: (val) {
                                        setState(() {
                                          tertiarySport = val;
                                        });
                                      },
                                      decoration: const InputDecoration(
                                        labelText: 'Tertiary Sport',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Remove Tertiary Sport',
                                    onPressed: () {
                                      setState(() {
                                        tertiarySport = null;
                                        showTertiary = false;
                                      });
                                    },
                                    icon: const Icon(Icons.remove_circle_outline),
                                  ),
                                ],
                              ),
                            // --- end sport dropdowns ---
                            // Removed Club and Specialty text fields
                            SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Metrics',
                                style: TextStyle(
                                  fontSize: 18.sp.clamp(18, 26),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: distanceUnit,
                                    items: _distanceMap.keys.map((label) => DropdownMenuItem(
                                      value: label,
                                      child: Text(label),
                                    )).toList(),
                                    onChanged: (value) {
                                      setState(() {
                                        distanceUnit = value;
                                        mapDistanceUnit = _distanceMap[distanceUnit!];
                                      });
                                    },
                                    decoration: InputDecoration(
                                      labelText: distanceUnit ?? 'Distance',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 16),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: timeUnit,
                                    items: _timeMap.keys.map((label) => DropdownMenuItem(
                                      value: label,
                                      child: Text(label),
                                    )).toList(),
                                    onChanged: (value) {
                                      setState(() {
                                        timeUnit = value;
                                        mapTimeUnit = _timeMap[timeUnit!];
                                      });
                                    },
                                    decoration: InputDecoration(
                                      labelText: timeUnit ?? 'Time',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              value: dateFormat,
                              items: _dateFormats.map((label) => DropdownMenuItem(
                                value: label,
                                child: Text(label),
                              )).toList(),
                              onChanged: (value) {
                                setState(() {
                                  dateFormat = value;
                                });
                              },
                              decoration: InputDecoration(
                                labelText: dateFormat ?? 'Date Format',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            SizedBox(height: 16.h),
                            // Cloud Sync toggle
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Cloud Sync',
                                style: TextStyle(
                                  fontSize: 18.sp.clamp(18, 26),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: RadioListTile<bool>(
                                    title: const Text('Enabled'),
                                    value: true,
                                    groupValue: isCloudSyncEnabled,
                                    onChanged: (val) {
                                      setState(() {
                                        isCloudSyncEnabled = val!;
                                      });
                                    },
                                  ),
                                ),
                                Expanded(
                                  child: RadioListTile<bool>(
                                    title: const Text('Disabled'),
                                    value: false,
                                    groupValue: isCloudSyncEnabled,
                                    onChanged: (val) {
                                      setState(() {
                                        isCloudSyncEnabled = val!;
                                      });
                                    },
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(
                              width: 250.w.clamp(250, 400),
                              height: 40.h.clamp(40, 60),
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0093FF),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10.r),
                                  ),
                                ),
                                onPressed: () async {
                                if (userId == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'User session not found.',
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
                                  'userFirstName':
                                      firstNameController.text
                                          .trim()
                                          .toUpperCase(),
                                  'userLastName':
                                      lastNameController.text
                                          .trim()
                                          .toUpperCase(),
                                  'userSex':
                                      sexController.text.trim().toUpperCase(),
                                  // send sports (uniform keys)
                                  'userPrimarySport': (primarySport != null && primarySport!.isNotEmpty) ? primarySport : null,
                                  'userSecondarySport': (secondarySport != null && secondarySport!.isNotEmpty) ? secondarySport : null,
                                  'userTertiarySport': (tertiarySport != null && tertiarySport!.isNotEmpty) ? tertiarySport : null,
                                  'isCloudSyncEnabled': isCloudSyncEnabled,
                                  'action': 'fromUpdate',
                                };
                                final response = await http.post(
                                  Uri.parse(url),
                                  headers: {'Content-Type': 'application/json'},
                                  body: jsonEncode(body),
                                );
                                if (response.statusCode == 200 ||
                                    response.statusCode == 201) {
                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  // Update shared prefs for all profile details
                                  final updatedProfile = {
                                    'userFirstName':
                                        firstNameController.text
                                            .trim()
                                            .toUpperCase(),
                                    'userLastName':
                                        lastNameController.text
                                            .trim()
                                            .toUpperCase(),
                                    'userSex':
                                        sexController.text
                                            .trim()
                                            .toUpperCase(),
                                    // include sports in cached profile (uniform keys)
                                    'userPrimarySport': primarySport ?? prefs.getString('userSport'),
                                    'userSecondarySport': secondarySport,
                                    'userTertiarySport': tertiarySport,
                                    'userType':
                                        userType ?? prefs.getString('userType'),
                                    'userPermissionLevel':
                                        userPermissionLevel ??
                                            prefs.getString('userPermissionLevel'),
                                    'distanceUnit': distanceUnit != null ? _distanceMap[distanceUnit] : null,
                                    'timeUnit': timeUnit != null ? _timeMap[timeUnit] : null,
                                    'isCloudSyncEnabled': isCloudSyncEnabled,
                                  };
                                  await prefs.setString(
                                    'userProfile',
                                    jsonEncode(updatedProfile),
                                  );
                                  // Save only primary sport into shared pref key 'userSport'
                                  if (primarySport != null && primarySport!.isNotEmpty) {
                                    await prefs.setString('userSport', primarySport!);
                                  }
                                  
                                  if (_pickedProfileImage != null || _pickedImageBytes != null) {
                                    // Upload to S3 instead of saving locally
                                    try {
                                      final s3Path = 'public/$userId/default_photo.png';
                                      final AWSFile awsFile;
                                      if (kIsWeb) {
                                        // Web: File() is unavailable — use byte stream
                                        final bytes = _pickedImageBytes!;
                                        awsFile = AWSFile.fromStream(
                                          Stream.value(bytes),
                                          size: bytes.length,
                                        );
                                      } else {
                                        awsFile = AWSFile.fromPath(_pickedProfileImage!.path);
                                      }
                                      await Amplify.Storage.uploadFile(
                                        localFile: awsFile,
                                        path: StoragePath.fromString(s3Path),
                                      ).result;
                                      // Persist the S3 path so the provider can
                                      // resolve a presigned URL on next launch.
                                      await prefs.setString('profileImagePath', s3Path);
                                      // Immediately get a presigned URL and push
                                      // it into the provider so every page that
                                      // watches userProfileProvider updates now —
                                      // no need to wait for the full re-fetch.
                                      try {
                                        final urlResult = await Amplify.Storage.getUrl(
                                          path: StoragePath.fromString(s3Path),
                                          options: const StorageGetUrlOptions(
                                            pluginOptions: S3GetUrlPluginOptions(
                                              expiresIn: Duration(hours: 1),
                                            ),
                                          ),
                                        ).result;
                                        ref.read(userProfileProvider.notifier)
                                            .setProfileImageUrl(urlResult.url.toString());
                                      } catch (_) {
                                        // URL generation failed — invalidate will
                                        // pick it up on the next fetch below.
                                      }
                                      setState(() {
                                        if (!kIsWeb) _profileImage = _pickedProfileImage;
                                        _pickedProfileImage = null;
                                        _pickedImageBytes = null;
                                      });
                                    } catch (e) {
                                      debugPrint('Failed to upload profile image to S3: $e');
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Failed to upload profile image.'),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                  }
                                  if (distanceUnit != null && _distanceMap[distanceUnit] != null) {
                                    await prefs.setString('distanceUnit', _distanceMap[distanceUnit]!);
                                  }
                                  if (timeUnit != null && _timeMap[timeUnit] != null) {
                                    await prefs.setString('timeUnit', _timeMap[timeUnit]!);
                                  }
                                  if (dateFormat != null) {
                                    await prefs.setString('dateFormat', dateFormat!);
                                  }
                                  await prefs.setString('isCloudSyncEnabled', isCloudSyncEnabled.toString());
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Profile updated successfully!',
                                        textAlign: TextAlign.center,
                                      ),
                                      backgroundColor: Colors.green,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );

                                  await Future.delayed(
                                    const Duration(milliseconds: 500),
                                  );
                                  // Refresh provider (re-fetches from API +
                                  // re-presigns image URL) without blanking
                                  // the current state like invalidate() would.
                                  await ref.read(userProfileProvider.notifier).refresh();
                                  if (!context.mounted) return;
                                  Navigator.of(
                                    context,
                                  ).pop(true); // Return true to SettingsPage
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to update profile: ${response.body}',
                                        textAlign: TextAlign.center,
                                      ),
                                      backgroundColor: Colors.red,
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              child: Text(
                                'Save Changes',
                                style: TextStyle(fontSize: 14),
                              ),
                            ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
                ),

            // ── Nav bar overlay ────────────────────────────────────
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: CustomNavBar(selectedIndex: 5),
            ),
          ],
        ),
      ),
    );
  }
}
