#!/usr/bin/env python3
"""Enforce the repository LOC cap on source files changed between two Git refs."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

MAX_LOC = 700
SOURCE_EXTENSIONS = {
    ".c", ".cc", ".cpp", ".cxx", ".h", ".hh", ".hpp", ".hxx",
    ".dart", ".m", ".mm", ".swift", ".rs", ".py", ".js", ".jsx",
    ".ts", ".tsx", ".java", ".kt", ".kts", ".sh", ".bash",
    ".cmake", ".gradle",
}


def validate_revision(value: str) -> str:
    """Allow simple Git refs only; reject option-like and expression syntax."""
    if (
        not re.fullmatch(r"[A-Za-z0-9_./-]{1,200}", value)
        or value.startswith("-")
        or value.endswith(("/", "."))
        or ".." in value
        or "//" in value
        or "@{" in value
    ):
        raise argparse.ArgumentTypeError(
            "revision must be a simple Git ref (letters, digits, _, ., /, -)"
        )
    return value


def resolve_commit(revision: str) -> str:
    """Resolve a validated CLI revision to a commit object before using Git diff."""
    revision = validate_revision(revision)
    result = subprocess.run(
        ["git", "rev-parse", "--verify", "--end-of-options", f"{revision}^{{commit}}"],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    return result.stdout.decode("ascii").strip()


def changed_paths(base: str, head: str) -> list[tuple[str, str]]:
    """Return (status, path) pairs, using the destination path for renames."""
    base_commit = resolve_commit(base)
    head_commit = resolve_commit(head)
    result = subprocess.run(
        ["git", "diff", "--name-status", "-z", f"{base_commit}...{head_commit}"],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    fields = result.stdout.decode("utf-8", errors="surrogateescape").split("\0")
    if fields and fields[-1] == "":
        fields.pop()
    changes: list[tuple[str, str]] = []
    index = 0
    while index < len(fields):
        status = fields[index]
        index += 1
        if status.startswith(("R", "C")):
            if index + 1 >= len(fields):
                raise ValueError("Malformed rename/copy record from git diff")
            old_path, new_path = fields[index : index + 2]
            index += 2
            changes.append((status, new_path))
        else:
            if index >= len(fields):
                raise ValueError("Malformed file record from git diff")
            path = fields[index]
            index += 1
            changes.append((status, path))
    return changes


def is_source(path: str) -> bool:
    candidate = Path(path)
    if candidate.suffix.lower() not in SOURCE_EXTENSIONS:
        return False
    if any(part in {".git", "build", ".dart_tool", "vendor"} for part in candidate.parts):
        return False
    return True


def count_lines(path: Path) -> int:
    return len(path.read_text(encoding="utf-8", errors="replace").splitlines())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", required=True, type=validate_revision, help="Base ref, commonly origin/qa")
    parser.add_argument("--head", default="HEAD", type=validate_revision, help="Proposed ref (default: HEAD)")
    parser.add_argument("--max-loc", type=int, default=MAX_LOC)
    args = parser.parse_args()
    if args.max_loc < 1:
        parser.error("--max-loc must be positive")

    try:
        changes = changed_paths(args.base, args.head)
    except (subprocess.CalledProcessError, ValueError) as error:
        detail = getattr(error, "stderr", b"")
        if isinstance(detail, bytes):
            detail = detail.decode("utf-8", errors="replace").strip()
        print(f"LOC check could not inspect Git diff: {detail or error}", file=sys.stderr)
        return 2

    candidates: list[tuple[str, int]] = []
    for status, relative_path in changes:
        if status.startswith("D") or not is_source(relative_path):
            continue
        path = Path(relative_path)
        if not path.is_file():
            print(f"LOC check cannot read changed source file: {relative_path}", file=sys.stderr)
            return 2
        candidates.append((relative_path, count_lines(path)))

    violations = [(path, count) for path, count in candidates if count > args.max_loc]
    if violations:
        for path, count in violations:
            print(f"{path}: {count} LOC (maximum {args.max_loc})")
        return 1
    if candidates:
        print(f"LOC check passed: {len(candidates)} changed source file(s), maximum {args.max_loc} LOC.")
    else:
        print("LOC check passed: no changed source files to inspect.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
