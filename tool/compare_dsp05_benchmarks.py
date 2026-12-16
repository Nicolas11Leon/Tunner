#!/usr/bin/env python3
"""Compare paired DSP-05 AOT benchmark JSON files and emit a Markdown report."""

import json
import math
import re
import statistics
import sys
from pathlib import Path

RELATIVE_LIMIT = 0.20
ABSOLUTE_LIMIT_US = 10.0
REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
GATED_METRICS = (
    ("Dart FFT / DSP frame p50", ("dart_sync_us", "p50"), 1.0),
    ("C worker processing p50", ("native_window_processing_us", "p50"), 1.0),
    ("Process CPU / window", ("process_cpu_per_completed_window_ns",), 0.001),
)
DIAGNOSTIC_METRICS = (
    ("Dart FFT / DSP frame p95", ("dart_sync_us", "p95"), 1.0),
    ("C worker processing p95", ("native_window_processing_us", "p95"), 1.0),
    ("Submit to snapshot p50", ("native_submit_to_snapshot_us", "p50"), 1.0),
    ("Submit to snapshot p95", ("native_submit_to_snapshot_us", "p95"), 1.0),
)


class InvalidBenchmark(ValueError):
    pass


def repository_path(path: Path) -> Path:
    resolved = path.resolve()
    try:
        resolved.relative_to(REPOSITORY_ROOT)
    except ValueError as error:
        raise InvalidBenchmark(f"Path must resolve inside the repository: {path}") from error
    return resolved


def load_benchmark(path: Path) -> dict:
    path = repository_path(path)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise InvalidBenchmark(f"Cannot read valid benchmark JSON at {path}: {error}")
    if not isinstance(data, dict):
        raise InvalidBenchmark(f"Benchmark root must be a JSON object in {path}")
    if data.get("schema_version") != 1:
        raise InvalidBenchmark(f"Unsupported schema_version in {path}")
    if data.get("host") not in ("linux", "macos"):
        raise InvalidBenchmark(f"Unsupported host in {path}: {data.get('host')}")
    requested = data.get("windows_requested")
    completed = data.get("windows_completed")
    dropped = data.get("windows_dropped")
    if not isinstance(requested, int) or requested <= 0:
        raise InvalidBenchmark(f"Invalid windows_requested in {path}")
    if completed != requested or dropped != 0:
        raise InvalidBenchmark(
            f"Incomplete benchmark in {path}: requested={requested}, "
            f"completed={completed}, dropped={dropped}"
        )
    for key in ("native_allocated_bytes", "rss_delta_bytes"):
        if not isinstance(data.get(key), int):
            raise InvalidBenchmark(f"Invalid {key} in {path}")
    return data


def load_benchmarks(directory: Path) -> list[dict]:
    directory = repository_path(directory)
    paths = sorted(directory.glob("dsp05_benchmark_*.json"))
    if len(paths) != 5:
        raise InvalidBenchmark(
            f"Expected 5 benchmark rounds in {directory}, found {len(paths)}"
        )
    return [load_benchmark(path) for path in paths]


def metric(data: dict, path: tuple[str, ...]) -> float:
    value = data
    for key in path:
        value = value[key]
    number = float(value)
    if not math.isfinite(number) or number <= 0:
        raise InvalidBenchmark(f"Invalid positive metric {'.'.join(path)}")
    return number


def median_metric(runs: list[dict], path: tuple[str, ...], scale: float) -> float:
    values = [metric(run, path) for run in runs]
    return statistics.median(values) * scale


FFT_SOURCE = Path("lib/core/audio/domain/radix2_fft_engine.dart")


def same_standalone_fft(base_root: Path, head_root: Path) -> bool:
    """Only recognize byte-identical FFT files importing Dart SDK libraries."""
    try:
        base = (base_root / FFT_SOURCE).read_bytes()
        head = (head_root / FFT_SOURCE).read_bytes()
        if base != head:
            return False
        source = head.decode("utf-8")
    except (OSError, UnicodeError):
        return False
    directives = re.findall(
        r"^\s*(?:import|export|part)\b[^;]*;", source, flags=re.MULTILINE
    )
    return bool(directives) and all(
        re.fullmatch(r"""\s*import\s+['"]dart:[a-zA-Z0-9_]+['"](?:\s+as\s+\w+)?\s*;""", directive)
        for directive in directives
    )


WORKER_SOURCES = (
    FFT_SOURCE,
    Path("lib/features/tuner/data/native_spectrum_worker_ffi.dart"),
    Path("lib/features/tuner/domain/i_native_spectrum_worker.dart"),
    Path("tool/bench_dsp05_native_spectrum_worker.dart"),
    Path("pubspec.lock"),
    Path("pubspec.yaml"),
)


def same_worker_sources(base_root: Path, head_root: Path) -> bool:
    """Require identical benchmark, bindings, dependencies and native build tree."""
    try:
        def files(root: Path) -> set[Path]:
            native = root / "native/dsp"
            if not native.is_dir():
                raise FileNotFoundError(native)
            return set(WORKER_SOURCES) | {
                path.relative_to(root) for path in native.rglob("*") if path.is_file()
            }

        base_files, head_files = files(base_root), files(head_root)
        return base_files == head_files and all(
            (base_root / path).read_bytes() == (head_root / path).read_bytes()
            for path in base_files
        )
    except OSError:
        return False


def compare(base: list[dict], head: list[dict], *, unchanged_fft: bool = False, unchanged_worker: bool = False) -> tuple[str, bool]:
    if len(base) != 5 or len(head) != 5:
        raise InvalidBenchmark("Base and head must each contain five rounds")
    hosts = {run["host"] for run in base + head}
    if len(hosts) != 1:
        raise InvalidBenchmark("Base and head were measured on different hosts")
    host = head[0]["host"]
    lines = [
        f"### DSP-05 AOT benchmark — {host}",
        "",
        "Base y head se midieron en el mismo runner durante cinco corridas alternadas. "
        "El gate compara la mediana de p50 del costo típico por ventana y CPU, "
        "y marca regresión cuando supera **20% y 10 µs** simultáneamente. "
        "El FFT y el CPU con fuentes completas idénticas se informan como diagnóstico.",
        "",
        "| Métrica | Base (mediana) | Head (mediana) | Cambio | Estado |",
        "|---|---:|---:|---:|---|",
    ]
    regression = False
    for label, path, scale in GATED_METRICS:
        before = median_metric(base, path, scale)
        after = median_metric(head, path, scale)
        delta = after - before
        percent = delta / before
        material = delta > ABSOLUTE_LIMIT_US and percent > RELATIVE_LIMIT
        diagnostic = (unchanged_fft and path == ("dart_sync_us", "p50")) or (
            unchanged_worker and path == ("process_cpu_per_completed_window_ns",)
        )
        regression = regression or (material and not diagnostic)
        status = ("Informativo: fuentes idénticas" if diagnostic else
                  "🔴 Regresión" if material else "✅ Dentro del margen")
        unit = "µs"
        lines.append(
            f"| {label} | {before:.2f} {unit} | {after:.2f} {unit} | "
            f"{percent:+.1%} ({delta:+.2f} {unit}) | {status} |"
        )
    for label, path, scale in DIAGNOSTIC_METRICS:
        before = median_metric(base, path, scale)
        after = median_metric(head, path, scale)
        delta = after - before
        percent = delta / before
        lines.append(
            f"| {label} | {before:.2f} µs | {after:.2f} µs | "
            f"{percent:+.1%} ({delta:+.2f} µs) | Informativo |"
        )

    base_memory = int(statistics.median(run["native_allocated_bytes"] for run in base))
    head_memory = int(statistics.median(run["native_allocated_bytes"] for run in head))
    memory_change = head_memory - base_memory
    base_rss = int(statistics.median(run["rss_delta_bytes"] for run in base))
    head_rss = int(statistics.median(run["rss_delta_bytes"] for run in head))
    lines.extend(
        [
            "",
            f"Memoria nativa reservada: {base_memory} B → {head_memory} B "
            f"({memory_change:+d} B; informativa, no bloquea).",
            f"RSS delta mediano (informativo): {base_rss} B → {head_rss} B.",
            "",
            ("**Resultado: regresión material detectada.**" if regression else
             "**Resultado: sin regresión material detectada.**"),
        ]
    )
    return "\n".join(lines) + "\n", regression


def main() -> int:
    if len(sys.argv) != 4:
        print(
            "usage: compare_dsp05_benchmarks.py BASE.json HEAD.json REPORT.md",
            file=sys.stderr,
        )
        return 2
    try:
        report_path = repository_path(Path(sys.argv[3]))
    except InvalidBenchmark as error:
        print(f"## DSP-05 AOT benchmark — inválido\n\n{error}")
        return 2
    try:
        base = load_benchmarks(Path(sys.argv[1]))
        head = load_benchmarks(Path(sys.argv[2]))
        unchanged_fft = same_standalone_fft(Path(sys.argv[1]).resolve().parent, REPOSITORY_ROOT)
        unchanged_worker = same_worker_sources(Path(sys.argv[1]).resolve().parent, REPOSITORY_ROOT)
        report, regression = compare(base, head, unchanged_fft=unchanged_fft, unchanged_worker=unchanged_worker)
        report_path.write_text(report, encoding="utf-8")
        print(report, end="")
        return 1 if regression else 0
    except (InvalidBenchmark, KeyError, TypeError, ValueError) as error:
        message = f"## DSP-05 AOT benchmark — inválido\n\n{error}\n"
        report_path.write_text(message, encoding="utf-8")
        print(message, end="")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
