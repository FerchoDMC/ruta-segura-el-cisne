#!/usr/bin/env python3
"""Analisis estadistico del benchmark GTA S8 / Performance Profiling.

Libreria estandar de Python (sin numpy/scipy/matplotlib). Acepta el CSV de
resumen o el CSV detallado exportado por PerformanceBenchmark, valida la
duracion de replica (30 s por defecto), excluye filas sinteticas e invalidas,
calcula estadistica descriptiva con t de Student, comparaciones independientes
de Welch y comparaciones emparejadas solo cuando existe una columna pair_key
explicita, y genera tablas CSV y graficos SVG.

Uso:
    python tools/analyze_performance.py resumen.csv --output-dir analisis_salida
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import statistics
import sys
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

NA_TEXT = "N/A"
NA_VALUES = {"", "n/a", "na", "none", "null", "nan", "none (n/a)"}
SYNTHETIC_TOKENS = (
    "synthetic",
    "sintetic",
    "fixture",
    "mock",
    "fake",
    "dummy",
    "demo",
    "test",
)
TRUE_VALUES = {"1", "true", "yes", "si", "sí", "verdadero"}
FALSE_VALUES = {"0", "false", "no", "falso"}

REQUIRED_COLUMNS = (
    "run_id",
    "timestamp",
    "platform",
    "device",
    "browser",
    "browser_version",
    "condition",
    "replica",
    "elapsed_s",
    "fps",
    "frame_ms",
    "process_ms",
    "physics_ms",
    "draw_calls",
    "primitives",
    "rendered_objects",
    "memory_mb",
    "render_scale",
    "viewport_width",
    "viewport_height",
)

SUMMARY_METRICS = ("fps", "frame_ms", "draw_calls", "primitives")
EXTRA_MEAN_METRICS = ("rendered_objects", "memory_mb")
DETAIL_SAMPLE_COLUMNS = (
    "elapsed_s",
    "fps",
    "frame_ms",
    "process_ms",
    "physics_ms",
    "draw_calls",
    "primitives",
    "rendered_objects",
    "memory_mb",
)

SUMMARY_OUTPUT_COLUMNS = [
    "platform",
    "condition",
    "n_replicas",
    "fps_mean",
    "fps_sd",
    "fps_ci95_low",
    "fps_ci95_high",
    "fps_t_critical",
    "frame_ms_mean",
    "frame_ms_sd",
    "frame_ms_ci95_low",
    "frame_ms_ci95_high",
    "frame_ms_t_critical",
    "draw_calls_mean",
    "primitives_mean",
    "rendered_objects_mean",
    "memory_mb_mean",
    "variation_fps_vs_baseline_pct",
    "variation_frame_ms_vs_baseline_pct",
    "baseline_condition",
    "devices",
    "browsers",
    "note",
]

COMPARISON_OUTPUT_COLUMNS = [
    "platform",
    "variable",
    "baseline_condition",
    "condition",
    "method",
    "method_detail",
    "n_baseline",
    "n_condition",
    "n_pairs",
    "mean_baseline",
    "mean_condition",
    "mean_difference",
    "statistic_t",
    "df",
    "p_value_two_sided",
    "alpha",
    "significant",
    "note",
]

EXCLUDED_OUTPUT_COLUMNS = [
    "exclusion_reason",
    "run_id",
    "timestamp",
    "platform",
    "condition",
    "replica",
    "attempt",
    "elapsed_s",
    "valid",
    "invalid_reason",
    "source",
    "is_synthetic",
    "total_frames",
    "fps",
    "frame_ms",
]


# ---------------------------------------------------------------------------
# Utilidades numericas y distribucion t de Student
# ---------------------------------------------------------------------------


def parse_number(value: Any) -> Optional[float]:
    """Convierte un campo CSV a float; devuelve None para N/A o no numerico."""
    if value is None:
        return None
    if isinstance(value, bool):
        return 1.0 if value else 0.0
    if isinstance(value, (int, float)):
        number = float(value)
        if math.isnan(number) or math.isinf(number):
            return None
        return number
    text = str(value).strip()
    if text.lower() in NA_VALUES:
        return None
    try:
        number = float(text)
    except ValueError:
        return None
    if math.isnan(number) or math.isinf(number):
        return None
    return number


def _betacf(a: float, b: float, x: float) -> float:
    """Fraccion continua de la funcion beta incompleta (Lentz)."""
    max_iterations = 300
    eps = 3.0e-14
    fp_min = 1.0e-300
    qab = a + b
    qap = a + 1.0
    qam = a - 1.0
    c = 1.0
    d = 1.0 - qab * x / qap
    if abs(d) < fp_min:
        d = fp_min
    d = 1.0 / d
    h = d
    for m in range(1, max_iterations + 1):
        m2 = 2 * m
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1.0 + aa * d
        if abs(d) < fp_min:
            d = fp_min
        c = 1.0 + aa / c
        if abs(c) < fp_min:
            c = fp_min
        d = 1.0 / d
        h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1.0 + aa * d
        if abs(d) < fp_min:
            d = fp_min
        c = 1.0 + aa / c
        if abs(c) < fp_min:
            c = fp_min
        d = 1.0 / d
        delta = d * c
        h *= delta
        if abs(delta - 1.0) < eps:
            break
    return h


def regularized_incomplete_beta(a: float, b: float, x: float) -> float:
    """I_x(a, b) regularizada."""
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    if a <= 0.0 or b <= 0.0:
        raise ValueError("a y b deben ser positivos")
    ln_bt = (
        math.lgamma(a + b)
        - math.lgamma(a)
        - math.lgamma(b)
        + a * math.log(x)
        + b * math.log(1.0 - x)
    )
    bt = math.exp(ln_bt)
    if x < (a + 1.0) / (a + b + 2.0):
        return bt * _betacf(a, b, x) / a
    return 1.0 - bt * _betacf(b, a, 1.0 - x) / b


def t_two_sided_p_value(t_stat: float, df: float) -> Optional[float]:
    """Valor p bilateral de una t de Student con df grados de libertad."""
    if df is None or df <= 0.0 or t_stat is None or math.isnan(t_stat):
        return None
    if math.isinf(t_stat):
        return 0.0
    x = df / (df + t_stat * t_stat)
    p = regularized_incomplete_beta(df * 0.5, 0.5, x)
    return min(1.0, max(0.0, p))


def t_critical(df: float, confidence: float = 0.95) -> Optional[float]:
    """Cuantil t_{1-alpha/2, df} mediante busqueda binaria sobre la CDF."""
    if df is None or df <= 0.0:
        return None
    if not (0.0 < confidence < 1.0):
        raise ValueError("confidence debe estar entre 0 y 1")
    alpha = 1.0 - confidence
    low = 0.0
    high = 1.0
    while True:
        p = t_two_sided_p_value(high, df)
        if p is not None and p <= alpha:
            break
        high *= 2.0
        if high > 1.0e12:
            return None
    for _ in range(200):
        mid = 0.5 * (low + high)
        p = t_two_sided_p_value(mid, df)
        if p is None:
            return None
        if p > alpha:
            low = mid
        else:
            high = mid
        if high - low <= 1.0e-12 * max(1.0, high):
            break
    return 0.5 * (low + high)


def sample_standard_deviation(values: Sequence[float]) -> Optional[float]:
    """Desviacion estandar muestral (n-1). None si n < 2."""
    if len(values) < 2:
        return None
    return statistics.stdev(values)


def mean_confidence_interval(
    values: Sequence[float], confidence: float = 0.95
) -> Dict[str, Optional[float]]:
    """Media, sd muestral, t critico e IC al nivel indicado."""
    n = len(values)
    result: Dict[str, Optional[float]] = {
        "n": n,
        "mean": None,
        "sd": None,
        "t_critical": None,
        "ci_low": None,
        "ci_high": None,
        "half_width": None,
    }
    if n == 0:
        return result
    mean = statistics.fmean(values)
    result["mean"] = mean
    if n < 2:
        return result
    sd = sample_standard_deviation(values)
    if sd is None:
        return result
    tc = t_critical(float(n - 1), confidence)
    result["sd"] = sd
    result["t_critical"] = tc
    if tc is not None:
        half = tc * sd / math.sqrt(n)
        result["half_width"] = half
        result["ci_low"] = mean - half
        result["ci_high"] = mean + half
    return result


def welch_test(
    baseline_values: Sequence[float], condition_values: Sequence[float]
) -> Dict[str, Any]:
    """Prueba t de Welch bilateral para dos muestras independientes."""
    n1 = len(baseline_values)
    n2 = len(condition_values)
    out: Dict[str, Any] = {
        "ok": False,
        "n1": n1,
        "n2": n2,
        "mean1": statistics.fmean(baseline_values) if n1 else None,
        "mean2": statistics.fmean(condition_values) if n2 else None,
        "mean_difference": None,
        "t": None,
        "df": None,
        "p_value": None,
        "note": "",
    }
    if n1 < 2 or n2 < 2:
        out["note"] = "n<2_sin_varianza_muestral"
        return out
    m1 = statistics.fmean(baseline_values)
    m2 = statistics.fmean(condition_values)
    s1_sq = statistics.variance(baseline_values)
    s2_sq = statistics.variance(condition_values)
    se_sq = s1_sq / n1 + s2_sq / n2
    diff = m1 - m2
    out["mean_difference"] = diff
    if se_sq <= 0.0:
        if abs(diff) <= 1.0e-15:
            out.update({"ok": True, "t": 0.0, "df": float(n1 + n2 - 2), "p_value": 1.0, "note": "varianza_cero_medias_iguales"})
        else:
            out.update({"ok": True, "t": None, "df": None, "p_value": 0.0, "note": "varianza_cero_medias_distintas"})
        return out
    t_stat = diff / math.sqrt(se_sq)
    numerator = se_sq * se_sq
    denominator = (s1_sq / n1) ** 2 / (n1 - 1) + (s2_sq / n2) ** 2 / (n2 - 1)
    df = numerator / denominator if denominator > 0.0 else float(n1 + n2 - 2)
    p_value = t_two_sided_p_value(t_stat, df)
    out.update(
        {
            "ok": True,
            "t": t_stat,
            "df": df,
            "p_value": p_value,
            "note": "Welch-Satterthwaite",
        }
    )
    return out


def paired_test(pairs: Sequence[Tuple[float, float]]) -> Dict[str, Any]:
    """Prueba t pareada bilateral sobre pares (baseline, condicion)."""
    n = len(pairs)
    out: Dict[str, Any] = {
        "ok": False,
        "n_pairs": n,
        "mean_baseline": None,
        "mean_condition": None,
        "mean_difference": None,
        "sd_difference": None,
        "t": None,
        "df": None,
        "p_value": None,
        "note": "",
    }
    if n == 0:
        out["note"] = "sin_pares"
        return out
    baselines = [pair[0] for pair in pairs]
    conditions = [pair[1] for pair in pairs]
    out["mean_baseline"] = statistics.fmean(baselines)
    out["mean_condition"] = statistics.fmean(conditions)
    if n < 2:
        out["mean_difference"] = out["mean_baseline"] - out["mean_condition"]
        out["note"] = "n_pares<2_sin_varianza"
        return out
    diffs = [b - c for b, c in pairs]
    mean_diff = statistics.fmean(diffs)
    sd_diff = sample_standard_deviation(diffs)
    out["mean_difference"] = mean_diff
    out["sd_difference"] = sd_diff
    if sd_diff is None:
        out["note"] = "sd_ausente"
        return out
    if sd_diff <= 0.0:
        if abs(mean_diff) <= 1.0e-15:
            out.update({"ok": True, "t": 0.0, "df": float(n - 1), "p_value": 1.0, "note": "diferencias_constantes_cero"})
        else:
            out.update({"ok": True, "t": None, "df": None, "p_value": 0.0, "note": "diferencias_constantes_no_cero"})
        return out
    t_stat = mean_diff / (sd_diff / math.sqrt(n))
    df = float(n - 1)
    p_value = t_two_sided_p_value(t_stat, df)
    out.update({"ok": True, "t": t_stat, "df": df, "p_value": p_value, "note": "emparejado_por_pair_key_explicito"})
    return out


# ---------------------------------------------------------------------------
# Lectura y normalizacion de CSV
# ---------------------------------------------------------------------------


def _clean_row(row: Dict[str, Any]) -> Dict[str, Any]:
    cleaned: Dict[str, Any] = {}
    for key, value in row.items():
        if key is None:
            continue
        cleaned[str(key).strip()] = value if value is not None else ""
    return cleaned


def _read_csv_rows(path: Path) -> Tuple[List[Dict[str, Any]], List[str]]:
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames is None:
            raise ValueError("El CSV no tiene encabezado")
        fieldnames = [name.strip() for name in reader.fieldnames]
        rows = [_clean_row(row) for row in reader]
    return rows, fieldnames


def is_detail_csv(fieldnames: Sequence[str]) -> bool:
    return "sample_index" in fieldnames and "total_frames" not in fieldnames


def _aggregate_detail_rows(
    detail_rows: List[Dict[str, Any]]
) -> List[Dict[str, Any]]:
    """Agrega el CSV detallado (muestras por segundo) a una fila por replica."""
    groups: Dict[Tuple[str, ...], List[Dict[str, Any]]] = {}
    for row in detail_rows:
        key = (
            str(row.get("run_id", "")),
            str(row.get("platform", "")),
            str(row.get("condition", "")),
            str(row.get("replica", "")),
            str(row.get("attempt", "")),
        )
        groups.setdefault(key, []).append(row)
    aggregated: List[Dict[str, Any]] = []
    for key in sorted(groups.keys()):
        samples = groups[key]
        first = dict(samples[0])
        summary: Dict[str, Any] = {}
        for meta_key in (
            "run_id",
            "timestamp",
            "platform",
            "device",
            "browser",
            "browser_version",
            "condition",
            "replica",
            "attempt",
            "render_scale",
            "render_scale_requested",
            "render_scale_effective",
            "render_method",
            "viewport_width",
            "viewport_height",
            "internal_width",
            "internal_height",
            "pixel_reduction_verified",
            "scenario",
            "scenario_name",
            "project_version",
            "engine_version",
            "commit",
            "build_branch",
            "vsync_requested",
            "vsync_effective",
            "fps_limit",
            "fps_limit_requested",
            "fps_limit_effective",
            "charger_status",
            "thermal_state",
            "camera_pos_x",
            "camera_pos_y",
            "camera_pos_z",
            "camera_rot_x",
            "camera_rot_y",
            "camera_rot_z",
            "camera_fov",
            "warmup_s",
            "pause_s",
            "user_agent",
            "pair_key",
            "object_test_target",
            "object_test_hidden_props",
            "object_test_hidden_meshes",
            "source",
            "is_synthetic",
        ):
            summary[meta_key] = first.get(meta_key, "")
        valid_flags = [_is_valid_flag(row) for row in samples]
        summary["valid"] = "1" if all(valid_flags) else "0"
        invalid_reasons = sorted(
            {
                str(row.get("invalid_reason", "")).strip()
                for row in samples
                if str(row.get("invalid_reason", "")).strip()
            }
        )
        summary["invalid_reason"] = ";".join(invalid_reasons)
        elapsed_values = [
            value
            for value in (parse_number(row.get("elapsed_s")) for row in samples)
            if value is not None
        ]
        summary["elapsed_s"] = max(elapsed_values) if elapsed_values else ""
        for metric in DETAIL_SAMPLE_COLUMNS:
            values = [
                value
                for value in (parse_number(row.get(metric)) for row in samples)
                if value is not None
            ]
            summary[f"mean_{metric}"] = statistics.fmean(values) if values else ""
        summary["fps"] = summary.get("mean_fps", "")
        summary["frame_ms"] = summary.get("mean_frame_ms", "")
        for extra in ("process_ms", "physics_ms", "draw_calls", "primitives", "rendered_objects", "memory_mb"):
            summary[extra] = summary.get(f"mean_{extra}", "")
        summary["valid_samples"] = str(len(samples))
        samples_frames = [
            value
            for value in (parse_number(row.get("sample_frames")) for row in samples)
            if value is not None
        ]
        summary["total_frames"] = int(sum(samples_frames)) if samples_frames else ""
        frame_values = [
            value
            for value in (parse_number(row.get("frame_ms")) for row in samples)
            if value is not None
        ]
        if frame_values:
            summary["frame_ms_min"] = min(frame_values)
            summary["frame_ms_max"] = max(frame_values)
            ordered = sorted(frame_values)
            rank = max(1, min(len(ordered), math.ceil(0.95 * len(ordered))))
            summary["frame_ms_p95"] = ordered[rank - 1]
        aggregated.append(summary)
    return aggregated


def load_measurements(
    path: Path,
) -> Tuple[List[Dict[str, Any]], str, List[str]]:
    """Carga un CSV de resumen o detallado y devuelve filas por replica."""
    rows, fieldnames = _read_csv_rows(path)
    missing = [column for column in REQUIRED_COLUMNS if column not in fieldnames]
    if missing:
        raise ValueError(
            "Faltan columnas minimas obligatorias en el CSV: " + ", ".join(missing)
        )
    if is_detail_csv(fieldnames):
        return _aggregate_detail_rows(rows), "detalle_agregado", fieldnames
    return rows, "resumen", fieldnames


# ---------------------------------------------------------------------------
# Validacion, exclusion de sinteticos y agrupacion
# ---------------------------------------------------------------------------


def is_synthetic_row(row: Dict[str, Any]) -> bool:
    """Detecta filas sinteticas por columna is_synthetic o fuente declarada."""
    flag = str(row.get("is_synthetic", "")).strip().lower()
    if flag in TRUE_VALUES:
        return True
    source = str(row.get("source", "")).strip().lower()
    if source:
        for token in SYNTHETIC_TOKENS:
            if token in source:
                return True
    return False


def _is_valid_flag(row: Dict[str, Any]) -> bool:
    raw = row.get("valid", "")
    text = str(raw).strip().lower()
    if text in FALSE_VALUES:
        return False
    if text in TRUE_VALUES:
        return True
    # Si no existe columna valid, solo es invalida cuando hay motivo explicito.
    return not str(row.get("invalid_reason", "")).strip()


def classify_row(
    row: Dict[str, Any],
    expected_duration: Optional[float] = 30.0,
    duration_tolerance: float = 1.0,
) -> List[str]:
    """Devuelve motivos de exclusion; lista vacia significa fila valida."""
    reasons: List[str] = []
    if is_synthetic_row(row):
        reasons.append("dato_sintetico")
    if not _is_valid_flag(row):
        invalid_reason = str(row.get("invalid_reason", "")).strip()
        reasons.append(
            "replica_invalida" + (f":{invalid_reason}" if invalid_reason else "")
        )
    if not str(row.get("platform", "")).strip():
        reasons.append("plataforma_ausente")
    if not str(row.get("condition", "")).strip():
        reasons.append("condicion_ausente")
    elapsed = parse_number(row.get("elapsed_s"))
    if elapsed is None:
        reasons.append("duracion_ausente")
    elif expected_duration is not None and expected_duration > 0.0:
        lower = expected_duration - max(0.0, duration_tolerance)
        upper = expected_duration + max(0.0, duration_tolerance)
        if elapsed < lower - 1e-9 or elapsed > upper + 1e-9:
            reasons.append(
                "duracion_fuera_de_rango(%.3fs; esperado %.1f+/-%.1fs)"
                % (elapsed, expected_duration, duration_tolerance)
            )
    return reasons


def split_valid_and_excluded(
    rows: List[Dict[str, Any]],
    expected_duration: Optional[float] = 30.0,
    duration_tolerance: float = 1.0,
) -> Tuple[List[Dict[str, Any]], List[Dict[str, Any]]]:
    valid_rows: List[Dict[str, Any]] = []
    excluded: List[Dict[str, Any]] = []
    for row in rows:
        reasons = classify_row(row, expected_duration, duration_tolerance)
        if reasons:
            record = {column: row.get(column, "") for column in EXCLUDED_OUTPUT_COLUMNS if column != "exclusion_reason"}
            record["exclusion_reason"] = "; ".join(reasons)
            excluded.append(record)
        else:
            valid_rows.append(row)
    return valid_rows, excluded


# ---------------------------------------------------------------------------
# Estadistica por condicion y comparaciones
# ---------------------------------------------------------------------------


def _metric_values(rows: Iterable[Dict[str, Any]], metric: str) -> List[float]:
    values: List[float] = []
    for row in rows:
        number = parse_number(row.get(metric))
        if number is not None:
            values.append(number)
    return values


def _join_unique(rows: Iterable[Dict[str, Any]], column: str) -> str:
    values = sorted(
        {
            str(row.get(column, "")).strip()
            for row in rows
            if str(row.get(column, "")).strip()
        }
    )
    return " | ".join(values)


def compute_group_summary(
    platform: str,
    condition: str,
    rows: List[Dict[str, Any]],
    baseline_means: Optional[Dict[str, Dict[str, float]]] = None,
    baseline_condition: str = "BASELINE",
    confidence: float = 0.95,
) -> Dict[str, Any]:
    """Resumen estadistico de una plataforma/condicion (replica = unidad)."""
    fps_stats = mean_confidence_interval(_metric_values(rows, "fps"), confidence)
    frame_stats = mean_confidence_interval(_metric_values(rows, "frame_ms"), confidence)
    draw_values = _metric_values(rows, "draw_calls")
    primitive_values = _metric_values(rows, "primitives")
    rendered_values = _metric_values(rows, "rendered_objects")
    memory_values = _metric_values(rows, "memory_mb")
    n = len(rows)
    notes: List[str] = []
    if n == 1:
        notes.append("n=1: solo referencia, sin sd ni IC")
    if n >= 2:
        notes.append("replicas independientes; sd muestral (n-1); IC %.0f%% con t de Student" % (confidence * 100.0))
    if not draw_values:
        notes.append("draw_calls sin datos numericos (N/A)")
    if not primitive_values:
        notes.append("primitives sin datos numericos (N/A)")

    fps_mean = fps_stats["mean"]
    frame_mean = frame_stats["mean"]
    var_fps: Optional[float] = None
    var_frame: Optional[float] = None
    if baseline_means is not None and platform in baseline_means:
        base = baseline_means[platform]
        base_fps = base.get("fps")
        base_frame = base.get("frame_ms")
        if fps_mean is not None and base_fps is not None and abs(base_fps) > 1e-12:
            var_fps = (fps_mean - base_fps) / base_fps * 100.0
        if frame_mean is not None and base_frame is not None and abs(base_frame) > 1e-12:
            var_frame = (frame_mean - base_frame) / base_frame * 100.0
        if condition == baseline_condition:
            var_fps = 0.0 if fps_mean is not None else None
            var_frame = 0.0 if frame_mean is not None else None
    elif condition != baseline_condition:
        notes.append("sin baseline para esta plataforma")

    return {
        "platform": platform,
        "condition": condition,
        "n_replicas": n,
        "fps_mean": fps_mean,
        "fps_sd": fps_stats["sd"],
        "fps_ci95_low": fps_stats["ci_low"],
        "fps_ci95_high": fps_stats["ci_high"],
        "fps_t_critical": fps_stats["t_critical"],
        "frame_ms_mean": frame_mean,
        "frame_ms_sd": frame_stats["sd"],
        "frame_ms_ci95_low": frame_stats["ci_low"],
        "frame_ms_ci95_high": frame_stats["ci_high"],
        "frame_ms_t_critical": frame_stats["t_critical"],
        "draw_calls_mean": statistics.fmean(draw_values) if draw_values else None,
        "primitives_mean": statistics.fmean(primitive_values) if primitive_values else None,
        "rendered_objects_mean": statistics.fmean(rendered_values) if rendered_values else None,
        "memory_mb_mean": statistics.fmean(memory_values) if memory_values else None,
        "variation_fps_vs_baseline_pct": var_fps,
        "variation_frame_ms_vs_baseline_pct": var_frame,
        "baseline_condition": baseline_condition,
        "devices": _join_unique(rows, "device"),
        "browsers": _join_unique(rows, "browser"),
        "note": "; ".join(notes),
    }


def _pair_key_map(rows: Iterable[Dict[str, Any]]) -> Tuple[Dict[str, Dict[str, Any]], bool]:
    """Mapa pair_key -> fila. Devuelve (mapa, hay_duplicados)."""
    mapping: Dict[str, Dict[str, Any]] = {}
    duplicate = False
    for row in rows:
        key = str(row.get("pair_key", "")).strip()
        if not key:
            continue
        if key in mapping:
            duplicate = True
            continue
        mapping[key] = row
    return mapping, duplicate


def compute_comparisons(
    groups: Dict[Tuple[str, str], List[Dict[str, Any]]],
    baseline_condition: str = "BASELINE",
    alpha: float = 0.05,
) -> List[Dict[str, Any]]:
    """Welch independiente y, solo con pair_key explicito, t pareada."""
    comparisons: List[Dict[str, Any]] = []
    platforms = sorted({platform for platform, _condition in groups.keys()})
    for platform in platforms:
        baseline_rows = groups.get((platform, baseline_condition), [])
        if len(baseline_rows) < 2:
            continue
        conditions = sorted(
            condition
            for (group_platform, condition) in groups.keys()
            if group_platform == platform and condition != baseline_condition
        )
        base_pairs, _base_dups = _pair_key_map(baseline_rows)
        for condition in conditions:
            condition_rows = groups[(platform, condition)]
            if len(condition_rows) < 2:
                continue
            for variable in ("fps", "frame_ms"):
                base_values = _metric_values(baseline_rows, variable)
                cond_values = _metric_values(condition_rows, variable)
                result = welch_test(base_values, cond_values)
                p_value = result["p_value"]
                significant: Optional[int] = None
                if p_value is not None:
                    significant = 1 if p_value < alpha else 0
                comparisons.append(
                    {
                        "platform": platform,
                        "variable": variable,
                        "baseline_condition": baseline_condition,
                        "condition": condition,
                        "method": "welch",
                        "method_detail": "Welch-Satterthwaite",
                        "n_baseline": result["n1"],
                        "n_condition": result["n2"],
                        "n_pairs": None,
                        "mean_baseline": result["mean1"],
                        "mean_condition": result["mean2"],
                        "mean_difference": result["mean_difference"],
                        "statistic_t": result["t"],
                        "df": result["df"],
                        "p_value_two_sided": p_value,
                        "alpha": alpha,
                        "significant": significant,
                        "note": result["note"],
                    }
                )
                # Emparejamiento SOLO si ambos grupos comparten pair_key
                # explicito, unico por condicion y documentado.
                cond_pairs, cond_dups = _pair_key_map(condition_rows)
                common_keys = sorted(set(base_pairs.keys()) & set(cond_pairs.keys()))
                if common_keys:
                    pairs: List[Tuple[float, float]] = []
                    for key in common_keys:
                        pair_b = parse_number(base_pairs[key].get(variable))
                        pair_c = parse_number(cond_pairs[key].get(variable))
                        if pair_b is not None and pair_c is not None:
                            pairs.append((pair_b, pair_c))
                    if len(pairs) >= 2 and not cond_dups and not _base_dups:
                        paired = paired_test(pairs)
                        p_paired = paired["p_value"]
                        comparisons.append(
                            {
                                "platform": platform,
                                "variable": variable,
                                "baseline_condition": baseline_condition,
                                "condition": condition,
                                "method": "paired",
                                "method_detail": "t_pareada_por_pair_key",
                                "n_baseline": len(base_values),
                                "n_condition": len(cond_values),
                                "n_pairs": paired["n_pairs"],
                                "mean_baseline": paired["mean_baseline"],
                                "mean_condition": paired["mean_condition"],
                                "mean_difference": paired["mean_difference"],
                                "statistic_t": paired["t"],
                                "df": paired["df"],
                                "p_value_two_sided": p_paired,
                                "alpha": alpha,
                                "significant": (1 if p_paired < alpha else 0) if p_paired is not None else None,
                                "note": paired["note"],
                            }
                        )
    return comparisons


# ---------------------------------------------------------------------------
# Formato CSV y graficos SVG
# ---------------------------------------------------------------------------


def format_cell(value: Any, digits: int = 6) -> str:
    if value is None:
        return NA_TEXT
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if math.isnan(value) or math.isinf(value):
            return NA_TEXT
        text = f"{value:.{digits}f}"
        if "." in text:
            text = text.rstrip("0").rstrip(".")
        return text
    return str(value)


def write_csv_table(path: Path, columns: Sequence[str], rows: Sequence[Dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(list(columns))
        for row in rows:
            writer.writerow([format_cell(row.get(column)) for column in columns])


def _svg_escape(text: str) -> str:
    return (
        str(text)
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def _svg_value(value: Any) -> str:
    number = parse_number(value)
    if number is None:
        return "0"
    return f"{number:.3f}".rstrip("0").rstrip(".") if "." in f"{number:.3f}" else f"{number:.3f}"


def render_horizontal_bar_svg(
    title: str,
    series: Sequence[Dict[str, Any]],
    x_label: str,
    output_path: Path,
    allow_negative: bool = False,
) -> bool:
    """Grafico SVG de barras horizontales con barras de error IC95 opcional."""
    usable = [item for item in series if item.get("value") is not None]
    if not usable:
        return False
    width = 980
    left_margin = 250
    right_margin = 90
    top_margin = 64
    bottom_margin = 48
    row_height = 38
    plot_width = width - left_margin - right_margin
    height = top_margin + bottom_margin + row_height * len(usable)

    values = [float(item["value"]) for item in usable]
    bounds = list(values)
    for item in usable:
        if item.get("ci_low") is not None:
            bounds.append(float(item["ci_low"]))
        if item.get("ci_high") is not None:
            bounds.append(float(item["ci_high"]))
    if allow_negative:
        data_min = min(min(bounds), 0.0)
        data_max = max(max(bounds), 0.0)
        span_low = abs(data_min)
        span_high = abs(data_max)
        total_span = span_low + span_high
        if total_span <= 0.0:
            total_span = 1.0
            span_low = 0.0
            span_high = 1.0
        zero_x = left_margin + plot_width * (span_low / total_span)

        def x_of(value: float) -> float:
            if value >= 0.0:
                return zero_x + plot_width * (value / total_span)
            return zero_x - plot_width * ((-value) / span_low) if span_low > 0 else zero_x

    else:
        data_min = 0.0
        data_max = max(max(bounds), 0.0)
        if data_max <= 0.0:
            data_max = 1.0
        max_scaled = data_max * 1.08

        def x_of(value: float) -> float:
            return left_margin + plot_width * (max(0.0, value) / max_scaled)

        zero_x = float(left_margin)

    parts: List[str] = []
    parts.append(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}" role="img" aria-label="{_svg_escape(title)}">'
    )
    parts.append('<rect x="0" y="0" width="100%" height="100%" fill="#ffffff"/>')
    parts.append(
        f'<text x="{left_margin}" y="30" font-family="Segoe UI, Arial, sans-serif" '
        f'font-size="18" font-weight="600" fill="#12263a">{_svg_escape(title)}</text>'
    )
    parts.append(
        f'<text x="{left_margin}" y="50" font-family="Segoe UI, Arial, sans-serif" '
        f'font-size="11" fill="#4a6070">Barras: media por condicion; linea vertical: IC 95% (t de Student) cuando n &gt;= 2.</text>'
    )
    axis_top = top_margin
    axis_bottom = top_margin + row_height * len(usable)
    parts.append(
        f'<line x1="{left_margin}" y1="{axis_top}" x2="{left_margin}" y2="{axis_bottom}" stroke="#8aa0b0" stroke-width="1"/>'
    )
    parts.append(
        f'<line x1="{zero_x:.2f}" y1="{axis_top}" x2="{zero_x:.2f}" y2="{axis_bottom}" stroke="#5a6b78" stroke-width="1"/>'
    )
    palette = ["#2f6f9f", "#d17a22", "#3c8d5a", "#8a5aa8", "#b54848", "#4f7f8f"]
    for index, item in enumerate(usable):
        y_center = top_margin + row_height * index + row_height * 0.5
        bar_height = 20.0
        value = float(item["value"])
        x_value = x_of(value)
        bar_start = min(zero_x, x_value)
        bar_width = max(1.0, abs(x_value - zero_x))
        color = palette[index % len(palette)]
        label = _svg_escape(str(item.get("label", "")))
        parts.append(
            f'<text x="{left_margin - 10}" y="{y_center + 4:.2f}" text-anchor="end" '
            f'font-family="Segoe UI, Arial, sans-serif" font-size="12" fill="#1d2b36">{label}</text>'
        )
        parts.append(
            f'<rect x="{bar_start:.2f}" y="{y_center - bar_height / 2:.2f}" width="{bar_width:.2f}" '
            f'height="{bar_height:.2f}" fill="{color}" fill-opacity="0.82"/>'
        )
        if item.get("ci_low") is not None and item.get("ci_high") is not None:
            x_low = x_of(float(item["ci_low"]))
            x_high = x_of(float(item["ci_high"]))
            parts.append(
                f'<line x1="{x_low:.2f}" y1="{y_center:.2f}" x2="{x_high:.2f}" y2="{y_center:.2f}" '
                f'stroke="#12263a" stroke-width="1.5"/>'
            )
            for x_cap in (x_low, x_high):
                parts.append(
                    f'<line x1="{x_cap:.2f}" y1="{y_center - 7:.2f}" x2="{x_cap:.2f}" y2="{y_center + 7:.2f}" '
                    f'stroke="#12263a" stroke-width="1.5"/>'
                )
            text_value = f"{value:.2f} [{float(item['ci_low']):.2f}, {float(item['ci_high']):.2f}]"
        else:
            text_value = f"{value:.2f}"
        text_x = max(x_value, zero_x) + 6.0
        if text_x > width - right_margin + 10:
            text_x = max(left_margin + 4.0, min(x_value, zero_x) - 6.0)
            anchor = "end"
        else:
            anchor = "start"
        parts.append(
            f'<text x="{text_x:.2f}" y="{y_center + 4:.2f}" text-anchor="{anchor}" '
            f'font-family="Segoe UI, Arial, sans-serif" font-size="11" fill="#243746">{_svg_escape(text_value)}</text>'
        )
    parts.append(
        f'<text x="{left_margin + plot_width / 2:.2f}" y="{height - 16}" text-anchor="middle" '
        f'font-family="Segoe UI, Arial, sans-serif" font-size="12" fill="#334a5a">{_svg_escape(x_label)}</text>'
    )
    parts.append("</svg>")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text("\n".join(parts) + "\n", encoding="utf-8")
    return True


def generate_charts(
    output_dir: Path,
    summaries: Sequence[Dict[str, Any]],
) -> List[str]:
    charts_dir = output_dir / "graficos"
    generated: List[str] = []
    if not summaries:
        return generated
    fps_series = [
        {
            "label": f"{row['platform']} / {row['condition']}",
            "value": row["fps_mean"],
            "ci_low": row["fps_ci95_low"],
            "ci_high": row["fps_ci95_high"],
        }
        for row in summaries
    ]
    if render_horizontal_bar_svg(
        "FPS efectivos medios por plataforma y condicion (GTA S8)",
        fps_series,
        "FPS efectivos (frames totales / tiempo real)",
        charts_dir / "fps_por_condicion.svg",
    ):
        generated.append("graficos/fps_por_condicion.svg")

    frame_series = [
        {
            "label": f"{row['platform']} / {row['condition']}",
            "value": row["frame_ms_mean"],
            "ci_low": row["frame_ms_ci95_low"],
            "ci_high": row["frame_ms_ci95_high"],
        }
        for row in summaries
    ]
    if render_horizontal_bar_svg(
        "Tiempo de fotograma real medio por plataforma y condicion (GTA S8)",
        frame_series,
        "Frame ms real medio (reloj monotonico)",
        charts_dir / "frame_ms_por_condicion.svg",
    ):
        generated.append("graficos/frame_ms_por_condicion.svg")

    variation_series: List[Dict[str, Any]] = []
    for row in summaries:
        if row["condition"] == row["baseline_condition"]:
            continue
        if row["variation_fps_vs_baseline_pct"] is None:
            continue
        variation_series.append(
            {
                "label": f"{row['platform']} / {row['condition']} (FPS)",
                "value": row["variation_fps_vs_baseline_pct"],
            }
        )
        if row["variation_frame_ms_vs_baseline_pct"] is not None:
            variation_series.append(
                {
                    "label": f"{row['platform']} / {row['condition']} (frame ms)",
                    "value": row["variation_frame_ms_vs_baseline_pct"],
                }
            )
    if render_horizontal_bar_svg(
        "Variacion porcentual vs baseline (GTA S8)",
        variation_series,
        "Variacion % (positivo = aumento; FPS y frame ms se interpretan segun metrica)",
        charts_dir / "variacion_vs_baseline.svg",
        allow_negative=True,
    ):
        generated.append("graficos/variacion_vs_baseline.svg")
    return generated


# ---------------------------------------------------------------------------
# Flujo principal de analisis
# ---------------------------------------------------------------------------


def analyze_file(
    input_path: Path,
    output_dir: Path,
    expected_duration: Optional[float] = 30.0,
    duration_tolerance: float = 1.0,
    baseline_condition: str = "BASELINE",
    confidence: float = 0.95,
    alpha: float = 0.05,
) -> Dict[str, Any]:
    rows, kind, fieldnames = load_measurements(input_path)
    valid_rows, excluded_rows = split_valid_and_excluded(
        rows, expected_duration, duration_tolerance
    )
    groups: Dict[Tuple[str, str], List[Dict[str, Any]]] = {}
    for row in valid_rows:
        key = (str(row.get("platform", "")).strip(), str(row.get("condition", "")).strip())
        groups.setdefault(key, []).append(row)

    baseline_means: Dict[str, Dict[str, float]] = {}
    for (platform, condition), group_rows in groups.items():
        if condition != baseline_condition:
            continue
        fps_values = _metric_values(group_rows, "fps")
        frame_values = _metric_values(group_rows, "frame_ms")
        baseline_means[platform] = {
            "fps": statistics.fmean(fps_values) if fps_values else None,
            "frame_ms": statistics.fmean(frame_values) if frame_values else None,
        }

    summaries: List[Dict[str, Any]] = []
    for (platform, condition) in sorted(groups.keys()):
        summaries.append(
            compute_group_summary(
                platform,
                condition,
                groups[(platform, condition)],
                baseline_means,
                baseline_condition,
                confidence,
            )
        )

    comparisons = compute_comparisons(groups, baseline_condition, alpha)

    output_dir.mkdir(parents=True, exist_ok=True)
    write_csv_table(
        output_dir / "resumen_condiciones.csv", SUMMARY_OUTPUT_COLUMNS, summaries
    )
    write_csv_table(
        output_dir / "comparaciones.csv", COMPARISON_OUTPUT_COLUMNS, comparisons
    )
    write_csv_table(
        output_dir / "excluidos.csv", EXCLUDED_OUTPUT_COLUMNS, excluded_rows
    )
    generated_charts = generate_charts(output_dir, summaries)

    synthetic_count = sum(
        1 for row in excluded_rows if "dato_sintetico" in str(row.get("exclusion_reason", ""))
    )
    invalid_count = sum(
        1 for row in excluded_rows if "replica_invalida" in str(row.get("exclusion_reason", ""))
    )
    duration_count = sum(
        1 for row in excluded_rows if "duracion_fuera_de_rango" in str(row.get("exclusion_reason", ""))
    )
    meta = {
        "input_csv": str(input_path),
        "input_kind": kind,
        "input_columns": fieldnames,
        "expected_duration_s": expected_duration,
        "duration_tolerance_s": duration_tolerance,
        "baseline_condition": baseline_condition,
        "confidence": confidence,
        "alpha": alpha,
        "total_rows": len(rows),
        "valid_rows": len(valid_rows),
        "excluded_rows": len(excluded_rows),
        "excluded_synthetic": synthetic_count,
        "excluded_invalid": invalid_count,
        "excluded_duration_out_of_range": duration_count,
        "groups": len(summaries),
        "comparisons": len(comparisons),
        "charts": generated_charts,
        "has_real_valid_data": bool(valid_rows),
    }
    (output_dir / "analisis_meta.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    report_lines = [
        "Analisis estadistico GTA S8 / Performance Profiling",
        "==================================================",
        f"Entrada: {input_path} ({kind})",
        f"Filas totales: {len(rows)}",
        f"Filas validas (replicas reales): {len(valid_rows)}",
        f"Filas excluidas: {len(excluded_rows)} "
        f"(sinteticas={synthetic_count}, invalidas={invalid_count}, duracion={duration_count})",
        f"Duracion esperada por replica: {expected_duration} s +/- {duration_tolerance} s"
        if expected_duration is not None
        else "Validacion de duracion: desactivada",
        f"Condicion baseline: {baseline_condition}",
        f"Grupos plataforma/condicion: {len(summaries)}",
        f"Comparaciones generadas: {len(comparisons)}",
        "",
        "Criterios:",
        "- Unidad experimental: una replica valida por fila (el CSV detallado se agrega por replica).",
        "- Se excluyen filas con source sintetico/test/fixture/mock/fake/dummy/demo o is_synthetic=1.",
        "- Se excluyen replicas invalidas (valid=0) y duraciones fuera de rango.",
        "- sd muestral con n-1; IC 95% con t de Student (df=n-1; 5 replicas => df=4, t=2.776445).",
        "- n=1 se reporta solo como referencia, sin sd ni IC.",
        "- Welch se usa para grupos independientes; paired solo si pair_key explicito coincide.",
        "- Los datos sinteticos nunca alimentan las tablas de resultados ni los graficos.",
        "",
        f"Graficos SVG generados con datos reales: {', '.join(generated_charts) if generated_charts else 'ninguno'}",
    ]
    (output_dir / "informe.txt").write_text(
        "\n".join(report_lines) + "\n", encoding="utf-8"
    )
    return {
        "meta": meta,
        "summaries": summaries,
        "comparisons": comparisons,
        "excluded": excluded_rows,
    }


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Analiza CSV de resumen o detalle del benchmark GTA S8 con estadistica "
            "t de Student, Welch y comparaciones pareadas solo con pair_key explicito."
        )
    )
    parser.add_argument("input_csv", help="Ruta al CSV de resumen o detalle exportado por el benchmark.")
    parser.add_argument(
        "--output-dir",
        default="resultados_gta_s8",
        help="Directorio de salida para tablas CSV, graficos SVG e informe (por defecto: resultados_gta_s8).",
    )
    parser.add_argument(
        "--expected-duration",
        type=float,
        default=30.0,
        help="Duracion esperada de cada replica en segundos (por defecto: 30.0).",
    )
    parser.add_argument(
        "--duration-tolerance",
        type=float,
        default=1.0,
        help="Tolerancia en segundos alrededor de la duracion esperada (por defecto: 1.0).",
    )
    parser.add_argument(
        "--skip-duration-check",
        action="store_true",
        help="Desactiva la validacion de duracion esperada (solo para diagnosticos explicimos).",
    )
    parser.add_argument(
        "--baseline-condition",
        default="BASELINE",
        help="Nombre de la condicion baseline (por defecto: BASELINE).",
    )
    parser.add_argument(
        "--confidence",
        type=float,
        default=0.95,
        help="Nivel de confianza para IC (por defecto: 0.95).",
    )
    parser.add_argument(
        "--alpha",
        type=float,
        default=0.05,
        help="Nivel alpha para marcar significancia en comparaciones (por defecto: 0.05).",
    )
    return parser


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    input_path = Path(args.input_csv)
    if not input_path.is_file():
        print(f"ERROR: no existe el archivo {input_path}", file=sys.stderr)
        return 2
    expected_duration = None if args.skip_duration_check else args.expected_duration
    try:
        result = analyze_file(
            input_path=input_path,
            output_dir=Path(args.output_dir),
            expected_duration=expected_duration,
            duration_tolerance=args.duration_tolerance,
            baseline_condition=args.baseline_condition,
            confidence=args.confidence,
            alpha=args.alpha,
        )
    except (OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    meta = result["meta"]
    print(
        "Analisis completado: "
        f"{meta['valid_rows']} replicas validas, {meta['excluded_rows']} excluidas "
        f"({meta['excluded_synthetic']} sinteticas), {meta['groups']} grupos, "
        f"{meta['comparisons']} comparaciones."
    )
    print(f"Salida: {Path(args.output_dir).resolve()}")
    if not meta["has_real_valid_data"]:
        print(
            "AVISO: no hay replicas reales validas; las tablas quedan vacias y no se generan graficos."
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
