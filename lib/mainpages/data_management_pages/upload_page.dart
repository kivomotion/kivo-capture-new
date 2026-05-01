import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import '../../mainpages/data_management_page.dart';
import '../../widgets/kivo_logo.dart';
import '../../global_data.dart';

class UploadPage extends StatefulWidget {
  const UploadPage({super.key});

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  static const int _maxFileSize = 10 * 1024 * 1024;
  static const List<String> _allowedExtensions = [
    'txt',
    'pdf',
    'doc',
    'docx',
    'csv',
  ];

  String? selectedFileName;
  String? selectedFilePath;
  Uint8List? selectedFileBytes;
  String status = '';
  bool isUploading = false;
  bool isPickingFile = false;
  int? fileSize;
  int _uploadPercent = 0;
  String? userId;
  String? userType;
  String? userTeam;
  String? selectedTeamForUpload;
  List<String> availableTeams = [];

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _clearFile() {
    setState(() {
      selectedFileName = null;
      selectedFilePath = null;
      selectedFileBytes = null;
      fileSize = null;
      status = '';
      _uploadPercent = 0;
    });
  }

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      userId = prefs.getString('userId');
      userType = prefs.getString('userType');

      print('Fetched user data: ID=$userId, Type=$userType'); 

    } catch (e) {
      debugPrint('Error fetching user data: $e');
    }
  }

  bool _validateFile(PlatformFile file) {
    if (file.size > _maxFileSize) {
      setState(() {
        status =
            'File too large. Maximum size is ${_formatFileSize(_maxFileSize)}.';
      });
      return false;
    }

    final extension = file.extension?.toLowerCase();
    if (extension == null || !_allowedExtensions.contains(extension)) {
      setState(() {
        status =
            'Invalid file type. Allowed types: ${_allowedExtensions.join(", ")}';
      });
      return false;
    }

    return true;
  }

  void pickFile() async {
    try {
      setState(() {
        isPickingFile = true;
        status = '';
      });
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _allowedExtensions,
        withData: true,
        allowMultiple: false,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        if (_validateFile(file)) {
          setState(() {
            selectedFileName = file.name;
            selectedFilePath = file.path;
            selectedFileBytes = file.bytes;
            fileSize = file.size;
            status = file.bytes == null
                ? 'Unable to read file bytes for upload.'
                : '';
          });
        } else {
          _clearFile();
        }
      }
    } catch (e) {
      setState(() {
        status = 'Failed to pick file. Please try again.';
        _clearFile();
      });
    } finally {
      setState(() {
        isPickingFile = false;
      });
    }
  }

  Future<void> _showTeamPickerDialog() async {
    if (availableTeams.isEmpty) {
      setState(() { status = 'No teams available for upload.'; });
      return;
    }
    String? picked;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        String? dropdownValue = availableTeams.first;
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Select Team to Upload'),
              content: DropdownButton<String>(
                value: dropdownValue,
                isExpanded: true,
                items: availableTeams.map((team) {
                  return DropdownMenuItem<String>(
                    value: team,
                    child: Text(team),
                  );
                }).toList(),
                onChanged: (value) {
                  setStateDialog(() { dropdownValue = value; });
                },
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop(dropdownValue);
                  },
                  child: const Text('Select'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop(null);
                  },
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    ).then((value) {
      picked = value;
    });
    setState(() { selectedTeamForUpload = picked; });
  }

  Future<void> _fetchAvailableTeams() async {
    // Example: fetch from SharedPreferences or API
    final prefs = await SharedPreferences.getInstance();
    final teams = prefs.getStringList('userTeams') ?? [];
    setState(() { availableTeams = teams; });
  }

  void uploadFile() async {
    String key = '';
    if (selectedFileBytes == null || selectedFileName == null) {
      setState(() { status = 'No file selected.'; });
      return;
    }
    try {
      if (!Amplify.isConfigured) {
        setState(() { status = 'Storage not configured.'; });
        return;
      }
      if (userType == "Coach" || userType == "Team") {
        await _fetchAvailableTeams();
        await _showTeamPickerDialog();
        if (selectedTeamForUpload == null) {
          setState(() { status = 'No team selected.'; });
          return;
        }
        key = 'public/$userId/team/${selectedTeamForUpload!}/${DateTime.now().millisecondsSinceEpoch}_${selectedFileName!.replaceAll(RegExp(r"[^A-Za-z0-9._-]"), '_')}';
      } else {
        key = 'public/$userId/${DateTime.now().millisecondsSinceEpoch}_${selectedFileName!.replaceAll(RegExp(r"[^A-Za-z0-9._-]"), '_')}';
      }
      setState(() {
        isUploading = true;
        _uploadPercent = 0;
        status = 'Uploading...';
      });
      final op = Amplify.Storage.uploadData(
        data: StorageDataPayload.bytes(selectedFileBytes!),
        path: StoragePath.fromString(key),
        onProgress: (progress) {
          final pct = (progress.fractionCompleted * 100).clamp(0, 100);
          setState(() {
            _uploadPercent = pct.round();
            status = 'Uploading... $_uploadPercent%';
          });
        },
      );
      await op.result;
      setState(() {
        isUploading = false;
        status = 'Upload successful!';
      });
      debugPrint('Uploaded to key: $key');
    } on StorageException catch (e) {
      setState(() {
        isUploading = false;
        status = 'Upload failed';
      });
      debugPrint('Upload error: ${e.message}');
    } catch (e) {
      setState(() {
        isUploading = false;
        status = 'Upload failed';
      });
      debugPrint('Upload error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(16.h.clamp(16, 22)),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: Icon(
                        Icons.arrow_back,
                        color: Theme.of(context).iconTheme.color,
                        size: 18.w.clamp(18, 32),
                      ),
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const DataManagementPage(),
                          ),
                        );
                      },
                    ),
                  ),
                  // Center(child: KivoLogo()),
                ],
              ),
            ),
            Text(
              'Upload Data',
              style: TextStyle(
                fontSize: 22.sp.clamp(22, 28),
                fontWeight: FontWeight.bold,
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
              textAlign: TextAlign.center,
            ),
            SmallCenteredPanel(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selectedFileName ?? 'No file selected',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: (16.sp).clamp(16.0, 22.0),
                                color: selectedFileName == null
                                    ? Colors.grey
                                    : Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color,
                              ),
                            ),
                            if (fileSize != null)
                              Text(
                                _formatFileSize(fileSize!),
                                style: TextStyle(
                                  fontSize: (14.sp).clamp(12.0, 16.0),
                                  color: Colors.grey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      SizedBox(width: 12.w),
                      if (selectedFileName != null)
                        IconButton(
                          icon: Icon(
                            Icons.clear,
                            size: (20.sp).clamp(16.0, 24.0),
                          ),
                          onPressed: isUploading ? null : _clearFile,
                          color: Colors.grey,
                        ),
                      SizedBox(width: 8.w),
                      Tooltip(
                        message: 'Pick a file to upload',
                        child: ElevatedButton.icon(
                          onPressed: (isUploading || isPickingFile)
                              ? null
                              : pickFile,
                          icon: isPickingFile
                              ? SizedBox(
                                  width: (16.sp).clamp(14.0, 20.0),
                                  height: (16.sp).clamp(14.0, 20.0),
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  Icons.attach_file,
                                  size: (22.sp).clamp(18.0, 28.0),
                                ),
                          label: Text(
                            isPickingFile ? 'Selecting...' : 'Choose File',
                            style: TextStyle(
                              fontSize: (16.sp).clamp(14.0, 18.0),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0093FF),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 10.h,
                            ),
                            minimumSize: Size(0, (40.h).clamp(36.0, 48.0)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 24.h),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: (selectedFileName != null && !isUploading)
                          ? uploadFile
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0093FF),
                        foregroundColor: Colors.white,
                        minimumSize: Size(0, 50.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                      ),
                      child: isUploading
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: (24.sp).clamp(18.0, 28.0),
                                  height: (24.sp).clamp(18.0, 28.0),
                                  child: const CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 3,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Text(
                                  'Uploading... ${_uploadPercent}%',
                                  style: TextStyle(
                                    fontSize: (20.sp).clamp(14.0, 20.0),
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              'Upload',
                              style: TextStyle(
                                fontSize: (20.sp).clamp(14.0, 20.0),
                              ),
                            ),
                    ),
                  ),
                  SizedBox(height: 16.h),
                  if (status.isNotEmpty)
                    Text(
                      status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: status.contains('success')
                            ? Colors.green
                            : status.contains('failed') ||
                                    status.contains('Invalid') ||
                                    status.contains('too large')
                                ? Colors.red
                                : Colors.black54,
                        fontSize: (16.sp).clamp(14.0, 16.0),
                      ),
                    ),
                ],
              ),
            ),
          ],
        )
      ),
    );
  }
}
