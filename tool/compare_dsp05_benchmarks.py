#!/usr/bin/env python3
"""Compare paired DSP-05 AOT benchmark JSON files and emit a Markdown report."""

import json
import math
import sys
from pathlib import Path

RELATIVE_LIMIT = 0.20
ABSOLUTE_LIMIT_US = 10.0
REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
TIMED_METRICS = (
    ("Dart FFT p95", ("dart_sync_us", "p95"), 1.0),
    ("C worker processing p95", ("native_window_processing_us", "p95"), 1.0),
    ("Submit to snapshot p95", ("native_submit_to_snapshot_us", "p95"), 1.0),
    ("Process CPU / window", ("process_cpu_per_completed_window_ns",), 0.001),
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


def metric(data: dict, path: tuple[str, ...]) -> float:
    value = data
    for key in path:
        value = value[key]
    number = float(value)
    if not math.isfinite(number) or number <= 0:
        raise InvalidBenchmark(f"Invalid positive metric {'.'.join(path)}")
    return number


def compare(base: dict, head: dict) -> tuple[str, bool]:
    if base["host"] != head["host"]:
        raise InvalidBenchmark("Base and head were measured on different hosts")
    lines = [
        f"### DSP-05 AOT benchmark — {head['host']}",
        "",
        "Base y head se midieron en el mismo runner. La detección compara p95 "
        "y marca regresión cuando supera **20% y 10 µs** simultáneamente.",
        "",
        "| Métrica | Base | Head | Cambio | Estado |",
        "|---|---:|---:|---:|---|",
    ]
    regression = False
    for label, path, scale in TIMED_METRICS:
        before = metric(base, path) * scale
        after = metric(head, path) * scale
        delta = after - before
        percent = delta / before
        material = delta > ABSOLUTE_LIMIT_US and percent > RELATIVE_LIMIT
        regression = regression or material
        status = "🔴 Regresión" if material else "✅ Dentro del margen"
        unit = "µs"
        lines.append(
            f"| {label} | {before:.2f} {unit} | {after:.2f} {unit} | "
            f"{percent:+.1%} ({delta:+.2f} {unit}) | {status} |"
        )

    base_memory = int(base["native_allocated_bytes"])
    head_memory = int(head["native_allocated_bytes"])
    memory_change = head_memory - base_memory
    lines.extend(
        [
            "",
            f"Memoria nativa reservada: {base_memory} B → {head_memory} B "
            f"({memory_change:+d} B; informativa, no bloquea).",
            f"RSS delta (informativo): {base['rss_delta_bytes']} B → "
            f"{head['rss_delta_bytes']} B.",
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
        base = load_benchmark(Path(sys.argv[1]))
        head = load_benchmark(Path(sys.argv[2]))
        report, regression = compare(base, head)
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
