#!/usr/bin/env bash
set -euo pipefail
engine_dir=$(cd "$(dirname "$0")/.." && pwd)
probe_dir=$(mktemp -d)
trap 'rm -rf "$probe_dir"' EXIT
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/realtime_binaural_probe.c" \
  "$engine_dir/tunner_audio_engine.c" \
  "$engine_dir/tunner_sequencer.c" \
  "$engine_dir/tunner_sf2_synth.c" \
  "$engine_dir/tunner_dj_fx.c" \
  "$engine_dir/tunner_binaural_panner.c" \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free \
  -Wl,--wrap=pthread_mutex_lock,--wrap=fopen,--wrap=fread,--wrap=fwrite \
  -Wl,--wrap=fclose,--wrap=fseek,--wrap=ftell,--wrap=open,--wrap=read,--wrap=write \
  -Wl,--wrap=pread,--wrap=pwrite,--wrap=lseek,--wrap=close \
  -lm -ldl -pthread -o "$probe_dir/realtime_binaural_probe"
"$probe_dir/realtime_binaural_probe"
