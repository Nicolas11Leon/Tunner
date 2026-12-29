cmake_minimum_required(VERSION 3.10)
project(tunner_audio_engine C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

add_library(tunner_audio_engine SHARED
    tunner_audio_engine.c
    tunner_audio_engine_aec.c
    tunner_audio_engine_aec.h
    tunner_audio_engine_dsp.c
    tunner_audio_engine_graph.c
    tunner_audio_engine_mix.c
    tunner_audio_engine_time_pitch.c
    tunner_audio_engine_time_pitch.h
    tunner_audio_engine_clips.c
    tunner_audio_engine_resampler.c
    tunner_audio_engine_devices.c
    tunner_audio_engine_stream.c
    tunner_audio_engine_offline.c
    tunner_audio_engine.h
    tunner_audio_engine_resampler.h
    tunner_sequencer.c
    tunner_sequencer_tempo.c
    tunner_sequencer_voice.c
    tunner_sequencer_render.c
    tunner_sequencer.h
    tunner_sf2_synth.c
    tunner_sf2_voice_pool.c
    tunner_sf2_synth.h
    tunner_sf2_bank.c
    tunner_sf2_bank_rt.c
    tunner_sf2_bank.h
    tunner_dj_fx.c
    tunner_dj_stems.c
    tunner_dj_fx.h
    tunner_dj_beat_fx.c
    tunner_dj_beat_fx.h
    tunner_binaural_panner.c
    tunner_binaural_panner.h
    tunner_resampler.c
    tunner_wsola.c
    tunner_freeverb.c
    tunner_convolver.c
    tunner_dj_fx_internal.h
)

target_include_directories(tunner_audio_engine PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
    $<INSTALL_INTERFACE:include>
)

if(MSVC)
    target_compile_options(tunner_audio_engine PRIVATE /O2 /W4)
elseif(APPLE)
    target_compile_options(tunner_audio_engine PRIVATE -O3 -fPIC -Wall -Wextra)
    target_link_libraries(tunner_audio_engine PRIVATE
        "-framework CoreFoundation"
        "-framework CoreAudio"
        "-framework AudioToolbox"
        m
        pthread
    )
elseif(ANDROID)
    target_compile_options(tunner_audio_engine PRIVATE -O3 -fPIC -Wall -Wextra)
    target_link_libraries(tunner_audio_engine PRIVATE m dl)
else()
    target_compile_options(tunner_audio_engine PRIVATE -O3 -fPIC -Wall -Wextra)
    target_link_libraries(tunner_audio_engine PRIVATE m pthread dl)
endif()

set_target_properties(tunner_audio_engine PROPERTIES
    PUBLIC_HEADER "tunner_audio_engine.h;tunner_sequencer.h;tunner_sf2_synth.h;tunner_sf2_bank.h;tunner_dj_fx.h;tunner_dj_beat_fx.h"
    OUTPUT_NAME "tunner_audio_engine"
)
