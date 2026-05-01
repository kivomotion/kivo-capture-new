// lib/providers/auth_provider.dart
//
// Owns the logged-in user's identity (userId, isAdmin).
// Written once at login/session-restore; cleared on logout.
// All other providers that need userId read from here.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── State ────────────────────────────────────────────────────────────────────

class AuthState {
  final String? userId;
  final bool isAdmin;
  final bool isLoading;

  const AuthState({
    this.userId,
    this.isAdmin = false,
    this.isLoading = true,
  });

  bool get isLoggedIn => userId != null && userId!.isNotEmpty;

  AuthState copyWith({
    String? userId,
    bool? isAdmin,
    bool? isLoading,
    bool clearUserId = false,
  }) {
    return AuthState(
      userId: clearUserId ? null : (userId ?? this.userId),
      isAdmin: isAdmin ?? this.isAdmin,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    // Kick off async restore immediately; widgets see isLoading=true first.
    _restoreSession();
    return const AuthState(isLoading: true);
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final isAdmin = prefs.getBool('isAdmin') ?? false;

    state = AuthState(
      userId: userId,
      isAdmin: isAdmin,
      isLoading: false,
    );
  }

  /// Called after a successful login to persist and expose identity.
  Future<void> login({
    required String userId,
    required bool isAdmin,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userId', userId);
    await prefs.setBool('isAdmin', isAdmin);

    state = AuthState(
      userId: userId,
      isAdmin: isAdmin,
      isLoading: false,
    );
  }

  /// Called on logout — clears SharedPreferences and resets state.
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    state = const AuthState(userId: null, isAdmin: false, isLoading: false);
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// Convenience selector: just the userId string (nullable).
final userIdProvider = Provider<String?>((ref) {
  return ref.watch(authProvider).userId;
});
