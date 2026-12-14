import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parents[2] / "tool" / "compare_dsp05_benchmarks.py"
SPEC = importlib.util.spec_from_file_location("compare_dsp05_benchmarks", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


def sample() -> dict:
    return {
        "schema_version": 1,
        "host": "linux",
        "windows_requested": 300,
        "windows_completed": 300,
        "windows_dropped": 0,
        "dart_sync_us": {"p95": 100.0},
        "native_window_processing_us": {"p95": 80.0},
        "native_submit_to_snapshot_us": {"p95": 2000.0},
        "process_cpu_per_completed_window_ns": 100000.0,
        "native_allocated_bytes": 246088,
        "rss_delta_bytes": 1024,
    }


class CompareDsp05BenchmarksTest(unittest.TestCase):
    def test_equal_baseline_is_not_regression(self) -> None:
        report, regression = MODULE.compare(sample(), sample())
        self.assertFalse(regression)
        self.assertIn("sin regresión material", report)

    def test_change_under_both_materiality_limits_is_not_regression(self) -> None:
        head = sample()
        head["dart_sync_us"]["p95"] = 110.0
        _, regression = MODULE.compare(sample(), head)
        self.assertFalse(regression)

    def test_change_over_both_limits_is_regression(self) -> None:
        head = sample()
        head["dart_sync_us"]["p95"] = 130.0
        report, regression = MODULE.compare(sample(), head)
        self.assertTrue(regression)
        self.assertIn("Regresión", report)

    def test_different_hosts_are_rejected(self) -> None:
        head = sample()
        head["host"] = "macos"
        with self.assertRaises(MODULE.InvalidBenchmark):
            MODULE.compare(sample(), head)

    def test_incomplete_benchmark_is_rejected(self) -> None:
        data = sample()
        data["windows_dropped"] = 1
        with tempfile.TemporaryDirectory(dir=MODULE.REPOSITORY_ROOT) as directory:
            path = Path(directory) / "benchmark.json"
            path.write_text(json.dumps(data), encoding="utf-8")
            with self.assertRaises(MODULE.InvalidBenchmark):
                MODULE.load_benchmark(path)

    def test_non_object_json_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory(dir=MODULE.REPOSITORY_ROOT) as directory:
            path = Path(directory) / "benchmark.json"
            path.write_text("[]", encoding="utf-8")
            with self.assertRaises(MODULE.InvalidBenchmark):
                MODULE.load_benchmark(path)

    def test_paths_outside_repository_are_rejected(self) -> None:
        with self.assertRaises(MODULE.InvalidBenchmark):
            MODULE.repository_path(Path("/tmp/untrusted-benchmark.json"))

    def test_non_finite_metric_is_rejected(self) -> None:
        head = sample()
        head["dart_sync_us"]["p95"] = float("nan")
        with self.assertRaises(MODULE.InvalidBenchmark):
            MODULE.compare(sample(), head)


if __name__ == "__main__":
    unittest.main()
