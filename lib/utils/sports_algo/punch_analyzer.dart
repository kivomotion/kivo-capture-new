/// BOXING IMU PUNCH ANALYSIS - INTEGRATED ALGORITHM v3.1 (Dart)
///
/// Converted from Python (BoxingAlgorithmv3_corrected.py)
/// Merges:
///   - OptimizedAlgorithm_v3: Unified _L/_R file loading, optimized v2.0
///     classification (GyroZ/GyroX features), 3.0g/800ms detection params
///   - PunchAnalyzer: Start-time detection, retraction acceleration, per-axis
///     features (AccX/AccY/GyroY), LinAccMag-based impact detection,
///     configurable thresholds with presets, summary statistics
///
/// NOTE: This file contains the core analysis logic.
/// CSV parsing requires the `csv` package (pub.dev/packages/csv).
/// No scipy dependency — peak detection is implemented natively.

import 'dart:math';

// ============================================================================
// CONFIGURATION
// ============================================================================

class PunchAnalyzerConfig {
  // === Sampling ===
  final int sampleRate;

  // === Peak Detection ===
  final double minPunchAcceleration; // g
  final double minPunchIntervalMs;   // ms
  final int smoothingWindow;         // samples

  // === Analysis Windows ===
  final double analysisWindowMs;
  final double impactWindowMs;

  // === Punch Type Thresholds (v2.0 optimized) ===
  final double jabGyroZMin;
  final double jabEulerMax;
  final double uppercutGyroZMax;
  final double uppercutGyroXMin;
  final double uppercutEulerMin;

  // === Legacy thresholds ===
  final double legacyJabEulerMax;
  final double legacyUppercutEulerMin;
  final double uppercutAccZMin;
  final double uppercutAccZEulerMin;

  // === Impact Detection Thresholds ===
  final double asymmetryThreshold;
  final double fallRateThreshold;
  final double timeToBaselineThresholdMs;
  final double oscillationThreshold;

  // Impact scoring weights
  final double weightAsymmetry;
  final double weightFallRate;
  final double weightBaseline;
  final double weightOscillation;

  // Final classification
  final double impactScoreThreshold;

  // === Start Time Detection ===
  final double startDetectionThreshold;

  const PunchAnalyzerConfig({
    this.sampleRate = 200,
    this.minPunchAcceleration = 3.0,
    this.minPunchIntervalMs = 800,
    this.smoothingWindow = 10,
    this.analysisWindowMs = 200,
    this.impactWindowMs = 300,
    this.jabGyroZMin = 475.0,
    this.jabEulerMax = 80.0,
    this.uppercutGyroZMax = 275.0,
    this.uppercutGyroXMin = 700.0,
    this.uppercutEulerMin = 300.0,
    this.legacyJabEulerMax = 55.0,
    this.legacyUppercutEulerMin = 140.0,
    this.uppercutAccZMin = 4.0,
    this.uppercutAccZEulerMin = 80.0,
    this.asymmetryThreshold = 2.0,
    this.fallRateThreshold = 0.5,
    this.timeToBaselineThresholdMs = 100,
    this.oscillationThreshold = 0.04,
    this.weightAsymmetry = 1.0,
    this.weightFallRate = 1.0,
    this.weightBaseline = 1.0,
    this.weightOscillation = 0.3,
    this.impactScoreThreshold = 0.5,
    this.startDetectionThreshold = 1.2,
  });

  // --- Presets ---

  static PunchAnalyzerConfig forBagTraining() => const PunchAnalyzerConfig(
        impactScoreThreshold: 0.45,
        weightOscillation: 0.8,
      );

  static PunchAnalyzerConfig forSparring() => const PunchAnalyzerConfig(
        impactScoreThreshold: 0.4,
        weightOscillation: 0.2,
        asymmetryThreshold: 2.2,
      );

  static PunchAnalyzerConfig highPrecision() => const PunchAnalyzerConfig(
        impactScoreThreshold: 0.6,
        minPunchAcceleration: 4.0,
      );

  static PunchAnalyzerConfig legacyV1() => const PunchAnalyzerConfig(
        minPunchAcceleration: 1.5,
        minPunchIntervalMs: 400,
        jabGyroZMin: 9999,
        jabEulerMax: 55.0,
        uppercutEulerMin: 140.0,
      );
}

// ============================================================================
// DATA STRUCTURES
// ============================================================================

/// Represents a single detected punch with all features and classifications.
class Punch {
  // === Identity ===
  final String hand; // 'Left' or 'Right'
  final int peakIndex;

  // === Timing ===
  final double startTime; // When punch motion began (s)
  final double peakTime;  // When peak acceleration occurred (s)

  // === Punch Type Classification ===
  final String punchType; // Jab / Hook / Uppercut
  final double typeConfidence;

  // === Impact Detection ===
  final bool isImpact;
  final double impactScore;

  // === Raw Metrics ===
  final double peakAcceleration;      // Peak AccMag (g)
  final double retractionAcceleration; // Max accel 20-80 samples after peak

  // === Classification Features ===
  final double eulerXRange;  // EulerX range in window (deg)
  final double gyroZRange;   // GyroZ range in window (deg/s)
  final double gyroXRange;   // GyroX range in window (deg/s)

  // === Per-Axis Features ===
  final double accZMax;    // Max upward acceleration (g)
  final double accXMax;    // Max lateral acceleration (g)
  final double accXMin;    // Min lateral acceleration (g)
  final double accYMax;    // Max forward acceleration (g)
  final double gyroYPeak;  // Peak horizontal rotation rate (deg/s)

  // === Impact Detection Features ===
  final double asymmetry;
  final double normalizedFallRate;
  final double timeToBaselineMs;
  final double normalizedOscillation;

  const Punch({
    required this.hand,
    required this.peakIndex,
    required this.startTime,
    required this.peakTime,
    required this.punchType,
    required this.typeConfidence,
    required this.isImpact,
    required this.impactScore,
    required this.peakAcceleration,
    required this.retractionAcceleration,
    required this.eulerXRange,
    required this.gyroZRange,
    required this.gyroXRange,
    required this.accZMax,
    required this.accXMax,
    required this.accXMin,
    required this.accYMax,
    required this.gyroYPeak,
    required this.asymmetry,
    required this.normalizedFallRate,
    required this.timeToBaselineMs,
    required this.normalizedOscillation,
  });

  Map<String, dynamic> toMap() => {
        'Hand': hand,
        'Start Time (s)': startTime,
        'Peak Time (s)': peakTime,
        'Punch Type': punchType,
        'Type Confidence': typeConfidence,
        'Is Impact': isImpact,
        'Impact Score': impactScore,
        'Peak Acceleration (g)': peakAcceleration,
        'Retraction Acceleration (g)': retractionAcceleration,
        'Euler X Range (deg)': eulerXRange,
        'GyroZ Range (deg/s)': gyroZRange,
        'GyroX Range (deg/s)': gyroXRange,
        'Acc Z Max (g)': accZMax,
        'Acc X Max (g)': accXMax,
        'Acc X Min (g)': accXMin,
        'Acc Y Max (g)': accYMax,
        'Gyro Y Peak (deg/s)': gyroYPeak,
        'Asymmetry': asymmetry,
        'Normalized Fall Rate': normalizedFallRate,
        'Time to Baseline (ms)': timeToBaselineMs,
        'Oscillation': normalizedOscillation,
      };

  @override
  String toString() =>
      'Punch($hand, $punchType, peakTime=$peakTime, peakAcc=$peakAcceleration, isImpact=$isImpact)';
}

/// Per-hand sensor data in columnar form.
class SensorFrame {
  final List<double> timestamp;
  final List<double> accX;
  final List<double> accY;
  final List<double> accZ;
  final List<double> gyroX;
  final List<double> gyroY;
  final List<double> gyroZ;
  final List<double> eulerX;
  // Optional gravity-removed linear acceleration
  final List<double>? linAccX;
  final List<double>? linAccY;
  final List<double>? linAccZ;

  SensorFrame({
    required this.timestamp,
    required this.accX,
    required this.accY,
    required this.accZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
    required this.eulerX,
    this.linAccX,
    this.linAccY,
    this.linAccZ,
  });

  int get length => timestamp.length;
}

// ============================================================================
// PUNCH SUMMARY
// ============================================================================

class PunchSummary {
  final int total;
  final Map<String, int> byType;
  final int impacts;
  final double impactRate;
  final double avgPeakAcceleration;
  final double maxPeakAcceleration;
  final double avgImpactScore;

  const PunchSummary({
    required this.total,
    required this.byType,
    required this.impacts,
    required this.impactRate,
    required this.avgPeakAcceleration,
    required this.maxPeakAcceleration,
    required this.avgImpactScore,
  });

  @override
  String toString() => 'PunchSummary(total=$total, impacts=$impacts, '
      'avgAcc=${avgPeakAcceleration.toStringAsFixed(1)})';
}

// ============================================================================
// MAIN ANALYZER CLASS
// ============================================================================

class PunchAnalyzer {
  final PunchAnalyzerConfig config;

  // Pre-computed sample parameters
  late final double _samplePeriod;
  late final int _minPunchDistanceSamples;
  late final int _analysisWindowSamples;
  late final int _impactWindowSamples;
  late final int _oscillationSamples;

  PunchAnalyzer([PunchAnalyzerConfig? config])
      : config = config ?? const PunchAnalyzerConfig() {
    _precomputeSampleParams();
  }

  void _precomputeSampleParams() {
    final sr = config.sampleRate;
    _samplePeriod = 1.0 / sr;
    _minPunchDistanceSamples =
        (config.minPunchIntervalMs / 1000.0 * sr).toInt();
    _analysisWindowSamples =
        (config.analysisWindowMs / 1000.0 * sr).toInt();
    _impactWindowSamples =
        (config.impactWindowMs / 1000.0 * sr).toInt();
    _oscillationSamples = (50.0 / 1000.0 * sr).toInt(); // 50ms
  }

  // ====================================================================
  // PUBLIC: Process a SensorFrame for one hand
  // ====================================================================

  /// Process a [SensorFrame] for the given [hand] ('Left' or 'Right').
  /// Returns a list of detected [Punch] objects.
  List<Punch> processFrame(SensorFrame frame, String hand) {
    final prepared = _prepareFrame(frame);
    final peaks = _detectPunchPeaks(prepared.accMagSmooth);

    final punches = <Punch>[];
    for (final peakIdx in peaks) {
      final punch = _analyzeSinglePunch(prepared, peakIdx, hand);
      if (punch != null) punches.add(punch);
    }
    return punches;
  }

  // ====================================================================
  // PUBLIC: Summary statistics
  // ====================================================================

  PunchSummary summary(List<Punch> punches) {
    if (punches.isEmpty) {
      return const PunchSummary(
        total: 0,
        byType: {},
        impacts: 0,
        impactRate: 0,
        avgPeakAcceleration: 0,
        maxPeakAcceleration: 0,
        avgImpactScore: 0,
      );
    }

    final impacts = punches.where((p) => p.isImpact).length;

    return PunchSummary(
      total: punches.length,
      byType: {
        'Jab': punches.where((p) => p.punchType == 'Jab').length,
        'Hook': punches.where((p) => p.punchType == 'Hook').length,
        'Uppercut': punches.where((p) => p.punchType == 'Uppercut').length,
      },
      impacts: impacts,
      impactRate: impacts / punches.length,
      avgPeakAcceleration: _mean(punches.map((p) => p.peakAcceleration)),
      maxPeakAcceleration:
          punches.map((p) => p.peakAcceleration).reduce(max),
      avgImpactScore: _mean(punches.map((p) => p.impactScore)),
    );
  }

  // ====================================================================
  // INTERNAL: Data Preparation
  // ====================================================================

  _PreparedFrame _prepareFrame(SensorFrame frame) {
    final n = frame.length;

    // AccMag = sqrt(AccX² + AccY² + AccZ²)
    final accMag = List<double>.generate(
      n,
      (i) => sqrt(frame.accX[i] * frame.accX[i] +
          frame.accY[i] * frame.accY[i] +
          frame.accZ[i] * frame.accZ[i]),
    );

    // LinAccMag — use linear acceleration if available
    final List<double> linAccMag;
    if (frame.linAccX != null &&
        frame.linAccY != null &&
        frame.linAccZ != null) {
      linAccMag = List<double>.generate(
        n,
        (i) => sqrt(
          frame.linAccX![i] * frame.linAccX![i] +
              frame.linAccY![i] * frame.linAccY![i] +
              frame.linAccZ![i] * frame.linAccZ![i],
        ),
      );
    } else {
      linAccMag = accMag;
    }

    // Smoothed signal (centered rolling mean)
    final accMagSmooth =
        _rollingMean(accMag, config.smoothingWindow);

    return _PreparedFrame(
      frame: frame,
      accMag: accMag,
      linAccMag: linAccMag,
      accMagSmooth: accMagSmooth,
    );
  }

  // ====================================================================
  // INTERNAL: Peak Detection
  // ====================================================================

  /// Finds local maxima in [signal] above [config.minPunchAcceleration]
  /// with at least [_minPunchDistanceSamples] between peaks.
  List<int> _detectPunchPeaks(List<double> signal) {
    final minHeight = config.minPunchAcceleration;
    final minDist = _minPunchDistanceSamples;
    final n = signal.length;

    // Collect candidate peaks (local maxima above threshold)
    final candidates = <int>[];
    for (var i = 1; i < n - 1; i++) {
      if (signal[i] > minHeight &&
          signal[i] >= signal[i - 1] &&
          signal[i] >= signal[i + 1]) {
        candidates.add(i);
      }
    }

    // Enforce minimum distance by keeping highest peak in each window
    final peaks = <int>[];
    for (final idx in candidates) {
      if (peaks.isEmpty || idx - peaks.last >= minDist) {
        peaks.add(idx);
      } else {
        // Replace last peak if the new one is higher
        if (signal[idx] > signal[peaks.last]) {
          peaks[peaks.length - 1] = idx;
        }
      }
    }

    return peaks;
  }

  // ====================================================================
  // INTERNAL: Single Punch Analysis
  // ====================================================================

  Punch? _analyzeSinglePunch(
      _PreparedFrame prepared, int peakIdx, String hand) {
    final window = _analysisWindowSamples;
    final frame = prepared.frame;
    final n = frame.length;

    if (peakIdx < window || peakIdx >= n - window) return null;

    // Analysis window slice indices
    final winStart = peakIdx - window;
    final winEnd = peakIdx + window;

    // --- Timing ---
    final timing = _extractTiming(prepared, peakIdx);
    final startTime = timing.$1;
    final peakTime = timing.$2;

    // --- Raw / per-axis features ---
    final raw = _extractRawFeatures(prepared, winStart, winEnd, peakIdx);

    // --- v2 classification features ---
    final eulerXRange = _rangeSlice(frame.eulerX, winStart, winEnd);
    final gyroZRange = _rangeSlice(frame.gyroZ, winStart, winEnd);
    final gyroXRange = _rangeSlice(frame.gyroX, winStart, winEnd);

    // --- Classification ---
    final classResult =
        _classifyPunchType(eulerXRange, gyroZRange, gyroXRange);
    final punchType = classResult.$1;
    final typeConf = classResult.$2;

    // --- Impact detection ---
    final impactFeatures =
        _extractImpactFeatures(prepared.linAccMag, peakIdx);
    final impactScore = _computeImpactScore(impactFeatures);
    final isImpact = impactScore >= config.impactScoreThreshold;

    return Punch(
      hand: hand,
      peakIndex: peakIdx,
      startTime: _round(startTime, 3),
      peakTime: _round(peakTime, 3),
      punchType: punchType,
      typeConfidence: _round(typeConf, 2),
      isImpact: isImpact,
      impactScore: _round(impactScore, 3),
      peakAcceleration: _round(raw.peakAcc, 2),
      retractionAcceleration: _round(raw.retractionAcc, 2),
      eulerXRange: _round(eulerXRange, 1),
      gyroZRange: _round(gyroZRange, 1),
      gyroXRange: _round(gyroXRange, 1),
      accZMax: _round(raw.accZMax, 2),
      accXMax: _round(raw.accXMax, 2),
      accXMin: _round(raw.accXMin, 2),
      accYMax: _round(raw.accYMax, 2),
      gyroYPeak: _round(raw.gyroYPeak, 1),
      asymmetry: _round(impactFeatures.asymmetry, 2),
      normalizedFallRate: _round(impactFeatures.normFallRate, 3),
      timeToBaselineMs: _round(impactFeatures.timeToBaselineMs, 1),
      normalizedOscillation: _round(impactFeatures.normOscillation, 4),
    );
  }

  // ====================================================================
  // INTERNAL: Timing
  // ====================================================================

  (double, double) _extractTiming(_PreparedFrame prepared, int peakIdx) {
    final frame = prepared.frame;
    final threshold = config.startDetectionThreshold;

    var startIdx = peakIdx;
    while (startIdx > 0 && prepared.accMag[startIdx] > threshold) {
      startIdx--;
    }

    return (frame.timestamp[startIdx], frame.timestamp[peakIdx]);
  }

  // ====================================================================
  // INTERNAL: Raw Feature Extraction
  // ====================================================================

  _RawFeatures _extractRawFeatures(
      _PreparedFrame prepared, int winStart, int winEnd, int peakIdx) {
    final frame = prepared.frame;
    final n = frame.length;

    final peakAcc = prepared.accMag[peakIdx];

    final accZMax = _maxSlice(frame.accZ, winStart, winEnd);
    final accXMax = _maxSlice(frame.accX, winStart, winEnd);
    final accXMin = _minSlice(frame.accX, winStart, winEnd);
    final accYMax = _maxSlice(frame.accY, winStart, winEnd);
    final gyroYPeak =
        _maxAbsSlice(frame.gyroY, winStart, winEnd);

    // Retraction acceleration (20-80 samples after peak)
    final retractStart = min(n - 1, peakIdx + 20);
    final retractEnd = min(n - 1, peakIdx + 80);
    final retractionAcc = retractStart < retractEnd
        ? _maxSlice(prepared.accMag, retractStart, retractEnd)
        : 0.0;

    return _RawFeatures(
      peakAcc: peakAcc,
      accZMax: accZMax,
      accXMax: accXMax,
      accXMin: accXMin,
      accYMax: accYMax,
      gyroYPeak: gyroYPeak,
      retractionAcc: retractionAcc,
    );
  }

  // ====================================================================
  // INTERNAL: Punch Type Classification (v2 optimized)
  // ====================================================================

  /// Decision tree:
  ///   1. JAB:      GyroZ > 475 AND EulerX < 80°
  ///   2. UPPERCUT: GyroZ < 275 AND GyroX > 700
  ///   3. UPPERCUT: EulerX > 300° (fallback)
  ///   4. HOOK:     Default
  (String, double) _classifyPunchType(
      double eulerXRange, double gyroZRange, double gyroXRange) {
    final cfg = config;

    // RULE 1: JAB — high wrist snap, low rotation
    if (gyroZRange > cfg.jabGyroZMin && eulerXRange < cfg.jabEulerMax) {
      final gyroConf =
          min(1.0, (gyroZRange - cfg.jabGyroZMin) / 200.0);
      final eulerConf = 1.0 - (eulerXRange / cfg.jabEulerMax);
      final conf = 0.6 + 0.4 * (gyroConf + eulerConf) / 2.0;
      return ('Jab', min(1.0, conf));
    }

    // RULE 2: UPPERCUT — low wrist snap, high arm rotation
    if (gyroZRange < cfg.uppercutGyroZMax &&
        gyroXRange > cfg.uppercutGyroXMin) {
      final gzConf = 1.0 - (gyroZRange / cfg.uppercutGyroZMax);
      final gxConf =
          min(1.0, (gyroXRange - cfg.uppercutGyroXMin) / 300.0);
      final conf = 0.6 + 0.4 * (gzConf + gxConf) / 2.0;
      return ('Uppercut', min(1.0, conf));
    }

    // RULE 3: UPPERCUT — very high EulerX (fallback)
    if (eulerXRange > cfg.uppercutEulerMin) {
      final conf = 0.6 +
          0.3 * min(1.0, (eulerXRange - cfg.uppercutEulerMin) / 60.0);
      return ('Uppercut', min(1.0, conf));
    }

    // RULE 4: HOOK — default
    var conf = 0.5;
    if (eulerXRange > 100 && eulerXRange < 250) conf = 0.6;
    if (gyroZRange > 350 && gyroZRange < 550) conf += 0.1;
    return ('Hook', min(1.0, conf));
  }

  // ====================================================================
  // INTERNAL: Impact Detection
  // ====================================================================

  _ImpactFeatures _extractImpactFeatures(List<double> acc, int peakIdx) {
    final defaults = _ImpactFeatures(
      asymmetry: 1.0,
      normFallRate: 0.0,
      timeToBaselineMs: 300.0,
      normOscillation: 0.0,
    );

    final window = _impactWindowSamples ~/ 2;
    final oscSamples = _oscillationSamples;
    final n = acc.length;

    if (peakIdx < window || peakIdx >= n - window) return defaults;

    final winStart = peakIdx - window;
    final winEnd = peakIdx + window;
    final peakLocal = window; // local index of peak within window
    final peakVal = acc[peakIdx];

    if (peakVal < 0.5) return defaults;

    // --- ASYMMETRY ---
    final threshold50 = peakVal * 0.5;
    // Find last index in pre-peak where value < threshold50
    int riseTime = peakLocal;
    for (var i = peakLocal - 1; i >= 0; i--) {
      if (acc[winStart + i] < threshold50) {
        riseTime = peakLocal - i;
        break;
      }
    }
    // Find first index in post-peak where value < threshold50
    int fallTime = winEnd - peakIdx; // default = rest of window
    for (var i = 0; i < winEnd - peakIdx; i++) {
      if (acc[peakIdx + i] < threshold50) {
        fallTime = i;
        break;
      }
    }
    final asymmetry = riseTime > 0 ? fallTime / riseTime : 1.0;

    // --- NORMALIZED FALL RATE ---
    double normFallRate = 0.0;
    if (peakIdx + oscSamples < n) {
      final accAfter = acc[peakIdx + oscSamples];
      normFallRate = (peakVal - accAfter) / peakVal;
    }

    // --- TIME TO BASELINE ---
    final threshold25 = peakVal * 0.25;
    double timeToBaselineMs = 300.0;
    for (var i = 0; i < winEnd - peakIdx; i++) {
      if (acc[peakIdx + i] < threshold25) {
        timeToBaselineMs = i * _samplePeriod * 1000.0;
        break;
      }
    }

    // --- NORMALIZED OSCILLATION ---
    double normOscillation = 0.0;
    final postOscEnd = min(peakIdx + oscSamples, n);
    final postOscLen = postOscEnd - peakIdx;
    if (postOscLen >= 3) {
      final diffs = List<double>.generate(
        postOscLen - 1,
        (i) => acc[peakIdx + i + 1] - acc[peakIdx + i],
      );
      normOscillation = _stdDev(diffs) / peakVal;
    }

    return _ImpactFeatures(
      asymmetry: asymmetry,
      normFallRate: normFallRate,
      timeToBaselineMs: timeToBaselineMs,
      normOscillation: normOscillation,
    );
  }

  double _computeImpactScore(_ImpactFeatures features) {
    final cfg = config;

    double sigmoid(double x) => 1.0 / (1.0 + exp(-x));

    final sAsym = sigmoid(
        -(features.asymmetry - cfg.asymmetryThreshold) * 2.0);
    final sFall = sigmoid(
        (features.normFallRate - cfg.fallRateThreshold) * 10.0);
    final sBase = sigmoid(
        -(features.timeToBaselineMs - cfg.timeToBaselineThresholdMs) *
            0.05);
    final sOsc = sigmoid(
        (features.normOscillation - cfg.oscillationThreshold) * 50.0);

    final totalW = cfg.weightAsymmetry +
        cfg.weightFallRate +
        cfg.weightBaseline +
        cfg.weightOscillation;

    return (cfg.weightAsymmetry * sAsym +
            cfg.weightFallRate * sFall +
            cfg.weightBaseline * sBase +
            cfg.weightOscillation * sOsc) /
        totalW;
  }

  // ====================================================================
  // HELPERS
  // ====================================================================

  /// Centered rolling mean (mirrors pandas rolling(center=True).mean()).
  List<double> _rollingMean(List<double> data, int window) {
    final n = data.length;
    final half = window ~/ 2;
    return List<double>.generate(n, (i) {
      final start = max(0, i - half);
      final end = min(n, i + half + 1);
      double sum = 0;
      for (var j = start; j < end; j++) {
        sum += data[j];
      }
      return sum / (end - start);
    });
  }

  double _rangeSlice(List<double> data, int start, int end) {
    double mn = double.infinity, mx = double.negativeInfinity;
    for (var i = start; i < end; i++) {
      if (data[i] < mn) mn = data[i];
      if (data[i] > mx) mx = data[i];
    }
    return mx - mn;
  }

  double _maxSlice(List<double> data, int start, int end) {
    double mx = double.negativeInfinity;
    for (var i = start; i < end; i++) {
      if (data[i] > mx) mx = data[i];
    }
    return mx;
  }

  double _minSlice(List<double> data, int start, int end) {
    double mn = double.infinity;
    for (var i = start; i < end; i++) {
      if (data[i] < mn) mn = data[i];
    }
    return mn;
  }

  double _maxAbsSlice(List<double> data, int start, int end) {
    double mx = 0;
    for (var i = start; i < end; i++) {
      final v = data[i].abs();
      if (v > mx) mx = v;
    }
    return mx;
  }

  double _mean(Iterable<double> values) {
    final list = values.toList();
    if (list.isEmpty) return 0;
    return list.reduce((a, b) => a + b) / list.length;
  }

  double _stdDev(List<double> values) {
    if (values.length < 2) return 0;
    final m = _mean(values);
    final variance =
        values.map((v) => (v - m) * (v - m)).reduce((a, b) => a + b) /
            values.length;
    return sqrt(variance);
  }

  double _round(double v, int decimals) {
    final factor = pow(10, decimals).toDouble();
    return (v * factor).roundToDouble() / factor;
  }
}

// ============================================================================
// INTERNAL HELPER TYPES
// ============================================================================

class _PreparedFrame {
  final SensorFrame frame;
  final List<double> accMag;
  final List<double> linAccMag;
  final List<double> accMagSmooth;

  _PreparedFrame({
    required this.frame,
    required this.accMag,
    required this.linAccMag,
    required this.accMagSmooth,
  });
}

class _RawFeatures {
  final double peakAcc;
  final double accZMax;
  final double accXMax;
  final double accXMin;
  final double accYMax;
  final double gyroYPeak;
  final double retractionAcc;

  _RawFeatures({
    required this.peakAcc,
    required this.accZMax,
    required this.accXMax,
    required this.accXMin,
    required this.accYMax,
    required this.gyroYPeak,
    required this.retractionAcc,
  });
}

class _ImpactFeatures {
  final double asymmetry;
  final double normFallRate;
  final double timeToBaselineMs;
  final double normOscillation;

  _ImpactFeatures({
    required this.asymmetry,
    required this.normFallRate,
    required this.timeToBaselineMs,
    required this.normOscillation,
  });
}
