// Minimal iOS host stubs for the optional visionOS guest foveation path.
// The initial iOS compositor renders both eyes uniformly; it does not expose
// rasterization-rate maps or foveated attachment remapping.
#include "WindowsVRGuestFoveation.h"

extern "C" void wvr_guest_foveation_reset_v1(void) {}

extern "C" void wvr_guest_foveation_register_eye_v1(
    uint32_t, void *, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t) {}
