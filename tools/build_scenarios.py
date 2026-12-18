#!/usr/bin/env python3
"""
Generador basado en datos de escenarios y enlaces logicos para Ruta Segura El Cisne.

Combina la configuracion de jugabilidad (geodata/config/events.json) con los datos
geograficos exactos derivados del GPX (geodata/processed/route.json y waypoints.json),
sin modificar el GPX original ni la configuracion fuente.

Uso:
    python tools/build_scenarios.py
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def find_nearest_trackpoint(points: list[dict[str, Any]], target_dist_m: float) -> dict[str, Any]:
    return min(points, key=lambda p: abs(p["dist_m"] - target_dist_m))


def match_event_to_gpx(
    ev: dict[str, Any],
    points: list[dict[str, Any]],
    waypoints: list[dict[str, Any]],
    total_dist_m: float,
) -> tuple[dict[str, Any], str]:
    """
    Asocia un evento de events.json con la coordenada, elevacion y distancia exacta del GPX.
    Retorna (datos_gpx, metodo_asociacion).
    """
    ev_id = ev["id"]
    approx_m = float(ev["km"]) * 1000.0

    if ev_id == "e00" or ev["tipo"] == "tutorial":
        pt = points[0]
        return {
            "lat": pt["lat"],
            "lon": pt["lon"],
            "ele_m": pt["ele_m"],
            "ele_smooth_m": pt["ele_smooth_m"],
            "utm_easting": pt["utm_easting"],
            "utm_northing": pt["utm_northing"],
            "local_pos": pt["local_pos"],
            "route_dist_m": pt["dist_m"],
            "slope_pct": pt["slope_pct"],
            "trackpoint_index": pt["index"],
            "source_waypoint_id": None,
            "source_waypoint_name": None,
        }, "trackpoint_start"

    if ev_id == "e13" or ev["tipo"] == "meta":
        pt = points[-1]
        return {
            "lat": pt["lat"],
            "lon": pt["lon"],
            "ele_m": pt["ele_m"],
            "ele_smooth_m": pt["ele_smooth_m"],
            "utm_easting": pt["utm_easting"],
            "utm_northing": pt["utm_northing"],
            "local_pos": pt["local_pos"],
            "route_dist_m": pt["dist_m"],
            "slope_pct": pt["slope_pct"],
            "trackpoint_index": pt["index"],
            "source_waypoint_id": None,
            "source_waypoint_name": None,
        }, "trackpoint_end"

    # Buscar waypoint mas cercano en distancia de ruta (tolerancia <= 100 m)
    best_wpt = min(waypoints, key=lambda w: abs(w["route_dist_m"] - approx_m))
    if abs(best_wpt["route_dist_m"] - approx_m) <= 100.0:
        pt = points[best_wpt["nearest_trackpoint_index"]]
        return {
            "lat": best_wpt["lat"],
            "lon": best_wpt["lon"],
            "ele_m": best_wpt["ele_m"],
            "ele_smooth_m": pt["ele_smooth_m"],
            "utm_easting": best_wpt["utm_easting"],
            "utm_northing": best_wpt["utm_northing"],
            "local_pos": best_wpt["local_pos"],
            "route_dist_m": best_wpt["route_dist_m"],
            "slope_pct": pt["slope_pct"],
            "trackpoint_index": best_wpt["nearest_trackpoint_index"],
            "source_waypoint_id": best_wpt["id"],
            "source_waypoint_name": best_wpt["name"],
        }, "gpx_waypoint"

    # Fallback: trackpoint mas cercano a km * 1000
    clamped_m = max(0.0, min(total_dist_m, approx_m))
    pt = find_nearest_trackpoint(points, clamped_m)
    return {
        "lat": pt["lat"],
        "lon": pt["lon"],
        "ele_m": pt["ele_m"],
        "ele_smooth_m": pt["ele_smooth_m"],
        "utm_easting": pt["utm_easting"],
        "utm_northing": pt["utm_northing"],
        "local_pos": pt["local_pos"],
        "route_dist_m": pt["dist_m"],
        "slope_pct": pt["slope_pct"],
        "trackpoint_index": pt["index"],
        "source_waypoint_id": None,
        "source_waypoint_name": None,
    }, "nearest_trackpoint"


def build_scenarios(config_path: Path, processed_dir: Path, output_path: Path) -> dict[str, Any]:
    config = json.loads(config_path.read_text(encoding="utf-8"))
    route_data = json.loads((processed_dir / "route.json").read_text(encoding="utf-8"))
    wpt_data = json.loads((processed_dir / "waypoints.json").read_text(encoding="utf-8"))

    points = route_data["points"]
    waypoints = wpt_data["waypoints"]
    total_dist_m = float(route_data["metadata"]["summary"]["total_distance_m"])

    default_before = float(config.get("walk_before_m", 10.0))
    default_after = float(config.get("walk_after_m", 10.0))
    portal_color = config.get("portal_color", "#38BDF8")

    scenarios: list[dict[str, Any]] = []
    for ev in config["events"]:
        gpx_info, match_method = match_event_to_gpx(ev, points, waypoints, total_dist_m)
        dist_m = float(gpx_info["route_dist_m"])

        # Permitir override por evento si se configura en events.json; ajustar extremos de ruta
        walk_before = float(ev.get("walk_before_m", 0.0 if match_method == "trackpoint_start" else default_before))
        walk_after = float(ev.get("walk_after_m", 0.0 if match_method == "trackpoint_end" else default_after))

        walk_start_m = max(0.0, dist_m - walk_before)
        walk_end_m = min(total_dist_m, dist_m + walk_after)

        ev_id = ev["id"]
        is_gpe_s8 = ev_id in ("e01", "e02")
        target_version = "v0.2.0" if is_gpe_s8 else ("v0.5.0" if ev["tipo"] == "emergencia" else "v0.4.0")

        scenarios.append(
            {
                "id": ev_id,
                "nombre": ev["nombre"],
                "tipo": ev["tipo"],
                "config_km_approx": ev["km"],
                "is_simulated_gameplay_event": True,
                "priority": "gpe_s8" if is_gpe_s8 else "deferred",
                "target_version": target_version,
                "match_method": match_method,
                "walk_before_m": round(dist_m - walk_start_m, 3),
                "walk_after_m": round(walk_end_m - dist_m, 3),
                "walk_start_dist_m": round(walk_start_m, 3),
                "walk_end_dist_m": round(walk_end_m, 3),
                "gpx": gpx_info,
            }
        )

    # Generar automaticamente los N-1 (13) enlaces logicos entre escenarios consecutivos
    links: list[dict[str, Any]] = []
    for idx in range(len(scenarios) - 1):
        src = scenarios[idx]
        dst = scenarios[idx + 1]
        d_src = float(src["gpx"]["route_dist_m"])
        d_dst = float(dst["gpx"]["route_dist_m"])
        geo_dist = max(0.0, d_dst - d_src)
        walk_after_src = float(src["walk_after_m"])
        walk_before_dst = float(dst["walk_before_m"])
        omitted_nominal = max(0.0, geo_dist - walk_after_src - walk_before_dst)

        is_gpe_s8_link = src["id"] == "e01" and dst["id"] == "e02"
        links.append(
            {
                "link_id": f"lnk_{idx:02d}",
                "from_event_id": src["id"],
                "to_event_id": dst["id"],
                "from_name": src["nombre"],
                "to_name": dst["nombre"],
                "portal_color": portal_color,
                "priority": "gpe_s8" if is_gpe_s8_link else "deferred",
                "geographic_distance_m": round(geo_dist, 3),
                "walk_after_source_m": round(walk_after_src, 3),
                "walk_before_target_m": round(walk_before_dst, 3),
                "omitted_distance_nominal_m": round(omitted_nominal, 3),
                "elevation_delta_m": round(float(dst["gpx"]["ele_m"]) - float(src["gpx"]["ele_m"]), 3),
                "preserve_player_state": True,
                "runtime_omitted_formula": "max(0.0, geographic_distance_m - walked_past_source_anchor_m - walk_before_target_m)",
            }
        )

    manifest = {
        "metadata": {
            "route_id": config["route_id"],
            "chapter": config["chapter"],
            "route_name": config["route_name"],
            "world_scale": config["world_scale"],
            "portal_color": portal_color,
            "walk_before_default_m": default_before,
            "walk_after_default_m": default_after,
            "scenario_count": len(scenarios),
            "link_count": len(links),
            "gpe_s8_priority_events": ["e01", "e02"],
            "gpe_s8_priority_link": "lnk_01",
            "disclaimer": "Los eventos configurados (hidratacion, donacion, emergencia, descanso) son elementos de simulacion y jugabilidad; no representan estaciones de asistencia oficiales.",
        },
        "scenarios": scenarios,
        "links": links,
    }

    output_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description="Generador de escenarios y enlaces logicos desde events.json y GPX.")
    parser.add_argument("--config", type=Path, default=Path("geodata/config/events.json"))
    parser.add_argument("--processed-dir", type=Path, default=Path("geodata/processed"))
    parser.add_argument("--output", type=Path, default=Path("geodata/processed/scenarios.json"))
    args = parser.parse_args()

    manifest = build_scenarios(args.config, args.processed_dir, args.output)
    print(json.dumps(manifest["metadata"], indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
