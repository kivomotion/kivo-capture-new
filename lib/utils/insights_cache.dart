import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:path_provider/path_provider.dart';
import 'dart:convert';

abstract class InsightsCache {
  /// Returns cached session data for [athleteId] + [dateStr], or null if not cached.
  Future<Map<String, dynamic>?> read(String athleteId, String dateStr);

  /// Writes [data] to cache for [athleteId] + [dateStr].
  Future<void> write(
      String athleteId, String dateStr, Map<String, dynamic> data);

  /// Deletes all cache entries older than 7 days for [athleteId].
  Future<void> purgeStale(String athleteId);

  /// Factory: returns the correct implementation based on platform.
  factory InsightsCache() {
    if (kIsWeb) return _WebInsightsCache();
    return _MobileInsightsCache();
  }
}

// -------------------------------------------------------------------
// WEB: No-op — always misses, never writes
// -------------------------------------------------------------------
class _WebInsightsCache implements InsightsCache {
  @override
  Future<Map<String, dynamic>?> read(String athleteId, String dateStr) async {
    return null; // Always a cache miss on web
  }

  @override
  Future<void> write(
      String athleteId, String dateStr, Map<String, dynamic> data) async {
    // No-op on web
  }

  @override
  Future<void> purgeStale(String athleteId) async {
    // No-op on web
  }
}

// -------------------------------------------------------------------
// MOBILE: path_provider-based file cache
// -------------------------------------------------------------------
class _MobileInsightsCache implements InsightsCache {
  Future<Directory> _getCacheDir(String athleteId) async {
    final appDir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${appDir.path}/insights_cache/$athleteId');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  @override
  Future<Map<String, dynamic>?> read(String athleteId, String dateStr) async {
    try {
      final cacheDir = await _getCacheDir(athleteId);
      final file = File('${cacheDir.path}/$dateStr.json');
      if (!await file.exists()) return null;

      final content = await file.readAsString();
      debugPrint('[Cache] HIT for $dateStr');
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[Cache] Corrupted or unreadable cache for $dateStr, will re-download. Error: $e');
      await _deleteFile(athleteId, dateStr);
      return null;
    }
  }

  @override
  Future<void> write(
      String athleteId, String dateStr, Map<String, dynamic> data) async {
    try {
      final cacheDir = await _getCacheDir(athleteId);
      final file = File('${cacheDir.path}/$dateStr.json');
      await file.writeAsString(jsonEncode(data));
      debugPrint('[Cache] Written $dateStr (${await file.length()} bytes)');
    } catch (e) {
      debugPrint('[Cache] Failed to write cache for $dateStr: $e');
    }
  }

  @override
  Future<void> purgeStale(String athleteId) async {
    try {
      final cacheDir = await _getCacheDir(athleteId);
      final cutoff = DateTime.now().subtract(const Duration(days: 7));

      await for (final entity in cacheDir.list()) {
        if (entity is! File) continue;
        final name = entity.path.split('/').last;
        final dateStr = name.replaceAll('.json', '');
        try {
          final date = DateTime.parse(dateStr);
          if (date.isBefore(cutoff)) {
            await entity.delete();
            debugPrint('[Cache] Purged stale entry: $dateStr');
          }
        } catch (_) {
          await entity.delete(); // Remove unrecognized files too
        }
      }
    } catch (e) {
      debugPrint('[Cache] Error during purge: $e');
    }
  }

  Future<void> _deleteFile(String athleteId, String dateStr) async {
    try {
      final cacheDir = await _getCacheDir(athleteId);
      final file = File('${cacheDir.path}/$dateStr.json');
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}