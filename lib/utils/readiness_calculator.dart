// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

// Readiness calculator: 1:1 port of the provided AWS Lambda (Python 3.13) into Dart (no external deps)
// Location: lib/utils/readiness_calculator.dart

import 'dart:math' as math;

class ReadinessCalculator {
  // ---------------------------
  // Config / Weights
  // ---------------------------
  static const Map<String, double> EXTERNAL_WEIGHTS = {
    "dist": 0.1, // totalDistance
    "hsr": 0.6, // highSpeedRunningAbs
    "hmld": 0.002 // hmld
  };
  static const Map<String, double> TYPE_WEIGHTS = {
    "N": 1.4,
    "M": 0.9,
    "Mixed": 1.0,
    "Rest": 1.0,
  };
  static const Map<String, double> FINAL_WEIGHTS = {
    "F_ACWR": 0.25,
    "F_ASR": 0.20,
    "F_MONO": 0.15,
    "Recovery": 0.20,
    "FFScore": 0.20,
  };

  // Fitness–Fatigue params
  static const double TAU_FIT = 30.0;
  static const double TAU_FAT = 6.0;
  static const double K1 = 1.0;
  static const double K2 = 2.0;

  // ---------------------------
  // Public API (1:1 with Python signatures)
  // ---------------------------
  static Map<String, dynamic> readinessFromEvent(Map<String, dynamic> event) {
    final String? athlete = event["athlete"] as String?;
    final List<dynamic> sessionsDyn = (event["sessions"] as List?) ?? const [];
    final String filterDrillTitle = (event["filter_drill_title"] as String?) ?? "Entire Session";
    final bool generatePseudoRpe = (event["generate_pseudo_rpe"] as bool?) ?? true;
    final int? seed = (event["seed"] is int) ? event["seed"] as int : 42;

    if (sessionsDyn.isEmpty) {
      return {"error": "No sessions provided."};
    }

    final sessions = sessionsDyn.map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map)).toList();

    try {
      return calculateReadinessTimeline(
        sessions: sessions,
        athlete: athlete,
        filterDrillTitle: filterDrillTitle,
        generatePseudoRpe: generatePseudoRpe,
        seed: seed,
      );
    } catch (e) {
      return {"error": e.toString()};
    }
  }

  static Map<String, dynamic> calculateReadinessTimeline({
    required List<Map<String, dynamic>> sessions,
    String? athlete,
    String filterDrillTitle = "Entire Session",
    bool generatePseudoRpe = true,
    int? seed = 42,
  }) {
    final List<String> warnings = [];

    // Filter by athlete & drill, parse dates
    final List<Map<String, dynamic>> filtered = [];
    for (final s in sessions) {
      if (athlete != null && athlete.isNotEmpty) {
        if ((s["playerName"] as String?) != athlete) continue;
      }
      if (filterDrillTitle.isNotEmpty) {
        if ((s["drillTitle"] as String?) != filterDrillTitle) continue;
      }
      final DateTime d = _parseDate(s["sessionDate"]);
      final double totalDistance = _toDouble(s["totalDistance"]) ?? 0.0;
      final double hsr = _toDouble(s["highSpeedRunningAbs"]) ?? 0.0;
      final double hmld = _toDouble(s["hmld"]) ?? 0.0;
      final double hrLoad = _toDouble(s["hrLoad"]) ?? 0.0;
      double? durationMin = _toDouble(s["duration_min"]);
      durationMin = _parseDurationMinutes(s["totalTime"], durationMin);
      final double? sRPE = _toDouble(s["sRPE"]);

      filtered.add({
        "date": d,
        "hrLoad": hrLoad,
        "duration_min": durationMin,
        "sRPE": sRPE,
        "totalDistance": totalDistance,
        "highSpeedRunningAbs": hsr,
        "hmld": hmld,
      });
    }

    if (filtered.isEmpty) {
      return {"error": "No matching sessions after filtering athlete/drillTitle."};
    }

    // Aggregate by date (sum loads; average sRPE if multiple)
    final Map<DateTime, Map<String, dynamic>> byDate = {};
    for (final r in filtered) {
      final DateTime d = r["date"] as DateTime;
      byDate.putIfAbsent(d, () => {
            "date": d,
            "hrLoad": 0.0,
            "duration_min": 0.0,
            "sRPEs": <double>[],
            "totalDistance": 0.0,
            "highSpeedRunningAbs": 0.0,
            "hmld": 0.0,
          });
      final agg = byDate[d]!;
      agg["hrLoad"] = (agg["hrLoad"] as double) + (r["hrLoad"] as double);
      agg["duration_min"] = (agg["duration_min"] as double) + (r["duration_min"] as double);
      if (r["sRPE"] != null) {
        (agg["sRPEs"] as List<double>).add(r["sRPE"] as double);
      }
      agg["totalDistance"] = (agg["totalDistance"] as double) + (r["totalDistance"] as double);
      agg["highSpeedRunningAbs"] = (agg["highSpeedRunningAbs"] as double) + (r["highSpeedRunningAbs"] as double);
      agg["hmld"] = (agg["hmld"] as double) + (r["hmld"] as double);
    }

    final List<DateTime> allDates = _ensureRestDays(byDate.keys.toList(), byDate);
    allDates.sort();

    final List<Map<String, dynamic>> timeline = [];

    for (final d in allDates) {
      final row = byDate[d]!;
      final bool isRest = (row["is_rest_day"] as bool?) ?? false;

      // sRPE: avg if provided else pseudo for non-rest, else 0
      double sRPE;
      final List<double> sRPEs = (row["sRPEs"] as List?)?.cast<double>() ?? const [];
      if (sRPEs.isNotEmpty) {
        sRPE = sRPEs.reduce((a, b) => a + b) / sRPEs.length;
      } else {
        if (!isRest && generatePseudoRpe) {
          final combinedSeed = (seed ?? 0) + int.parse(_yyyymmdd(d));
          final rnd = math.Random(combinedSeed);
          sRPE = (rnd.nextInt(6) + 5).toDouble(); // 5..10 inclusive
          warnings.add("Pseudo sRPE used on ${d.toIso8601String().split('T').first} (5..10).");
        } else {
          sRPE = 0.0;
        }
      }

      final double durationMin = (row["duration_min"] as double?) ?? 0.0;
      final double subjectiveLoad = sRPE * (isRest ? 0.0 : durationMin);

      // session type & weighting
      final stype = isRest
          ? "Rest"
          : _classifySession(
              row["totalDistance"] as double,
              row["highSpeedRunningAbs"] as double,
              row["hmld"] as double,
            );
      final typeWeight = TYPE_WEIGHTS[stype] ?? 1.0;

      final external = (EXTERNAL_WEIGHTS["dist"]! * (row["totalDistance"] as double) +
          EXTERNAL_WEIGHTS["hsr"]! * (row["highSpeedRunningAbs"] as double) +
          EXTERNAL_WEIGHTS["hmld"]! * (row["hmld"] as double));
      final internal = (isRest ? 0.0 : (row["hrLoad"] as double)) + subjectiveLoad;
      final L = (external + internal) * typeWeight;

      timeline.add({
        "date": d,
        "is_rest_day": isRest,
        "sessionType": stype,
        "sRPE": sRPE,
        "duration_min": durationMin,
        "subjective_load": subjectiveLoad,
        "hrLoad": isRest ? 0.0 : (row["hrLoad"] as double),
        "totalDistance": row["totalDistance"],
        "highSpeedRunningAbs": row["highSpeedRunningAbs"],
        "hmld": row["hmld"],
        "external": external,
        "L": L,
      });
    }

    // Rolling metrics
    final Ls = timeline.map<double>((t) => t["L"] as double).toList();
    final A = _rollingMean(Ls, 7);
    final B = _rollingMean(Ls, 14);
    final C = _rollingMean(Ls, 28);
    final ACWR = _ratioSeries(A, C);
    final ASR = _ratioSeries(A, B);
    final Monotony = _computeMonotony(Ls);

    // Recovery proxy: hrLoad inverse z over 21 days
    final hrSeries = timeline.map<double?>((t) {
      final v = t["hrLoad"] as double;
      return v != 0.0 ? v : null;
    }).toList();
    final zHr = _zscoreSeries(hrSeries, 21);
    final Recovery = zHr.map<double?>((z) => z == null ? null : _sigmoid(-(z))).toList();

    // Fitness–Fatigue
    final ff = _fitnessFatigue(Ls, TAU_FIT, TAU_FAT, K1, K2);
    final FFScore = ff["FFScore"] as List<double?>;

    // Scaled components
    final F_ACWR = ACWR.map<double?>((x) => x == null ? null : _uShapeRatio(x, 1.0, 0.3)).toList();
    final F_ASR = ASR.map<double?>((x) => x == null ? null : _uShapeRatio(x, 1.0, 0.2)).toList();
    final F_MONO = Monotony.map<double?>((x) => _fMonotony(x)).toList();

    // Final readiness (weighted by available components)
    final List<double?> readiness = [];
    for (int i = 0; i < timeline.length; i++) {
      final Map<String, double?> parts = {
        "F_ACWR": F_ACWR[i],
        "F_ASR": F_ASR[i],
        "F_MONO": F_MONO[i],
        "Recovery": Recovery[i],
        "FFScore": FFScore[i],
      };
      double num = 0.0;
      double den = 0.0;
      FINAL_WEIGHTS.forEach((k, w) {
        final v = parts[k];
        if (v != null) {
          num += w * v;
          den += w;
        }
      });
      readiness.add(den > 0 ? 100.0 * num / den : null);
    }

    // Attach back to timeline rows
    for (int i = 0; i < timeline.length; i++) {
      final t = timeline[i];
      t.addAll({
        "A": A[i],
        "B": B[i],
        "C": C[i],
        "ACWR": ACWR[i],
        "ASR": ASR[i],
        "Monotony": Monotony[i],
        "F_ACWR": F_ACWR[i],
        "F_ASR": F_ASR[i],
        "F_MONO": F_MONO[i],
        "Recovery": Recovery[i],
        "FFScore": FFScore[i],
        "Readiness": readiness[i],
      });
    }

    // ---------------------------
    // Gauges (7 values, 0–100): TL, HR Load, Physical Load, Monotony, Strain, ASW, ACWR
    // ---------------------------
    double? _clip100(double? x) {
      if (x == null) return null;
      if (x < 0) return 0;
      if (x > 100) return 100;
      return x;
    }

    final int iLast = timeline.length - 1;
    final double L_last = Ls[iLast];
    final double C_last = C[iLast];
    final double trainingLoadPct = (_uShapeRatio(L_last / (C_last + 1e-6), 1.0, 0.3) ?? 0.0) * 100.0;

    double? hrPct;
    {
      final List<double> hrNonZero = [];
      for (int i = iLast; i >= 0 && hrNonZero.length < 7; i--) {
        final double v = timeline[i]["hrLoad"] as double;
        if (v > 0) hrNonZero.add(v);
      }
      if (hrNonZero.isNotEmpty) {
        final double hrLast = (timeline[iLast]["hrLoad"] as double) > 0 ? (timeline[iLast]["hrLoad"] as double) : hrNonZero.first;
        final double baseHr = hrNonZero.reduce((a, b) => a + b) / hrNonZero.length;
        hrPct = (_uShapeRatio(hrLast / (baseHr + 1e-6), 1.0, 0.3) ?? 0.0) * 100.0;
      } else {
        hrPct = null;
      }
    }

    double? physPct;
    {
      final List<double> extNonZero = [];
      for (int i = iLast; i >= 0 && extNonZero.length < 7; i--) {
        final double v = (timeline[i]["external"] as double? ) ?? 0.0;
        if (v > 0) extNonZero.add(v);
      }
      if (extNonZero.isNotEmpty) {
        double extLast = (timeline[iLast]["external"] as double? ) ?? 0.0;
        if (extLast == 0.0) extLast = extNonZero.first;
        final double baseExt = extNonZero.reduce((a, b) => a + b) / extNonZero.length;
        physPct = (_uShapeRatio(extLast / (baseExt + 1e-6), 1.0, 0.3) ?? 0.0) * 100.0;
      } else {
        physPct = null;
      }
    }

    final double? monoPct = F_MONO[iLast] == null ? null : (F_MONO[iLast]! * 100.0);

    double? strainPct;
    {
      final int start7 = math.max(0, iLast - 6);
      double sum7 = 0.0;
      for (int i = start7; i <= iLast; i++) sum7 += Ls[i];
      final double? monoRaw = Monotony[iLast];
      if (monoRaw != null) {
        final double currentStrain = sum7 * monoRaw;
        final int start28 = math.max(0, iLast - 27);
        final List<double> strains = [];
        for (int j = start28; j <= iLast; j++) {
          final double s7 = _windowSum(Ls, math.max(0, j - 6), j);
          final double? mRaw = Monotony[j];
          if (mRaw != null) strains.add(s7 * mRaw);
        }
        if (strains.isNotEmpty) {
          final double baseStrain = strains.reduce((a, b) => a + b) / strains.length;
          strainPct = (_uShapeRatio(currentStrain / (baseStrain + 1e-6), 1.0, 0.3) ?? 0.0) * 100.0;
        } else {
          strainPct = null;
        }
      } else {
        strainPct = null;
      }
    }

    final double? aswPct = F_ASR[iLast] == null ? null : (F_ASR[iLast]! * 100.0);
    final double? acwrPct = F_ACWR[iLast] == null ? null : (F_ACWR[iLast]! * 100.0);

    final List<double?> chartValues = [
      _clip100(trainingLoadPct),
      _clip100(hrPct),
      _clip100(physPct),
      _clip100(monoPct),
      _clip100(strainPct),
      _clip100(aswPct),
      _clip100(acwrPct),
    ];

    final latest = timeline.last;
    final latestDateStr = (latest["date"] as DateTime).toIso8601String().split('T').first;

    // Build result
    final Map<String, dynamic> result = {
      "athlete": athlete,
      "latest_date": latestDateStr,
      "readiness": latest["Readiness"] == null ? null : _round(latest["Readiness"] as double, 1),
      "components": {
        "F_ACWR": latest["F_ACWR"] == null ? null : _round((latest["F_ACWR"] as double) * 100, 1),
        "F_ASR": latest["F_ASR"] == null ? null : _round((latest["F_ASR"] as double) * 100, 1),
        "F_MONO": latest["F_MONO"] == null ? null : _round((latest["F_MONO"] as double) * 100, 1),
        "Recovery": latest["Recovery"] == null ? null : _round((latest["Recovery"] as double) * 100, 1),
        "FFScore": latest["FFScore"] == null ? null : _round((latest["FFScore"] as double) * 100, 1),
      },
      "raw": {
        "A": _round(A.last, 2),
        "B": _round(B.last, 2),
        "C": _round(C.last, 2),
        "ACWR": ACWR.last == null ? null : _round(ACWR.last!, 2),
        "ASR": ASR.last == null ? null : _round(ASR.last!, 2),
        "Monotony": Monotony.last == null ? null : _round(Monotony.last!, 2),
      },
      "warnings": warnings.toSet().toList()..sort(),
      "chart_labels": const [
        "Training Load",
        "Heart Rate Load",
        "Physical Load",
        "Monotony",
        "Strain",
        "ASW",
        "ACWR",
      ],
      "chart_values": chartValues,
      "timeline": [
        for (final t in timeline)
          {
            "date": (t["date"] as DateTime).toIso8601String().split('T').first,
            "is_rest_day": t["is_rest_day"],
            "sessionType": t["sessionType"],
            "Readiness": t["Readiness"] == null ? null : _round(t["Readiness"] as double, 1),
            "F_ACWR": t["F_ACWR"] == null ? null : _round((t["F_ACWR"] as double) * 100, 1),
            "F_ASR": t["F_ASR"] == null ? null : _round((t["F_ASR"] as double) * 100, 1),
            "F_MONO": t["F_MONO"] == null ? null : _round((t["F_MONO"] as double) * 100, 1),
            "Recovery": t["Recovery"] == null ? null : _round((t["Recovery"] as double) * 100, 1),
            "FFScore": t["FFScore"] == null ? null : _round((t["FFScore"] as double) * 100, 1),
            "A": t["A"] == null ? null : _round(t["A"] as double, 1),
            "B": t["B"] == null ? null : _round(t["B"] as double, 1),
            "C": t["C"] == null ? null : _round(t["C"] as double, 1),
            "ACWR": t["ACWR"] == null ? null : _round(t["ACWR"] as double, 2),
            "ASR": t["ASR"] == null ? null : _round(t["ASR"] as double, 2),
            "Monotony": t["Monotony"] == null ? null : _round(t["Monotony"] as double, 2),
            "external": _round(t["external"] as double, 2),
            "L": _round(t["L"] as double, 2),
          }
      ],
    };

    return result;
  }

  // ---------------------------
  // Utilities
  // ---------------------------
  static DateTime _parseDate(dynamic dstr) {
    final s = (dstr ?? "").toString().trim();
    // Simple manual parse to avoid intl dependency
    DateTime? tryParseDdMMyyyy(String x) {
      final parts = x.split('/');
      if (parts.length != 3) return null;
      final d = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (d == null || m == null || y == null) return null;
      return DateTime(y, m, d);
    }

    DateTime? tryParseYyyyMmDd(String x) {
      final p = x.split('T').first; // handle ISO-like strings
      final parts = p.split('-');
      if (parts.length != 3) return null;
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (d == null || m == null || y == null) return null;
      return DateTime(y, m, d);
    }

    final a = tryParseDdMMyyyy(s);
    if (a != null) return a;
    final b = tryParseYyyyMmDd(s);
    if (b != null) return b;

    // ISO-ish fallback (e.g., 2025-09-25T00:00:00)
    try {
      final iso = s.substring(0, math.min(10, s.length));
      return DateTime.parse(iso);
    } catch (_) {
      throw ArgumentError('Unparseable sessionDate: $dstr');
    }
  }

  static double _parseDurationMinutes(dynamic totalTime, double? durationMin) {
    if (durationMin != null) {
      return durationMin;
    }
    if (totalTime == null || totalTime.toString().isEmpty) {
      return 0.0;
    }
    final parts = totalTime.toString().split(":");
    if (parts.length != 3) {
      return 0.0;
    }
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final s = int.tryParse(parts[2]) ?? 0;
    return h * 60 + m + s / 60.0;
  }

  static String _classifySession(double totalDistance, double hsr, double hmld) {
    if ((hsr >= 0.5) || (hmld >= 100)) return "N";
    if ((totalDistance >= 4.0) && (hsr < 0.3)) return "M";
    return "Mixed";
  }

  static double? _uShapeRatio(double? ratio, [double center = 1.0, double halfwidth = 0.3]) {
    if (ratio == null) return null;
    return math.max(0.0, 1.0 - (ratio - center).abs() / halfwidth);
  }

  static double? _clip01(double? x) {
    if (x == null) return null;
    if (x > 1.0) return 1.0;
    if (x < 0.0) return 0.0;
    return x;
  }

  static double? _safePstdev(List<double?> vals) {
    final xs = vals.where((v) => v != null).cast<double>().toList();
    final n = xs.length;
    if (n == 0) return null;
    if (n == 1) return 0.0;
    final mu = xs.reduce((a, b) => a + b) / n;
    final varSum = xs.map((x) => (x - mu) * (x - mu)).reduce((a, b) => a + b) / n;
    return math.sqrt(varSum);
  }

  static double _sigmoid(double x, [double k = 0.75]) {
    return 1.0 / (1.0 + math.exp(-k * x));
  }

  static List<double?> _zscoreSeries(List<double?> x, int window) {
    final List<double?> z = [];
    for (int i = 0; i < x.length; i++) {
      final start = math.max(0, i - window + 1);
      final windowVals = x.sublist(start, i + 1).where((v) => v != null).cast<double>().toList();
      final minCount = math.max(5, (window / 4).floor());
      if (windowVals.length < minCount) {
        z.add(null);
        continue;
      }
      final mu = (windowVals.isEmpty) ? 0.0 : (windowVals.reduce((a, b) => a + b) / windowVals.length);
      final sd = _safePstdev(windowVals.cast<double?>()) ?? 0.0;
      final denom = sd > 1e-6 ? sd : 1.0;
      final xi = x[i] ?? 0.0;
      z.add((xi - mu) / denom);
    }
    return z;
  }

  static List<double> _expKernel(double tau, int length) {
    return List.generate(length, (i) => math.exp(-i / tau));
  }

  static Map<String, List<double?>> _fitnessFatigue(List<double> L, double tauFit, double tauFat, double k1, double k2) {
    final T = L.length;
    final horizon = math.min(T, 120);
    final kfit = _expKernel(tauFit, horizon);
    final kfat = _expKernel(tauFat, horizon);
    final List<double> Fitness = [];
    final List<double> Fatigue = [];
    final List<double> P = [];

    for (int t = 0; t < T; t++) {
      double sFit = 0.0;
      double sFat = 0.0;
      for (int i = 0; i < horizon; i++) {
        final ti = t - i;
        if (ti < 0) break;
        final val = L[ti];
        sFit += val * kfit[i];
        sFat += val * kfat[i];
      }
      Fitness.add(k1 * sFit);
      Fatigue.add(k2 * sFat);
      P.add(Fitness.last - Fatigue.last);
    }

    final List<double?> FF = [];
    for (int i = 0; i < T; i++) {
      final start = math.max(0, i - 28 + 1);
      final windowVals = P.sublist(start, i + 1);
      if (windowVals.length < 7) {
        FF.add(null);
        continue;
      }
      final mu = windowVals.reduce((a, b) => a + b) / windowVals.length;
      // population stdev
      final n = windowVals.length;
      final varSum = windowVals.map((x) => (x - mu) * (x - mu)).reduce((a, b) => a + b) / n;
      final sd = math.sqrt(varSum);
      final denom = sd > 1e-6 ? sd : 1.0;
      final z = (P[i] - mu) / denom;
      FF.add(_sigmoid(z));
    }

    return {"Fitness": Fitness, "Fatigue": Fatigue, "P": P, "FFScore": FF};
  }

  static List<DateTime> _ensureRestDays(List<DateTime> dates, Map<DateTime, Map<String, dynamic>> rowsByDate) {
    if (dates.isEmpty) return [];
    DateTime d0 = dates.reduce((a, b) => a.isBefore(b) ? a : b);
    DateTime d1 = dates.reduce((a, b) => a.isAfter(b) ? a : b);
    final out = <DateTime>[];
    DateTime d = DateTime(d0.year, d0.month, d0.day);

    while (!d.isAfter(d1)) {
      rowsByDate.putIfAbsent(d, () => {"is_rest_day": true});
      out.add(d);
      d = d.add(const Duration(days: 1));
    }
    return out;
  }

  static List<double?> _computeMonotony(List<double> L) {
    final M = <double?>[];
    for (int i = 0; i < L.length; i++) {
      final start = math.max(0, i - 7 + 1);
      final window = L.sublist(start, i + 1);
      if (window.length < 2) {
        M.add(null);
        continue;
      }
      final m = window.reduce((a, b) => a + b) / window.length;
      // population stdev
      final n = window.length;
      final varSum = window.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) / n;
      final sd = math.sqrt(varSum);
      final denom = sd > 1e-6 ? sd : 1.0;
      M.add(m / denom);
    }
    return M;
  }

  static double? _fMonotony(double? mono) {
    if (mono == null) return null;
    // Ideal <= ~1.2; penalize higher uniformity
    return _clip01(1.0 - (mono - 1.2) / 0.8);
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    try {
      return double.parse(v.toString().trim());
    } catch (_) {
      return null;
    }
  }

  static List<double> _rollingMean(List<double> series, int window) {
    final out = <double>[];
    for (int i = 0; i < series.length; i++) {
      final start = math.max(0, i - window + 1);
      final segment = series.sublist(start, i + 1);
      out.add(segment.reduce((a, b) => a + b) / segment.length);
    }
    return out;
  }

  static List<double?> _ratioSeries(List<double> num, List<double> den) {
    final out = <double?>[];
    for (int i = 0; i < num.length; i++) {
      final a = num[i];
      final b = den[i];
      out.add(a / (b + 1e-6));
    }
    return out;
  }

  static double _round(double x, int decimals) {
    final p = math.pow(10, decimals).toDouble();
    return (x * p).roundToDouble() / p;
  }

  static String _yyyymmdd(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final da = d.day.toString().padLeft(2, '0');
    return "$y$m$da";
  }

  static double _windowSum(List<double> x, int start, int endInclusive) {
    double s = 0.0;
    for (int i = start; i <= endInclusive; i++) {
      s += x[i];
    }
    return s;
  }
}
