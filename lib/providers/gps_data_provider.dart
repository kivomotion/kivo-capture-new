// lib/providers/gps_data_provider.dart
//
// Owns the GPS summary data for the current athlete's latest session.
// Loads from SharedPreferences cache immediately, then fetches fresh from S3.
// Previously all of this logic lived inside _HomePageState.

import 'dart:convert';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/summary_stats.dart';
import 'auth_provider.dart';

// ─── State ────────────────────────────────────────────────────────────────────

class GpsDataState {
  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> rows;
  final DateTime? date;
  final bool isLoadingFresh;
  final String? error;

  const GpsDataState({
    this.summary = const {},
    this.rows = const [],
    this.date,
    this.isLoadingFresh = false,
    this.error,
  });

  bool get hasData => rows.isNotEmpty;

  GpsDataState copyWith({
    Map<String, dynamic>? summary,
    List<Map<String, dynamic>>? rows,
    DateTime? date,
    bool? isLoadingFresh,
    String? error,
  }) {
    return GpsDataState(
      summary: summary ?? this.summary,
      rows: rows ?? this.rows,
      date: date ?? this.date,
      isLoadingFresh: isLoadingFresh ?? this.isLoadingFresh,
      error: error,
    );
  }
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class GpsDataNotifier extends Notifier<GpsDataState> {
  // In-memory cache to avoid re-parsing CSVs within the same session.
  DateTime? _lastFetchedDate;
  List<Map<String, dynamic>>? _lastRowsCache;
  Map<String, dynamic>? _lastSummaryCache;

  @override
  GpsDataState build() {
    // When userId changes, reload GPS data automatically.
    final userId = ref.watch(userIdProvider);
    if (userId != null) {
      // Schedule after build() returns so `state` is initialized first.
      Future.microtask(() => _loadCachedThenFresh(userId: userId));
    }
    return const GpsDataState(isLoadingFresh: true);
  }

  Future<void> _loadCachedThenFresh({required String userId}) async {
    // Guard: only set isLoadingFresh if state is already initialized.
    state = state.copyWith(isLoadingFresh: true);

    final prefs = await SharedPreferences.getInstance();
    final cachedSummaryJson = prefs.getString('gps_summary_$userId');
    final cachedRowsJson = prefs.getString('gps_rows_$userId');
    final cachedDateMillis = prefs.getInt('gps_date_$userId');

    // Show cache immediately.
    if (cachedSummaryJson != null &&
        cachedRowsJson != null &&
        cachedDateMillis != null) {
      state = GpsDataState(
        summary:
            Map<String, dynamic>.from(jsonDecode(cachedSummaryJson)),
        rows: List<Map<String, dynamic>>.from(jsonDecode(cachedRowsJson)),
        date: DateTime.fromMillisecondsSinceEpoch(cachedDateMillis),
        isLoadingFresh: true,
      );
    }

    await _fetchFresh(userId: userId, prefs: prefs);
  }

  Future<void> _fetchFresh({
    required String userId,
    SharedPreferences? prefs,
  }) async {
    prefs ??= await SharedPreferences.getInstance();
    try {
      final listOp = await Amplify.Storage.list(
        path: StoragePath.fromString('public/$userId/'),
      );
      final listResult = await listOp.result;
      final files = listResult.items
          .where((item) => item.path.contains('RAW_GPSData.csv'))
          .toList();

      if (files.isEmpty) {
        state = state.copyWith(isLoadingFresh: false);
        return;
      }

      files.sort((a, b) =>
          b.lastModified?.compareTo(a.lastModified ?? DateTime(1970)) ?? 0);
      final latestFile = files.first;

      final RegExp dateExp = RegExp(r'(\d{4}-\d{2}-\d{2})');
      final String? foundDateStr =
          dateExp.firstMatch(latestFile.path)?.group(1);
      final DateTime? foundDate =
          foundDateStr != null ? DateTime.tryParse(foundDateStr) : null;
      final DateTime fileDate =
          foundDate ?? latestFile.lastModified ?? DateTime.now();

      // Skip download if we already parsed this exact file in this session.
      if (_lastFetchedDate != null &&
          fileDate == _lastFetchedDate &&
          _lastRowsCache != null &&
          _lastSummaryCache != null) {
        state = state.copyWith(isLoadingFresh: false);
        return;
      }

      final downloadOp = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(latestFile.path),
      );
      final downloadResult = await downloadOp.result;
      final fileString = String.fromCharCodes(downloadResult.bytes);
      final allRows = _parseCsv(fileString);
      final summary = Map<String, dynamic>.from(
          allRows.isNotEmpty ? SummaryStats.getSummaryStats(allRows) : {});

      _lastFetchedDate = fileDate;
      _lastRowsCache = allRows;
      _lastSummaryCache = summary;

      // Only update UI if data changed from what's already shown.
      final dataChanged = state.date == null ||
          fileDate.isAfter(state.date!) ||
          summary.toString() != state.summary.toString();

      if (dataChanged) {
        state = GpsDataState(
          summary: summary,
          rows: allRows,
          date: fileDate,
          isLoadingFresh: false,
        );
        await prefs.setString('gps_summary_$userId', jsonEncode(summary));
        await prefs.setString('gps_rows_$userId', jsonEncode(allRows));
        await prefs.setInt(
            'gps_date_$userId', fileDate.millisecondsSinceEpoch);
      } else {
        state = state.copyWith(isLoadingFresh: false);
      }
    } catch (e) {
      debugPrint('GpsDataProvider: error fetching fresh data: $e');
      state = state.copyWith(isLoadingFresh: false, error: e.toString());
    }
  }

  List<Map<String, dynamic>> _parseCsv(String fileString) {
    final lines =
        fileString.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return [];

    int headerLine = -1;
    List<String> header = [];
    for (int i = 0; i < lines.length; i++) {
      final cols =
          lines[i].split(',').map((e) => e.trim().toLowerCase()).toList();
      if (cols.contains('timestamp') &&
          cols.contains('seconds') &&
          cols.contains('velocity') &&
          cols.contains('acceleration') &&
          cols.contains('odometer')) {
        headerLine = i;
        header = cols;
        break;
      }
    }
    if (headerLine == -1) return [];

    final timeIdx = header.indexOf('timestamp');
    final secIdx  = header.indexOf('seconds');
    final velIdx  = header.indexOf('velocity');
    final accIdx  = header.indexOf('acceleration');
    final odoIdx  = header.indexOf('odometer');

    if ([timeIdx, secIdx, velIdx, accIdx, odoIdx].any((i) => i == -1)) {
      return [];
    }

    final List<Map<String, dynamic>> allRows = [];
    for (var i = headerLine + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      final parts = lines[i].split(',');
      final maxIdx = [timeIdx, secIdx, velIdx, accIdx, odoIdx]
          .reduce((a, b) => a > b ? a : b);
      if (parts.length > maxIdx) {
        final seconds = double.tryParse(parts[secIdx].trim());
        final velocity = double.tryParse(parts[velIdx].trim());
        final acceleration = double.tryParse(parts[accIdx].trim());
        final odometer = double.tryParse(parts[odoIdx].trim());
        if (seconds != null && velocity != null && acceleration != null) {
          allRows.add({
            'timestamp': parts[timeIdx].trim(),
            'seconds': seconds,
            'velocity': velocity,
            'acceleration': acceleration,
            'odometer': odometer,
          });
        }
      }
    }
    return allRows;
  }

  /// Pull-to-refresh: bust in-memory cache and re-fetch.
  Future<void> refresh({String? athleteId}) async {
    _lastFetchedDate = null;
    _lastRowsCache = null;
    _lastSummaryCache = null;

    state = GpsDataState(isLoadingFresh: true);

    final prefs = await SharedPreferences.getInstance();
    final userId = athleteId ?? prefs.getString('userId');
    if (userId == null) {
      state = const GpsDataState(isLoadingFresh: false);
      return;
    }

    await prefs.remove('gps_summary_$userId');
    await prefs.remove('gps_rows_$userId');
    await prefs.remove('gps_date_$userId');

    await _fetchFresh(userId: userId, prefs: prefs);
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final gpsDataProvider =
    NotifierProvider<GpsDataNotifier, GpsDataState>(
  GpsDataNotifier.new,
);
