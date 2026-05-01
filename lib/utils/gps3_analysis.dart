// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// GPS 3.0 Analysis Engine
// ========================
// Implements the key algorithms from:
// Buchheit et al. (2026) "GPS 3.0: from distance into zones toward better
// proxies of internal neuromuscular load in elite football" SPSR #280.
//
// Algorithms implemented:
// 1. Complete Acceleration Vector (tangential + centripetal)
// 2. Mechanical Work (MW) & Mechanical Power (MP) - W·kg⁻¹
// 3. MW decomposition: MWthigh (acc/dec/CoD) vs MWstride (high-speed stride)
// 4. Movement Signature classification (linear vs curvilinear manoeuvres)
// 5. Most Intense Periods (MIPs) via rolling windows (30s, 1, 3, 5 min)
// 6. Intensity Exposure Time (IET) at multiple thresholds
// 7. Estimated Maximal MP1min (Bundle–Weyand model, Equation 2)
// 8. Traditional GPS 2.0 metrics for comparison

import 'dart:math';

// ─────────────────────────────────────────────────────────────────────
//  CONSTANTS
// ─────────────────────────────────────────────────────────────────────
class Gps3Constants {
  static const double earthRadius = 6371000; // metres
  static const double costOfTransport = 4.18; // J·kg⁻¹·m⁻¹ (level running)
  static const double grossEfficiency = 0.25; // ~25%
  static const double gravity = 9.81; // m·s⁻²
  static const double bundleK = 0.013; // s⁻¹ (Bundle & Weyand 2003 time constant)
  static const double asrFraction60s = 0.695; // fraction of ASR sustainable over 60s

  // Default player profile
  static const double defaultBodyMassKg = 75.0;
  static const double defaultMasKmh = 16.0; // Maximal Aerobic Speed
  static const double defaultMssKmh = 33.0; // Maximal Sprinting Speed

  // Speed-zone thresholds (km/h) — GPS 2.0 absolute defaults
  static const Map<String, List<double>> speedZonesAbs = {
    "Walking": [0, 7],
    "Jogging": [7, 14.4],
    "Running": [14.4, 19.8],
    "HSR": [19.8, 25.2],
    "Sprinting": [25.2, 100],
  };

  // Acceleration thresholds (m·s⁻²)
  static const double accThreshold = 2.0; // ≥ +2 m·s⁻²
  static const double decThreshold = -2.0; // ≤ -2 m·s⁻²

  // MWthigh vs MWstride speed cutoff (m/s)
  static const double strideSpeedCutoffMs = 4.0; // ~14.4 km/h

  // Minimum speed for bearing calculation (m/s)
  static const double minSpeedForBearing = 1.5;

  // Maximum centripetal acceleration (m/s²)
  static const double maxCentripetal = 10.0;

  // Sample rate (Hz)
  static const int sampleRateHz = 10;
}

// ─────────────────────────────────────────────────────────────────────
//  DATA MODELS
// ─────────────────────────────────────────────────────────────────────

/// Raw GPS sample data
class GpsSample {
  final double seconds;
  final double velocity; // km/h
  final double acceleration;
  final double odometer;
  final double latitude;
  final double longitude;
  final double heartRate;
  final double playerLoad;

  // Computed fields
  double dt = 0;
  double speedMs = 0;
  double speedKmh = 0;
  double accT = 0; // Tangential acceleration
  double accC = 0; // Centripetal acceleration
  double accV = 0; // Resultant acceleration
  double bearingRad = 0;
  double angularVelocity = 0;
  double mpWkg = 0; // Mechanical power per kg
  double mpTotalW = 0; // Total mechanical power
  double mwIncrementalJ = 0; // Incremental mechanical work
  double mwCumulativeKj = 0; // Cumulative mechanical work
  double mwStrideJ = 0;
  double mwThighJ = 0;
  double mwStrideCumulativeKj = 0;
  double mwThighCumulativeKj = 0;
  String actionType = "";
  String manoeuvre = "";

  GpsSample({
    required this.seconds,
    required this.velocity,
    this.acceleration = 0,
    this.odometer = 0,
    required this.latitude,
    required this.longitude,
    this.heartRate = 0,
    this.playerLoad = 0,
  }) {
    speedMs = velocity / 3.6;
    speedKmh = velocity;
  }

  factory GpsSample.fromMap(Map<String, dynamic> row) {
    return GpsSample(
      seconds: _parseDouble(row['Seconds']),
      velocity: _parseDouble(row['Velocity']),
      acceleration: _parseDouble(row['Acceleration']),
      odometer: _parseDouble(row['Odometer']),
      latitude: _parseDouble(row['Latitude']),
      longitude: _parseDouble(row['Longitude']),
      heartRate: _parseDouble(row['Heart Rate']),
      playerLoad: _parseDouble(row['Player Load']),
    );
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}

// ─────────────────────────────────────────────────────────────────────
//  RESULT MODELS FOR EACH DASHBOARD SECTION
// ─────────────────────────────────────────────────────────────────────

/// Session Summary data for Overview tab stat cards
class SessionSummaryData {
  final double totalDistanceM;
  final double durationMin;
  final double topSpeedKmh;
  final double hsrDistanceM;
  final double sprintDistanceM;
  final double totalMwKj;
  final double peakMpWkg;
  final double avgMpWkg;
  final double mPerMin;
  final int accCount;
  final int decCount;

  SessionSummaryData({
    required this.totalDistanceM,
    required this.durationMin,
    required this.topSpeedKmh,
    required this.hsrDistanceM,
    required this.sprintDistanceM,
    required this.totalMwKj,
    required this.peakMpWkg,
    required this.avgMpWkg,
    required this.mPerMin,
    required this.accCount,
    required this.decCount,
  });

  Map<String, dynamic> toJson() => {
    'total_distance_m': totalDistanceM,
    'duration_min': durationMin,
    'top_speed_kmh': topSpeedKmh,
    'hsr_distance_m': hsrDistanceM,
    'sprint_distance_m': sprintDistanceM,
    'total_mw_kj': totalMwKj,
    'peak_mp_wkg': peakMpWkg,
    'avg_mp_wkg': avgMpWkg,
    'm_per_min': mPerMin,
    'acc_count': accCount,
    'dec_count': decCount,
  };
}

/// GPS 2.0 vs 3.0 comparison data for doughnut chart
class Gps2vs3ComparisonData {
  // GPS 2.0 metrics
  final double gps2TotalDistanceM;
  final double gps2HsrDistanceM;
  final double gps2SprintDistanceM;
  final int gps2AccCount;
  final int gps2DecCount;

  // GPS 3.0 metrics
  final double gps3TotalMwKj;
  final double gps3MwThighKj;
  final double gps3MwStrideKj;
  final double gps3LinearMwKj;
  final double gps3NonlinearMwKj;
  final double pctMwMissedByGps2;

  Gps2vs3ComparisonData({
    required this.gps2TotalDistanceM,
    required this.gps2HsrDistanceM,
    required this.gps2SprintDistanceM,
    required this.gps2AccCount,
    required this.gps2DecCount,
    required this.gps3TotalMwKj,
    required this.gps3MwThighKj,
    required this.gps3MwStrideKj,
    required this.gps3LinearMwKj,
    required this.gps3NonlinearMwKj,
    required this.pctMwMissedByGps2,
  });

  Map<String, dynamic> toJson() => {
    'gps2_total_distance_m': gps2TotalDistanceM,
    'gps2_hsr_distance_m': gps2HsrDistanceM,
    'gps2_sprint_distance_m': gps2SprintDistanceM,
    'gps2_acc_count': gps2AccCount,
    'gps2_dec_count': gps2DecCount,
    'gps3_total_mw_kj': gps3TotalMwKj,
    'gps3_mw_thigh_kj': gps3MwThighKj,
    'gps3_mw_stride_kj': gps3MwStrideKj,
    'gps3_linear_mw_kj': gps3LinearMwKj,
    'gps3_nonlinear_mw_kj': gps3NonlinearMwKj,
    'pct_mw_missed_by_gps2': pctMwMissedByGps2,
  };
}

/// Mechanical Work Decomposition data for doughnut chart
class MwDecompositionData {
  final double mwThighKj;
  final double mwStrideKj;
  final double mwThighPct;
  final double mwStridePct;
  final double mwLinearKj;
  final double mwNonlinearKj;
  final double mwLinearPct;
  final double mwNonlinearPct;

  MwDecompositionData({
    required this.mwThighKj,
    required this.mwStrideKj,
    required this.mwThighPct,
    required this.mwStridePct,
    required this.mwLinearKj,
    required this.mwNonlinearKj,
    required this.mwLinearPct,
    required this.mwNonlinearPct,
  });

  Map<String, dynamic> toJson() => {
    'mw_thigh_kj': mwThighKj,
    'mw_stride_kj': mwStrideKj,
    'mw_thigh_pct': mwThighPct,
    'mw_stride_pct': mwStridePct,
    'mw_linear_kj': mwLinearKj,
    'mw_nonlinear_kj': mwNonlinearKj,
    'mw_linear_pct': mwLinearPct,
    'mw_nonlinear_pct': mwNonlinearPct,
  };
}

/// Speed Zone data for bar chart
class SpeedZoneData {
  final String zoneName;
  final double minSpeedKmh;
  final double maxSpeedKmh;
  final double distanceM;
  final double timeS;
  final double distancePct;
  final double timePct;

  SpeedZoneData({
    required this.zoneName,
    required this.minSpeedKmh,
    required this.maxSpeedKmh,
    required this.distanceM,
    required this.timeS,
    required this.distancePct,
    required this.timePct,
  });

  Map<String, dynamic> toJson() => {
    'zone_name': zoneName,
    'min_speed_kmh': minSpeedKmh,
    'max_speed_kmh': maxSpeedKmh,
    'distance_m': distanceM,
    'time_s': timeS,
    'distance_pct': distancePct,
    'time_pct': timePct,
  };
}

/// Bundle-Weyand Model data for progress indicator
class BundleWeyandData {
  final double masKmh;
  final double mssKmh;
  final double asrKmh;
  final double estimatedMaxS1minKmh;
  final double estimatedMaxS1minMs;
  final double estimatedMaxMp1minWkg;
  final double sessionPeak1minMpWkg;
  final double peakAsPctOfMax;

  BundleWeyandData({
    required this.masKmh,
    required this.mssKmh,
    required this.asrKmh,
    required this.estimatedMaxS1minKmh,
    required this.estimatedMaxS1minMs,
    required this.estimatedMaxMp1minWkg,
    required this.sessionPeak1minMpWkg,
    required this.peakAsPctOfMax,
  });

  Map<String, dynamic> toJson() => {
    'mas_kmh': masKmh,
    'mss_kmh': mssKmh,
    'asr_kmh': asrKmh,
    'estimated_max_s1min_kmh': estimatedMaxS1minKmh,
    'estimated_max_s1min_ms': estimatedMaxS1minMs,
    'estimated_max_mp1min_wkg': estimatedMaxMp1minWkg,
    'session_peak_1min_mp_wkg': sessionPeak1minMpWkg,
    'peak_as_pct_of_max': peakAsPctOfMax,
  };
}

/// Speed & Power data for line/bar charts
class SpeedPowerData {
  final List<double> timeSeriesS;
  final List<double> speedKmh;
  final List<double> speedMs;
  final List<double> accT;
  final List<double> accC;
  final List<double> accV;
  final List<double> mpWkg;
  final List<double> mwCumulativeKj;
  final double peakSpeedKmh;
  final double avgSpeedKmh;
  final double peakAccT;
  final double peakDecT;
  final double peakAccC;

  SpeedPowerData({
    required this.timeSeriesS,
    required this.speedKmh,
    required this.speedMs,
    required this.accT,
    required this.accC,
    required this.accV,
    required this.mpWkg,
    required this.mwCumulativeKj,
    required this.peakSpeedKmh,
    required this.avgSpeedKmh,
    required this.peakAccT,
    required this.peakDecT,
    required this.peakAccC,
  });
}

/// Mechanical Work detailed data for the Mechanical Work tab
class MechanicalWorkData {
  final List<double> timeSeriesS;
  final List<double> mpWkg;
  final List<double> mwCumulativeKj;
  final List<double> mwThighCumulativeKj;
  final List<double> mwStrideCumulativeKj;
  final List<String> actionTypes;
  final double totalMwKj;
  final double mwThighKj;
  final double mwStrideKj;
  final double mwPerMinKj;
  final double peakMpWkg;
  final double avgMpWkg;

  MechanicalWorkData({
    required this.timeSeriesS,
    required this.mpWkg,
    required this.mwCumulativeKj,
    required this.mwThighCumulativeKj,
    required this.mwStrideCumulativeKj,
    required this.actionTypes,
    required this.totalMwKj,
    required this.mwThighKj,
    required this.mwStrideKj,
    required this.mwPerMinKj,
    required this.peakMpWkg,
    required this.avgMpWkg,
  });
}

/// Movement Signature data for radar chart
class MovementSignatureData {
  final Map<String, MovementCategory> categories;
  final double totalTimeS;
  final double totalMwKj;

  MovementSignatureData({
    required this.categories,
    required this.totalTimeS,
    required this.totalMwKj,
  });

  Map<String, dynamic> toJson() => {
    'categories': categories.map((k, v) => MapEntry(k, v.toJson())),
    'total_time_s': totalTimeS,
    'total_mw_kj': totalMwKj,
  };
}

class MovementCategory {
  final double timeS;
  final double timePct;
  final double mwKj;
  final double mwPct;

  MovementCategory({
    required this.timeS,
    required this.timePct,
    required this.mwKj,
    required this.mwPct,
  });

  Map<String, dynamic> toJson() => {
    'time_s': timeS,
    'time_pct': timePct,
    'mw_kj': mwKj,
    'mw_pct': mwPct,
  };
}

/// MIP (Most Intense Periods) data for power-duration curve
class MipData {
  final Map<String, MipWindowResult> windows;

  MipData({required this.windows});

  Map<String, dynamic> toJson() =>
      windows.map((k, v) => MapEntry(k, v.toJson()));
}

class MipWindowResult {
  final int windowSec;
  final double tdMPerMin;
  final double hsrMPerMin;
  final double sprintMPerMin;
  final double accDecPerMin;
  final double mpWkgPeak;
  final double mwThighKjPerMin;
  final double mwStrideKjPerMin;
  final double mwTotalKjPerMin;

  MipWindowResult({
    required this.windowSec,
    required this.tdMPerMin,
    required this.hsrMPerMin,
    required this.sprintMPerMin,
    required this.accDecPerMin,
    required this.mpWkgPeak,
    required this.mwThighKjPerMin,
    required this.mwStrideKjPerMin,
    required this.mwTotalKjPerMin,
  });

  Map<String, dynamic> toJson() => {
    'window_sec': windowSec,
    'td_m_per_min': tdMPerMin,
    'hsr_m_per_min': hsrMPerMin,
    'sprint_m_per_min': sprintMPerMin,
    'acc_dec_per_min': accDecPerMin,
    'mp_wkg_peak': mpWkgPeak,
    'mw_thigh_kj_per_min': mwThighKjPerMin,
    'mw_stride_kj_per_min': mwStrideKjPerMin,
    'mw_total_kj_per_min': mwTotalKjPerMin,
  };
}

/// IET (Intensity Exposure Time) data for area/line charts
class IetData {
  final Map<String, IetMetricResult> capacityBased;
  final Map<String, IetMetricResult> multiMetric;

  IetData({
    required this.capacityBased,
    required this.multiMetric,
  });

  Map<String, dynamic> toJson() => {
    'capacity_based': capacityBased.map((k, v) => MapEntry(k, v.toJson())),
    'multi_metric': multiMetric.map((k, v) => MapEntry(k, v.toJson())),
  };
}

class IetMetricResult {
  final double mip;
  final Map<int, IetThresholdResult> thresholds;

  IetMetricResult({
    required this.mip,
    required this.thresholds,
  });

  Map<String, dynamic> toJson() => {
    'mip': mip,
    'thresholds': thresholds.map((k, v) => MapEntry(k.toString(), v.toJson())),
  };
}

class IetThresholdResult {
  final int pct;
  final double threshold;
  final double timeAboveMin;

  IetThresholdResult({
    required this.pct,
    required this.threshold,
    required this.timeAboveMin,
  });

  Map<String, dynamic> toJson() => {
    'pct': pct,
    'threshold': threshold,
    'time_above_min': timeAboveMin,
  };
}

/// Individualised Speed Zones data
class IndividualisedZonesData {
  final double masKmh;
  final double mssKmh;
  final double asrKmh;
  final List<IndividualisedZone> zones;

  IndividualisedZonesData({
    required this.masKmh,
    required this.mssKmh,
    required this.asrKmh,
    required this.zones,
  });
}

class IndividualisedZone {
  final String name;
  final double minKmh;
  final double maxKmh;
  final double distanceM;
  final double timeS;

  IndividualisedZone({
    required this.name,
    required this.minKmh,
    required this.maxKmh,
    required this.distanceM,
    required this.timeS,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'min_kmh': minKmh,
    'max_kmh': maxKmh,
    'distance_m': distanceM,
    'time_s': timeS,
  };
}

// ─────────────────────────────────────────────────────────────────────
//  MATH UTILITIES
// ─────────────────────────────────────────────────────────────────────

class _MathUtils {
  static double deg2rad(double deg) => deg * pi / 180.0;
  static double rad2deg(double rad) => rad * 180.0 / pi;

  static double haversineDistance(
      double lat1, double lon1, double lat2, double lon2) {
    final lat1Rad = deg2rad(lat1);
    final lon1Rad = deg2rad(lon1);
    final lat2Rad = deg2rad(lat2);
    final lon2Rad = deg2rad(lon2);

    final dLat = lat2Rad - lat1Rad;
    final dLon = lon2Rad - lon1Rad;

    final a = pow(sin(dLat / 2), 2) +
        cos(lat1Rad) * cos(lat2Rad) * pow(sin(dLon / 2), 2);
    final c = 2 * asin(sqrt(a.toDouble().clamp(0.0, 1.0)));

    return Gps3Constants.earthRadius * c;
  }

  static double computeBearing(
      double lat1, double lon1, double lat2, double lon2) {
    final lat1Rad = deg2rad(lat1);
    final lat2Rad = deg2rad(lat2);
    final dLon = deg2rad(lon2 - lon1);

    final x = sin(dLon) * cos(lat2Rad);
    final y = cos(lat1Rad) * sin(lat2Rad) - sin(lat1Rad) * cos(lat2Rad) * cos(dLon);

    return atan2(x, y);
  }

  static List<double> uniformFilter1d(List<double> data, int windowSize) {
    if (windowSize <= 0 || data.isEmpty) return List.from(data);

    final result = List<double>.filled(data.length, 0);
    final halfWindow = windowSize ~/ 2;

    for (int i = 0; i < data.length; i++) {
      double sum = 0;
      int count = 0;

      for (int j = i - halfWindow; j <= i + halfWindow; j++) {
        if (j >= 0 && j < data.length) {
          sum += data[j];
          count++;
        } else {
          sum += j < 0 ? data[0] : data[data.length - 1];
          count++;
        }
      }

      result[i] = count > 0 ? sum / count : 0;
    }

    return result;
  }

  static double wrapToPi(double angle) {
    return ((angle + pi) % (2 * pi)) - pi;
  }

  static List<double> rollingSum(List<double> data, int windowSize) {
    final result = List<double>.filled(data.length, 0);
    double sum = 0;

    for (int i = 0; i < windowSize && i < data.length; i++) {
      sum += data[i];
    }
    if (windowSize <= data.length) {
      result[windowSize - 1] = sum;
    }

    for (int i = windowSize; i < data.length; i++) {
      sum += data[i] - data[i - windowSize];
      result[i] = sum;
    }

    return result;
  }

  static double nanMax(List<double> data) {
    if (data.isEmpty) return 0;
    double maxVal = double.negativeInfinity;
    for (final val in data) {
      if (!val.isNaN && val > maxVal) maxVal = val;
    }
    return maxVal.isInfinite ? 0 : maxVal;
  }

  static double nanMin(List<double> data) {
    if (data.isEmpty) return 0;
    double minVal = double.infinity;
    for (final val in data) {
      if (!val.isNaN && val < minVal) minVal = val;
    }
    return minVal.isInfinite ? 0 : minVal;
  }

  static double mean(List<double> data) {
    if (data.isEmpty) return 0;
    double sum = 0;
    int count = 0;
    for (final val in data) {
      if (!val.isNaN) {
        sum += val;
        count++;
      }
    }
    return count > 0 ? sum / count : 0;
  }

  static double roundTo(double value, int decimals) {
    final factor = pow(10, decimals).toDouble();
    return (value * factor).round() / factor;
  }
}

// ─────────────────────────────────────────────────────────────────────
//  MAIN GPS 3.0 ANALYSIS ENGINE
// ─────────────────────────────────────────────────────────────────────

class Gps3Analysis {
  final double bodyMass;
  final double masKmh;
  final double mssKmh;
  List<GpsSample> _samples = [];
  bool _isProcessed = false;

  Gps3Analysis({
    this.bodyMass = Gps3Constants.defaultBodyMassKg,
    this.masKmh = Gps3Constants.defaultMasKmh,
    this.mssKmh = Gps3Constants.defaultMssKmh,
  });

  /// Load and process GPS samples
  void loadSamples(List<GpsSample> samples) {
    _samples = samples;
    _processData();
  }

  /// Process all data through the GPS 3.0 pipeline
  void _processData() {
    if (_samples.length < 2) return;

    _preprocessData();
    _computeCompleteAcceleration();
    _computeMechanicalPower();
    _decomposeMw();
    _classifyManoeuvres();
    _isProcessed = true;
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 1: SESSION SUMMARY (Overview Tab - Stat Cards)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns session summary data for stat cards
  SessionSummaryData getSessionSummary() {
    if (!_isProcessed || _samples.isEmpty) {
      return SessionSummaryData(
        totalDistanceM: 0, durationMin: 0, topSpeedKmh: 0, hsrDistanceM: 0,
        sprintDistanceM: 0, totalMwKj: 0, peakMpWkg: 0, avgMpWkg: 0,
        mPerMin: 0, accCount: 0, decCount: 0,
      );
    }

    final totalTimeMin = _samples.map((s) => s.dt).reduce((a, b) => a + b) / 60.0;
    double totalDist = 0;
    double hsrDist = 0;
    double sprintDist = 0;
    int accCount = 0;
    int decCount = 0;
    bool prevHighAcc = false;
    bool prevHighDec = false;

    for (final s in _samples) {
      final dist = s.speedMs * s.dt;
      totalDist += dist;
      if (s.speedKmh >= 19.8) hsrDist += dist;
      if (s.speedKmh >= 25.2) sprintDist += dist;

      final highAcc = s.accT >= Gps3Constants.accThreshold;
      final highDec = s.accT <= Gps3Constants.decThreshold;
      if (highAcc && !prevHighAcc) accCount++;
      if (highDec && !prevHighDec) decCount++;
      prevHighAcc = highAcc;
      prevHighDec = highDec;
    }

    return SessionSummaryData(
      totalDistanceM: _MathUtils.roundTo(totalDist, 1),
      durationMin: _MathUtils.roundTo(totalTimeMin, 1),
      topSpeedKmh: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.speedKmh).toList()), 1),
      hsrDistanceM: _MathUtils.roundTo(hsrDist, 1),
      sprintDistanceM: _MathUtils.roundTo(sprintDist, 1),
      totalMwKj: _MathUtils.roundTo(_samples.last.mwCumulativeKj, 2),
      peakMpWkg: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.mpWkg).toList()), 2),
      avgMpWkg: _MathUtils.roundTo(_MathUtils.mean(_samples.map((s) => s.mpWkg).toList()), 2),
      mPerMin: _MathUtils.roundTo(totalDist / totalTimeMin, 1),
      accCount: accCount,
      decCount: decCount,
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 2: GPS 2.0 vs 3.0 COMPARISON (Overview Tab - Doughnut)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns GPS 2.0 vs 3.0 comparison data for doughnut chart
  Gps2vs3ComparisonData getGps2vs3Comparison() {
    if (!_isProcessed || _samples.isEmpty) {
      return Gps2vs3ComparisonData(
        gps2TotalDistanceM: 0, gps2HsrDistanceM: 0, gps2SprintDistanceM: 0,
        gps2AccCount: 0, gps2DecCount: 0, gps3TotalMwKj: 0,
        gps3MwThighKj: 0, gps3MwStrideKj: 0, gps3LinearMwKj: 0,
        gps3NonlinearMwKj: 0, pctMwMissedByGps2: 0,
      );
    }

    final summary = getSessionSummary();
    final totalMwKj = _samples.last.mwCumulativeKj;
    final mwThighKj = _samples.last.mwThighCumulativeKj;
    final mwStrideKj = _samples.last.mwStrideCumulativeKj;

    double mwLinearKj = 0;
    for (final s in _samples) {
      if (s.accC < 0.3) {
        mwLinearKj += s.mwIncrementalJ / 1000;
      }
    }
    final mwNonlinearKj = totalMwKj - mwLinearKj;
    final pctMissed = totalMwKj > 0 ? (mwNonlinearKj / totalMwKj * 100) : 0;

    return Gps2vs3ComparisonData(
      gps2TotalDistanceM: summary.totalDistanceM,
      gps2HsrDistanceM: summary.hsrDistanceM,
      gps2SprintDistanceM: summary.sprintDistanceM,
      gps2AccCount: summary.accCount,
      gps2DecCount: summary.decCount,
      gps3TotalMwKj: _MathUtils.roundTo(totalMwKj, 2),
      gps3MwThighKj: _MathUtils.roundTo(mwThighKj, 2),
      gps3MwStrideKj: _MathUtils.roundTo(mwStrideKj, 2),
      gps3LinearMwKj: _MathUtils.roundTo(mwLinearKj, 2),
      gps3NonlinearMwKj: _MathUtils.roundTo(mwNonlinearKj, 2),
      pctMwMissedByGps2: _MathUtils.roundTo(pctMissed.toDouble(), 1),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 3: MW DECOMPOSITION (Overview Tab - Doughnut)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns MW decomposition data for doughnut chart
  MwDecompositionData getMwDecomposition() {
    if (!_isProcessed || _samples.isEmpty) {
      return MwDecompositionData(
        mwThighKj: 0, mwStrideKj: 0, mwThighPct: 0, mwStridePct: 0,
        mwLinearKj: 0, mwNonlinearKj: 0, mwLinearPct: 0, mwNonlinearPct: 0,
      );
    }

    final totalMwKj = _samples.last.mwCumulativeKj;
    final mwThighKj = _samples.last.mwThighCumulativeKj;
    final mwStrideKj = _samples.last.mwStrideCumulativeKj;

    double mwLinearKj = 0;
    for (final s in _samples) {
      if (s.accC < 0.3) {
        mwLinearKj += s.mwIncrementalJ / 1000;
      }
    }
    final mwNonlinearKj = totalMwKj - mwLinearKj;

    return MwDecompositionData(
      mwThighKj: _MathUtils.roundTo(mwThighKj, 2),
      mwStrideKj: _MathUtils.roundTo(mwStrideKj, 2),
      mwThighPct: totalMwKj > 0 ? _MathUtils.roundTo(mwThighKj / totalMwKj * 100, 1) : 0,
      mwStridePct: totalMwKj > 0 ? _MathUtils.roundTo(mwStrideKj / totalMwKj * 100, 1) : 0,
      mwLinearKj: _MathUtils.roundTo(mwLinearKj, 2),
      mwNonlinearKj: _MathUtils.roundTo(mwNonlinearKj, 2),
      mwLinearPct: totalMwKj > 0 ? _MathUtils.roundTo(mwLinearKj / totalMwKj * 100, 1) : 0,
      mwNonlinearPct: totalMwKj > 0 ? _MathUtils.roundTo(mwNonlinearKj / totalMwKj * 100, 1) : 0,
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 4: SPEED ZONES (Overview Tab - Bar Chart)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns speed zone data for bar chart
  List<SpeedZoneData> getSpeedZones() {
    if (!_isProcessed || _samples.isEmpty) return [];

    final totalDist = _samples.map((s) => s.speedMs * s.dt).reduce((a, b) => a + b);
    final totalTime = _samples.map((s) => s.dt).reduce((a, b) => a + b);

    final zones = <SpeedZoneData>[];
    for (final entry in Gps3Constants.speedZonesAbs.entries) {
      final name = entry.key;
      final lo = entry.value[0];
      final hi = entry.value[1];

      double zoneDistance = 0;
      double zoneTime = 0;

      for (final s in _samples) {
        if (s.speedKmh >= lo && s.speedKmh < hi) {
          zoneDistance += s.speedMs * s.dt;
          zoneTime += s.dt;
        }
      }

      zones.add(SpeedZoneData(
        zoneName: name,
        minSpeedKmh: lo,
        maxSpeedKmh: hi,
        distanceM: _MathUtils.roundTo(zoneDistance, 1),
        timeS: _MathUtils.roundTo(zoneTime, 1),
        distancePct: totalDist > 0 ? _MathUtils.roundTo(zoneDistance / totalDist * 100, 1) : 0,
        timePct: totalTime > 0 ? _MathUtils.roundTo(zoneTime / totalTime * 100, 1) : 0,
      ));
    }

    return zones;
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 5: BUNDLE-WEYAND MODEL (Overview Tab - Progress)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns Bundle-Weyand model data for progress indicator
  BundleWeyandData getBundleWeyandModel() {
    final asr = mssKmh - masKmh;
    final estMaxS1minKmh = masKmh + Gps3Constants.asrFraction60s * asr;
    final estMaxS1minMs = estMaxS1minKmh / 3.6;
    final estMaxMp1min = 1.045 * ((masKmh / 3.6) + 0.695 * ((mssKmh - masKmh) / 3.6));

    double sessionPeak1minMp = 0;
    if (_isProcessed && _samples.isNotEmpty) {
      final mips = getMipData();
      sessionPeak1minMp = mips.windows['60s']?.mpWkgPeak ?? 0;
    }

    final pctOfMax = estMaxMp1min > 0 ? (sessionPeak1minMp / estMaxMp1min * 100) : 0.0;

    return BundleWeyandData(
      masKmh: masKmh,
      mssKmh: mssKmh,
      asrKmh: _MathUtils.roundTo(asr, 1),
      estimatedMaxS1minKmh: _MathUtils.roundTo(estMaxS1minKmh, 1),
      estimatedMaxS1minMs: _MathUtils.roundTo(estMaxS1minMs, 2),
      estimatedMaxMp1minWkg: _MathUtils.roundTo(estMaxMp1min, 2),
      sessionPeak1minMpWkg: _MathUtils.roundTo(sessionPeak1minMp, 2),
      peakAsPctOfMax: _MathUtils.roundTo(pctOfMax.toDouble(), 1),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 6: SPEED & POWER DATA (Speed & Power Tab)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns speed and power time series data
  SpeedPowerData getSpeedPowerData() {
    if (!_isProcessed || _samples.isEmpty) {
      return SpeedPowerData(
        timeSeriesS: [], speedKmh: [], speedMs: [], accT: [], accC: [],
        accV: [], mpWkg: [], mwCumulativeKj: [], peakSpeedKmh: 0,
        avgSpeedKmh: 0, peakAccT: 0, peakDecT: 0, peakAccC: 0,
      );
    }

    return SpeedPowerData(
      timeSeriesS: _samples.map((s) => s.seconds).toList(),
      speedKmh: _samples.map((s) => s.speedKmh).toList(),
      speedMs: _samples.map((s) => s.speedMs).toList(),
      accT: _samples.map((s) => s.accT).toList(),
      accC: _samples.map((s) => s.accC).toList(),
      accV: _samples.map((s) => s.accV).toList(),
      mpWkg: _samples.map((s) => s.mpWkg).toList(),
      mwCumulativeKj: _samples.map((s) => s.mwCumulativeKj).toList(),
      peakSpeedKmh: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.speedKmh).toList()), 1),
      avgSpeedKmh: _MathUtils.roundTo(_MathUtils.mean(_samples.map((s) => s.speedKmh).toList()), 1),
      peakAccT: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.accT).toList()), 2),
      peakDecT: _MathUtils.roundTo(_MathUtils.nanMin(_samples.map((s) => s.accT).toList()), 2),
      peakAccC: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.accC).toList()), 2),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 7: MECHANICAL WORK DATA (Mechanical Work Tab)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns mechanical work detailed data
  MechanicalWorkData getMechanicalWorkData() {
    if (!_isProcessed || _samples.isEmpty) {
      return MechanicalWorkData(
        timeSeriesS: [], mpWkg: [], mwCumulativeKj: [], mwThighCumulativeKj: [],
        mwStrideCumulativeKj: [], actionTypes: [], totalMwKj: 0,
        mwThighKj: 0, mwStrideKj: 0, mwPerMinKj: 0, peakMpWkg: 0, avgMpWkg: 0,
      );
    }

    final totalTimeMin = _samples.map((s) => s.dt).reduce((a, b) => a + b) / 60.0;
    final totalMwKj = _samples.last.mwCumulativeKj;

    return MechanicalWorkData(
      timeSeriesS: _samples.map((s) => s.seconds).toList(),
      mpWkg: _samples.map((s) => s.mpWkg).toList(),
      mwCumulativeKj: _samples.map((s) => s.mwCumulativeKj).toList(),
      mwThighCumulativeKj: _samples.map((s) => s.mwThighCumulativeKj).toList(),
      mwStrideCumulativeKj: _samples.map((s) => s.mwStrideCumulativeKj).toList(),
      actionTypes: _samples.map((s) => s.actionType).toList(),
      totalMwKj: _MathUtils.roundTo(totalMwKj, 2),
      mwThighKj: _MathUtils.roundTo(_samples.last.mwThighCumulativeKj, 2),
      mwStrideKj: _MathUtils.roundTo(_samples.last.mwStrideCumulativeKj, 2),
      mwPerMinKj: _MathUtils.roundTo(totalMwKj / totalTimeMin, 2),
      peakMpWkg: _MathUtils.roundTo(_MathUtils.nanMax(_samples.map((s) => s.mpWkg).toList()), 2),
      avgMpWkg: _MathUtils.roundTo(_MathUtils.mean(_samples.map((s) => s.mpWkg).toList()), 2),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 8: MOVEMENT SIGNATURE (Movement Signature Tab)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns movement signature data for radar chart
  MovementSignatureData getMovementSignatureData() {
    if (!_isProcessed || _samples.isEmpty) {
      return MovementSignatureData(categories: {}, totalTimeS: 0, totalMwKj: 0);
    }

    final dtTotal = _samples.map((s) => s.dt).reduce((a, b) => a + b);
    final mwTotal = _samples.map((s) => s.mwIncrementalJ).reduce((a, b) => a + b) / 1000;

    final categories = <String, MovementCategory>{};
    final uniqueManoeuvres = _samples.map((s) => s.manoeuvre).toSet();

    for (final cat in uniqueManoeuvres) {
      final matchingSamples = _samples.where((s) => s.manoeuvre == cat);
      final t = matchingSamples.map((s) => s.dt).reduce((a, b) => a + b);
      final mw = matchingSamples.map((s) => s.mwIncrementalJ).reduce((a, b) => a + b) / 1000;

      categories[cat] = MovementCategory(
        timeS: _MathUtils.roundTo(t, 1),
        timePct: _MathUtils.roundTo(100 * t / dtTotal, 1),
        mwKj: _MathUtils.roundTo(mw, 2),
        mwPct: mwTotal > 0 ? _MathUtils.roundTo(100 * mw / mwTotal, 1) : 0,
      );
    }

    return MovementSignatureData(
      categories: categories,
      totalTimeS: _MathUtils.roundTo(dtTotal, 1),
      totalMwKj: _MathUtils.roundTo(mwTotal, 2),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 9: MIP DATA (MIP & IET Tab - Power Duration Curve)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns MIP (Most Intense Periods) data for power-duration curve
  MipData getMipData({List<int> windowsSec = const [30, 60, 180, 300]}) {
    final windows = <String, MipWindowResult>{};

    if (!_isProcessed || _samples.isEmpty) {
      return MipData(windows: windows);
    }

    const sampleRate = Gps3Constants.sampleRateHz;

    for (final wSec in windowsSec) {
      final wSamples = wSec * sampleRate;
      if (wSamples > _samples.length) continue;

      final label = "${wSec}s";

      final distPerSample = _samples.map((s) => s.speedMs * s.dt).toList();
      final hsrPerSample = _samples.map((s) => s.speedKmh >= 19.8 ? s.speedMs * s.dt : 0.0).toList();
      final sprintPerSample = _samples.map((s) => s.speedKmh >= 25.2 ? s.speedMs * s.dt : 0.0).toList();
      final accDecEvents = _samples.map((s) =>
          (s.accT >= Gps3Constants.accThreshold || s.accT <= Gps3Constants.decThreshold) ? 1.0 : 0.0).toList();

      final tdRolling = _MathUtils.rollingSum(distPerSample, wSamples);
      final hsrRolling = _MathUtils.rollingSum(hsrPerSample, wSamples);
      final sprintRolling = _MathUtils.rollingSum(sprintPerSample, wSamples);
      final accDecRolling = _MathUtils.rollingSum(accDecEvents, wSamples);
      final mpRolling = _MathUtils.uniformFilter1d(_samples.map((s) => s.mpWkg).toList(), wSamples);
      final mwThighRolling = _MathUtils.rollingSum(_samples.map((s) => s.mwThighJ).toList(), wSamples);
      final mwStrideRolling = _MathUtils.rollingSum(_samples.map((s) => s.mwStrideJ).toList(), wSamples);

      final minutes = wSec / 60.0;

      final half = wSamples ~/ 2;
      final start = half < _samples.length ~/ 2 ? half : 0;
      final end = half < _samples.length ~/ 2 ? _samples.length - half : _samples.length;

      final tdSlice = tdRolling.sublist(start, end);
      final hsrSlice = hsrRolling.sublist(start, end);
      final sprintSlice = sprintRolling.sublist(start, end);
      final accDecSlice = accDecRolling.sublist(start, end);
      final mpSlice = mpRolling.sublist(start, end);
      final mwThighSlice = mwThighRolling.sublist(start, end);
      final mwStrideSlice = mwStrideRolling.sublist(start, end);

      windows[label] = MipWindowResult(
        windowSec: wSec,
        tdMPerMin: _MathUtils.roundTo(_MathUtils.nanMax(tdSlice) / minutes, 1),
        hsrMPerMin: _MathUtils.roundTo(_MathUtils.nanMax(hsrSlice) / minutes, 1),
        sprintMPerMin: _MathUtils.roundTo(_MathUtils.nanMax(sprintSlice) / minutes, 1),
        accDecPerMin: _MathUtils.roundTo(_MathUtils.nanMax(accDecSlice) / minutes, 1),
        mpWkgPeak: _MathUtils.roundTo(_MathUtils.nanMax(mpSlice), 2),
        mwThighKjPerMin: _MathUtils.roundTo(_MathUtils.nanMax(mwThighSlice) / 1000 / minutes, 2),
        mwStrideKjPerMin: _MathUtils.roundTo(_MathUtils.nanMax(mwStrideSlice) / 1000 / minutes, 2),
        mwTotalKjPerMin: _MathUtils.roundTo(
            (_MathUtils.nanMax(mwThighSlice) + _MathUtils.nanMax(mwStrideSlice)) / 1000 / minutes, 2),
      );
    }

    return MipData(windows: windows);
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 10: IET DATA (MIP & IET Tab - Intensity Exposure Time)
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns IET (Intensity Exposure Time) data
  IetData getIetData({int windowSec = 60, List<int> thresholdsPct = const [60, 70, 80, 90]}) {
    final capacityBased = <String, IetMetricResult>{};
    final multiMetric = <String, IetMetricResult>{};

    if (!_isProcessed || _samples.isEmpty) {
      return IetData(capacityBased: capacityBased, multiMetric: multiMetric);
    }

    final bundleWeyand = getBundleWeyandModel();
    final maxMp1minWkg = bundleWeyand.estimatedMaxMp1minWkg;

    // Capacity-based IET (% of estimated max MP1min)
    final wSamples = windowSec * Gps3Constants.sampleRateHz;
    final mpValues = _samples.map((s) => s.mpWkg).toList();
    final rollingMp = _MathUtils.uniformFilter1d(mpValues, wSamples);

    final mpThresholds = <int, IetThresholdResult>{};
    for (final pct in thresholdsPct) {
      final thresh = maxMp1minWkg * (pct / 100.0);
      double timeAbove = 0;

      for (int i = 0; i < _samples.length; i++) {
        if (rollingMp[i] >= thresh) {
          timeAbove += _samples[i].dt;
        }
      }

      mpThresholds[pct] = IetThresholdResult(
        pct: pct,
        threshold: _MathUtils.roundTo(thresh, 2),
        timeAboveMin: _MathUtils.roundTo(timeAbove / 60.0, 2),
      );
    }

    capacityBased['MP_Wkg'] = IetMetricResult(
      mip: maxMp1minWkg,
      thresholds: mpThresholds,
    );

    // Multi-metric IET (% of session MIP)
    final minutes = windowSec / 60.0;

    final distPerSample = _samples.map((s) => s.speedMs * s.dt).toList();
    final hsrPerSample = _samples.map((s) => s.speedKmh >= 19.8 ? s.speedMs * s.dt : 0.0).toList();
    final accDecEvents = _samples.map((s) =>
        (s.accT >= Gps3Constants.accThreshold || s.accT <= Gps3Constants.decThreshold) ? 1.0 : 0.0).toList();

    final metrics = <String, List<double>>{
      'TD_m_per_min': _MathUtils.rollingSum(distPerSample, wSamples).map((v) => v / minutes).toList(),
      'HSR_m_per_min': _MathUtils.rollingSum(hsrPerSample, wSamples).map((v) => v / minutes).toList(),
      'AccDec_per_min': _MathUtils.rollingSum(accDecEvents, wSamples).map((v) => v / minutes).toList(),
      'MWthigh_kJ_per_min': _MathUtils.rollingSum(_samples.map((s) => s.mwThighJ).toList(), wSamples)
          .map((v) => v / 1000 / minutes).toList(),
      'MWstride_kJ_per_min': _MathUtils.rollingSum(_samples.map((s) => s.mwStrideJ).toList(), wSamples)
          .map((v) => v / 1000 / minutes).toList(),
      'MP_Wkg': _MathUtils.uniformFilter1d(_samples.map((s) => s.mpWkg).toList(), wSamples),
    };

    for (final entry in metrics.entries) {
      final name = entry.key;
      final rolling = entry.value;
      final mip = _MathUtils.nanMax(rolling);

      final metricThresholds = <int, IetThresholdResult>{};
      for (final pct in [60, 70, 80]) {
        final thresh = mip * pct / 100;
        double timeAbove = 0;

        for (int i = 0; i < _samples.length; i++) {
          if (rolling[i] >= thresh) {
            timeAbove += _samples[i].dt;
          }
        }

        metricThresholds[pct] = IetThresholdResult(
          pct: pct,
          threshold: _MathUtils.roundTo(thresh, 2),
          timeAboveMin: _MathUtils.roundTo(timeAbove / 60.0, 2),
        );
      }

      multiMetric[name] = IetMetricResult(
        mip: _MathUtils.roundTo(mip, 2),
        thresholds: metricThresholds,
      );
    }

    return IetData(capacityBased: capacityBased, multiMetric: multiMetric);
  }

  // ─────────────────────────────────────────────────────────────────────
  //  SECTION 11: INDIVIDUALISED SPEED ZONES
  // ─────────────────────────────────────────────────────────────────────
  
  /// Returns individualised speed zones based on MAS/MSS/ASR
  IndividualisedZonesData getIndividualisedSpeedZones() {
    final asr = mssKmh - masKmh;

    final zoneDefinitions = <String, List<double>>{
      "Zone 1 (<60% MAS)": [0, 0.60 * masKmh],
      "Zone 2 (60-80% MAS)": [0.60 * masKmh, 0.80 * masKmh],
      "Zone 3 (80-100% MAS)": [0.80 * masKmh, masKmh],
      "Zone 4 (MAS to MAS+30%ASR)": [masKmh, masKmh + 0.30 * asr],
      "Zone 5 (>MAS+30%ASR / HSR)": [masKmh + 0.30 * asr, masKmh + 0.60 * asr],
      "Zone 6 (>60%ASR / Sprint)": [masKmh + 0.60 * asr, mssKmh + 5],
    };

    final zones = <IndividualisedZone>[];

    for (final entry in zoneDefinitions.entries) {
      final name = entry.key;
      final lo = entry.value[0];
      final hi = entry.value[1];

      double zoneDistance = 0;
      double zoneTime = 0;

      if (_isProcessed && _samples.isNotEmpty) {
        for (final s in _samples) {
          if (s.speedKmh >= lo && s.speedKmh < hi) {
            zoneDistance += s.speedMs * s.dt;
            zoneTime += s.dt;
          }
        }
      }

      zones.add(IndividualisedZone(
        name: name,
        minKmh: _MathUtils.roundTo(lo, 1),
        maxKmh: _MathUtils.roundTo(hi, 1),
        distanceM: _MathUtils.roundTo(zoneDistance, 1),
        timeS: _MathUtils.roundTo(zoneTime, 1),
      ));
    }

    return IndividualisedZonesData(
      masKmh: masKmh,
      mssKmh: mssKmh,
      asrKmh: _MathUtils.roundTo(asr, 1),
      zones: zones,
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  //  INTERNAL PROCESSING METHODS
  // ─────────────────────────────────────────────────────────────────────

  void _preprocessData() {
    _samples[0].dt = 0.1;
    for (int i = 1; i < _samples.length; i++) {
      _samples[i].dt = _samples[i].seconds - _samples[i - 1].seconds;
      if (_samples[i].dt <= 0) _samples[i].dt = 0.1;
    }
  }

  void _computeCompleteAcceleration() {
    final n = _samples.length;
    final speeds = _samples.map((s) => s.speedMs).toList();
    final speedSmooth = _MathUtils.uniformFilter1d(speeds, 3);

    final accTangential = List<double>.filled(n, 0);
    for (int i = 1; i < n; i++) {
      final dt = _samples[i].dt.clamp(1e-6, double.infinity);
      accTangential[i] = (speedSmooth[i] - speedSmooth[i - 1]) / dt;
    }

    final bearing = List<double>.filled(n, 0);
    for (int i = 1; i < n; i++) {
      if (speedSmooth[i] > Gps3Constants.minSpeedForBearing) {
        bearing[i] = _MathUtils.computeBearing(
          _samples[i - 1].latitude, _samples[i - 1].longitude,
          _samples[i].latitude, _samples[i].longitude,
        );
      } else {
        bearing[i] = bearing[i - 1];
      }
    }

    final omega = List<double>.filled(n, 0);
    for (int i = 1; i < n; i++) {
      double dBearing = bearing[i] - bearing[i - 1];
      dBearing = _MathUtils.wrapToPi(dBearing);
      final dt = _samples[i].dt.clamp(1e-6, double.infinity);
      omega[i] = dBearing / dt;
    }

    final omegaSmooth = _MathUtils.uniformFilter1d(omega, 10);

    final accCentripetal = List<double>.filled(n, 0);
    for (int i = 0; i < n; i++) {
      if (speedSmooth[i] >= Gps3Constants.minSpeedForBearing) {
        accCentripetal[i] = (speedSmooth[i] * omegaSmooth[i].abs())
            .clamp(0, Gps3Constants.maxCentripetal);
      }
    }

    final accTSmooth = _MathUtils.uniformFilter1d(accTangential, 5);
    final accCSmooth = _MathUtils.uniformFilter1d(accCentripetal, 5);

    for (int i = 0; i < n; i++) {
      _samples[i].accT = accTSmooth[i];
      _samples[i].accC = accCSmooth[i];
      _samples[i].accV = sqrt(pow(accTSmooth[i], 2) + pow(accCSmooth[i], 2));
      _samples[i].bearingRad = bearing[i];
      _samples[i].angularVelocity = omegaSmooth[i];
    }
  }

  void _computeMechanicalPower() {
    double cumulativeMw = 0;

    for (int i = 0; i < _samples.length; i++) {
      final speed = _samples[i].speedMs;
      final accV = _samples[i].accV;
      final dt = _samples[i].dt;

      final powerMaintainPerKg = Gps3Constants.costOfTransport * speed * Gps3Constants.grossEfficiency;
      final powerAccelPerKg = accV * speed;
      final mpPerKg = powerMaintainPerKg + powerAccelPerKg;

      final mwIncrementalJ = mpPerKg * bodyMass * dt;
      cumulativeMw += mwIncrementalJ / 1000.0;

      _samples[i].mpWkg = mpPerKg;
      _samples[i].mpTotalW = mpPerKg * bodyMass;
      _samples[i].mwIncrementalJ = mwIncrementalJ;
      _samples[i].mwCumulativeKj = cumulativeMw;
    }
  }

  void _decomposeMw() {
    double cumulativeStride = 0;
    double cumulativeThigh = 0;

    for (int i = 0; i < _samples.length; i++) {
      final speed = _samples[i].speedMs;
      final accTAbs = _samples[i].accT.abs();
      final dt = _samples[i].dt;
      final mp = _samples[i].mpWkg;

      final isStride = speed >= Gps3Constants.strideSpeedCutoffMs && accTAbs < 1.5;

      if (isStride) {
        _samples[i].mwStrideJ = mp * bodyMass * dt;
        _samples[i].mwThighJ = 0;
        _samples[i].actionType = "stride";
      } else {
        _samples[i].mwStrideJ = 0;
        _samples[i].mwThighJ = mp * bodyMass * dt;
        _samples[i].actionType = "thigh";
      }

      cumulativeStride += _samples[i].mwStrideJ / 1000;
      cumulativeThigh += _samples[i].mwThighJ / 1000;

      _samples[i].mwStrideCumulativeKj = cumulativeStride;
      _samples[i].mwThighCumulativeKj = cumulativeThigh;
    }
  }

  void _classifyManoeuvres() {
    // Thresholds for manoeuvre classification
    const double lowIntensitySpeed = 2.0; // km/h - below this is low intensity
    const double accThreshold = 2.0; // m/s² - acceleration threshold
    const double decThreshold = -2.0; // m/s² - deceleration threshold
    const double turnThreshold = 0.15; // rad/s - angular velocity threshold for turns (~8.6 deg/s)
    
    for (int i = 0; i < _samples.length; i++) {
      final accT = _samples[i].accT;
      final speed = _samples[i].speedKmh;
      final omega = _samples[i].angularVelocity; // rad/s
      
      String category = 'low_intensity';
      
      // Low intensity: low speed or stationary
      if (speed < lowIntensitySpeed) {
        category = 'low_intensity';
      } else {
        // Classify based on acceleration and turning
        final isAccelerating = accT >= accThreshold;
        final isDecelerating = accT <= decThreshold;
        final isTurningLeft = omega > turnThreshold;
        final isTurningRight = omega < -turnThreshold;
        final isLinear = !isTurningLeft && !isTurningRight;
        
        // Deceleration manoeuvres
        if (isDecelerating) {
          if (isLinear) {
            category = 'slow_down_linear';
          } else if (isTurningLeft) {
            category = 'slow_down_turn_left';
          } else if (isTurningRight) {
            category = 'slow_down_turn_right';
          }
        }
        // Acceleration manoeuvres
        else if (isAccelerating) {
          if (isLinear) {
            category = 'speed_up_linear';
          } else if (isTurningLeft) {
            category = 'speed_up_turn_left';
          } else if (isTurningRight) {
            category = 'speed_up_turn_right';
          }
        }
        // Constant speed manoeuvres (no significant acc/dec)
        else {
          if (isTurningLeft) {
            category = 'turn_left_constant_speed';
          } else if (isTurningRight) {
            category = 'turn_right_constant_speed';
          } else {
            // Constant speed, linear movement (still counts as low_intensity or could be a separate category)
            category = 'low_intensity';
          }
        }
      }
      
      _samples[i].manoeuvre = category;
    }
  }
}
