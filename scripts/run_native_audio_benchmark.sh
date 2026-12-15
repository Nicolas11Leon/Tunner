#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build="${TUNNER_BENCH_BUILD_DIR:-$root/build/native-benchmark}"
mkdir -p "$build"
"${CC:-cc}" -std=c11 -O3 -Wall -Wextra -Werror \
  "$root/native/benchmarks/audio_blocks_benchmark.c" \
  "$root/native/engine/tunner_sequencer.c" \
  "$root/native/engine/tunner_sequencer_tempo.c" "$root/native/engine/tunner_sequencer_voice.c" \
  "$root/native/engine/tunner_sequencer_render.c" \
  "$root/native/dsp/tunner_dsp.c" -lm -o "$build/audio_blocks_benchmark"
"$build/audio_blocks_benchmark"
