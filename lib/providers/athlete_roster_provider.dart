// lib/providers/athlete_roster_provider.dart
//
// Single source of truth for the team roster (coach/team user types).
// Previously duplicated verbatim between InsightsPage and VbtPage.
// For athlete users it returns a single-entry list (themselves).

import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_provider.dart';
import 'user_profile_provider.dart';

// ─── Model ────────────────────────────────────────────────────────────────────

class Athlete {
  final String id;
  final String name;

  const Athlete({required this.id, required this.name});

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  String get firstName => name.split(' ').first;

  factory Athlete.fromApiMap(Map<String, dynamic> raw) {
    final id = (raw['userId'] ??
            raw['userID'] ??
            raw['id'] ??
            raw['athleteId'] ??
            raw['userDataId'])
        ?.toString() ??
        '';
    final first =
        (raw['userFirstName'] ?? raw['firstName'] ?? '')?.toString() ?? '';
    final last =
        (raw['userLastName'] ?? raw['lastName'] ?? '')?.toString() ?? '';
    final fullName = ('$first $last').trim();
    final name = fullName.isNotEmpty
        ? fullName
        : (raw['displayName'] ?? raw['name'] ?? 'Unnamed User').toString();
    return Athlete(id: id, name: name);
  }

  @override
  bool operator ==(Object other) =>
      other is Athlete && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

// ─── State ────────────────────────────────────────────────────────────────────

class AthleteRosterState {
  final List<Athlete> athletes;
  final bool isLoading;
  final String? error;

  const AthleteRosterState({
    this.athletes = const [],
    this.isLoading = true,
    this.error,
  });

  AthleteRosterState copyWith({
    List<Athlete>? athletes,
    bool? isLoading,
    String? error,
  }) {
    return AthleteRosterState(
      athletes: athletes ?? this.athletes,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class AthleteRosterNotifier extends Notifier<AthleteRosterState> {
  static const String _teamUrl =
      'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoTeamManagement';

  @override
  AthleteRosterState build() {
    // Re-fetch whenever the logged-in user changes.
    final userId = ref.watch(userIdProvider);
    final profile = ref.watch(userProfileProvider);

    if (userId != null && !profile.isLoading) {
      // Schedule after build() returns so `state` is initialized first.
      Future.microtask(() => _fetchRoster(userId, profile));
    }
    return const AthleteRosterState(isLoading: true);
  }

  Future<void> _fetchRoster(String userId, UserProfile profile) async {
    final userType = profile.userType.toLowerCase();

    if (userType == 'athlete') {
      // Athlete sees only themselves.
      state = AthleteRosterState(
        athletes: [
          Athlete(
            id: userId,
            name: profile.fullName.isNotEmpty ? profile.fullName : 'My Data',
          ),
        ],
        isLoading: false,
      );
      return;
    }

    // Coach / team — fetch from API.
    try {
      final response = await http.post(
        Uri.parse(_teamUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userID': userId, 'action': 'getTeamData'}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<Map<String, dynamic>> rawList = [];
        if (data is List) {
          rawList = List<Map<String, dynamic>>.from(data);
        } else if (data is Map && data['athletes'] is List) {
          rawList = List<Map<String, dynamic>>.from(data['athletes']);
        }

        final athletes = rawList
            .map(Athlete.fromApiMap)
            .where((a) => a.id.isNotEmpty && a.id != userId)
            .toList();

        state = AthleteRosterState(athletes: athletes, isLoading: false);
      } else {
        state = state.copyWith(isLoading: false, error: 'API ${response.statusCode}');
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Force a fresh fetch (e.g. pull-to-refresh).
  Future<void> refresh() async {
    state = state.copyWith(isLoading: true);
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    final profile = ref.read(userProfileProvider);
    if (userId != null) await _fetchRoster(userId, profile);
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final athleteRosterProvider =
    NotifierProvider<AthleteRosterNotifier, AthleteRosterState>(
  AthleteRosterNotifier.new,
);

/// Convenience: the first athlete in the roster (safe default selection).
final defaultAthleteProvider = Provider<Athlete?>((ref) {
  return ref.watch(athleteRosterProvider).athletes.firstOrNull;
});
