#!/usr/bin/env bash
set -euo pipefail
engine_dir=$(cd "$(dirname "$0")/.." && pwd)
probe_dir=$(mktemp -d)
trap 'rm -rf "$probe_dir"' EXIT
# Link the production engine sources through GNU ld wrappers so allocations
# and mutex locks inside the measured render callback are observable.
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/realtime_probe.c" "$engine_dir"/tunner_*.c \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/probe"
"$probe_dir/probe"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/dezippering_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/dezippering_test"
"$probe_dir/dezippering_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/sequencer_abi_v1_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/sequencer_abi_v1_test"
"$probe_dir/sequencer_abi_v1_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/file_stream_test.c" "$engine_dir"/tunner_*.c \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -Wl,--wrap=fopen,--wrap=fread,--wrap=fseek,--wrap=fclose,--wrap=open,--wrap=read,--wrap=nanosleep \
  -lm -ldl -pthread -o "$probe_dir/file_stream_test"
"$probe_dir/file_stream_test" "$engine_dir/tests/fixtures/dsp13b_valid.flac"
