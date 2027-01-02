/*
 * VyseTV LD_PRELOAD shim.
 *
 * Two workarounds, both for this NVIDIA/Wayland host:
 *
 * 1. Disable Flutter's Impeller renderer. VyseTV 1.2.1 ships Flutter 3.47,
 *    which makes Impeller (OpenGLES) the default on Linux. On NVIDIA
 *    proprietary + Wayland it freezes the Dart UI thread for ~2 s right
 *    after startup (and occasionally later); Flutter's Skia renderer does
 *    not. Upstream has no setting for this on Linux, and
 *    FLUTTER_ENGINE_SWITCHES is compiled out of release builds, so set the
 *    documented embedder flag (fl_dart_project_set_enable_impeller) from a
 *    constructor wrapper around fl_dart_project_new().
 *
 * 2. Skip libc exit handlers in the main VyseTV process. On exit the NVIDIA
 *    EGL library's exit handler segfaults (upstream issue #10), dumping a
 *    200-900 MB core every time the app closes. Calling _exit() after
 *    flushing closes cleanly; child processes forward to the real exit().
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

typedef struct _FlDartProject FlDartProject;

static bool is_vyse_tv = false;

__attribute__((constructor)) static void init(void) {
  char exe[4096];
  ssize_t n = readlink("/proc/self/exe", exe, sizeof exe - 1);
  if (n > 0) {
    exe[n] = '\0';
    const char *base = strrchr(exe, '/');
    base = base != NULL ? base + 1 : exe;
    is_vyse_tv = strcmp(base, "vyse_tv") == 0;
  }
}

FlDartProject *fl_dart_project_new(void) {
  static FlDartProject *(*real_new)(void) = NULL;
  static void (*set_impeller)(FlDartProject *, int) = NULL;
  if (real_new == NULL) {
    real_new = (FlDartProject * (*)(void)) dlsym(RTLD_NEXT, "fl_dart_project_new");
    set_impeller =
        (void (*)(FlDartProject *, int)) dlsym(RTLD_NEXT, "fl_dart_project_set_enable_impeller");
  }
  FlDartProject *project = real_new != NULL ? real_new() : NULL;
  /* gboolean FALSE (0) */
  if (set_impeller != NULL && project != NULL) set_impeller(project, 0);
  return project;
}

void exit(int status) {
  if (is_vyse_tv) {
    fflush(NULL);
    _exit(status);
  }
  static void (*real_exit)(int) = NULL;
  if (real_exit == NULL) real_exit = (void (*)(int)) dlsym(RTLD_NEXT, "exit");
  if (real_exit == NULL) _exit(status);
  real_exit(status);
  __builtin_unreachable();
}
