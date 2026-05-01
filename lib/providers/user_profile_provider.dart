// lib/providers/user_profile_provider.dart
//
// Owns the logged-in user's profile data (name, sport, type, permissions).
// Reads from SharedPreferences cache first, then falls back to the API.
// Invalidate via ref.invalidate(userProfileProvider) to force a fresh API fetch.

import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_storage_s3/amplify_storage_s3.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_provider.dart';

// ─── State ────────────────────────────────────────────────────────────────────

class UserProfile {
  final String firstName;
  final String lastName;
  final String sport;
  final String userType;
  final String permissionLevel;
  final String inviteCode;
  final String distanceUnit;
  final String timeUnit;
  final String? profileImageUrl;
  final bool isLoading;
  final String? error;

  const UserProfile({
    this.firstName = '',
    this.lastName = '',
    this.sport = '',
    this.userType = '',
    this.permissionLevel = '',
    this.inviteCode = '',
    this.distanceUnit = '',
    this.timeUnit = '',
    this.profileImageUrl,
    this.isLoading = true,
    this.error,
  });

  String get fullName => '$firstName $lastName'.trim();
  String get metrics => distanceUnit.isNotEmpty && timeUnit.isNotEmpty
      ? '$distanceUnit/$timeUnit'
      : '';

  /// True when the user has Tier One permission AND is a coach or team manager.
  bool get canManageTeam =>
      permissionLevel == 'Tier One' &&
      (userType.toLowerCase() == 'coach' ||
          userType.toLowerCase() == 'team');

  UserProfile copyWith({
    String? firstName,
    String? lastName,
    String? sport,
    String? userType,
    String? permissionLevel,
    String? inviteCode,
    String? distanceUnit,
    String? timeUnit,
    String? profileImageUrl,
    bool clearProfileImageUrl = false,
    bool? isLoading,
    String? error,
  }) {
    return UserProfile(
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      sport: sport ?? this.sport,
      userType: userType ?? this.userType,
      permissionLevel: permissionLevel ?? this.permissionLevel,
      inviteCode: inviteCode ?? this.inviteCode,
      distanceUnit: distanceUnit ?? this.distanceUnit,
      timeUnit: timeUnit ?? this.timeUnit,
      profileImageUrl: clearProfileImageUrl
          ? null
          : (profileImageUrl ?? this.profileImageUrl),
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class UserProfileNotifier extends Notifier<UserProfile> {
  static const String _apiUrl =
      'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';

  @override
  UserProfile build() {
    // React to auth changes: whenever userId changes, re-fetch the profile.
    final userId = ref.watch(userIdProvider);
    if (userId != null) {
      // Schedule after build() returns so `state` is initialized first.
      Future.microtask(() => _fetchProfile(userId));
    } else {
      // Logged out — reset to empty.
      Future.microtask(
          () => state = const UserProfile(isLoading: false));
    }
    return const UserProfile(isLoading: true);
  }

  Future<void> _fetchProfile(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final distanceUnit = prefs.getString('distanceUnit') ?? '';
    final timeUnit = prefs.getString('timeUnit') ?? '';

    // Resolve a fresh presigned URL for the profile image.
    // Prefer the saved path; fall back to the well-known S3 key for this user.
    final s3Path = prefs.getString('profileImagePath') ?? 'public/$userId/default_photo.png';
    final imageUrl = await _presignedUrl(s3Path);

    // 1. Show cache immediately if available.
    final cachedJson = prefs.getString('userProfile');
    if (cachedJson != null) {
      final data = jsonDecode(cachedJson) as Map<String, dynamic>;
      state = _fromMap(data,
          distanceUnit: distanceUnit,
          timeUnit: timeUnit,
          profileImageUrl: imageUrl);
    }

    // 2. Fetch fresh from API (runs even if cache hit, to stay current).
    try {
      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userID': userId, 'action': 'getUserData'}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final profile = _fromMap(
          data,
          distanceUnit: distanceUnit,
          timeUnit: timeUnit,
          fromApi: true,
          profileImageUrl: imageUrl,
        );
        state = profile;

        // Persist fresh data to prefs for next cold start.
        await prefs.setString('userProfile', jsonEncode(data));
        await prefs.setString('userType', profile.userType);
        await prefs.setString('userSport', profile.sport);
        await prefs.setString('distanceUnit', profile.distanceUnit);
        await prefs.setString('timeUnit', profile.timeUnit);
      } else {
        // API failed but cache was already applied — just clear isLoading.
        if (state.isLoading) {
          state = state.copyWith(isLoading: false);
        }
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// Returns a short-lived presigned HTTPS URL for the given S3 [path],
  /// or `null` if the file doesn't exist yet or the operation fails.
  Future<String?> _presignedUrl(String path) async {
    try {
      final result = await Amplify.Storage.getUrl(
        path: StoragePath.fromString(path),
        options: const StorageGetUrlOptions(
          pluginOptions: S3GetUrlPluginOptions(
            expiresIn: Duration(hours: 1),
          ),
        ),
      ).result;
      return result.url.toString();
    } catch (_) {
      return null;
    }
  }

  UserProfile _fromMap(
    Map<String, dynamic> data, {
    required String distanceUnit,
    required String timeUnit,
    bool fromApi = false,
    String? profileImageUrl,
  }) {
    return UserProfile(
      firstName: (data['userFirstName'] ?? '').toString(),
      lastName: (data['userLastName'] ?? '').toString(),
      sport: (fromApi
              ? (data['userPrimarySport'] ?? data['userSport'])
              : data['userSport'])
          ?.toString() ??
          '',
      userType: (data['userType'] ?? '').toString(),
      permissionLevel: (data['userPermissionLevel'] ?? '').toString(),
      inviteCode: (data['userInviteCode'] ?? '').toString(),
      distanceUnit: distanceUnit,
      timeUnit: timeUnit,
      profileImageUrl: profileImageUrl,
      isLoading: false,
    );
  }

  /// Call this after EditProfilePage saves changes so all consumers update.
  /// Also re-fetches a fresh presigned URL for the profile image from S3.
  Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userProfile'); // bust API cache
    final userId = ref.read(userIdProvider);
    if (userId == null) return;

    // Re-generate presigned URL immediately so the image updates in the UI
    // even before the API call completes (handles expired URL case on pull-to-refresh).
    final s3Path = prefs.getString('profileImagePath') ?? 'public/$userId/default_photo.png';
    final freshUrl = await _presignedUrl(s3Path);
    if (freshUrl != null) {
      state = state.copyWith(profileImageUrl: freshUrl);
    }

    await _fetchProfile(userId);
  }

  /// Update the in-memory profile image URL without a full re-fetch.
  void setProfileImageUrl(String? url) {
    state = url == null
        ? state.copyWith(clearProfileImageUrl: true)
        : state.copyWith(profileImageUrl: url);
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final userProfileProvider =
    NotifierProvider<UserProfileNotifier, UserProfile>(
  UserProfileNotifier.new,
);
