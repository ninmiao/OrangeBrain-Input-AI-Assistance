// SPDX-License-Identifier: GPL-3.0-or-later
// Umbrella header for the librime C API. rime_api.h is a verbatim copy of the
// header shipped with the pinned librime build (BSD-3-Clause, see
// LICENSE-librime.txt and ios/ThirdPartyNotices.md); ios/scripts/fetch-deps.sh
// checks that it is byte-identical to the one in the downloaded package.
#ifndef CRIME_H
#define CRIME_H

#include "rime_api.h"

#ifdef __cplusplus
extern "C" {
#endif
int oc_typing_plan(const char* directory, const char* schema, const char* input,
                   char* output, int capacity);
void oc_typing_release(void);
#ifdef __cplusplus
}
#endif

#endif
