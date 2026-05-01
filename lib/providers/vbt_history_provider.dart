// lib/providers/vbt_history_provider.dart
//
// Owns VBT session history, previously managed entirely inside _VbtPageState.
// Persists to SharedPreferences so history survives app restarts.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Models (now public, shared between VbtPage and any future consumers) ─────

class RepVelocityData {
  final String label;
  final double velocity;
  final int setIndex;

  const RepVelocityData({
    required this.label,
    required this.velocity,
    required this.setIndex,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'velocity': velocity,
        'setIndex': setIndex,
      };

  factory RepVelocityData.fromJson(Map<String, dynamic> j) => RepVelocityData(
        label: j['label'] as String,
        velocity: (j['velocity'] as num).toDouble(),
        setIndex: j['setIndex'] as int,
      );
}

class ExerciseSnapshot {
  final String exercise;
  final double minThreshold;
  final double weight;
  final List<RepVelocityData> reps;
  final List<double> setMeans;
  final String? athleteId;

  const ExerciseSnapshot({
    required this.exercise,
    required this.minThreshold,
    required this.weight,
    required this.reps,
    required this.setMeans,
    this.athleteId,
  });

  int get totalSets => setMeans.length;
  int get totalReps => reps.length;

  Map<String, dynamic> toJson() => {
        'exercise': exercise,
        'minThreshold': minThreshold,
        'weight': weight,
        'reps': reps.map((r) => r.toJson()).toList(),
        'setMeans': setMeans,
        if (athleteId != null) 'athleteId': athleteId,
      };

  factory ExerciseSnapshot.fromJson(Map<String, dynamic> j) => ExerciseSnapshot(
        exercise: j['exercise'] as String,
        minThreshold: (j['minThreshold'] as num).toDouble(),
        weight: (j['weight'] as num).toDouble(),
        reps: (j['reps'] as List)
            .map((r) => RepVelocityData.fromJson(r as Map<String, dynamic>))
            .toList(),
        setMeans: (j['setMeans'] as List)
            .map((v) => (v as num).toDouble())
            .toList(),
        athleteId: j['athleteId'] as String?,
      );
}

class VbtSessionEntry {
  final String date;
  final List<ExerciseSnapshot> exercises;

  const VbtSessionEntry({required this.date, required this.exercises});

  int get totalSets => exercises.fold(0, (s, e) => s + e.totalSets);
  int get totalReps => exercises.fold(0, (s, e) => s + e.totalReps);

  String get displayLabel {
    final dt = DateTime.tryParse(date);
    final dateStr = dt != null
        ? '${dt.day.toString().padLeft(2, '0')}/'
            '${dt.month.toString().padLeft(2, '0')}/'
            '${dt.year}  '
            '${dt.hour.toString().padLeft(2, '0')}:'
            '${dt.minute.toString().padLeft(2, '0')}'
        : date;
    final names = exercises.map((e) => e.exercise).toList();
    final preview = names.length <= 2
        ? names.join(' · ')
        : '${names.take(2).join(' · ')} +${names.length - 2} more';
    return '$preview\n$dateStr';
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'exercises': exercises.map((e) => e.toJson()).toList(),
      };

  factory VbtSessionEntry.fromJson(Map<String, dynamic> j) {
    if (j.containsKey('exercises')) {
      return VbtSessionEntry(
        date: j['date'] as String,
        exercises: (j['exercises'] as List)
            .map((e) => ExerciseSnapshot.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
    }
    // Legacy single-exercise format.
    return VbtSessionEntry(
      date: j['date'] as String,
      exercises: [
        ExerciseSnapshot(
          exercise: j['exercise'] as String? ?? 'Unknown',
          minThreshold: (j['minThreshold'] as num?)?.toDouble() ?? 0.8,
          weight: (j['weight'] as num?)?.toDouble() ?? 0.0,
          reps: (j['reps'] as List? ?? [])
              .map((r) => RepVelocityData.fromJson(r as Map<String, dynamic>))
              .toList(),
          setMeans: (j['setMeans'] as List? ?? [])
              .map((v) => (v as num).toDouble())
              .toList(),
        ),
      ],
    );
  }
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class VbtHistoryNotifier extends Notifier<List<VbtSessionEntry>> {
  static const String _kKey = 'vbt_session_history';

  @override
  List<VbtSessionEntry> build() {
    _loadFromPrefs();
    return [];
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kKey);
      if (raw == null || raw.isEmpty) return;
      final loaded = (jsonDecode(raw) as List)
          .map((e) => VbtSessionEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      state = loaded;
    } catch (e) {
      debugPrint('VbtHistoryProvider: failed to load: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _kKey, jsonEncode(state.map((e) => e.toJson()).toList()));
    } catch (e) {
      debugPrint('VbtHistoryProvider: failed to persist: $e');
    }
  }

  Future<void> addSession(VbtSessionEntry entry) async {
    state = [entry, ...state];
    await _persist();
  }

  Future<void> removeAt(int index) async {
    final updated = [...state];
    updated.removeAt(index);
    state = updated;
    await _persist();
  }

  Future<void> clearAll() async {
    state = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kKey);
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final vbtHistoryProvider =
    NotifierProvider<VbtHistoryNotifier, List<VbtSessionEntry>>(
  VbtHistoryNotifier.new,
);
