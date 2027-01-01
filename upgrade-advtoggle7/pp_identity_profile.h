#pragma once

// Compile-time identity slot selection.
// Slot 1 always uses the existing pp_device_material.h and this package
// never modifies that file. To compile another identity that you own:
//   1. Generate pp_device_material_slot2.h (or slot3/slot4) with the same
//      macro names as pp_device_material.template.h.
//   2. Change PP_IDENTITY_SLOT below to 2, 3, or 4.
//   3. Rebuild and upload. Pairing/sleep state is shared, so clear pairing
//      before switching identities.
// Runtime switching is intentionally not faked: the current protocol code
// binds address/cert/key material as compile-time constants.
#ifndef PP_IDENTITY_SLOT
#define PP_IDENTITY_SLOT 1
#endif
