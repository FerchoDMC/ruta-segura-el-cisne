#!/usr/bin/env python3
"""
Procesador geoespacial reproducible para Ruta Segura El Cisne (Fase 0).

Lee un archivo GPX 1.1 (WGS84), calcula distancias geodesicas (Vincenty/WGS84),
proyecta a UTM Zona 17S (EPSG:32717) mediante Transverse Mercator (serie de Kruger),
establece un origen metrico local para Godot 4 (1 unidad = 1 metro, Y-up, Norte = -Z),
detecta anomalias GPS, calcula perfiles de elevacion y pendientes suavizadas,
asocia waypoints al trazado y genera segmentos geograficos en JSON.

Uso:
    python tools/process_gpx.py --input geodata/raw/catamayo-loja.gpx --output-dir geodata/processed
"""

from __future__ import annotations

import argparse
import json
import math
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

# Constantes del elipsoide WGS84
WGS84_A = 6378137.0
WGS84_F = 1.0 / 298.257223563
WGS84_B = WGS84_A * (1.0 - WGS84_F)
WGS84_E2 = 2.0 * WGS84_F - WGS84_F ** 2

# Constantes UTM Zona 17S (EPSG:32717)
UTM_ZONE = 17
UTM_HEMISPHERE = "S"
UTM_EPSG = "EPSG:32717"
UTM_LON0_DEG = -81.0  # Meridiano central zona 17: 6 * 17 - 183 = -81
UTM_K0 = 0.9996
UTM_FALSE_EASTING = 500000.0
UTM_FALSE_NORTHING_SOUTH = 10000000.0

GPX_NS = {"gpx": "http://www.topografix.com/GPX/1/1"}


@dataclass
class RawPoint:
    index: int
    lat: float
    lon: float
    ele: float | None
    time_iso: str | None


def parse_iso_time(time_str: str | None) -> datetime | None:
    if not time_str:
        return None
    try:
        return datetime.fromisoformat(time_str.replace("Z", "+00:00"))
    except ValueError:
        return None


def vincenty_distance_m(lat1_deg: float, lon1_deg: float, lat2_deg: float, lon2_deg: float) -> float:
    """Distancia geodesica sobre el elipsoide WGS84 (formula inversa de Vincenty)."""
    if lat1_deg == lat2_deg and lon1_deg == lon2_deg:
        return 0.0

    phi1 = math.radians(lat1_deg)
    phi2 = math.radians(lat2_deg)
    u1 = math.atan((1.0 - WGS84_F) * math.tan(phi1))
    u2 = math.atan((1.0 - WGS84_F) * math.tan(phi2))
    dlon = math.radians(lon2_deg - lon1_deg)

    sin_u1, cos_u1 = math.sin(u1), math.cos(u1)
    sin_u2, cos_u2 = math.sin(u2), math.cos(u2)

    lam = dlon
    for _ in range(200):
        sin_lam = math.sin(lam)
        cos_lam = math.cos(lam)
        sin_sigma = math.sqrt(
            (cos_u2 * sin_lam) ** 2 + (cos_u1 * sin_u2 - sin_u1 * cos_u2 * cos_lam) ** 2
        )
        if sin_sigma == 0.0:
            return 0.0
        cos_sigma = sin_u1 * sin_u2 + cos_u1 * cos_u2 * cos_lam
        sigma = math.atan2(sin_sigma, cos_sigma)
        sin_alpha = (cos_u1 * cos_u2 * sin_lam) / sin_sigma
        cos2_alpha = 1.0 - sin_alpha ** 2
        cos_2sigma_m = cos_sigma - (2.0 * sin_u1 * sin_u2 / cos2_alpha) if cos2_alpha != 0.0 else 0.0
        c_val = (WGS84_F / 16.0) * cos2_alpha * (4.0 + WGS84_F * (4.0 - 3.0 * cos2_alpha))
        lam_prev = lam
        lam = dlon + (1.0 - c_val) * WGS84_F * sin_alpha * (
            sigma + c_val * sin_sigma * (cos_2sigma_m + c_val * cos_sigma * (-1.0 + 2.0 * cos_2sigma_m ** 2))
        )
        if abs(lam - lam_prev) < 1e-12:
            break
    else:
        # Fallback Haversine en caso de no convergencia (puntos casi antipodales)
        dphi = phi2 - phi1
        a_hav = math.sin(dphi / 2.0) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlon / 2.0) ** 2
        return 2.0 * 6371008.8 * math.asin(min(1.0, math.sqrt(a_hav)))

    u2_sq = cos2_alpha * (WGS84_A ** 2 - WGS84_B ** 2) / (WGS84_B ** 2)
    big_a = 1.0 + (u2_sq / 16384.0) * (4096.0 + u2_sq * (-768.0 + u2_sq * (320.0 - 175.0 * u2_sq)))
    big_b = (u2_sq / 1024.0) * (256.0 + u2_sq * (-128.0 + u2_sq * (74.0 - 47.0 * u2_sq)))
    delta_sigma = big_b * sin_sigma * (
        cos_2sigma_m
        + (big_b / 4.0)
        * (
            cos_sigma * (-1.0 + 2.0 * cos_2sigma_m ** 2)
            - (big_b / 6.0) * cos_2sigma_m * (-3.0 + 4.0 * sin_sigma ** 2) * (-3.0 + 4.0 * cos_2sigma_m ** 2)
        )
    )
    return WGS84_B * big_a * (sigma - delta_sigma)


def wgs84_to_utm17s(lat_deg: float, lon_deg: float) -> tuple[float, float, float]:
    """
    Proyecta (lat, lon) WGS84 a UTM Zona 17S (EPSG:32717) mediante Transverse Mercator
    (serie de Kruger de 4to orden). Retorna (easting_m, northing_m, scale_factor).
    """
    phi = math.radians(lat_deg)
    lam = math.radians(lon_deg)
    lam0 = math.radians(UTM_LON0_DEG)
    dlam = lam - lam0

    n = WGS84_F / (2.0 - WGS84_F)
    n2 = n * n
    n3 = n2 * n
    n4 = n3 * n

    # Radio rectificante A
    a_rect = (WGS84_A / (1.0 + n)) * (1.0 + n2 / 4.0 + n4 / 64.0)

    # Latitud conformal
    e = math.sqrt(WGS84_E2)
    sin_phi = math.sin(phi)
    t = math.sinh(math.atanh(sin_phi) - (2.0 * math.sqrt(n) / (1.0 + n)) * math.atanh((2.0 * math.sqrt(n) / (1.0 + n)) * sin_phi))
    xi_p = math.atan2(t, math.cos(dlam))
    eta_p = math.asinh(math.sin(dlam) / math.hypot(t, math.cos(dlam)))

    # Coeficientes alpha de Kruger (hasta n^4)
    alpha1 = (1.0 / 2.0) * n - (2.0 / 3.0) * n2 + (5.0 / 16.0) * n3 + (41.0 / 180.0) * n4
    alpha2 = (13.0 / 48.0) * n2 - (3.0 / 5.0) * n3 + (557.0 / 1440.0) * n4
    alpha3 = (61.0 / 240.0) * n3 - (103.0 / 140.0) * n4
    alpha4 = (49561.0 / 161280.0) * n4

    xi = xi_p
    eta = eta_p
    for j, alpha_j in enumerate((alpha1, alpha2, alpha3, alpha4), start=1):
        xi += alpha_j * math.sin(2.0 * j * xi_p) * math.cosh(2.0 * j * eta_p)
        eta += alpha_j * math.cos(2.0 * j * xi_p) * math.sinh(2.0 * j * eta_p)

    easting = UTM_FALSE_EASTING + UTM_K0 * a_rect * eta
    northing = UTM_FALSE_NORTHING_SOUTH + UTM_K0 * a_rect * xi

    # Factor de escala puntual aproximado
    cos_phi = math.cos(phi)
    k_scale = UTM_K0 * (1.0 + (dlam ** 2 * cos_phi ** 2) / 2.0)
    return easting, northing, k_scale


def read_gpx(gpx_path: Path) -> tuple[dict[str, Any], list[dict[str, Any]], list[RawPoint]]:
    """Lee archivo GPX 1.1 y extrae metadata, waypoints y trackpoints."""
    tree = ET.parse(gpx_path)
    root = tree.getroot()

    # Metadata
    meta_el = root.find("gpx:metadata", GPX_NS)
    metadata: dict[str, Any] = {
        "gpx_version": root.attrib.get("version"),
        "creator": root.attrib.get("creator"),
        "name": None,
        "author": None,
        "time": None,
        "link": None,
    }
    if meta_el is not None:
        name_el = meta_el.find("gpx:name", GPX_NS)
        time_el = meta_el.find("gpx:time", GPX_NS)
        author_el = meta_el.find("gpx:author/gpx:name", GPX_NS)
        link_el = meta_el.find("gpx:link", GPX_NS)
        metadata["name"] = name_el.text.strip() if name_el is not None and name_el.text else None
        metadata["time"] = time_el.text.strip() if time_el is not None and time_el.text else None
        metadata["author"] = author_el.text.strip() if author_el is not None and author_el.text else None
        metadata["link"] = link_el.attrib.get("href") if link_el is not None else None

    # Waypoints
    waypoints: list[dict[str, Any]] = []
    for idx, wpt in enumerate(root.findall("gpx:wpt", GPX_NS)):
        ele_el = wpt.find("gpx:ele", GPX_NS)
        time_el = wpt.find("gpx:time", GPX_NS)
        name_el = wpt.find("gpx:name", GPX_NS)
        cmt_el = wpt.find("gpx:cmt", GPX_NS)
        desc_el = wpt.find("gpx:desc", GPX_NS)
        waypoints.append(
            {
                "index": idx,
                "lat": float(wpt.attrib["lat"]),
                "lon": float(wpt.attrib["lon"]),
                "ele": float(ele_el.text) if ele_el is not None and ele_el.text else None,
                "time": time_el.text.strip() if time_el is not None and time_el.text else None,
                "name": name_el.text.strip() if name_el is not None and name_el.text else f"waypoint_{idx}",
                "cmt": cmt_el.text.strip() if cmt_el is not None and cmt_el.text else "",
                "desc": desc_el.text.strip() if desc_el is not None and desc_el.text else "",
            }
        )

    # Trackpoints
    trackpoints: list[RawPoint] = []
    idx = 0
    for trkpt in root.findall(".//gpx:trk/gpx:trkseg/gpx:trkpt", GPX_NS):
        ele_el = trkpt.find("gpx:ele", GPX_NS)
        time_el = trkpt.find("gpx:time", GPX_NS)
        trackpoints.append(
            RawPoint(
                index=idx,
                lat=float(trkpt.attrib["lat"]),
                lon=float(trkpt.attrib["lon"]),
                ele=float(ele_el.text) if ele_el is not None and ele_el.text else None,
                time_iso=time_el.text.strip() if time_el is not None and time_el.text else None,
            )
        )
        idx += 1

    return metadata, waypoints, trackpoints


def smooth_elevations_gaussian(distances: list[float], elevations: list[float], sigma_m: float = 35.0) -> list[float]:
    """Suaviza el perfil de elevacion usando un kernel gaussiano en el dominio de la distancia."""
    n = len(distances)
    smoothed: list[float] = []
    radius_m = sigma_m * 3.0
    two_sigma_sq = 2.0 * sigma_m * sigma_m

    left = 0
    for i in range(n):
        di = distances[i]
        while left < i and di - distances[left] > radius_m:
            left += 1
        w_sum = 0.0
        val_sum = 0.0
        j = left
        while j < n and distances[j] - di <= radius_m:
            dd = distances[j] - di
            w = math.exp(-(dd * dd) / two_sigma_sq)
            w_sum += w
            val_sum += w * elevations[j]
            j += 1
        smoothed.append(val_sum / w_sum if w_sum > 0.0 else elevations[i])
    return smoothed


def project_point_to_polyline(
    px: float,
    py: float,
    poly_utm: list[tuple[float, float]],
    cum_dist_m: list[float],
) -> tuple[int, float, float, float]:
    """
    Proyecta un punto UTM (px, py) sobre la polilinea de la ruta.
    Retorna (segment_idx, t_clamped, route_dist_m, lateral_offset_m).
    """
    best_dist_sq = float("inf")
    best_seg = 0
    best_t = 0.0

    for i in range(len(poly_utm) - 1):
        ax, ay = poly_utm[i]
        bx, by = poly_utm[i + 1]
        vx = bx - ax
        vy = by - ay
        seg_len_sq = vx * vx + vy * vy
        if seg_len_sq == 0.0:
            t = 0.0
            cx, cy = ax, ay
        else:
            t = ((px - ax) * vx + (py - ay) * vy) / seg_len_sq
            t = max(0.0, min(1.0, t))
            cx = ax + t * vx
            cy = ay + t * vy
        dx = px - cx
        dy = py - cy
        d_sq = dx * dx + dy * dy
        if d_sq < best_dist_sq:
            best_dist_sq = d_sq
            best_seg = i
            best_t = t

    seg_d = cum_dist_m[best_seg + 1] - cum_dist_m[best_seg]
    route_dist = cum_dist_m[best_seg] + best_t * seg_d
    return best_seg, best_t, route_dist, math.sqrt(best_dist_sq)


def process_gpx(input_path: Path, output_dir: Path) -> dict[str, Any]:
    metadata, raw_waypoints, trackpoints = read_gpx(input_path)
    if len(trackpoints) < 2:
        raise ValueError("El archivo GPX debe contener al menos 2 trackpoints.")

    # Origen local: primer trackpoint de la ruta
    origin_raw = trackpoints[0]
    origin_easting, origin_northing, origin_k = wgs84_to_utm17s(origin_raw.lat, origin_raw.lon)
    origin_ele = origin_raw.ele if origin_raw.ele is not None else 0.0

    cum_dist_m: list[float] = [0.0]
    cum_dist_3d_m: list[float] = [0.0]
    utm_coords: list[tuple[float, float]] = []
    elevations_raw: list[float] = []
    anomalies: list[dict[str, Any]] = []

    gross_pos_gain = 0.0
    gross_neg_gain = 0.0

    prev_dt: datetime | None = None

    for i, pt in enumerate(trackpoints):
        easting, northing, k_scale = wgs84_to_utm17s(pt.lat, pt.lon)
        utm_coords.append((easting, northing))
        ele = pt.ele if pt.ele is not None else (elevations_raw[-1] if elevations_raw else 0.0)
        if pt.ele is None:
            anomalies.append({"trackpoint_index": i, "type": "missing_elevation", "detail": "Sin etiqueta <ele>"})
        elevations_raw.append(ele)

        cur_dt = parse_iso_time(pt.time_iso)

        if i > 0:
            prev_pt = trackpoints[i - 1]
            ds = vincenty_distance_m(prev_pt.lat, prev_pt.lon, pt.lat, pt.lon)
            dh = ele - elevations_raw[i - 1]
            ds_3d = math.hypot(ds, dh)
            cum_dist_m.append(cum_dist_m[-1] + ds)
            cum_dist_3d_m.append(cum_dist_3d_m[-1] + ds_3d)

            if dh > 0:
                gross_pos_gain += dh
            elif dh < 0:
                gross_neg_gain += abs(dh)

            # Deteccion de anomalias GPS
            if ds < 0.5:
                anomalies.append(
                    {
                        "trackpoint_index": i,
                        "type": "duplicate_or_static_point",
                        "step_distance_m": round(ds, 3),
                        "detail": "Distancia horizontal < 0.5 m respecto al punto anterior",
                    }
                )
            if ds > 150.0:
                anomalies.append(
                    {
                        "trackpoint_index": i,
                        "type": "horizontal_jump",
                        "step_distance_m": round(ds, 3),
                        "detail": "Salto horizontal > 150 m en un solo intervalo",
                    }
                )
            if abs(dh) > 25.0:
                anomalies.append(
                    {
                        "trackpoint_index": i,
                        "type": "vertical_jump",
                        "step_ele_m": round(dh, 3),
                        "detail": "Cambio vertical > 25 m en un solo intervalo",
                    }
                )
            if ds > 2.0 and abs(dh / ds) > 0.45:
                anomalies.append(
                    {
                        "trackpoint_index": i,
                        "type": "extreme_raw_slope",
                        "raw_slope_pct": round((dh / ds) * 100.0, 2),
                        "step_distance_m": round(ds, 3),
                        "step_ele_m": round(dh, 3),
                        "detail": "Pendiente bruta > 45% (posible ruido de altimetro/GPS)",
                    }
                )
            if cur_dt is not None and prev_dt is not None:
                dt_s = (cur_dt - prev_dt).total_seconds()
                if dt_s <= 0:
                    anomalies.append(
                        {
                            "trackpoint_index": i,
                            "type": "timestamp_non_monotonic",
                            "delta_time_s": dt_s,
                            "detail": "Marca de tiempo <= punto anterior",
                        }
                    )
                else:
                    speed_kmh = (ds / dt_s) * 3.6
                    if speed_kmh > 140.0:
                        anomalies.append(
                            {
                                "trackpoint_index": i,
                                "type": "speed_spike",
                                "speed_kmh": round(speed_kmh, 2),
                                "step_distance_m": round(ds, 3),
                                "delta_time_s": dt_s,
                                "detail": "Velocidad implicita > 140 km/h",
                            }
                        )
        prev_dt = cur_dt

    # Elevacion suavizada y pendientes
    elevations_smooth = smooth_elevations_gaussian(cum_dist_m, elevations_raw, sigma_m=35.0)
    slopes_pct: list[float] = []
    slopes_deg: list[float] = []
    for i in range(len(trackpoints)):
        i0 = max(0, i - 1)
        i1 = min(len(trackpoints) - 1, i + 1)
        dd = cum_dist_m[i1] - cum_dist_m[i0]
        if dd > 0.1:
            slope = (elevations_smooth[i1] - elevations_smooth[i0]) / dd
        else:
            slope = 0.0
        slopes_pct.append(slope * 100.0)
        slopes_deg.append(math.degrees(math.atan(slope)))

    # Construir puntos procesados para route.json
    processed_points: list[dict[str, Any]] = []
    for i, pt in enumerate(trackpoints):
        easting, northing = utm_coords[i]
        local_x = easting - origin_easting
        local_y = elevations_raw[i] - origin_ele
        local_z = -(northing - origin_northing)
        processed_points.append(
            {
                "index": i,
                "lat": pt.lat,
                "lon": pt.lon,
                "ele_m": round(elevations_raw[i], 3),
                "ele_smooth_m": round(elevations_smooth[i], 3),
                "time": pt.time_iso,
                "utm_easting": round(easting, 3),
                "utm_northing": round(northing, 3),
                "local_pos": [round(local_x, 3), round(local_y, 3), round(local_z, 3)],
                "dist_m": round(cum_dist_m[i], 3),
                "dist_3d_m": round(cum_dist_3d_m[i], 3),
                "slope_pct": round(slopes_pct[i], 3),
                "slope_deg": round(slopes_deg[i], 3),
            }
        )

    # Procesar y asociar waypoints
    processed_waypoints: list[dict[str, Any]] = []
    for wpt in raw_waypoints:
        we, wn, _ = wgs84_to_utm17s(wpt["lat"], wpt["lon"])
        seg_idx, seg_t, route_dist_m, lateral_offset_m = project_point_to_polyline(we, wn, utm_coords, cum_dist_m)
        nearest_idx = seg_idx if seg_t < 0.5 else seg_idx + 1
        w_ele = wpt["ele"] if wpt["ele"] is not None else elevations_raw[nearest_idx]
        name_lower = wpt["name"].lower()
        category = "descanso" if "descanso" in name_lower else "punto_interes"
        processed_waypoints.append(
            {
                "id": f"wpt_{wpt['index']:02d}",
                "index": wpt["index"],
                "name": wpt["name"],
                "category": category,
                "lat": wpt["lat"],
                "lon": wpt["lon"],
                "ele_m": round(w_ele, 3),
                "time": wpt["time"],
                "utm_easting": round(we, 3),
                "utm_northing": round(wn, 3),
                "local_pos": [
                    round(we - origin_easting, 3),
                    round(w_ele - origin_ele, 3),
                    round(-(wn - origin_northing), 3),
                ],
                "route_dist_m": round(route_dist_m, 3),
                "route_dist_km": round(route_dist_m / 1000.0, 4),
                "lateral_offset_m": round(lateral_offset_m, 3),
                "nearest_trackpoint_index": nearest_idx,
                "segment_index": seg_idx,
                "segment_t": round(seg_t, 5),
                "cmt": wpt["cmt"],
                "desc": wpt["desc"],
            }
        )

    # Ordenar waypoints por distancia a lo largo de la ruta para construir segmentos
    sorted_wpts = sorted(processed_waypoints, key=lambda w: w["route_dist_m"])

    # Definir hitos de segmentacion: Inicio -> Waypoints -> Fin
    milestones: list[dict[str, Any]] = [
        {"id": "start", "name": "Inicio (Catamayo)", "trackpoint_index": 0, "dist_m": 0.0}
    ]
    for w in sorted_wpts:
        milestones.append(
            {
                "id": w["id"],
                "name": w["name"],
                "trackpoint_index": w["nearest_trackpoint_index"],
                "dist_m": w["route_dist_m"],
            }
        )
    milestones.append(
        {
            "id": "end",
            "name": "Fin (Loja / El Cisne tramo)",
            "trackpoint_index": len(trackpoints) - 1,
            "dist_m": cum_dist_m[-1],
        }
    )

    segments: list[dict[str, Any]] = []
    for s_idx in range(len(milestones) - 1):
        m_start = milestones[s_idx]
        m_end = milestones[s_idx + 1]
        i_start = m_start["trackpoint_index"]
        i_end = m_end["trackpoint_index"]
        if i_end <= i_start:
            continue
        seg_gain = 0.0
        seg_loss = 0.0
        for k in range(i_start + 1, i_end + 1):
            dh = elevations_raw[k] - elevations_raw[k - 1]
            if dh > 0:
                seg_gain += dh
            elif dh < 0:
                seg_loss += abs(dh)
        seg_len_m = cum_dist_m[i_end] - cum_dist_m[i_start]
        seg_slopes = slopes_pct[i_start : i_end + 1]
        avg_slope = ((elevations_raw[i_end] - elevations_raw[i_start]) / seg_len_m * 100.0) if seg_len_m > 0 else 0.0
        segments.append(
            {
                "segment_id": f"seg_{s_idx:02d}",
                "from_id": m_start["id"],
                "from_name": m_start["name"],
                "to_id": m_end["id"],
                "to_name": m_end["name"],
                "trackpoint_start_index": i_start,
                "trackpoint_end_index": i_end,
                "start_dist_m": round(cum_dist_m[i_start], 3),
                "end_dist_m": round(cum_dist_m[i_end], 3),
                "length_m": round(seg_len_m, 3),
                "length_km": round(seg_len_m / 1000.0, 4),
                "start_ele_m": round(elevations_raw[i_start], 3),
                "end_ele_m": round(elevations_raw[i_end], 3),
                "net_ele_m": round(elevations_raw[i_end] - elevations_raw[i_start], 3),
                "ele_gain_m": round(seg_gain, 3),
                "ele_loss_m": round(seg_loss, 3),
                "avg_slope_pct": round(avg_slope, 3),
                "max_slope_pct": round(max(seg_slopes), 3),
                "min_slope_pct": round(min(seg_slopes), 3),
            }
        )

    ele_min = min(elevations_raw)
    ele_max = max(elevations_raw)

    common_meta = {
        "source_file": input_path.name,
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "gpx_metadata": metadata,
        "projection": {
            "crs": UTM_EPSG,
            "name": "WGS 84 / UTM zone 17S",
            "central_meridian_deg": UTM_LON0_DEG,
            "scale_factor_k0": UTM_K0,
            "origin_scale_factor": round(origin_k, 8),
        },
        "local_origin": {
            "reference": "trackpoint_0",
            "lat": origin_raw.lat,
            "lon": origin_raw.lon,
            "ele_m": round(origin_ele, 3),
            "utm_easting": round(origin_easting, 3),
            "utm_northing": round(origin_northing, 3),
            "godot_convention": "1 unidad = 1 metro; +X = Este, +Y = Arriba (elevacion), -Z = Norte",
        },
        "summary": {
            "trackpoint_count": len(trackpoints),
            "waypoint_count": len(processed_waypoints),
            "rest_waypoint_count": sum(1 for w in processed_waypoints if w["category"] == "descanso"),
            "total_distance_m": round(cum_dist_m[-1], 3),
            "total_distance_km": round(cum_dist_m[-1] / 1000.0, 4),
            "total_distance_3d_m": round(cum_dist_3d_m[-1], 3),
            "ele_min_m": round(ele_min, 3),
            "ele_max_m": round(ele_max, 3),
            "gross_ele_gain_m": round(gross_pos_gain, 3),
            "gross_ele_loss_m": round(gross_neg_gain, 3),
            "net_ele_change_m": round(elevations_raw[-1] - elevations_raw[0], 3),
            "anomaly_count": len(anomalies),
            "vehicle_recording_warning": "Trayecto registrado en vehiculo; tiempos y velocidades excluidos de parametros fisiologicos.",
        },
    }

    output_dir.mkdir(parents=True, exist_ok=True)

    route_json = {"metadata": common_meta, "points": processed_points, "anomalies": anomalies}
    waypoints_json = {"metadata": common_meta["projection"], "local_origin": common_meta["local_origin"], "waypoints": processed_waypoints}
    elevation_json = {
        "metadata": {
            "smoothing_method": "gaussian_distance_kernel",
            "smoothing_sigma_m": 35.0,
            "total_distance_m": round(cum_dist_m[-1], 3),
            "ele_min_m": round(ele_min, 3),
            "ele_max_m": round(ele_max, 3),
            "gross_ele_gain_m": round(gross_pos_gain, 3),
            "gross_ele_loss_m": round(gross_neg_gain, 3),
        },
        "samples": [
            {
                "index": p["index"],
                "dist_m": p["dist_m"],
                "ele_m": p["ele_m"],
                "ele_smooth_m": p["ele_smooth_m"],
                "slope_pct": p["slope_pct"],
                "slope_deg": p["slope_deg"],
            }
            for p in processed_points
        ],
    }
    segments_json = {"metadata": common_meta["summary"], "segments": segments}

    (output_dir / "route.json").write_text(json.dumps(route_json, indent=2, ensure_ascii=False), encoding="utf-8")
    (output_dir / "waypoints.json").write_text(json.dumps(waypoints_json, indent=2, ensure_ascii=False), encoding="utf-8")
    (output_dir / "elevation_profile.json").write_text(json.dumps(elevation_json, indent=2, ensure_ascii=False), encoding="utf-8")
    (output_dir / "segments.json").write_text(json.dumps(segments_json, indent=2, ensure_ascii=False), encoding="utf-8")

    return {
        "summary": common_meta["summary"],
        "waypoints": processed_waypoints,
        "segments": segments,
        "anomalies": anomalies,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Procesador GPX 1.1 a JSON metrico (UTM 17S) para Godot 4.")
    parser.add_argument("--input", type=Path, default=Path("geodata/raw/catamayo-loja.gpx"))
    parser.add_argument("--output-dir", type=Path, default=Path("geodata/processed"))
    args = parser.parse_args()

    result = process_gpx(args.input, args.output_dir)
    print(json.dumps(result["summary"], indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
