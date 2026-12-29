#!/usr/bin/env bash
set -euo pipefail
engine_dir=$(cd "$(dirname "$0")/.." && pwd)
repo_root=$(cd "$engine_dir/../.." && pwd)
probe_dir=$(mktemp -d)
trap 'rm -rf "$probe_dir"' EXIT
cd "$repo_root"
sf2_path_define="-DTUNNER_TEST_SF2_PATH=\"$repo_root/assets/soundfonts/TimGM6mb.sf2\""
# Link the production engine sources through GNU ld wrappers so allocations
# and mutex locks inside the actual miniaudio callback are observable.
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$sf2_path_define" \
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
# Validate file streaming and polyphase resampling through the modular engine.
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/file_stream_test.c" "$engine_dir"/tunner_*.c \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -Wl,--wrap=fopen,--wrap=fread,--wrap=fseek,--wrap=fclose,--wrap=open,--wrap=read,--wrap=nanosleep \
  -lm -ldl -pthread -o "$probe_dir/file_stream_test"
"$probe_dir/file_stream_test" "$engine_dir/tests/fixtures/dsp13b_valid.flac"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/polyphase_resampler_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/polyphase_resampler_test"
"$probe_dir/polyphase_resampler_test"
cc -std=c11 -D_GNU_SOURCE -O1 -DTUNNER_RESAMPLER_FORCE_SCALAR -I"$engine_dir" \
  "$engine_dir/tests/polyphase_resampler_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/polyphase_resampler_scalar_test"
"$probe_dir/polyphase_resampler_scalar_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/sidechain_ducking_test.c" "$engine_dir"/tunner_*.c \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/sidechain_ducking_test"
"$probe_dir/sidechain_ducking_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/latency_info_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/latency_info_test"
"$probe_dir/latency_info_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/split_cue_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/split_cue_test"
"$probe_dir/split_cue_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$sf2_path_define" \
  "$engine_dir/tests/multi_sf2_bank_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/multi_sf2_bank_test"
"$probe_dir/multi_sf2_bank_test"
cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -I"$engine_dir" \
  "$engine_dir/tests/offline_bounce_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -lm -ldl -pthread -o "$probe_dir/offline_bounce_test"
"$probe_dir/offline_bounce_test"
cc -std=c11 -D_GNU_SOURCE -O1 -Wall -Wextra -I"$engine_dir" -I"$repo_root/native/dsp" \
  "$engine_dir/tests/aec_nlms_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/aec_nlms_test"
"$probe_dir/aec_nlms_test"
cc -std=c11 -D_GNU_SOURCE -O1 -Wall -Wextra -I"$engine_dir" \
  "$sf2_path_define" \
  "$engine_dir/tests/sf2_voice_pool_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/sf2_voice_pool_test"
"$probe_dir/sf2_voice_pool_test"
cc -std=c11 -D_GNU_SOURCE -O1 -I"$engine_dir" \
  "$engine_dir/tests/multiband_limiter_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/multiband_limiter_test"
"$probe_dir/multiband_limiter_test"
cc -std=c11 -D_GNU_SOURCE -O1 -Wall -Wextra -I"$engine_dir" \
  "$engine_dir/tests/input_hotswap_test.c" "$engine_dir"/tunner_*.c "$repo_root/native/dsp/tunner_aec.c" \
  -lm -ldl -pthread -o "$probe_dir/input_hotswap_test"
"$probe_dir/input_hotswap_test"
cc -std=c11 -D_GNU_SOURCE -O1 -Wall -Wextra -I"$engine_dir" \
  "$engine_dir/tests/beat_fx_test.c" "$engine_dir"/tunner_*.c \
  -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock \
  -lm -ldl -pthread -o "$probe_dir/beat_fx_test"
"$probe_dir/beat_fx_test"
cc -std=c11 -D_GNU_SOURCE -O1 -Wall -Wextra -I"$engine_dir" \
  "$engine_dir/tests/dj_stems_isolation_test.c" "$engine_dir"/tunner_*.c \
  -lm -ldl -pthread -o "$probe_dir/dj_stems_isolation_test"
"$probe_dir/dj_stems_isolation_test"
# El motor se compila una vez para las tres pruebas de la cadena de tempo y tono.
mkdir "$probe_dir/time_pitch"
(cd "$probe_dir/time_pitch" && cc -std=c11 -D_GNU_SOURCE -O2 -I"$engine_dir" -c "$engine_dir"/tunner_*.c)
for test in time_pitch_test time_pitch_dsp_test time_pitch_long_test; do
  wraps=()
  if [ "$test" = time_pitch_test ]; then
    wraps=(-Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=pthread_mutex_lock)
  fi
  cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -I"$engine_dir" \
    "$engine_dir/tests/$test.c" "$probe_dir"/time_pitch/*.o ${wraps[@]+"${wraps[@]}"} \
    -lm -ldl -pthread -o "$probe_dir/$test"
  "$probe_dir/$test"
done
