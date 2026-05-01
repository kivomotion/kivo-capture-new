import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Simple CSV-based store for readiness metrics.
/// File: readinessData.csv in app documents directory
/// Columns: date,trainingLoad,heartRateLoad,physicalLoad,monotony,strain,asw,acwr
class ReadinessDataStore {
  static const String _fileName = 'readinessData.csv';

  static Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$_fileName';
    final file = File(path);
    if (!await file.exists()) {
      await file.create(recursive: true);
      await file.writeAsString(_csvHeader + '\n');
    }
    return file;
  }

  static const String _csvHeader = 'date,trainingLoad,heartRateLoad,physicalLoad,monotony,strain,asw,acwr';

  /// Upsert a row for [date] (yyyy-MM-dd). Overwrites existing date row if present, else appends.
  static Future<void> upsertForDate({
    required DateTime date,
    required double trainingLoad,
    required double heartRateLoad,
    required double physicalLoad,
    required double monotony,
    required double strain,
    required double asw,
    required double acwr,
  }) async {
    final file = await _getFile();
    final dateStr = _toDateStr(date);
    final rows = await file.readAsLines();
    // Ensure header present
    if (rows.isEmpty || rows.first.trim() != _csvHeader) {
      rows.insert(0, _csvHeader);
    }
    final newLine = _toCsvLine(
      dateStr: dateStr,
      trainingLoad: trainingLoad,
      heartRateLoad: heartRateLoad,
      physicalLoad: physicalLoad,
      monotony: monotony,
      strain: strain,
      asw: asw,
      acwr: acwr,
    );
    int idx = -1;
    for (int i = 1; i < rows.length; i++) {
      final line = rows[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(',');
      if (parts.isNotEmpty && parts.first == dateStr) {
        idx = i;
        break;
      }
    }
    if (idx >= 0) {
      rows[idx] = newLine;
    } else {
      rows.add(newLine);
    }
    await file.writeAsString(rows.join('\n') + '\n');
  }

  /// Load metrics for [date]. Returns null if no row found.
  static Future<Map<String, double>?> loadForDate(DateTime date) async {
    // Date ignored: return latest non-empty row regardless of date
    final file = await _getFile();
    if (!await file.exists()) return null;
    final rows = await file.readAsLines();
    if (rows.length <= 1) return null; // only header present
    for (int i = rows.length - 1; i >= 1; i--) {
      final line = rows[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(',');
      if (parts.length < 8) continue; // malformed
      double parseD(int idx) => double.tryParse(parts[idx]) ?? 0.0;
      return {
        'trainingLoad': parseD(1),
        'heartRateLoad': parseD(2),
        'physicalLoad': parseD(3),
        'monotony': parseD(4),
        'strain': parseD(5),
        'asw': parseD(6),
        'acwr': parseD(7),
      };
    }
    return null;
  }

  static Future<Map<String, double>?> loadLatest() async {
    return loadForDate(DateTime.now());
  }

  /// Loads RAW_GPSData for a given date (yyyy-MM-dd). Returns a list of rows for that date.
  static Future<List<Map<String, dynamic>>> loadRawGpsForDate(DateTime date) async {
    final dir = await getApplicationDocumentsDirectory();
    final filePath = '${dir.path}/RAW_GPSData.csv';
    final file = File(filePath);
    if (!await file.exists()) return [];
    final lines = await file.readAsLines();
    if (lines.isEmpty) return [];
    int headerLine = -1;
    List<String> header = [];
    for (int i = 0; i < lines.length; i++) {
      final cols = lines[i].split(',').map((e) => e.trim().toLowerCase()).toList();
      if (cols.contains('timestamp') && cols.contains('seconds') && cols.contains('velocity') && cols.contains('acceleration') && cols.contains('odometer')) {
        headerLine = i;
        header = cols;
        break;
      }
    }
    if (headerLine == -1) return [];
    final timeIdx = header.indexOf('timestamp');
    final secIdx = header.indexOf('seconds');
    final velIdx = header.indexOf('velocity');
    final accIdx = header.indexOf('acceleration');
    final odoIdx = header.indexOf('odometer');
    if (timeIdx == -1 || secIdx == -1 || velIdx == -1 || accIdx == -1 || odoIdx == -1) return [];
    final dateStr = _toDateStr(date);
    List<Map<String, dynamic>> rows = [];
    for (var i = headerLine + 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      var parts = lines[i].split(',');
      if (parts.length > [timeIdx, secIdx, velIdx, accIdx, odoIdx].reduce((a, b) => a > b ? a : b)) {
        String timestamp = parts[timeIdx].trim();
        if (!timestamp.startsWith(dateStr)) continue; // Only include rows for the given date
        double? seconds = double.tryParse(parts[secIdx].trim());
        double? velocity = double.tryParse(parts[velIdx].trim());
        double? acceleration = double.tryParse(parts[accIdx].trim());
        double? odometer = double.tryParse(parts[odoIdx].trim());
        if (seconds != null && velocity != null && acceleration != null) {
          final row = {
            'timestamp': timestamp,
            'seconds': seconds,
            'velocity': velocity,
            'acceleration': acceleration,
            'odometer': odometer
          };
          rows.add(row);
        }
      }
    }
    return rows;
  }

  static String _toDateStr(DateTime d) {
    // yyyy-MM-dd
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String _toCsvLine({
    required String dateStr,
    required double trainingLoad,
    required double heartRateLoad,
    required double physicalLoad,
    required double monotony,
    required double strain,
    required double asw,
    required double acwr,
  }) {
    double clamp01(double v) => v.clamp(0.0, 100.0);
    return [
      dateStr,
      clamp01(trainingLoad).toStringAsFixed(0),
      clamp01(heartRateLoad).toStringAsFixed(0),
      clamp01(physicalLoad).toStringAsFixed(0),
      clamp01(monotony).toStringAsFixed(0),
      clamp01(strain).toStringAsFixed(0),
      clamp01(asw).toStringAsFixed(0),
      clamp01(acwr).toStringAsFixed(0),
    ].join(',');
  }
}
