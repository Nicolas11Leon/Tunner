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
        "dart_sync_us": {"p50": 80.0, "p95": 100.0},
        "native_window_processing_us": {"p50": 60.0, "p95": 80.0},
        "native_submit_to_snapshot_us": {"p50": 1900.0, "p95": 2000.0},
        "process_cpu_per_completed_window_ns": 100000.0,
        "native_allocated_bytes": 246088,
        "rss_delta_bytes": 1024,
    }


def five_samples() -> list[dict]:
    return [sample() for _ in range(5)]


class CompareDsp05BenchmarksTest(unittest.TestCase):
    def test_equal_baseline_is_not_regression(self) -> None:
        report, regression = MODULE.compare(five_samples(), five_samples())
        self.assertFalse(regression)
        self.assertIn("sin regresión material", report)

    def test_single_tail_outlier_does_not_gate(self) -> None:
        head = five_samples()
        head[0]["dart_sync_us"]["p95"] = 1000.0
        report, regression = MODULE.compare(five_samples(), head)
        self.assertFalse(regression)
        self.assertIn("Informativo", report)

    def test_change_under_both_materiality_limits_is_not_regression(self) -> None:
        head = five_samples()
        for run in head:
            run["dart_sync_us"]["p50"] = 90.0
        _, regression = MODULE.compare(five_samples(), head)
        self.assertFalse(regression)

    def test_change_over_both_limits_is_regression(self) -> None:
        head = five_samples()
        for run in head:
            run["dart_sync_us"]["p50"] = 110.0
        report, regression = MODULE.compare(five_samples(), head)
        self.assertTrue(regression)
        self.assertIn("Regresión", report)

    def test_identical_fft_is_diagnostic_but_worker_and_cpu_still_gate(self) -> None:
        head = five_samples()
        for run in head:
            run["dart_sync_us"]["p50"] = 150.0
        report, regression = MODULE.compare(five_samples(), head, unchanged_fft=True)
        self.assertFalse(regression)
        self.assertIn("fuentes idénticas", report)
        for field in ("worker", "cpu"):
            changed = five_samples()
            for run in changed:
                if field == "worker":
                    run["native_window_processing_us"]["p50"] = 100.0
                else:
                    run["process_cpu_per_completed_window_ns"] = 150000.0
            self.assertTrue(MODULE.compare(five_samples(), changed, unchanged_fft=True)[1])

    def test_fft_must_be_identical_and_sdk_only(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            base, head = Path(directory) / "base", Path(directory) / "head"
            for root in (base, head):
                path = root / MODULE.FFT_SOURCE
                path.parent.mkdir(parents=True)
                path.write_text("import 'dart:math';\n", encoding="utf-8")
            self.assertTrue(MODULE.same_standalone_fft(base, head))
            path = head / MODULE.FFT_SOURCE
            path.write_text("import 'dart:typed_data';\n", encoding="utf-8")
            self.assertFalse(MODULE.same_standalone_fft(base, head))
            for root in (base, head):
                (root / MODULE.FFT_SOURCE).write_text(
                    "import 'package:example/fft.dart';\n", encoding="utf-8"
                )
            self.assertFalse(MODULE.same_standalone_fft(base, head))
            (base / MODULE.FFT_SOURCE).unlink()
            self.assertFalse(MODULE.same_standalone_fft(base, head))

    def test_worker_identity_requires_all_sources_and_native_tree(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            base, head = Path(directory) / "base", Path(directory) / "head"
            paths = (*MODULE.WORKER_SOURCES, Path("native/dsp/worker.c"))
            for root in (base, head):
                for relative in paths:
                    path = root / relative
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text("same", encoding="utf-8")
            self.assertTrue(MODULE.same_worker_sources(base, head))
            (head / "native/dsp/worker.c").write_text("changed", encoding="utf-8")
            self.assertFalse(MODULE.same_worker_sources(base, head))
            (head / "native/dsp/worker.c").write_text("same", encoding="utf-8")
            (head / "native/dsp/new.c").write_text("new", encoding="utf-8")
            self.assertFalse(MODULE.same_worker_sources(base, head))
            (head / "native/dsp/new.c").unlink()
            (head / MODULE.WORKER_SOURCES[1]).unlink()
            self.assertFalse(MODULE.same_worker_sources(base, head))

    def test_cpu_is_diagnostic_only_for_identical_worker(self) -> None:
        head = five_samples()
        for run in head:
            run["process_cpu_per_completed_window_ns"] = 150000.0
        self.assertFalse(MODULE.compare(five_samples(), head, unchanged_worker=True)[1])
        self.assertTrue(MODULE.compare(five_samples(), head)[1])
        for run in head:
            run["native_window_processing_us"]["p50"] = 100.0
        self.assertTrue(MODULE.compare(five_samples(), head, unchanged_worker=True)[1])

    def test_different_hosts_are_rejected(self) -> None:
        head = five_samples()
        for run in head:
            run["host"] = "macos"
        with self.assertRaises(MODULE.InvalidBenchmark):
            MODULE.compare(five_samples(), head)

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

    def test_benchmark_directory_requires_five_rounds(self) -> None:
        with tempfile.TemporaryDirectory(dir=MODULE.REPOSITORY_ROOT) as directory:
            root = Path(directory)
            payload = json.dumps(sample())
            for index in range(5):
                (root / f"dsp05_benchmark_{index}.json").write_text(
                    payload, encoding="utf-8"
                )
            self.assertEqual(len(MODULE.load_benchmarks(root)), 5)
            (root / "dsp05_benchmark_4.json").unlink()
            with self.assertRaises(MODULE.InvalidBenchmark):
                MODULE.load_benchmarks(root)

    def test_non_finite_metric_is_rejected(self) -> None:
        head = five_samples()
        head[0]["dart_sync_us"]["p95"] = float("nan")
        with self.assertRaises(MODULE.InvalidBenchmark):
            MODULE.compare(five_samples(), head)


if __name__ == "__main__":
    unittest.main()
