cmake_minimum_required(VERSION 3.10)
project(tunner_dsp C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

add_library(tunner_dsp SHARED
    tunner_dsp.c
    tunner_aec.c
    tunner_spectrum_worker.c
    tunner_dsp.h
)

target_include_directories(tunner_dsp PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
    $<INSTALL_INTERFACE:include>
)

if(MSVC)
    target_compile_options(tunner_dsp PRIVATE /O2 /W4 /experimental:c11atomics)
else()
    target_compile_options(tunner_dsp PRIVATE -O3 -fPIC -Wall -Wextra)
    find_package(Threads REQUIRED)
    target_link_libraries(tunner_dsp PRIVATE m Threads::Threads)
endif()

set_target_properties(tunner_dsp PROPERTIES
    PUBLIC_HEADER tunner_dsp.h
    OUTPUT_NAME "tunner_dsp"
)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    include(GNUInstallDirs)
    install(TARGETS tunner_dsp
        LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
        ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
        RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
        PUBLIC_HEADER DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
    )
endif()
