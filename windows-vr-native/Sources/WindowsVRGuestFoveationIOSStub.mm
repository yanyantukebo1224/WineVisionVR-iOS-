#include "WindowsVRGuestFoveation.h"
#include <cstring>

// The first iOS host milestone intentionally uses uniform stereo rendering.
// Keep the ABI callable so the shared compositor can disable optional foveation
// without linking the visionOS AIR shader compiler.
extern "C" int wvr_guest_foveation_install_v1(void) { return 0; }
extern "C" void wvr_guest_foveation_reset_v1(void) {}
extern "C" void wvr_guest_foveation_publish_maps_v1(void *, uint32_t, void *, uint32_t) {}
extern "C" void wvr_guest_foveation_register_eye_v1(uint32_t, void *, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t) {}
extern "C" int wvr_guest_foveation_process_v1(WVRGuestFoveationPassV1 *request) {
    if (request) request->status = -1;
    return -1;
}
extern "C" int wvr_guest_foveation_copy_stats_v1(char *buffer, uint32_t capacity) {
    if (buffer && capacity) buffer[0] = '\0';
    return 0;
}
extern "C" int wvr_guest_foveation_copy_gaze_v1(uint32_t, float *center, float *radius) {
    if (center) { center[0] = 0.5f; center[1] = 0.5f; }
    if (radius) *radius = 0.25f;
    return 0;
}
extern "C" int wvr_guest_foveation_yoro_secondary_skip_v1(float *scale) {
    if (scale) *scale = 1.0f;
    return 0;
}
extern "C" void wvr_guest_foveation_report_frame_interval_v1(uint64_t, uint64_t) {}
