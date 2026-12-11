#include "WindowsVRMetalDiagnostics.h"

// Shader capture/rewrite and GPU telemetry are optional diagnostics. The basic
// iOS stereo host does not load the LLVM AIR rewriter.
extern "C" void wvr_metal_shader_compatibility_install(int) {}
extern "C" void wvr_metal_gpu_statistics_install(void) {}
extern "C" int wvr_metal_copy_gpu_statistics(char *buffer, uint32_t capacity) {
    if (buffer && capacity) buffer[0] = '\0';
    return 0;
}
extern "C" int wvr_metal_copy_compiler_failure(char *buffer, uint32_t capacity) {
    if (buffer && capacity) buffer[0] = '\0';
    return 0;
}
