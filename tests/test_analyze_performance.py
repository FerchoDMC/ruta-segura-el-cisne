import csv
import json
import math
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import analyze_performance as ap  # noqa: E402


def make_summary_row(
    *,
    run_id="run1",
    condition="BASELINE",
    platform="native",
    replica=1,
    elapsed_s=30.02,
    fps=60.0,
    frame_ms=16.6667,
    draw_calls=12,
    primitives=1500,
    valid=1,
    invalid_reason="",
    source="gta_s8_benchmark",
    is_synthetic="",
    pair_key="",
    device="Desktop | CPU | Windows",
    browser="N/A",
    browser_version="N/A",
):
    return {
        "run_id": run_id,
        "timestamp": "2026-12-27T15:00:00Z",
        "platform": platform,
        "device": device,
        "browser": browser,
        "browser_version": browser_version,
        "condition": condition,
        "replica": replica,
        "attempt": 1,
        "valid": valid,
        "invalid_reason": invalid_reason,
        "elapsed_s": elapsed_s,
        "fps": fps,
        "frame_ms": frame_ms,
        "frame_ms_min": frame_ms - 1.0,
        "frame_ms_max": frame_ms + 2.0,
        "frame_ms_p95": frame_ms + 1.0,
        "total_frames": 1800,
        "valid_samples": 30,
        "max_frame_gap_ms": 17.0,
        "process_ms": 1.2,
        "physics_ms": 0.4,
        "draw_calls": draw_calls,
        "primitives": primitives,
        "rendered_objects": 30,
        "memory_mb": 120.5,
        "render_scale": 1.0,
        "render_scale_requested": 1.0,
        "render_scale_effective": 1.0,
        "render_method": "root_viewport_compatibility",
        "viewport_width": 1280,
        "viewport_height": 720,
        "internal_width": 1280,
        "internal_height": 720,
        "pixel_reduction_verified": "N/A",
        "scenario": "e02",
        "scenario_name": "Punto 2 - Hidratacion",
        "project_version": "0.3.0-dev",
        "engine_version": "4.8.stable",
        "commit": "abc123",
        "build_branch": "feature/gta-s8-performance",
        "vsync_requested": "disabled",
        "vsync_effective": "disabled",
        "fps_limit": 0,
        "fps_limit_requested": "0 (sin limite artificial)",
        "fps_limit_effective": 0,
        "charger_status": "ac",
        "thermal_state": "normal",
        "camera_pos_x": 0.0,
        "camera_pos_y": 1.6,
        "camera_pos_z": 8.5,
        "camera_rot_x": -3.0,
        "camera_rot_y": -28.0,
        "camera_rot_z": 0.0,
        "camera_fov": 70.0,
        "warmup_s": 30.0,
        "pause_s": 5.0,
        "user_agent": "N/A",
        "pair_key": pair_key,
        "object_test_target": "",
        "object_test_hidden_props": 0,
        "object_test_hidden_meshes": 0,
        "source": source,
        "is_synthetic": is_synthetic,
    }


def write_rows_csv(path: Path, rows):
    fieldnames = list(ap.SUMMARY_OUTPUT_COLUMNS)  # placeholder to keep lint quiet
    fieldnames = list(make_summary_row(condition="BASELINE").keys())
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        for row in rows:
            writer.writerow(row)


def make_fixture_rows(pair_keys=False):
    rows = []
    baseline_fps = [60.0, 61.0, 59.0, 62.0, 60.5]
    baseline_frame = [16.67, 16.39, 16.95, 16.13, 16.53]
    for index, (fps, frame) in enumerate(zip(baseline_fps, baseline_frame), start=1):
        rows.append(
            make_summary_row(
                condition="BASELINE",
                replica=index,
                elapsed_s=30.0 + 0.01 * index,
                fps=fps,
                frame_ms=frame,
                pair_key=f"p{index}" if pair_keys else "",
            )
        )
    pixel_fps = [72.0, 74.0, 71.0, 73.5, 72.5]
    pixel_frame = [13.89, 13.51, 14.08, 13.61, 13.79]
    for index, (fps, frame) in enumerate(zip(pixel_fps, pixel_frame), start=1):
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=index,
                elapsed_s=30.0 + 0.01 * index,
                fps=fps,
                frame_ms=frame,
                draw_calls=12,
                primitives="N/A",
                pair_key=f"p{index}" if pair_keys else "",
            )
        )
    return rows


class TestStatistics(unittest.TestCase):
    def test_t_critical_known_values(self) -> None:
        tc4 = ap.t_critical(4, 0.95)
        self.assertIsNotNone(tc4)
        self.assertAlmostEqual(tc4, 2.7764451051977987, places=4)
        tc1 = ap.t_critical(1, 0.95)
        self.assertAlmostEqual(tc1, 12.706204736432095, places=3)
        # p bilateral en el valor critico debe ser ~0.05
        p = ap.t_two_sided_p_value(tc4, 4)
        self.assertAlmostEqual(p, 0.05, places=6)

    def test_confidence_interval_mean_and_sample_sd(self) -> None:
        stats = ap.mean_confidence_interval([10.0, 10.0, 10.0, 10.0, 10.0], 0.95)
        self.assertEqual(stats["n"], 5)
        self.assertAlmostEqual(stats["mean"], 10.0)
        self.assertAlmostEqual(stats["sd"], 0.0)
        self.assertAlmostEqual(stats["ci_low"], 10.0)
        self.assertAlmostEqual(stats["ci_high"], 10.0)
        self.assertAlmostEqual(stats["t_critical"], 2.7764451051977987, places=4)

        values = [1.0, 2.0, 3.0, 4.0, 5.0]
        self.assertAlmostEqual(ap.sample_standard_deviation(values), 1.5811388300841898, places=9)
        stats2 = ap.mean_confidence_interval(values, 0.95)
        self.assertAlmostEqual(stats2["mean"], 3.0)
        expected_half = 2.7764451051977987 * 1.5811388300841898 / math.sqrt(5.0)
        self.assertAlmostEqual(stats2["ci_low"], 3.0 - expected_half, places=4)
        self.assertAlmostEqual(stats2["ci_high"], 3.0 + expected_half, places=4)

        single = ap.mean_confidence_interval([42.0], 0.95)
        self.assertEqual(single["n"], 1)
        self.assertAlmostEqual(single["mean"], 42.0)
        self.assertIsNone(single["sd"])
        self.assertIsNone(single["ci_low"])
        self.assertIsNone(single["ci_high"])

    def test_welch_test(self) -> None:
        a = [10.0, 12.0, 11.0, 13.0, 12.0]
        b = [8.0, 9.0, 10.0, 9.0, 8.0]
        result = ap.welch_test(a, b)
        self.assertTrue(result["ok"])
        mean_a = sum(a) / 5.0
        mean_b = sum(b) / 5.0
        var_a = sum((x - mean_a) ** 2 for x in a) / 4.0
        var_b = sum((x - mean_b) ** 2 for x in b) / 4.0
        se_sq = var_a / 5.0 + var_b / 5.0
        expected_t = (mean_a - mean_b) / math.sqrt(se_sq)
        expected_df = (se_sq ** 2) / (
            ((var_a / 5.0) ** 2) / 4.0 + ((var_b / 5.0) ** 2) / 4.0
        )
        self.assertAlmostEqual(result["t"], expected_t, places=9)
        self.assertAlmostEqual(result["df"], expected_df, places=9)
        self.assertLess(result["p_value"], 0.01)
        swapped = ap.welch_test(b, a)
        self.assertAlmostEqual(swapped["t"], -result["t"], places=9)
        self.assertAlmostEqual(swapped["p_value"], result["p_value"], places=12)
        self.assertAlmostEqual(swapped["df"], result["df"], places=9)

    def test_welch_requires_two_replicas(self) -> None:
        result = ap.welch_test([10.0], [12.0, 13.0])
        self.assertFalse(result["ok"])
        self.assertIsNone(result["p_value"])
        self.assertIn("n<2", result["note"])

    def test_paired_test(self) -> None:
        pairs = [(10.0, 9.0), (11.0, 10.5), (12.0, 11.0), (13.0, 12.5), (14.0, 13.0)]
        result = ap.paired_test(pairs)
        self.assertTrue(result["ok"])
        diffs = [b - c for b, c in pairs]
        mean_diff = sum(diffs) / len(diffs)
        sd_diff = ap.sample_standard_deviation(diffs)
        expected_t = mean_diff / (sd_diff / math.sqrt(len(diffs)))
        self.assertAlmostEqual(result["mean_difference"], mean_diff, places=9)
        self.assertAlmostEqual(result["sd_difference"], sd_diff, places=9)
        self.assertAlmostEqual(result["t"], expected_t, places=9)
        self.assertEqual(result["df"], 4.0)
        expected_p = ap.t_two_sided_p_value(expected_t, 4.0)
        self.assertAlmostEqual(result["p_value"], expected_p, places=12)
        self.assertFalse(ap.paired_test([(1.0, 2.0)])["ok"])


class TestExclusionAndPipeline(unittest.TestCase):
    def test_synthetic_detection(self) -> None:
        self.assertTrue(ap.is_synthetic_row({"source": "synthetic_unit_test"}))
        self.assertTrue(ap.is_synthetic_row({"source": "gta_s8_benchmark", "is_synthetic": "1"}))
        self.assertFalse(ap.is_synthetic_row({"source": "gta_s8_benchmark", "is_synthetic": ""}))
        self.assertFalse(ap.is_synthetic_row({"source": "gta_s8_benchmark"}))

    def test_classify_row(self) -> None:
        good = make_summary_row()
        self.assertEqual(ap.classify_row(good, 30.0, 1.0), [])
        synthetic = make_summary_row(source="synthetic_test")
        self.assertIn("dato_sintetico", ap.classify_row(synthetic, 30.0, 1.0))
        invalid = make_summary_row(valid=0, invalid_reason="focus_lost")
        reasons = ap.classify_row(invalid, 30.0, 1.0)
        self.assertTrue(any(reason.startswith("replica_invalida") for reason in reasons))
        short = make_summary_row(elapsed_s=12.0)
        reasons_short = ap.classify_row(short, 30.0, 1.0)
        self.assertTrue(any("duracion_fuera_de_rango" in reason for reason in reasons_short))
        self.assertEqual(ap.classify_row(make_summary_row(elapsed_s=30.95), 30.0, 1.0), [])
        self.assertIn("duracion_ausente", ap.classify_row(make_summary_row(elapsed_s="N/A"), 30.0, 1.0))
        # La validacion de duracion puede desactivarse explicitamente.
        self.assertEqual(ap.classify_row(short, None, 1.0), [])

    def test_pipeline_excludes_synthetic_invalid_and_duration(self) -> None:
        rows = make_fixture_rows(pair_keys=False)
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=6,
                fps=999.0,
                frame_ms=1.0,
                source="synthetic_unit_test",
                is_synthetic="1",
            )
        )
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=7,
                fps=1.0,
                frame_ms=1000.0,
                valid=0,
                invalid_reason="focus_lost",
            )
        )
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=8,
                fps=500.0,
                frame_ms=2.0,
                elapsed_s=12.0,
            )
        )
        # Grupo web con una sola replica -> solo referencia, sin sd/IC.
        rows.append(
            make_summary_row(
                platform="web",
                condition="BASELINE",
                replica=1,
                fps=30.0,
                frame_ms=33.33,
                browser="Chrome",
                browser_version="120.0",
                source="gta_s8_benchmark",
            )
        )
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            csv_path = tmp_path / "resumen.csv"
            out_dir = tmp_path / "salida"
            write_rows_csv(csv_path, rows)
            result = ap.analyze_file(csv_path, out_dir)

            meta = result["meta"]
            self.assertEqual(meta["total_rows"], 14)
            self.assertEqual(meta["valid_rows"], 11)
            self.assertEqual(meta["excluded_rows"], 3)
            self.assertEqual(meta["excluded_synthetic"], 1)
            self.assertEqual(meta["excluded_invalid"], 1)
            self.assertEqual(meta["excluded_duration_out_of_range"], 1)
            self.assertTrue(meta["has_real_valid_data"])

            summaries = {(row["platform"], row["condition"]): row for row in result["summaries"]}
            self.assertEqual(set(summaries.keys()), {("native", "BASELINE"), ("native", "PIXEL_TEST"), ("web", "BASELINE")})
            native_base = summaries[("native", "BASELINE")]
            self.assertEqual(native_base["n_replicas"], 5)
            self.assertAlmostEqual(native_base["fps_mean"], sum([60.0, 61.0, 59.0, 62.0, 60.5]) / 5.0, places=9)
            self.assertIsNotNone(native_base["fps_sd"])
            self.assertIsNotNone(native_base["fps_ci95_low"])
            self.assertAlmostEqual(native_base["fps_t_critical"], 2.7764451051977987, places=4)
            native_pixel = summaries[("native", "PIXEL_TEST")]
            self.assertEqual(native_pixel["n_replicas"], 5)
            # La fila sintetica con fps=999 no debe contaminar la media.
            self.assertAlmostEqual(native_pixel["fps_mean"], sum([72.0, 74.0, 71.0, 73.5, 72.5]) / 5.0, places=9)
            self.assertLess(native_pixel["fps_mean"], 100.0)
            # primitive N/A en PIXEL_TEST no debe convertirse en 0.
            self.assertIsNone(native_pixel["primitives_mean"])
            self.assertAlmostEqual(native_pixel["draw_calls_mean"], 12.0)
            # Variacion porcentual vs baseline.
            expected_var = (native_pixel["fps_mean"] - native_base["fps_mean"]) / native_base["fps_mean"] * 100.0
            self.assertAlmostEqual(native_pixel["variation_fps_vs_baseline_pct"], expected_var, places=9)
            web_base = summaries[("web", "BASELINE")]
            self.assertEqual(web_base["n_replicas"], 1)
            self.assertIsNone(web_base["fps_sd"])
            self.assertIsNone(web_base["fps_ci95_low"])
            self.assertIsNone(web_base["fps_ci95_high"])
            self.assertIn("n=1", web_base["note"])

            # Sin pair_key explicito no hay comparaciones pareadas aunque
            # coincidan los numeros de replica.
            methods = {(row["method"], row["variable"]) for row in result["comparisons"]}
            self.assertIn(("welch", "fps"), methods)
            self.assertIn(("welch", "frame_ms"), methods)
            self.assertNotIn(("paired", "fps"), methods)
            self.assertNotIn(("paired", "frame_ms"), methods)

            # Archivos generados
            for name in (
                "resumen_condiciones.csv",
                "comparaciones.csv",
                "excluidos.csv",
                "analisis_meta.json",
                "informe.txt",
                "graficos/fps_por_condicion.svg",
                "graficos/frame_ms_por_condicion.svg",
                "graficos/variacion_vs_baseline.svg",
            ):
                self.assertTrue((out_dir / name).is_file(), f"falta {name}")
            excluidos = (out_dir / "excluidos.csv").read_text(encoding="utf-8")
            self.assertIn("dato_sintetico", excluidos)
            self.assertIn("replica_invalida:focus_lost", excluidos)
            self.assertIn("duracion_fuera_de_rango", excluidos)
            svg = (out_dir / "graficos/fps_por_condicion.svg").read_text(encoding="utf-8")
            self.assertIn("<svg", svg)
            self.assertNotIn("nan", svg.lower())
            self.assertIn("native / PIXEL_TEST", svg.replace("&amp;", "&"))

            with (out_dir / "resumen_condiciones.csv").open(encoding="utf-8") as handle:
                header = next(csv.reader(handle))
            self.assertEqual(header, ap.SUMMARY_OUTPUT_COLUMNS)

    def test_paired_only_with_explicit_pair_key(self) -> None:
        rows = make_fixture_rows(pair_keys=True)
        # Fila extra sintetica no debe romper el emparejamiento.
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=99,
                fps=500.0,
                source="synthetic_test",
                pair_key="p99",
            )
        )
        with tempfile.TemporaryDirectory() as tmp:
            csv_path = Path(tmp) / "resumen.csv"
            out_dir = Path(tmp) / "salida"
            write_rows_csv(csv_path, rows)
            result = ap.analyze_file(csv_path, out_dir)
            paired = [row for row in result["comparisons"] if row["method"] == "paired"]
            self.assertEqual(len(paired), 2)
            for row in paired:
                self.assertEqual(row["n_pairs"], 5)
                self.assertEqual(row["df"], 4.0)
                self.assertEqual(row["note"], "emparejado_por_pair_key_explicito")
                self.assertIsNotNone(row["p_value_two_sided"])

    def test_pair_key_duplicates_do_not_force_pairing(self) -> None:
        rows = make_fixture_rows(pair_keys=True)
        # Duplicar pair_key dentro de PIXEL_TEST invalida el emparejamiento.
        rows.append(
            make_summary_row(
                condition="PIXEL_TEST",
                replica=6,
                fps=72.0,
                frame_ms=13.9,
                pair_key="p1",
            )
        )
        with tempfile.TemporaryDirectory() as tmp:
            csv_path = Path(tmp) / "resumen.csv"
            out_dir = Path(tmp) / "salida"
            write_rows_csv(csv_path, rows)
            result = ap.analyze_file(csv_path, out_dir)
            paired = [row for row in result["comparisons"] if row["method"] == "paired"]
            self.assertEqual(paired, [])
            self.assertTrue(any(row["method"] == "welch" for row in result["comparisons"]))

    def test_only_synthetic_input_produces_no_charts(self) -> None:
        rows = [
            make_summary_row(condition="BASELINE", replica=1, source="synthetic_test"),
            make_summary_row(condition="PIXEL_TEST", replica=1, source="synthetic_test"),
        ]
        with tempfile.TemporaryDirectory() as tmp:
            csv_path = Path(tmp) / "resumen.csv"
            out_dir = Path(tmp) / "salida"
            write_rows_csv(csv_path, rows)
            result = ap.analyze_file(csv_path, out_dir)
            self.assertFalse(result["meta"]["has_real_valid_data"])
            self.assertEqual(result["meta"]["valid_rows"], 0)
            self.assertEqual(result["meta"]["excluded_synthetic"], 2)
            self.assertEqual(result["summaries"], [])
            self.assertEqual(result["meta"]["charts"], [])
            self.assertFalse((out_dir / "graficos").exists())
            meta = json.loads((out_dir / "analisis_meta.json").read_text(encoding="utf-8"))
            self.assertFalse(meta["has_real_valid_data"])

    def test_detail_csv_aggregation_and_cli(self) -> None:
        detail_rows = []
        fieldnames = [
            "run_id", "timestamp", "platform", "device", "browser", "browser_version",
            "condition", "replica", "attempt", "valid", "invalid_reason", "sample_index",
            "elapsed_s", "fps", "frame_ms", "process_ms", "physics_ms", "draw_calls",
            "primitives", "rendered_objects", "memory_mb", "render_scale",
            "render_scale_requested", "render_scale_effective", "render_method",
            "viewport_width", "viewport_height", "internal_width", "internal_height",
            "pixel_reduction_verified", "scenario", "scenario_name", "project_version",
            "engine_version", "commit", "build_branch", "vsync_requested", "vsync_effective",
            "fps_limit", "fps_limit_requested", "fps_limit_effective", "charger_status",
            "thermal_state", "camera_pos_x", "camera_pos_y", "camera_pos_z", "camera_rot_x",
            "camera_rot_y", "camera_rot_z", "camera_fov", "warmup_s", "pause_s", "user_agent",
            "pair_key", "object_test_target", "object_test_hidden_props",
            "object_test_hidden_meshes", "source",
        ]
        for replica in (1, 2):
            for sample_index in range(1, 31):
                base = make_summary_row(condition="BASELINE", replica=replica)
                row = {key: base.get(key, "") for key in fieldnames}
                row.update(
                    {
                        "sample_index": sample_index,
                        "elapsed_s": float(sample_index),
                        "fps": 60.0 + 0.1 * sample_index,
                        "frame_ms": 16.5 + 0.01 * sample_index,
                        "process_ms": 1.0,
                        "physics_ms": 0.5,
                        "draw_calls": 10,
                        "primitives": 1000,
                        "rendered_objects": 20,
                        "memory_mb": 100.0,
                        "source": "gta_s8_benchmark",
                    }
                )
                detail_rows.append(row)
        # Muestra sintetica que debe excluirse tambien al agregar detalle.
        for sample_index in range(1, 31):
            base = make_summary_row(condition="PIXEL_TEST", replica=1)
            row = {key: base.get(key, "") for key in fieldnames}
            row.update(
                {
                    "sample_index": sample_index,
                    "elapsed_s": float(sample_index),
                    "fps": 300.0,
                    "frame_ms": 3.3,
                    "process_ms": 1.0,
                    "physics_ms": 0.5,
                    "draw_calls": 10,
                    "primitives": 1000,
                    "rendered_objects": 20,
                    "memory_mb": 100.0,
                    "source": "synthetic_detail_fixture",
                }
            )
            detail_rows.append(row)
        with tempfile.TemporaryDirectory() as tmp:
            detail_path = Path(tmp) / "detalle.csv"
            with detail_path.open("w", encoding="utf-8", newline="") as handle:
                writer = csv.DictWriter(handle, fieldnames=fieldnames)
                writer.writeheader()
                writer.writerows(detail_rows)
            rows, kind, _fieldnames = ap.load_measurements(detail_path)
            self.assertEqual(kind, "detalle_agregado")
            self.assertEqual(len(rows), 3)
            base_row = [row for row in rows if row["condition"] == "BASELINE" and str(row["replica"]) == "1"][0]
            self.assertAlmostEqual(float(base_row["elapsed_s"]), 30.0)
            self.assertAlmostEqual(float(base_row["fps"]), sum(60.0 + 0.1 * i for i in range(1, 31)) / 30.0)
            self.assertEqual(int(base_row["valid_samples"]), 30)

            out_dir = Path(tmp) / "salida_cli"
            exit_code = ap.main([
                str(detail_path),
                "--output-dir",
                str(out_dir),
                "--expected-duration",
                "30",
                "--duration-tolerance",
                "1",
            ])
            self.assertEqual(exit_code, 0)
            meta = json.loads((out_dir / "analisis_meta.json").read_text(encoding="utf-8"))
            self.assertEqual(meta["input_kind"], "detalle_agregado")
            self.assertEqual(meta["valid_rows"], 2)
            self.assertEqual(meta["excluded_synthetic"], 1)
            self.assertTrue((out_dir / "graficos/fps_por_condicion.svg").is_file())

    def test_cli_missing_file_returns_error(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            exit_code = ap.main([str(Path(tmp) / "no_existe.csv"), "--output-dir", str(Path(tmp) / "out")])
            self.assertEqual(exit_code, 2)


if __name__ == "__main__":
    unittest.main()
