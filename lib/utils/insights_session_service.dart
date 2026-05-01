// lib/services/insights_session_service.dart
//
// Owns all data-fetching, caching, and stat computation for InsightsPage.
// Access via InsightsSessionService.instance anywhere in the app.

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

// ─── Domain models ─────────────────────────────────────────────────────────────

class GpsRow {
  final double seconds;
  final double velocity;   // km/h  (raw CSV)
  final double acceleration;
  final double odometer;   // metres cumulative
  final double? latitude;
  final double? longitude;

  const GpsRow({
    required this.seconds,
    required this.velocity,
    required this.acceleration,
    required this.odometer,
    this.latitude,
    this.longitude,
  });

  factory GpsRow.fromMap(Map<String, dynamic> m) => GpsRow(
        seconds:      _d(m['seconds'])      ?? 0,
        velocity:     _d(m['velocity'])     ?? 0,
        acceleration: _d(m['acceleration']) ?? 0,
        odometer:     _d(m['odometer'])     ?? 0,
        latitude:     _d(m['latitude']),
        longitude:    _d(m['longitude']),
      );

  static double? _d(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim());
  }
}

// Pre-computed stats stored alongside each cached entry so build() never recomputes.
class SessionStats {
  // Core (shown on cards)
  final double totalDistanceKm;
  final double totalDurationS;
  final double topSpeedKmh;
  final double maxAcceleration;

  // Extended
  final double activeDurationS;
  final double topSpeedMs;
  final double highSpeedDistanceM;   // > 5.3 m/s
  final double veryHighSpeedDistanceM; // > 7.0 m/s
  final double maxDecelerationMs2;
  final int    sprintCount;
  final double sprintDistanceM;
  final double sprintDurationS;
  final double sprintDistPerMin;

  // Velocity bands (m)
  final double vBand1Dist;
  final double vBand2Dist;
  final double vBand3Dist;
  final double vBand4Dist;
  final double vBand5Dist;

  // Velocity band durations (s)
  final double vBand1Dur;
  final double vBand2Dur;
  final double vBand3Dur;
  final double vBand4Dur;
  final double vBand5Dur;

  // Acc bands (count / dur / dist per band 1-5)
  final List<int>    accBandCount;
  final List<double> accBandDurS;
  final List<double> accBandDistM;
  final List<int>    decBandCount;
  final List<double> decBandDurS;
  final List<double> decBandDistM;

  final int    intenseAccCount;
  final double intenseAccPerMin;
  final int    intenseDecCount;
  final double intenseDecPerMin;

  // Metabolic (simplified — no Butterworth available in Dart)
  final double estimatedKjBurned;    // rough trapezoid integration
  final double estimatedCalories;
  final double metabolicLoadJPerKg;

  // Peak work-rates (m/min over best 1/3/5 min window)
  final double peak1MinWorkrate;
  final double peak3MinWorkrate;
  final double peak5MinWorkrate;

  // HMLD proxy (distance covered while velocity > 19.8 km/h OR |acc| > 2 m/s²)
  final double highMetabolicLoadDistM;

  const SessionStats({
    required this.totalDistanceKm,
    required this.totalDurationS,
    required this.topSpeedKmh,
    required this.maxAcceleration,
    required this.activeDurationS,
    required this.topSpeedMs,
    required this.highSpeedDistanceM,
    required this.veryHighSpeedDistanceM,
    required this.maxDecelerationMs2,
    required this.sprintCount,
    required this.sprintDistanceM,
    required this.sprintDurationS,
    required this.sprintDistPerMin,
    required this.vBand1Dist,
    required this.vBand2Dist,
    required this.vBand3Dist,
    required this.vBand4Dist,
    required this.vBand5Dist,
    required this.vBand1Dur,
    required this.vBand2Dur,
    required this.vBand3Dur,
    required this.vBand4Dur,
    required this.vBand5Dur,
    required this.accBandCount,
    required this.accBandDurS,
    required this.accBandDistM,
    required this.decBandCount,
    required this.decBandDurS,
    required this.decBandDistM,
    required this.intenseAccCount,
    required this.intenseAccPerMin,
    required this.intenseDecCount,
    required this.intenseDecPerMin,
    required this.estimatedKjBurned,
    required this.estimatedCalories,
    required this.metabolicLoadJPerKg,
    required this.peak1MinWorkrate,
    required this.peak3MinWorkrate,
    required this.peak5MinWorkrate,
    required this.highMetabolicLoadDistM,
  });

  // ── Serialization ────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() => {
        'totalDistanceKm': totalDistanceKm,
        'totalDurationS': totalDurationS,
        'topSpeedKmh': topSpeedKmh,
        'maxAcceleration': maxAcceleration,
        'activeDurationS': activeDurationS,
        'topSpeedMs': topSpeedMs,
        'highSpeedDistanceM': highSpeedDistanceM,
        'veryHighSpeedDistanceM': veryHighSpeedDistanceM,
        'maxDecelerationMs2': maxDecelerationMs2,
        'sprintCount': sprintCount,
        'sprintDistanceM': sprintDistanceM,
        'sprintDurationS': sprintDurationS,
        'sprintDistPerMin': sprintDistPerMin,
        'vBand1Dist': vBand1Dist,
        'vBand2Dist': vBand2Dist,
        'vBand3Dist': vBand3Dist,
        'vBand4Dist': vBand4Dist,
        'vBand5Dist': vBand5Dist,
        'vBand1Dur': vBand1Dur,
        'vBand2Dur': vBand2Dur,
        'vBand3Dur': vBand3Dur,
        'vBand4Dur': vBand4Dur,
        'vBand5Dur': vBand5Dur,
        'accBandCount': accBandCount,
        'accBandDurS': accBandDurS,
        'accBandDistM': accBandDistM,
        'decBandCount': decBandCount,
        'decBandDurS': decBandDurS,
        'decBandDistM': decBandDistM,
        'intenseAccCount': intenseAccCount,
        'intenseAccPerMin': intenseAccPerMin,
        'intenseDecCount': intenseDecCount,
        'intenseDecPerMin': intenseDecPerMin,
        'estimatedKjBurned': estimatedKjBurned,
        'estimatedCalories': estimatedCalories,
        'metabolicLoadJPerKg': metabolicLoadJPerKg,
        'peak1MinWorkrate': peak1MinWorkrate,
        'peak3MinWorkrate': peak3MinWorkrate,
        'peak5MinWorkrate': peak5MinWorkrate,
        'highMetabolicLoadDistM': highMetabolicLoadDistM,
      };

  factory SessionStats.fromJson(Map<String, dynamic> j) {
    List<int>    intList(String k)    => (j[k] as List? ?? []).map((e) => (e as num).toInt()).toList();
    List<double> doubleList(String k) => (j[k] as List? ?? []).map((e) => (e as num).toDouble()).toList();
    double       d(String k)          => (j[k] as num?)?.toDouble() ?? 0.0;
    int          i(String k)          => (j[k] as num?)?.toInt()    ?? 0;
    return SessionStats(
      totalDistanceKm:        d('totalDistanceKm'),
      totalDurationS:         d('totalDurationS'),
      topSpeedKmh:            d('topSpeedKmh'),
      maxAcceleration:        d('maxAcceleration'),
      activeDurationS:        d('activeDurationS'),
      topSpeedMs:             d('topSpeedMs'),
      highSpeedDistanceM:     d('highSpeedDistanceM'),
      veryHighSpeedDistanceM: d('veryHighSpeedDistanceM'),
      maxDecelerationMs2:     d('maxDecelerationMs2'),
      sprintCount:            i('sprintCount'),
      sprintDistanceM:        d('sprintDistanceM'),
      sprintDurationS:        d('sprintDurationS'),
      sprintDistPerMin:       d('sprintDistPerMin'),
      vBand1Dist:             d('vBand1Dist'),
      vBand2Dist:             d('vBand2Dist'),
      vBand3Dist:             d('vBand3Dist'),
      vBand4Dist:             d('vBand4Dist'),
      vBand5Dist:             d('vBand5Dist'),
      vBand1Dur:              d('vBand1Dur'),
      vBand2Dur:              d('vBand2Dur'),
      vBand3Dur:              d('vBand3Dur'),
      vBand4Dur:              d('vBand4Dur'),
      vBand5Dur:              d('vBand5Dur'),
      accBandCount:           intList('accBandCount'),
      accBandDurS:            doubleList('accBandDurS'),
      accBandDistM:           doubleList('accBandDistM'),
      decBandCount:           intList('decBandCount'),
      decBandDurS:            doubleList('decBandDurS'),
      decBandDistM:           doubleList('decBandDistM'),
      intenseAccCount:        i('intenseAccCount'),
      intenseAccPerMin:       d('intenseAccPerMin'),
      intenseDecCount:        i('intenseDecCount'),
      intenseDecPerMin:       d('intenseDecPerMin'),
      estimatedKjBurned:      d('estimatedKjBurned'),
      estimatedCalories:      d('estimatedCalories'),
      metabolicLoadJPerKg:    d('metabolicLoadJPerKg'),
      peak1MinWorkrate:       d('peak1MinWorkrate'),
      peak3MinWorkrate:       d('peak3MinWorkrate'),
      peak5MinWorkrate:       d('peak5MinWorkrate'),
      highMetabolicLoadDistM: d('highMetabolicLoadDistM'),
    );
  }

  // ── Convenience accessors ────────────────────────────────────────────────────

  Map<String, String> get coreStats => {
        'Total Distance':  '${totalDistanceKm.toStringAsFixed(2)} km',
        'Total Duration':  _hms(totalDurationS),
        'Max Speed':       '${topSpeedKmh.toStringAsFixed(2)} km/h',
        'Max Accel':       '${maxAcceleration.toStringAsFixed(2)} m/s²',
      };

  Map<String, String> get extendedStats => {
        'Active Duration':       _hms(activeDurationS),
        'Top Speed (m/s)':       '${topSpeedMs.toStringAsFixed(2)} m/s',
        'HSM Distance':          '${highSpeedDistanceM.toStringAsFixed(2)} m',
        'VHSM Distance':         '${veryHighSpeedDistanceM.toStringAsFixed(2)} m',
        'Max Decel':             '${maxDecelerationMs2.toStringAsFixed(2)} m/s²',
        'Sprint Count':          '$sprintCount',
        'Sprint Distance':       '${sprintDistanceM.toStringAsFixed(2)} m',
        'Sprint Duration':       _hms(sprintDurationS),
        'Sprint Dist/min':       '${sprintDistPerMin.toStringAsFixed(2)} m/min',
        'Est. kJ Burned':        '${estimatedKjBurned.toStringAsFixed(1)} kJ',
        'Est. Calories':         '${estimatedCalories.toStringAsFixed(1)} kcal',
        'Metabolic Load':        '${metabolicLoadJPerKg.toStringAsFixed(1)} J/kg',
        'Peak 1-min WR':         '${peak1MinWorkrate.toStringAsFixed(1)} m/min',
        'Peak 3-min WR':         '${peak3MinWorkrate.toStringAsFixed(1)} m/min',
        'Peak 5-min WR':         '${peak5MinWorkrate.toStringAsFixed(1)} m/min',
        'HMLD':                  '${highMetabolicLoadDistM.toStringAsFixed(2)} m',
        'Intense Acc Count':     '$intenseAccCount',
        'Intense Acc/min':       '${intenseAccPerMin.toStringAsFixed(2)}',
        'Intense Dec Count':     '$intenseDecCount',
        'Intense Dec/min':       '${intenseDecPerMin.toStringAsFixed(2)}',
      };

  Map<String, String> get allStats => {...coreStats, ...extendedStats};

  static String _hms(double s) {
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s.round() % 60;
    return [h, m, sec].map((v) => v.toString().padLeft(2, '0')).join(':');
  }
}

// A single day's entry in the 7-day queue.
class DayEntry {
  final String   dateStr;    // yyyy-MM-dd
  final String   fileName;   // S3 basename used as cache key
  final String   sportName;
  final SessionStats stats;
  final List<GpsRow> rows;   // kept for chart rendering; stripped before disk persist if too large

  const DayEntry({
    required this.dateStr,
    required this.fileName,
    required this.sportName,
    required this.stats,
    required this.rows,
  });

  Map<String, dynamic> toJson() => {
        'dateStr':   dateStr,
        'fileName':  fileName,
        'sportName': sportName,
        'stats':     stats.toJson(),
        // Persist only 2000 rows maximum to keep SharedPreferences lean.
        // The full row set is only needed for the velocity chart on the detail page,
        // which reloads from S3 anyway when the user taps through.
        'rows': rows.take(2000).map((r) => {
          'seconds':      r.seconds,
          'velocity':     r.velocity,
          'acceleration': r.acceleration,
          'odometer':     r.odometer,
          if (r.latitude  != null) 'latitude':  r.latitude,
          if (r.longitude != null) 'longitude': r.longitude,
        }).toList(),
      };

  factory DayEntry.fromJson(Map<String, dynamic> j) => DayEntry(
        dateStr:   j['dateStr']   as String,
        fileName:  j['fileName']  as String,
        sportName: j['sportName'] as String? ?? '',
        stats:     SessionStats.fromJson(j['stats'] as Map<String, dynamic>),
        rows:      (j['rows'] as List? ?? [])
            .map((r) => GpsRow.fromMap(r as Map<String, dynamic>))
            .toList(),
      );
}

// ─── Threshold helpers ─────────────────────────────────────────────────────────

/// Loads zone thresholds saved by sport_settings_page from SharedPreferences.
/// Returns a Map with keys: 'vel', 'acc', 'dec' each being List<double> of 6
/// upper-bound values (i.e. each zone's "high" field), sorted ascending.
/// Falls back to the original hardcoded values if nothing has been saved.
Future<Map<String, List<double>>> _loadThresholds() async {
  final prefs = await SharedPreferences.getInstance();
  final sport = (prefs.getString('userSport') ?? '').toLowerCase();

  // Default hardcoded bands (same as the original constants, expressed as upper bounds in native units)
  // velocity: m/s upper bounds for zones 1-6
  final defaultVel = [2.0, 2.75, 3.75, 4.75, 6.0, double.infinity];
  // acceleration: m/s² upper bounds for zones 1-6
  final defaultAcc = [1.0, 2.0, 3.0, 4.0, 5.0, double.infinity];
  // deceleration: abs m/s² upper bounds for zones 1-6
  final defaultDec = [1.0, 2.0, 3.0, 4.0, 5.0, double.infinity];

  List<double> loadBands(String metric, List<double> defaults) {
    // sport_settings_page uses key pattern:
    //   threshold_{sport}_{metric}_{band}_{zoneIndex}
    // where band == metric (e.g. 'velocity', 'acceleration', 'deceleration')
    // and zoneIndex is 1-based.  We use the 'high' field as the upper bound.
    final highs = <double>[];
    for (int i = 1; i <= 6; i++) {
      final key = 'threshold_${sport}_${metric}_${metric}_$i';
      final raw = prefs.getString(key);
      if (raw == null) return defaults;
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        final h = double.tryParse(m['high']?.toString() ?? '');
        if (h == null) return defaults;
        highs.add(h);
      } catch (_) {
        return defaults;
      }
    }
    if (highs.length != 6) return defaults;
    // Ensure ascending order; replace last with infinity so the final zone is open-ended
    highs.sort();
    highs[5] = double.infinity;
    return highs;
  }

  return {
    'vel': loadBands('velocity',     defaultVel),
    'acc': loadBands('acceleration', defaultAcc),
    'dec': loadBands('deceleration', defaultDec),
  };
}

// ─── Stat computation (runs in a background isolate) ──────────────────────────

// Entry-point for Isolate.run — receives raw rows + thresholds, returns SessionStats JSON map.
// Thresholds are passed as a plain Map so they can cross isolate boundaries.
Map<String, dynamic> _computeStats(
    (List<Map<String, dynamic>>, Map<String, List<double>>) args) {
  final rawRows   = args.$1;
  final thresholds = args.$2;

  // Unpack threshold upper-bound lists
  final velBands = thresholds['vel']!; // 6 upper bounds in m/s (zone 1..6)
  final accBands = thresholds['acc']!; // 6 upper bounds in m/s²
  final decBands = thresholds['dec']!; // 6 upper bounds in abs m/s²

  // Local band classifiers that use the dynamic thresholds (1-indexed, clamped to 1-6)
  int velBand(double vMs) {
    for (int z = 0; z < 6; z++) {
      if (vMs < velBands[z]) return z + 1;
    }
    return 6;
  }

  int accBandFn(double absAcc) {
    for (int z = 0; z < 6; z++) {
      if (absAcc <= accBands[z]) return z + 1;
    }
    return 6;
  }

  int decBandFn(double absAcc) {
    for (int z = 0; z < 6; z++) {
      if (absAcc <= decBands[z]) return z + 1;
    }
    return 6;
  }

  // Sprint threshold = upper bound of zone 3 (velBands[2]) — zones 4+ count as sprints.
  // Intense acc/dec threshold = upper bound of zone 3 (accBands[2] / decBands[2]).
  // These are encoded implicitly in the `velBand` / `accBandFn` / `decBandFn` classifiers above.

  if (rawRows.isEmpty) return SessionStats(
    totalDistanceKm: 0, totalDurationS: 0, topSpeedKmh: 0,
    maxAcceleration: 0, activeDurationS: 0, topSpeedMs: 0,
    highSpeedDistanceM: 0, veryHighSpeedDistanceM: 0,
    maxDecelerationMs2: 0, sprintCount: 0, sprintDistanceM: 0,
    sprintDurationS: 0, sprintDistPerMin: 0,
    vBand1Dist: 0, vBand2Dist: 0, vBand3Dist: 0, vBand4Dist: 0, vBand5Dist: 0,
    vBand1Dur: 0, vBand2Dur: 0, vBand3Dur: 0, vBand4Dur: 0, vBand5Dur: 0,
    accBandCount: [0,0,0,0,0], accBandDurS: [0,0,0,0,0], accBandDistM: [0,0,0,0,0],
    decBandCount: [0,0,0,0,0], decBandDurS: [0,0,0,0,0], decBandDistM: [0,0,0,0,0],
    intenseAccCount: 0, intenseAccPerMin: 0,
    intenseDecCount: 0, intenseDecPerMin: 0,
    estimatedKjBurned: 0, estimatedCalories: 0, metabolicLoadJPerKg: 0,
    peak1MinWorkrate: 0, peak3MinWorkrate: 0, peak5MinWorkrate: 0,
    highMetabolicLoadDistM: 0,
  ).toJson();

  // Parse rows once
  final rows = rawRows.map(GpsRow.fromMap).toList()
    ..sort((a, b) => a.seconds.compareTo(b.seconds));

  final n = rows.length;
  final totalDurationS = rows.last.seconds - rows.first.seconds;
  final durationMin    = totalDurationS / 60.0;

  // ── Total distance ──────────────────────────────────────────────────────────
  double totalDistanceM = 0;
  final firstOdo = rows.first.odometer;
  final lastOdo  = rows.last.odometer;
  if (lastOdo > firstOdo) {
    totalDistanceM = lastOdo - firstOdo;
  } else {
    for (int i = 1; i < n; i++) {
      final dt = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
      final vAvg = ((rows[i].velocity + rows[i-1].velocity) / 2.0) / 3.6;
      totalDistanceM += vAvg * dt;
    }
  }

  // ── Top speed ───────────────────────────────────────────────────────────────
  final topSpeedKmh = rows.map((r) => r.velocity).reduce(max);
  final topSpeedMs  = topSpeedKmh / 3.6;

  // ── Max acceleration / deceleration ─────────────────────────────────────────
  double maxAcc = 0, minAcc = 0;
  for (final r in rows) {
    if (r.acceleration > maxAcc) maxAcc = r.acceleration;
    if (r.acceleration < minAcc) minAcc = r.acceleration;
  }

  // ── Active duration (velocity > 1 m/s ≈ 3.6 km/h) ──────────────────────────
  double activeDurS = 0;
  for (int i = 1; i < n; i++) {
    final dt = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
    final vMs = rows[i].velocity / 3.6;
    if (vMs > 1.0) activeDurS += dt;
  }

  // ── Velocity bands (m/s thresholds matching Python) ─────────────────────────
  // Band 1: < 2 m/s (walk)
  // Band 2: 2–2.75 (jog)
  // Band 3: 2.75–3.75 (run)
  // Band 4: 3.75–4.75 (high run)
  // Band 5: >= 4.75 (sprint)
  final vBandDist = [0.0, 0.0, 0.0, 0.0, 0.0];
  final vBandDur  = [0.0, 0.0, 0.0, 0.0, 0.0];

  for (int i = 1; i < n; i++) {
    final dt     = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
    final vMs    = rows[i].velocity / 3.6;
    final odoA   = rows[i-1].odometer;
    final odoB   = rows[i].odometer;
    final dDelta = (odoB > odoA) ? (odoB - odoA) : ((vMs * dt));

    final band = velBand(vMs) - 1; // 0-indexed
    vBandDist[band] += dDelta;
    vBandDur[band]  += dt;
  }

  // ── Sprint stats ─────────────────────────────────────────────────────────────
  final sprintDistM   = vBandDist[3] + vBandDist[4];
  final sprintDurS    = vBandDur[3]  + vBandDur[4];
  final sprintDistPM  = durationMin > 0 ? sprintDistM / durationMin : 0.0;

  // Count sprint efforts (contiguous zones 4-6 separated by a gap)
  int sprintCount = 0;
  bool inSprint   = false;
  for (final r in rows) {
    final band = velBand(r.velocity / 3.6);
    if (band >= 4) {
      if (!inSprint) { sprintCount++; inSprint = true; }
    } else {
      inSprint = false;
    }
  }

  // ── HSM / VHSM distance ──────────────────────────────────────────────────────
  double hsmDist = 0, vhsmDist = 0;
  for (int i = 1; i < n; i++) {
    final dt   = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
    final vMs  = rows[i].velocity / 3.6;
    final odoA = rows[i-1].odometer;
    final odoB = rows[i].odometer;
    final dm   = (odoB > odoA) ? (odoB - odoA) : (vMs * dt);
    if (vMs > 5.3)  hsmDist  += dm;
    if (vMs > 7.0)  vhsmDist += dm;
  }

  // ── Acceleration bands ────────────────────────────────────────────────────────
  // Bands: |a| ≤1, (1,2], (2,3], (3,4], >4 m/s²
  final accBandCount  = [0, 0, 0, 0, 0];
  final accBandDurS   = [0.0, 0.0, 0.0, 0.0, 0.0];
  final accBandDistM  = [0.0, 0.0, 0.0, 0.0, 0.0];
  final decBandCount  = [0, 0, 0, 0, 0];
  final decBandDurS   = [0.0, 0.0, 0.0, 0.0, 0.0];
  final decBandDistM  = [0.0, 0.0, 0.0, 0.0, 0.0];

  // Group consecutive acc/dec efforts using the dynamic band classifiers
  _groupEfforts(rows, isAcc: true,  bandCount: accBandCount, bandDur: accBandDurS, bandDist: accBandDistM, bandClassifier: accBandFn);
  _groupEfforts(rows, isAcc: false, bandCount: decBandCount, bandDur: decBandDurS, bandDist: decBandDistM, bandClassifier: decBandFn);

  // "Intense" = zones 4+ (upper bound of zone 3 is the threshold)
  final intenseAccCount  = accBandCount.sublist(3).fold(0, (a, b) => a + b);
  final intenseAccPerMin = durationMin > 0 ? intenseAccCount / durationMin : 0.0;
  final intenseDecCount  = decBandCount.sublist(3).fold(0, (a, b) => a + b);
  final intenseDecPerMin = durationMin > 0 ? intenseDecCount / durationMin : 0.0;

  // ── Metabolic estimate (simplified Minetti, no Butterworth) ──────────────────
  // Uses raw velocity — close enough for mobile display.
  // Full Butterworth smoothing stays server-side.
  double kjBurned = 0.0;
  double metabolicLoad = 0.0; // J/kg
  const double massKg       = 80.0;
  const double kWalkCost    = 0.0025; // kJ/kg/m
  const double K            = 1.29;
  const double g            = 9.81;
  const double vLo          = 1.8;   // m/s walk/run transition lower
  const double vHi          = 2.2;
  const double kDec         = 0.5;
  const double eps          = 0.05;
  const double esLo         = -0.45;
  const double esHi         =  0.45;

  for (int i = 1; i < n; i++) {
    final dtSec = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
    final vMs   = rows[i].velocity / 3.6;
    if (vMs <= 0) continue;

    double ppkg; // kW/kg
    if (vMs <= vLo) {
      ppkg = kWalkCost * vMs * K;
    } else {
      final es     = (rows[i].acceleration / g).clamp(esLo, esHi);
      final em     = sqrt(1 + es * es);
      final ec     = _minettiPolynomial(es);
      final ec0    = _minettiPolynomial(0);
      final delta  = (ec - ec0) / 1000.0 * em * K;
      final deltaP = delta > 0 ? delta : 0;
      final deltaN = delta < 0 ? delta * kDec : 0;
      final ecEff  = (ec0 / 1000.0 * K * (1 - eps))
          .clamp(0, double.infinity)
          + deltaP + deltaN;
      ppkg         = max(ecEff * vMs, 0);
    }

    if (vMs > vLo && vMs < vHi) {
      final wRun = ((vMs - vLo) / (vHi - vLo)).clamp(0.0, 1.0);
      final walkPpkg = kWalkCost * vMs * K;
      ppkg = (1 - wRun) * walkPpkg + wRun * ppkg;
    }

    final dKj = massKg * dtSec * ppkg;
    kjBurned      += dKj;
    metabolicLoad += ppkg * dtSec * 1000.0; // J/kg
  }
  final calBurned = kjBurned / 4.18;

  // ── HMLD proxy: dist where ppkg > threshold OR |acc| ≥ 2 m/s² ───────────────
  double hmldM = 0.0;
  const double ppkgThreshold = 0.0255; // kW/kg (matches Python)
  for (int i = 1; i < n; i++) {
    final dtSec = (rows[i].seconds - rows[i-1].seconds).abs().clamp(0.001, 1.0);
    final vMs   = rows[i].velocity / 3.6;
    final odoA  = rows[i-1].odometer;
    final odoB  = rows[i].odometer;
    final dm    = (odoB > odoA) ? (odoB - odoA) : (vMs * dtSec);

    double ppkg = 0;
    if (vMs > 0) {
      if (vMs <= vLo) {
        ppkg = kWalkCost * vMs * K;
      } else {
        final es    = (rows[i].acceleration / g).clamp(esLo, esHi);
        final em    = sqrt(1 + es * es);
        final ec    = _minettiPolynomial(es);
        final ec0   = _minettiPolynomial(0);
        final delta = (ec - ec0) / 1000.0 * em * K;
        final ecEff = max((ec0 / 1000.0 * K * (1 - eps)) + (delta > 0 ? delta : delta * kDec), 0.0);
        ppkg        = max(ecEff * vMs, 0.0);
      }
    }

    if (ppkg > ppkgThreshold || rows[i].acceleration.abs() >= 2.0) {
      hmldM += dm;
    }
  }

  // ── Peak work-rates (m/min over best window) ──────────────────────────────────
  final peak1 = _peakWorkrate(rows, 1);
  final peak3 = _peakWorkrate(rows, 3);
  final peak5 = _peakWorkrate(rows, 5);

  return SessionStats(
    totalDistanceKm:        totalDistanceM / 1000.0,
    totalDurationS:         totalDurationS,
    topSpeedKmh:            topSpeedKmh,
    maxAcceleration:        maxAcc,
    activeDurationS:        activeDurS,
    topSpeedMs:             topSpeedMs,
    highSpeedDistanceM:     hsmDist,
    veryHighSpeedDistanceM: vhsmDist,
    maxDecelerationMs2:     minAcc.abs(),
    sprintCount:            sprintCount,
    sprintDistanceM:        sprintDistM,
    sprintDurationS:        sprintDurS,
    sprintDistPerMin:       sprintDistPM,
    vBand1Dist: vBandDist[0], vBand2Dist: vBandDist[1],
    vBand3Dist: vBandDist[2], vBand4Dist: vBandDist[3], vBand5Dist: vBandDist[4],
    vBand1Dur:  vBandDur[0],  vBand2Dur:  vBandDur[1],
    vBand3Dur:  vBandDur[2],  vBand4Dur:  vBandDur[3],  vBand5Dur:  vBandDur[4],
    accBandCount: accBandCount, accBandDurS: accBandDurS, accBandDistM: accBandDistM,
    decBandCount: decBandCount, decBandDurS: decBandDurS, decBandDistM: decBandDistM,
    intenseAccCount: intenseAccCount, intenseAccPerMin: intenseAccPerMin,
    intenseDecCount: intenseDecCount, intenseDecPerMin: intenseDecPerMin,
    estimatedKjBurned:      kjBurned,
    estimatedCalories:      calBurned,
    metabolicLoadJPerKg:    metabolicLoad,
    peak1MinWorkrate:       peak1,
    peak3MinWorkrate:       peak3,
    peak5MinWorkrate:       peak5,
    highMetabolicLoadDistM: hmldM,
  ).toJson();
}

// ── Pure helpers used inside the isolate ──────────────────────────────────────

double _minettiPolynomial(double es) =>
    155.4 * pow(es, 5) - 30.4 * pow(es, 4) - 43.3 * pow(es, 3) +
    46.3 * pow(es, 2) + 19.5 * es + 3.6;

void _groupEfforts(
  List<GpsRow> rows, {
  required bool isAcc,
  required List<int>    bandCount,
  required List<double> bandDur,
  required List<double> bandDist,
  required int Function(double) bandClassifier,
}) {
  // An "effort" is a run of consecutive rows where acc satisfies the sign condition.
  // At the end of each effort, classify by peak |acceleration| using the supplied classifier.
  double effortMaxAbs = 0;
  double effortDur    = 0;
  double effortDist   = 0;
  bool   inEffort     = false;

  void commitEffort() {
    if (!inEffort) return;
    final band = bandClassifier(effortMaxAbs) - 1; // 0-indexed, clamped inside classifier
    final idx  = band.clamp(0, bandCount.length - 1);
    bandCount[idx]++;
    bandDur[idx]   += effortDur;
    bandDist[idx]  += effortDist;
    effortMaxAbs = 0; effortDur = 0; effortDist = 0; inEffort = false;
  }

  for (int i = 0; i < rows.length - 1; i++) {
    final a    = rows[i].acceleration;
    final dt   = (rows[i+1].seconds - rows[i].seconds).abs().clamp(0.001, 1.0);
    final vMs  = rows[i].velocity / 3.6;
    final odoA = rows[i].odometer;
    final odoB = rows[i+1].odometer;
    final dm   = (odoB > odoA) ? (odoB - odoA) : (vMs * dt);
    final cond = isAcc ? (a >= 0) : (a <= 0);

    if (cond) {
      inEffort = true;
      if (a.abs() > effortMaxAbs) effortMaxAbs = a.abs();
      effortDur  += dt;
      effortDist += dm;
    } else {
      commitEffort();
    }
  }
  commitEffort();
}

double _peakWorkrate(List<GpsRow> rows, int windowMinutes) {
  // Sliding forward window — O(n) with two-pointer approach.
  final windowS = windowMinutes * 60.0;
  double best   = 0;
  int    j      = 0;
  double windowDist = 0;

  for (int i = 0; i < rows.length; i++) {
    // Advance j until window is full
    while (j < rows.length - 1 &&
        rows[j].seconds - rows[i].seconds < windowS) {
      j++;
      final odoA = rows[j-1].odometer;
      final odoB = rows[j].odometer;
      final dt   = (rows[j].seconds - rows[j-1].seconds).abs().clamp(0.001, 1.0);
      final vMs  = rows[j-1].velocity / 3.6;
      windowDist += (odoB > odoA) ? (odoB - odoA) : (vMs * dt);
    }
    final elapsed = rows[j].seconds - rows[i].seconds;
    if (elapsed >= windowS * 0.9) {
      // Normalise to m/min
      final wr = windowDist / (elapsed / 60.0);
      if (wr > best) best = wr;
    }
    // Remove row[i] from window
    if (i < rows.length - 1) {
      final odoA = rows[i].odometer;
      final odoB = rows[i+1].odometer;
      final dt   = (rows[i+1].seconds - rows[i].seconds).abs().clamp(0.001, 1.0);
      final vMs  = rows[i].velocity / 3.6;
      windowDist -= (odoB > odoA) ? (odoB - odoA) : (vMs * dt);
      if (windowDist < 0) windowDist = 0;
    }
  }
  return best;
}

// ─── CSV parser ────────────────────────────────────────────────────────────────

List<Map<String, dynamic>> _parseCsv(String raw) {
  final lines = raw.split('\n');
  if (lines.length < 2) return [];

  // Find the header line — it's the first line that contains 'seconds'
  int headerIdx = 0;
  for (int i = 0; i < lines.length && i < 10; i++) {
    if (lines[i].toLowerCase().contains('seconds')) {
      headerIdx = i;
      break;
    }
  }

  final headers = lines[headerIdx]
      .split(',')
      .map((h) => h.trim().toLowerCase())
      .toList();

  final results = <Map<String, dynamic>>[];
  for (int i = headerIdx + 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final parts = line.split(',');
    if (parts.length < headers.length) continue;
    final row = <String, dynamic>{};
    for (int k = 0; k < headers.length; k++) {
      row[headers[k]] = parts[k].trim();
    }
    results.add(row);
  }
  return results;
}

// ─── Service ───────────────────────────────────────────────────────────────────

class InsightsSessionService extends ChangeNotifier {
  InsightsSessionService._();
  static final InsightsSessionService instance = InsightsSessionService._();

  // SharedPreferences keys
  static const String _queueKey         = 'insights_7day_queue_v2';
  static const String _calDateDatesKey   = 'insights_cal_marked_dates_v2';

  // ── In-memory state ───────────────────────────────────────────────────────────
  // 7-day queue: up to 7 DayEntry objects ordered by date desc (newest first).
  final List<DayEntry> _queue = [];
  List<DayEntry> get queue => List.unmodifiable(_queue);

  // Dates that have at least one S3 file (for calendar dot markers).
  Set<DateTime> _markedDates = {};
  Set<DateTime> get markedDates => Set.unmodifiable(_markedDates);

  // Calendar date entries (all files for a picked date).
  List<DayEntry>? _calendarEntries;
  List<DayEntry>? get calendarEntries => _calendarEntries;

  bool _loadingQueue    = false;
  bool _loadingCalendar = false;
  bool get isLoadingQueue    => _loadingQueue;
  bool get isLoadingCalendar => _loadingCalendar;

  String? _error;
  String? get error => _error;

  bool _initialized = false;

  // ─────────────────────────────────────────────────────────────────────────────
  // Public API
  // ─────────────────────────────────────────────────────────────────────────────

  /// Call once from main() — loads the persisted queue from SharedPreferences.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    await _loadQueueFromPrefs();
    await _loadMarkedDatesFromPrefs();
  }

  /// Refresh the 7-day queue for a given user.
  /// For athlete: fetches JSON trim → falls back to CSV raw_gps.
  /// For team/coach: uses [athleteId] directly (no sport filtering).
  Future<void> refreshQueue({
    required String  userId,
    required String  userType,
    String?          athleteId,  // for coach/team
    String?          userSport,  // from prefs 'userSport' for athlete
  }) async {
    final targetId = (userType == 'athlete') ? userId : (athleteId ?? userId);

    _loadingQueue = true;
    _error        = null;
    notifyListeners();

    try {
      // ── 1. List all available files ─────────────────────────────────────────
      final allFiles = await _listS3Files(targetId);

      // ── 2. Find the latest file per date within the last 7 days ─────────────
      final today    = DateTime.now();
      final cutoff   = DateTime(today.year, today.month, today.day)
          .subtract(const Duration(days: 6)); // inclusive 7-day window

      // Map date → latest S3 path (JSON preferred, CSV fallback)
      final Map<String, _S3File> latestPerDate = {};

      for (final f in allFiles) {
        final d = DateTime.tryParse(f.dateStr);
        if (d == null) continue;
        final normalized = DateTime(d.year, d.month, d.day);
        if (normalized.isBefore(cutoff)) continue;

        // For athlete: filter by sport name in file
        if (userType == 'athlete' && userSport != null && userSport.isNotEmpty) {
          if (!f.path.toLowerCase().contains(userSport.toLowerCase())) continue;
        }

        final existing = latestPerDate[f.dateStr];
        if (existing == null) {
          latestPerDate[f.dateStr] = f;
        } else {
          // Prefer JSON over CSV; then prefer newer timestamp
          final preferJson = f.isJson && !existing.isJson;
          final sameType   = f.isJson == existing.isJson;
          if (preferJson || (sameType && f.timestamp > existing.timestamp)) {
            latestPerDate[f.dateStr] = f;
          }
        }
      }

      // ── 3. Evict queue entries that are now outside the window ───────────────
      _queue.removeWhere((e) {
        final d = DateTime.tryParse(e.dateStr);
        if (d == null) return true;
        return d.isBefore(cutoff);
      });

      // ── 4. Determine which dates are already cached ──────────────────────────
      final cachedFileNames = _queue.map((e) => e.fileName).toSet();

      // ── 5. Download and process only missing dates in parallel ───────────────
      final missingFiles = latestPerDate.values
          .where((f) => !cachedFileNames.contains(f.name))
          .toList();

      if (missingFiles.isNotEmpty) {
        final newEntries = await Future.wait(
          missingFiles.map((f) => _downloadAndProcess(f, targetId, userSport ?? '')),
        );
        for (final entry in newEntries) {
          if (entry != null) {
            // Replace if already exists (same date, different file)
            _queue.removeWhere((e) => e.dateStr == entry.dateStr);
            _queue.add(entry);
          }
        }
      }

      // ── 6. Sort descending by date ───────────────────────────────────────────
      _queue.sort((a, b) => b.dateStr.compareTo(a.dateStr));

      // ── 7. Keep at most 7 entries ────────────────────────────────────────────
      if (_queue.length > 7) _queue.removeRange(7, _queue.length);

      await _persistQueue();

    } catch (e, st) {
      debugPrint('[InsightsService] refreshQueue error: $e\n$st');
      _error = e.toString();
    } finally {
      _loadingQueue = false;
      notifyListeners();
    }
  }

  /// Scan S3 to discover which dates have files → updates [markedDates].
  Future<void> scanMarkedDates({
    required String userId,
    required String userType,
    String?         athleteId,
    String?         userSport,
  }) async {
    final targetId = (userType == 'athlete') ? userId : (athleteId ?? userId);
    try {
      final files = await _listS3Files(targetId);
      final Set<DateTime> found = {};
      for (final f in files) {
        if (userType == 'athlete' && userSport != null && userSport.isNotEmpty) {
          if (!f.path.toLowerCase().contains(userSport.toLowerCase())) continue;
        }
        final d = DateTime.tryParse(f.dateStr);
        if (d == null) continue;
        found.add(DateTime(d.year, d.month, d.day));
      }
      _markedDates = found;
      await _persistMarkedDates();
      notifyListeners();
    } catch (e) {
      debugPrint('[InsightsService] scanMarkedDates error: $e');
    }
  }

  /// Load all files for a calendar-picked date.
  Future<void> loadCalendarDate({
    required DateTime date,
    required String   userId,
    required String   userType,
    String?           athleteId,
    String?           userSport,
  }) async {
    final targetId  = (userType == 'athlete') ? userId : (athleteId ?? userId);
    final dateStr   = '${date.year}-${date.month.toString().padLeft(2,'0')}-${date.day.toString().padLeft(2,'0')}';

    _loadingCalendar = true;
    _calendarEntries = null;
    notifyListeners();

    try {
      final allFiles = await _listS3Files(targetId);
      final dayFiles = allFiles.where((f) {
        if (f.dateStr != dateStr) return false;
        if (userType == 'athlete' && userSport != null && userSport.isNotEmpty) {
          return f.path.toLowerCase().contains(userSport.toLowerCase());
        }
        return true;
      }).toList();

      // For calendar view, load ALL files for that date in parallel
      final entries = await Future.wait(
        dayFiles.map((f) => _downloadAndProcess(f, targetId, userSport ?? '')),
      );
      _calendarEntries = entries.whereType<DayEntry>().toList();
    } catch (e, st) {
      debugPrint('[InsightsService] loadCalendarDate error: $e\n$st');
      _error = e.toString();
      _calendarEntries = [];
    } finally {
      _loadingCalendar = false;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Private helpers
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<_S3File>> _listS3Files(String userId) async {
    final trimResult = await Amplify.Storage.list(
      path: StoragePath.fromString('public/$userId/trim_export'),
    ).result;
    final rawResult  = await Amplify.Storage.list(
      path: StoragePath.fromString('public/$userId/raw_gps'),
    ).result;

    // JSON trim files: {sportName}_{date}_session_{timestamp}.json
    final jsonRe = RegExp(r'^(.+)_(\d{4}-\d{2}-\d{2})_session_(\d+)\.json$', caseSensitive: false);
    // CSV raw files:  {sportName}_{date}_{timestamp}.csv
    final csvRe  = RegExp(r'^(.+)_(\d{4}-\d{2}-\d{2})_(\d+)\.csv$',         caseSensitive: false);

    final files = <_S3File>[];

    for (final item in trimResult.items) {
      final name  = item.path.split('/').last;
      final match = jsonRe.firstMatch(name);
      if (match == null) continue;
      files.add(_S3File(
        path:      item.path,
        name:      name,
        sportName: match.group(1)!,
        dateStr:   match.group(2)!,
        timestamp: int.tryParse(match.group(3)!) ?? 0,
        isJson:    true,
      ));
    }

    for (final item in rawResult.items) {
      final name  = item.path.split('/').last;
      final match = csvRe.firstMatch(name);
      if (match == null) continue;
      files.add(_S3File(
        path:      item.path,
        name:      name,
        sportName: match.group(1)!,
        dateStr:   match.group(2)!,
        timestamp: int.tryParse(match.group(3)!) ?? 0,
        isJson:    false,
      ));
    }

    return files;
  }

  Future<DayEntry?> _downloadAndProcess(_S3File f, String userId, String sportName) async {
    try {
      final dl = await Amplify.Storage.downloadData(
        path: StoragePath.fromString(f.path),
      ).result;
      final content = String.fromCharCodes(dl.bytes);

      List<Map<String, dynamic>> rawRows;

      if (f.isJson) {
        rawRows = _rowsFromJsonSession(content);
      } else {
        rawRows = _parseCsv(content);
      }

      if (rawRows.isEmpty) return null;

      // Load thresholds from SharedPreferences (main isolate) before spawning
      final thresholds = await _loadThresholds();

      // Run heavy computation in a background isolate so UI stays responsive
      final statsJson = await Isolate.run(() => _computeStats((rawRows, thresholds)));
      final stats     = SessionStats.fromJson(statsJson);
      final rows      = rawRows.map(GpsRow.fromMap).toList()
        ..sort((a, b) => a.seconds.compareTo(b.seconds));

      return DayEntry(
        dateStr:   f.dateStr,
        fileName:  f.name,
        sportName: f.sportName.isNotEmpty ? f.sportName : sportName,
        stats:     stats,
        rows:      rows,
      );
    } catch (e, st) {
      debugPrint('[InsightsService] _downloadAndProcess ${f.name}: $e\n$st');
      return null;
    }
  }

  // Extract rows from a trim export JSON (periods → athletes → data)
  List<Map<String, dynamic>> _rowsFromJsonSession(String content) {
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {
      return [];
    }

    // If it already has 'tracks' (converted format), flatten data arrays
    if (json.containsKey('tracks')) {
      final rows = <Map<String, dynamic>>[];
      for (final track in (json['tracks'] as List? ?? [])) {
        if (track is Map<String, dynamic> && track['data'] is List) {
          rows.addAll(List<Map<String, dynamic>>.from(track['data']));
        }
      }
      return rows;
    }

    // Standard periods format
    final rows = <Map<String, dynamic>>[];
    for (final period in (json['periods'] as List? ?? [])) {
      if (period is! Map<String, dynamic>) continue;
      final athletes = period['athletes'] as Map<String, dynamic>? ?? {};
      for (final ath in athletes.values) {
        if (ath is! Map<String, dynamic>) continue;
        if (ath['data'] is List) {
          rows.addAll(List<Map<String, dynamic>>.from(ath['data']));
        }
      }
    }
    return rows;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // SharedPreferences persistence
  // ─────────────────────────────────────────────────────────────────────────────

  Future<void> _loadQueueFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return;
      final list  = jsonDecode(raw) as List<dynamic>;
      _queue
        ..clear()
        ..addAll(list.map((e) => DayEntry.fromJson(e as Map<String, dynamic>)));
    } catch (e) {
      debugPrint('[InsightsService] _loadQueueFromPrefs: $e');
    }
  }

  Future<void> _persistQueue() async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_queue.map((e) => e.toJson()).toList());
      await prefs.setString(_queueKey, encoded);
    } catch (e) {
      debugPrint('[InsightsService] _persistQueue: $e');
    }
  }

  Future<void> _loadMarkedDatesFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getStringList(_calDateDatesKey) ?? [];
      _markedDates = raw
          .map(DateTime.tryParse)
          .whereType<DateTime>()
          .toSet();
    } catch (e) {
      debugPrint('[InsightsService] _loadMarkedDatesFromPrefs: $e');
    }
  }

  Future<void> _persistMarkedDates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _calDateDatesKey,
        _markedDates.map((d) => d.toIso8601String()).toList(),
      );
    } catch (e) {
      debugPrint('[InsightsService] _persistMarkedDates: $e');
    }
  }

  // Clear everything (for logout / account switch)
  Future<void> clear() async {
    _queue.clear();
    _markedDates.clear();
    _calendarEntries = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_queueKey);
    await prefs.remove(_calDateDatesKey);
    notifyListeners();
  }
}

// ─── Internal helper model ─────────────────────────────────────────────────────

class _S3File {
  final String path;
  final String name;
  final String sportName;
  final String dateStr;
  final int    timestamp;
  final bool   isJson;

  const _S3File({
    required this.path,
    required this.name,
    required this.sportName,
    required this.dateStr,
    required this.timestamp,
    required this.isJson,
  });
}