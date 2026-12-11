// Optional visionOS reconstruction/upscaling features are deliberately
// disabled in the first iOS host slice. The iOS compositor presents the
// guest's two rendered eyes directly, without FSR, MetalFX, neural synthesis,
// or foveated raster maps. Unsupported entrypoints fail closed.
#include "WindowsVRFrameSynthesis.h"
#include "WindowsVRFsr3Upscaler.h"
#include "WindowsVRGuestFoveation.h"
#include "WindowsVRMetalFXUpscaler.h"
#include "WindowsVRNeuralReconstruction.h"
#include "WindowsVRMetalDiagnostics.h"
#include "WindowsVRThreadDump.h"
#include "WindowsVRThreadTrace.h"

extern "C" {
void *wvr_fsr3_create_v1(void *) { return nullptr; }
void wvr_fsr3_destroy_v1(void *) {}
void wvr_fsr3_reset_v1(void *) {}
int32_t wvr_fsr3_dispatch_v1(void *, const WVRFsr3DispatchV1 *) { return -1; }
int32_t wvr_fsr3_copy_stats_v1(void *, char *, uint32_t) { return -1; }

void *wvr_metalfx_create_v1(void *) { return nullptr; }
void wvr_metalfx_destroy_v1(void *) {}
void wvr_metalfx_reset_v1(void *) {}
int32_t wvr_metalfx_dispatch_v1(void *, const WVRMetalFXDispatchV1 *) { return -1; }
int32_t wvr_metalfx_copy_stats_v1(void *, char *, uint32_t) { return -1; }

void *wvr_synthesis_create_v1(void *, uint32_t) { return nullptr; }
void wvr_synthesis_destroy_v1(void *) {}
void wvr_synthesis_reset_v1(void *) {}
int32_t wvr_synthesis_ingest_v1(void *, const WVRAcquiredStereoFrameV2 *,
                                const WVRFrameTrackingV1 *, uint64_t, void *) { return -1; }
int32_t wvr_synthesis_encode_display_v1(void *, uint64_t,
    const WVRFrameSynthesisViewV1[2], uint32_t, void *) { return -1; }
int32_t wvr_synthesis_encode_display_ratemap_v1(void *, uint64_t,
    const WVRFrameSynthesisViewV1[2], void *, uint32_t, void *, uint32_t,
    uint32_t, void *) { return -1; }
int32_t wvr_synthesis_encode_v1(void *, uint64_t, uint32_t, uint32_t,
    uint32_t, uint32_t, uint32_t, void *) { return -1; }
void *wvr_synthesis_copy_source_v1(void *, uint32_t) { return nullptr; }
void *wvr_synthesis_copy_output_v1(void *, uint32_t) { return nullptr; }
void *wvr_synthesis_copy_motion_v1(void *, uint32_t) { return nullptr; }
void *wvr_synthesis_copy_depth_v1(void *, uint32_t) { return nullptr; }
int32_t wvr_synthesis_copy_stats_v1(void *, char *, uint32_t) { return -1; }
int32_t wvr_synthesis_forecast_reliable_v1(void *) { return 0; }
void *wvr_synthesis_copy_display_depth_v1(void *, uint32_t) { return nullptr; }
void wvr_synthesis_reset_history_v1(void *) {}

int wvr_guest_foveation_install_v1(void) { return -1; }
void wvr_guest_foveation_reset_v1(void) {}
void wvr_guest_foveation_publish_maps_v1(void *, uint32_t, void *, uint32_t) {}
void wvr_guest_foveation_register_eye_v1(uint32_t, void *, uint32_t,
    uint32_t, uint32_t, uint32_t, uint32_t) {}
int wvr_guest_foveation_process_v1(WVRGuestFoveationPassV1 *) { return -1; }
int wvr_guest_foveation_copy_stats_v1(char *, uint32_t) { return -1; }
int wvr_guest_foveation_copy_gaze_v1(uint32_t, float *, float *) { return -1; }
int wvr_guest_foveation_yoro_secondary_skip_v1(float *) { return -1; }
void wvr_guest_foveation_report_frame_interval_v1(uint64_t, uint64_t) {}

WVRNeuralContext *wvr_neural_create_v1(void *) { return nullptr; }
void wvr_neural_destroy_v1(WVRNeuralContext *) {}
void wvr_neural_reset_v1(WVRNeuralContext *) {}
int32_t wvr_neural_encode_v1(WVRNeuralContext *, void *,
    const WVRNeuralFrameParamsV1 *, void *, void *, void *, void *,
    void *, void *, void *, void *, const float[16], const float[16],
    const float[16], const float[16]) { return -1; }
int32_t wvr_neural_encode_ratemap_v1(WVRNeuralContext *, void *,
    const WVRNeuralFrameParamsV1 *, void *, void *, void *, void *,
    void *, void *, void *, void *, const float[16], const float[16],
    const float[16], const float[16], void *, uint32_t, void *, uint32_t) { return -1; }
int32_t wvr_neural_copy_stats_v1(WVRNeuralContext *, char *, uint32_t) { return -1; }
void wvr_neural_drs_update_v1(WVRNeuralContext *, float) {}
WVRDynamicGovernorStatusV1 wvr_neural_drs_get_status_v1(WVRNeuralContext *) {
    WVRDynamicGovernorStatusV1 status{};
    return status;
}
WVRNetworkPacingStatusV1 wvr_neural_drs_get_pacing_v1(WVRNeuralContext *) {
    WVRNetworkPacingStatusV1 status{};
    return status;
}
int32_t wvr_neural_load_coreml_model_v1(WVRNeuralContext *, const char *) { return -1; }
int32_t wvr_neural_predict_ane_v1(WVRNeuralContext *, void *, void *) { return -1; }
int32_t wvr_neural_load_splats_v1(WVRNeuralContext *, const char *) { return -1; }
int32_t wvr_neural_rasterize_splats_v1(WVRNeuralContext *, void *, void *,
    uint32_t, uint32_t) { return -1; }

void wvr_metal_shader_compatibility_install(int) {}
void wvr_metal_gpu_statistics_install(void) {}
int wvr_metal_copy_gpu_statistics(char *buffer, uint32_t capacity) {
    if (buffer && capacity) buffer[0] = '\\0';
    return 0;
}
int wvr_metal_copy_compiler_failure(char *buffer, uint32_t capacity) {
    if (buffer && capacity) buffer[0] = '\\0';
    return 0;
}
int wvr_trace_thread_creation_v1(const char *, const char *) { return 0; }
void wvr_dump_thread_stacks_v1(const char *, const char *) {}
}
