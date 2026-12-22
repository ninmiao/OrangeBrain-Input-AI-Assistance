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

// Correction of slips, and learning from what was chosen: shared/native-core/src/learner.h. One per process, called
// on the thread that owns Rime only. Without oc_learning_start only the word table of oc_typing_candidates works.

// `data`: the bundled tables. `personal`: this person's file, read again at every start.
// The user dictionary must be open for this process, because a second Rime session writes to it.
void oc_learning_start(const char* data, const char* personal);
// Keeps what is waiting, closes the second session and saves. Call it before the last session of the keyboard closes.
void oc_learning_stop(void);
// 0: nothing is learned and nothing learned is used.
void oc_learning_enable(int on);
// Before a letter key: how far the finger was from every key a...z (26 log odds), or NULL when unknown.
void oc_learning_tap(char letter, const float* costs);

// The candidate bar for `input`, or NULL to show Rime's own list. `offered` is that list, one text per line. The
// result has one line per candidate: text, comment, index in `offered` or -1, separated by tabs; it is valid until the
// next call. Call it after every key, with an empty `input` or `offered` NULL when there is nothing to add.
const char* oc_typing_candidates(const char* directory, const char* schema, int traditional, const char* input,
                                 const char* offered);
// Drops the tables that are read again when needed.
void oc_typing_release(void);

// `text` was committed for the letters `input`. `source`: 0 first candidate, 1 picked from the list, 2 AI correction.
// `teach`: Rime did not see this choice. Kept only by oc_learning_settle or oc_learning_stop.
void oc_learning_chosen(const char* schema, int traditional, const char* input, const char* text, int source, int teach);
// The text that was just committed is being deleted.
void oc_learning_withdraw(void);
// Keeps what has waited OC_LEARNING_SETTLE_MS. Returns whether something still waits.
int oc_learning_settle(void);
#define OC_LEARNING_SETTLE_MS 3000

// Text copies of the user dictionaries and the personal file, out to and in from `folder`. No session may be open;
// the engine must run with the module "levers". Return 0 when anything failed.
int oc_userdata_export(const char* personal, const char* folder);
int oc_userdata_import(const char* personal, const char* folder);
// Empties the personal file. Not while oc_learning_start is in force.
int oc_userdata_forget(const char* personal);

#ifdef __cplusplus
}
#endif

#endif
