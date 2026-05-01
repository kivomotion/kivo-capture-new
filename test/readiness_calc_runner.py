#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Run readiness calculation on a CSV file.
Usage:
  python test/readiness_calc_runner.py <path-to-csv> [--athlete <name>] [--drill "Entire Session"]

CSV must include columns:
- sessionDate, playerName, drillTitle, hrLoad, sRPE, duration_min, totalTime, totalDistance, highSpeedRunningAbs, hmld
"""

from __future__ import annotations

import sys
import csv
from datetime import datetime, timedelta, date
import math
import random
from typing import List, Dict, Any, Optional

# ---------------------------
# Config / Weights
# ---------------------------
EXTERNAL_WEIGHTS = {
    "dist": 0.1,
    "hsr": 0.6,
    "hmld": 0.002
}
TYPE_WEIGHTS = {"N": 1.4, "M": 0.9, "Mixed": 1.0, "Rest": 1.0}
FINAL_WEIGHTS = {"F_ACWR": 0.25, "F_ASR": 0.20, "F_MONO": 0.15, "Recovery": 0.20, "FFScore": 0.20}

# Fitness–Fatigue params
TAU_FIT = 30.0
TAU_FAT = 6.0
K1 = 1.0
K2 = 2.0

# ---------------------------
# Utilities
# ---------------------------
def parse_date(dstr: str) -> date:
    s = (dstr or "").strip()
    for fmt in ("%d/%m/%Y", "%Y-%m-%d"):
        try:
            return datetime.strptime(s, fmt).date()
        except ValueError:
            continue
    try:
        return datetime.fromisoformat(s[:10]).date()
    except Exception as e:
        raise ValueError(f"Unparseable sessionDate: {dstr}") from e

def parse_duration_minutes(total_time: Optional[str], duration_min: Optional[float]) -> float:
    if duration_min is not None:
        try:
            return float(duration_min)
        except Exception:
            pass
    if not total_time:
        return 0.0
    parts = str(total_time).split(":")
    if len(parts) != 3:
        return 0.0
    h, m, s = (int(parts[0]), int(parts[1]), int(parts[2]))
    return h*60 + m + s/60.0

def classify_session(total_distance: float, hsr: float, hmld: float) -> str:
    if (hsr is not None and hsr >= 0.5) or (hmld is not None and hmld >= 100):
        return "N"
    if (total_distance is not None and total_distance >= 4.0) and (hsr is None or hsr < 0.3):
        return "M"
    return "Mixed"

def u_shape_ratio(ratio: Optional[float], center=1.0, halfwidth=0.3) -> Optional[float]:
    if ratio is None:
        return None
    return max(0.0, 1.0 - abs(ratio - center)/halfwidth)

def clip01(x: Optional[float]) -> Optional[float]:
    if x is None:
        return None
    return 1.0 if x > 1.0 else (0.0 if x < 0.0 else x)

def safe_mean(vals: List[float]) -> Optional[float]:
    xs = [v for v in vals if v is not None]
    return None if not xs else sum(xs)/len(xs)

def safe_pstdev(vals: List[float]) -> Optional[float]:
    xs = [v for v in vals if v is not None]
    n = len(xs)
    if n == 0:
        return None
    if n == 1:
        return 0.0
    mu = sum(xs)/n
    var = sum((x - mu) ** 2 for x in xs) / n
    return math.sqrt(var)

def sigmoid(x: float, k: float = 0.75) -> float:
    return 1.0 / (1.0 + math.exp(-k*x))

def zscore_series(x: List[Optional[float]], window: int) -> List[Optional[float]]:
    z = []
    for i in range(len(x)):
        start = max(0, i - window + 1)
        window_vals = [v for v in x[start:i+1] if v is not None]
        if len(window_vals) < max(5, window // 4):
            z.append(None)
            continue
        mu = safe_mean(window_vals) or 0.0
        sd = safe_pstdev(window_vals) or 0.0
        denom = sd if sd > 1e-6 else 1.0
        xi = x[i] if x[i] is not None else 0.0
        z.append((xi - mu) / denom)
    return z

def exp_kernel(tau: float, length: int) -> List[float]:
    return [math.exp(-i / tau) for i in range(length)]

def fitness_fatigue(L: List[float], tau_fit=TAU_FIT, tau_fat=TAU_FAT, k1=K1, k2=K2) -> Dict[str, List[float]]:
    T = len(L)
    horizon = min(T, 120)
    kfit = exp_kernel(tau_fit, horizon)
    kfat = exp_kernel(tau_fat, horizon)
    Fitness, Fatigue, P = [], [], []
    for t in range(T):
        s_fit = 0.0
        s_fat = 0.0
        for i in range(horizon):
            ti = t - i
            if ti < 0:
                break
            val = L[ti]
            s_fit += val * kfit[i]
            s_fat += val * kfat[i]
        Fitness.append(k1 * s_fit)
        Fatigue.append(k2 * s_fat)
        P.append(Fitness[-1] - Fatigue[-1])
    FF = []
    for i in range(T):
        start = max(0, i - 28 + 1)
        window_vals = P[start:i+1]
        if len(window_vals) < 7:
            FF.append(None)
            continue
        mu = safe_mean(window_vals) or 0.0
        sd = safe_pstdev(window_vals) or 0.0
        denom = sd if (sd and sd > 1e-6) else 1.0
        z = (P[i] - mu) / denom
        FF.append(sigmoid(z))
    return {"Fitness": Fitness, "Fatigue": Fatigue, "P": P, "FFScore": FF}

def ensure_rest_days(dates: List[date], rows_by_date: Dict[date, Dict[str, Any]]) -> List[date]:
    if not dates:
        return []
    d0, d1 = min(dates), max(dates)
    out = []
    d = d0
    one = timedelta(days=1)
    while d <= d1:
        if d not in rows_by_date:
            rows_by_date[d] = {"is_rest_day": True}
        out.append(d)
        d += one
    return out

def compute_monotony(L: List[float]) -> List[Optional[float]]:
    M = []
    for i in range(len(L)):
        start = max(0, i - 7 + 1)
        window = L[start:i+1]
        if len(window) < 2:
            M.append(None)
            continue
        m = safe_mean(window) or 0.0
        sd = safe_pstdev(window) or 0.0
        denom = sd if sd > 1e-6 else 1.0
        M.append(m / denom)
    return M

def f_monotony(mono: Optional[float]) -> Optional[float]:
    if mono is None:
        return None
    return clip01(1.0 - (mono - 1.2) / 0.8)

# ---------------------------
# Core timeline computation
# ---------------------------

def _to_float(v) -> Optional[float]:
    if v is None:
        return None
    try:
        return float(v)
    except Exception:
        try:
            return float(str(v).strip())
        except Exception:
            return None

def rolling_mean(series: List[float], window: int) -> List[Optional[float]]:
    out = []
    for i in range(len(series)):
        start = max(0, i - window + 1)
        segment = series[start:i+1]
        out.append(sum(segment) / len(segment))
    return out

def ratio_series(num: List[Optional[float]], den: List[Optional[float]]) -> List[Optional[float]]:
    out = []
    for a, b in zip(num, den):
        out.append(None if (a is None or b is None) else a / (b + 1e-6))
    return out

def calculate_readiness_timeline(
    sessions: List[Dict[str, Any]],
    athlete: Optional[str] = None,
    filter_drill_title: str = "Entire Session",
    generate_pseudo_rpe: bool = True,
    seed: Optional[int] = 42
) -> Dict[str, Any]:
    warnings: List[str] = []

    filtered: List[Dict[str, Any]] = []
    for s in sessions:
        if athlete and s.get("playerName") != athlete:
            continue
        if filter_drill_title and s.get("drillTitle") != filter_drill_title:
            continue
        d = parse_date(s.get("sessionDate", ""))
        total_distance = _to_float(s.get("totalDistance")) or 0.0
        hsr = _to_float(s.get("highSpeedRunningAbs")) or 0.0
        hmld = _to_float(s.get("hmld")) or 0.0
        hrLoad = _to_float(s.get("hrLoad")) or 0.0
        duration_min = s.get("duration_min", None)
        duration_min = _to_float(duration_min) if duration_min is not None else None
        duration_min = parse_duration_minutes(s.get("totalTime"), duration_min)
        sRPE = _to_float(s.get("sRPE"))
        filtered.append({
            "date": d,
            "hrLoad": hrLoad,
            "duration_min": duration_min,
            "sRPE": sRPE,
            "totalDistance": total_distance,
            "highSpeedRunningAbs": hsr,
            "hmld": hmld,
        })

    if not filtered:
        return {"error": "No matching sessions after filtering athlete/drillTitle."}

    by_date: Dict[date, Dict[str, Any]] = {}
    for r in filtered:
        d = r["date"]
        if d not in by_date:
            by_date[d] = {
                "date": d, "hrLoad": 0.0, "duration_min": 0.0, "sRPEs": [],
                "totalDistance": 0.0, "highSpeedRunningAbs": 0.0, "hmld": 0.0
            }
        agg = by_date[d]
        agg["hrLoad"] += r["hrLoad"]
        agg["duration_min"] += r["duration_min"]
        if r["sRPE"] is not None:
            agg["sRPEs"].append(r["sRPE"])
        agg["totalDistance"] += r["totalDistance"]
        agg["highSpeedRunningAbs"] += r["highSpeedRunningAbs"]
        agg["hmld"] += r["hmld"]

    all_dates = ensure_rest_days(list(by_date.keys()), by_date)
    all_dates.sort()

    rnd = random.Random(seed if seed is not None else 12345)

    timeline: List[Dict[str, Any]] = []
    for d in all_dates:
        row = by_date[d]
        is_rest = row.get("is_rest_day", False)

        if row["sRPEs"]:
            sRPE = sum(row["sRPEs"]) / len(row["sRPEs"])
        else:
            if not is_rest and generate_pseudo_rpe:
                rnd.seed((seed or 0) + int(d.strftime("%Y%m%d")))
                sRPE = rnd.randint(5, 10)
                warnings.append(f"Pseudo sRPE used on {d.isoformat()} (5..10).")
            else:
                sRPE = 0.0

        subjective_load = sRPE * (0.0 if is_rest else row["duration_min"])

        stype = "Rest" if is_rest else classify_session(row.get("totalDistance", 0.0), row.get("highSpeedRunningAbs", 0.0), row.get("hmld", 0.0))
        type_weight = TYPE_WEIGHTS.get(stype, 1.0)

        external = 0.0 if is_rest else (
            EXTERNAL_WEIGHTS["dist"] * row.get("totalDistance", 0.0) +
            EXTERNAL_WEIGHTS["hsr"]  * row.get("highSpeedRunningAbs", 0.0) +
            EXTERNAL_WEIGHTS["hmld"] * row.get("hmld", 0.0)
        )
        internal = (0.0 if is_rest else row["hrLoad"]) + subjective_load
        L = (external + internal) * type_weight

        timeline.append({
            "date": d,
            "is_rest_day": is_rest,
            "sessionType": stype,
            "sRPE": sRPE,
            "duration_min": row["duration_min"],
            "subjective_load": subjective_load,
            "hrLoad": 0.0 if is_rest else row["hrLoad"],
            "totalDistance": row.get("totalDistance", 0.0),
            "highSpeedRunningAbs": row.get("highSpeedRunningAbs", 0.0),
            "hmld": row.get("hmld", 0.0),
            "L": L
        })

    Ls = [t["L"] for t in timeline]
    A = rolling_mean(Ls, 7)
    B = rolling_mean(Ls, 14)
    C = rolling_mean(Ls, 28)
    ACWR = ratio_series(A, C)
    ASR  = ratio_series(A, B)
    Monotony = compute_monotony(Ls)

    hr_series = [t["hrLoad"] if t["hrLoad"] != 0 else None for t in timeline]
    z_hr = zscore_series(hr_series, 21)
    Recovery = [sigmoid(-(z or 0.0)) if z is not None else None for z in z_hr]

    ff = fitness_fatigue(Ls, TAU_FIT, TAU_FAT, K1, K2)
    FFScore = ff["FFScore"]

    F_ACWR = [u_shape_ratio(x, 1.0, 0.3) if x is not None else None for x in ACWR]
    F_ASR  = [u_shape_ratio(x, 1.0, 0.2) if x is not None else None for x in ASR]
    F_MONO = [f_monotony(x) for x in Monotony]

    readiness: List[Optional[float]] = []
    for i in range(len(timeline)):
        parts = {
            "F_ACWR": F_ACWR[i],
            "F_ASR": F_ASR[i],
            "F_MONO": F_MONO[i],
            "Recovery": Recovery[i],
            "FFScore": FFScore[i]
        }
        num = 0.0
        den = 0.0
        for k, w in FINAL_WEIGHTS.items():
            v = parts.get(k)
            if v is not None:
                num += w * v
                den += w
        readiness.append(100.0 * num / den if den > 0 else None)

    for i, t in enumerate(timeline):
        t.update({
            "A": A[i], "B": B[i], "C": C[i],
            "ACWR": ACWR[i], "ASR": ASR[i], "Monotony": Monotony[i],
            "F_ACWR": F_ACWR[i], "F_ASR": F_ASR[i], "F_MONO": F_MONO[i],
            "Recovery": Recovery[i], "FFScore": FFScore[i],
            "Readiness": readiness[i]
        })

    latest = timeline[-1]
    return {
        "latest_date": latest["date"].isoformat(),
        "readiness": round(latest["Readiness"], 1) if latest["Readiness"] is not None else None,
        "components": {
            "F_ACWR": None if latest["F_ACWR"] is None else round(latest["F_ACWR"]*100, 1),
            "F_ASR":  None if latest["F_ASR"]  is None else round(latest["F_ASR"]*100, 1),
            "F_MONO": None if latest["F_MONO"] is None else round(latest["F_MONO"]*100, 1),
            "Recovery": None if latest["Recovery"] is None else round(latest["Recovery"]*100, 1),
            "FFScore": None if latest["FFScore"] is None else round(latest["FFScore"]*100, 1)
        },
        "timeline_len": len(timeline)
    }


def main():
    if len(sys.argv) < 2:
        print("Usage: python test/readiness_calc_runner.py <path-to-csv> [--athlete <name>] [--drill \"Entire Session\"]")
        sys.exit(1)
    csv_path = sys.argv[1]
    athlete = None
    drill = "Entire Session"
    args = sys.argv[2:]
    if "--athlete" in args:
        i = args.index("--athlete")
        if i + 1 < len(args):
            athlete = args[i + 1]
    if "--drill" in args:
        i = args.index("--drill")
        if i + 1 < len(args):
            drill = args[i + 1]

    sessions: List[Dict[str, Any]] = []
    with open(csv_path, newline='', encoding='utf-8') as f:
        reader = csv.DictReader(f)
        for r in reader:
            sessions.append({
                "sessionDate": r.get("sessionDate") or r.get("SessionDate") or r.get("date") or "",
                "playerName": r.get("playerName") or r.get("PlayerName") or r.get("athlete") or "",
                "drillTitle": r.get("drillTitle") or r.get("DrillTitle") or r.get("drill") or "Entire Session",
                "hrLoad": r.get("hrLoad") or r.get("HRLoad") or r.get("hrload"),
                "sRPE": r.get("sRPE") or r.get("srpe") or r.get("RPE"),
                "duration_min": r.get("duration_min") or r.get("durationMin"),
                "totalTime": r.get("totalTime") or r.get("TotalTime"),
                "totalDistance": r.get("totalDistance") or r.get("distance") or r.get("TotalDistance"),
                "highSpeedRunningAbs": r.get("highSpeedRunningAbs") or r.get("HSR") or r.get("highSpeedRunning"),
                "hmld": r.get("hmld") or r.get("HMLD")
            })

    # If athlete was specified, run for that only; else run per athlete
    if athlete:
        result = calculate_readiness_timeline(sessions, athlete=athlete, filter_drill_title=drill)
        print({"athlete": athlete, **result})
    else:
        names = sorted({s.get("playerName", "") for s in sessions if s.get("playerName")})
        for name in names:
            result = calculate_readiness_timeline(sessions, athlete=name, filter_drill_title=drill)
            print({"athlete": name, **result})


if __name__ == "__main__":
    main()
