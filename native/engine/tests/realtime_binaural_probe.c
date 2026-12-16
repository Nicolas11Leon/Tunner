#include "tunner_audio_engine.h"

#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>
#include <unistd.h>

static _Thread_local int measuring;
static _Thread_local unsigned forbidden_calls;

void* __real_malloc(size_t);
void* __real_calloc(size_t, size_t);
void* __real_realloc(void*, size_t);
void __real_free(void*);
int __real_pthread_mutex_lock(pthread_mutex_t*);
FILE* __real_fopen(const char*, const char*);
size_t __real_fread(void*, size_t, size_t, FILE*);
size_t __real_fwrite(const void*, size_t, size_t, FILE*);
int __real_fclose(FILE*);
int __real_fseek(FILE*, long, int);
long __real_ftell(FILE*);
int __real_open(const char*, int, ...);
ssize_t __real_read(int, void*, size_t);
ssize_t __real_write(int, const void*, size_t);
ssize_t __real_pread(int, void*, size_t, off_t);
ssize_t __real_pwrite(int, const void*, size_t, off_t);
off_t __real_lseek(int, off_t, int);
int __real_close(int);

void* __wrap_malloc(size_t size) { forbidden_calls += measuring; return __real_malloc(size); }
void* __wrap_calloc(size_t n, size_t size) { forbidden_calls += measuring; return __real_calloc(n, size); }
void* __wrap_realloc(void* ptr, size_t size) { forbidden_calls += measuring; return __real_realloc(ptr, size); }
void __wrap_free(void* ptr) { forbidden_calls += measuring; __real_free(ptr); }
int __wrap_pthread_mutex_lock(pthread_mutex_t* mutex) { forbidden_calls += measuring; return __real_pthread_mutex_lock(mutex); }
FILE* __wrap_fopen(const char* path, const char* mode) { forbidden_calls += measuring; return __real_fopen(path, mode); }
size_t __wrap_fread(void* ptr, size_t size, size_t n, FILE* file) { forbidden_calls += measuring; return __real_fread(ptr, size, n, file); }
size_t __wrap_fwrite(const void* ptr, size_t size, size_t n, FILE* file) { forbidden_calls += measuring; return __real_fwrite(ptr, size, n, file); }
int __wrap_fclose(FILE* file) { forbidden_calls += measuring; return __real_fclose(file); }
int __wrap_fseek(FILE* file, long offset, int whence) { forbidden_calls += measuring; return __real_fseek(file, offset, whence); }
long __wrap_ftell(FILE* file) { forbidden_calls += measuring; return __real_ftell(file); }
int __wrap_open(const char* path, int flags, ...) {
    forbidden_calls += measuring;
    if ((flags & O_CREAT) != 0) {
        va_list args;
        va_start(args, flags);
        mode_t mode = va_arg(args, mode_t);
        va_end(args);
        return __real_open(path, flags, mode);
    }
    return __real_open(path, flags);
}
ssize_t __wrap_read(int fd, void* buffer, size_t n) { forbidden_calls += measuring; return __real_read(fd, buffer, n); }
ssize_t __wrap_write(int fd, const void* buffer, size_t n) { forbidden_calls += measuring; return __real_write(fd, buffer, n); }
ssize_t __wrap_pread(int fd, void* buffer, size_t n, off_t offset) { forbidden_calls += measuring; return __real_pread(fd, buffer, n, offset); }
ssize_t __wrap_pwrite(int fd, const void* buffer, size_t n, off_t offset) { forbidden_calls += measuring; return __real_pwrite(fd, buffer, n, offset); }
off_t __wrap_lseek(int fd, off_t offset, int whence) { forbidden_calls += measuring; return __real_lseek(fd, offset, whence); }
int __wrap_close(int fd) { forbidden_calls += measuring; return __real_close(fd); }

int main(void) {
    TunnerAudioEngine* engine = tunner_engine_create(48000u, 128u);
    if (engine == NULL) return EXIT_FAILURE;
    if (tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_MASTER_LIMITER, 0u, 0u, 0u, 0.0f, 0.0f) != 0 ||
        tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_TRACK_SOURCE_SINE, 0u, 0u, 1u, 440.0f, 0.25f) != 0 ||
        tunner_engine_enqueue_scalar(
            engine, TUNNER_CMD_SET_TRACK_BINAURAL_PANNER, 0u, 0u, 1u, 90.0f, 5.0f) != 0) {
        tunner_engine_destroy(engine);
        return EXIT_FAILURE;
    }

    float left[128] = {0};
    float right[128] = {0};
    measuring = 1;
    for (uint32_t block = 0u; block < 64u; block++) {
        tunner_engine_render_block_planar(engine, NULL, NULL, left, right, 128u);
    }
    measuring = 0;
    fprintf(stderr, "binaural render blocks=64 forbidden_calls=%u\n", forbidden_calls);
    int ok = forbidden_calls == 0u;
    tunner_engine_destroy(engine);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
