import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import process_gpx  # noqa: E402


class TestProcessGpx(unittest.TestCase):
    def test_vincenty_known_zero_and_symmetry(self) -> None:
        self.assertEqual(process_gpx.vincenty_distance_m(-3.986592, -79.358935, -3.986592, -79.358935), 0.0)
        d1 = process_gpx.vincenty_distance_m(-3.986592, -79.358935, -3.981030, -79.345107)
        d2 = process_gpx.vincenty_distance_m(-3.981030, -79.345107, -3.986592, -79.358935)
        self.assertAlmostEqual(d1, d2, places=6)
        self.assertGreater(d1, 1500.0)
        self.assertLess(d1, 1750.0)

    def test_utm17s_projection_bounds(self) -> None:
        e, n, k = process_gpx.wgs84_to_utm17s(-3.986592, -79.358935)
        # Catamayo esta en UTM 17S alrededor de E=682195, N=9559173
        self.assertGreater(e, 680000.0)
        self.assertLess(e, 700000.0)
        self.assertGreater(n, 9550000.0)
        self.assertLess(n, 9570000.0)
        self.assertGreater(k, 0.9996)
        self.assertLess(k, 1.001)

    def test_generated_outputs_exist_and_match_gpx(self) -> None:
        base = Path(__file__).resolve().parent.parent / "geodata" / "processed"
        for name in ("route.json", "waypoints.json", "elevation_profile.json", "segments.json"):
            self.assertTrue((base / name).exists(), f"Falta {name}")

        route = json.loads((base / "route.json").read_text(encoding="utf-8"))
        self.assertEqual(route["metadata"]["summary"]["trackpoint_count"], 2724)
        self.assertEqual(route["metadata"]["summary"]["waypoint_count"], 12)
        self.assertEqual(route["metadata"]["summary"]["rest_waypoint_count"], 5)
        self.assertEqual(route["points"][0]["local_pos"], [0.0, 0.0, 0.0])

        wpts = json.loads((base / "waypoints.json").read_text(encoding="utf-8"))
        self.assertEqual(len(wpts["waypoints"]), 12)
        self.assertEqual(wpts["waypoints"][0]["name"], "descanso 1")
        self.assertEqual(wpts["waypoints"][1]["name"], "punto 2")

    def test_scenarios_and_13_links_from_events_config(self) -> None:
        base = Path(__file__).resolve().parent.parent / "geodata" / "processed"
        scenarios_doc = json.loads((base / "scenarios.json").read_text(encoding="utf-8"))
        self.assertEqual(scenarios_doc["metadata"]["scenario_count"], 14)
        self.assertEqual(scenarios_doc["metadata"]["link_count"], 13)
        self.assertEqual(len(scenarios_doc["scenarios"]), 14)
        self.assertEqual(len(scenarios_doc["links"]), 13)

        e01 = next(s for s in scenarios_doc["scenarios"] if s["id"] == "e01")
        e02 = next(s for s in scenarios_doc["scenarios"] if s["id"] == "e02")
        self.assertEqual(e01["priority"], "gpe_s8")
        self.assertEqual(e02["priority"], "gpe_s8")
        self.assertAlmostEqual(e01["gpx"]["route_dist_m"], 2870.32, places=2)
        self.assertAlmostEqual(e02["gpx"]["route_dist_m"], 4486.411, places=2)

        lnk01 = scenarios_doc["links"][1]
        self.assertEqual(lnk01["from_event_id"], "e01")
        self.assertEqual(lnk01["to_event_id"], "e02")
        self.assertEqual(lnk01["portal_color"], "#38BDF8")
        self.assertAlmostEqual(lnk01["omitted_distance_nominal_m"], 1596.091, places=2)


if __name__ == "__main__":
    unittest.main()
