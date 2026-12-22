// SPDX-License-Identifier: GPL-3.0-or-later
// JNI side of shared/native-core/src/learner.h. Included once, at the end of rime_jni.cc: it needs the Rime class.
// Called on the Rime thread only, like everything else in that file.
#pragma once

// UTF-8 bytes to and from Java: NewStringUTF wants modified UTF-8 and stops at a character outside the BMP.
static jbyteArray toBytes(JNIEnv *env, const std::string &text) {
  auto bytes = env->NewByteArray(static_cast<jsize>(text.size()));
  if (bytes) env->SetByteArrayRegion(bytes, 0, static_cast<jsize>(text.size()), reinterpret_cast<const jbyte *>(text.data()));
  return bytes;
}
static std::string fromBytes(JNIEnv *env, jbyteArray bytes) {
  std::string text(static_cast<size_t>(env->GetArrayLength(bytes)), '\0');
  env->GetByteArrayRegion(bytes, 0, static_cast<jsize>(text.size()), reinterpret_cast<jbyte *>(text.data()));
  return text;
}

extern "C" JNIEXPORT void JNICALL
Java_com_osfans_trime_core_Rime_setRimeLearning(JNIEnv *, jclass, jboolean enabled) {
  Learner::instance().enable(enabled);
}

// Where the next letter was tapped, as a cost for each of the 26 letters (0 for the key that was hit).
extern "C" JNIEXPORT void JNICALL
Java_com_osfans_trime_core_Rime_noteRimeTap(JNIEnv *env, jclass, jint letter, jfloatArray costs) {
  orangecell::typing::TapCost cost{};
  if (letter < 'a' || letter > 'z' || env->GetArrayLength(costs) != static_cast<jsize>(cost.size())) return;
  env->GetFloatArrayRegion(costs, 0, static_cast<jsize>(cost.size()), cost.data());
  Learner::instance().taps().next(static_cast<char>(letter), cost);
}

// An AI correction the person picked for the letters in the composition.
extern "C" JNIEXPORT void JNICALL
Java_com_osfans_trime_core_Rime_learnRimeChoice(JNIEnv *env, jclass, jbyteArray raw, jbyteArray text) {
  auto &rime = Rime::Instance();
  Learner::instance().chosen(rime.currentSchemaId(), rime.traditional(), fromBytes(env, raw), fromBytes(env, text),
                             orangecell::typing::Source::Ai, true);
}

// Keeps lessons that have waited long enough, or all of them and the file. Returns whether more are waiting.
extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_settleRimeLessons(JNIEnv *, jclass, jboolean all) {
  auto &learner = Learner::instance();
  if (all) {
    learner.settle();
    learner.save();
  } else {
    learner.settleDue();
  }
  return learner.waiting();
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_hasRimeLessons(JNIEnv *, jclass) {
  return Learner::instance().waiting();
}

// The exact inputs remembered: "letters \t text \t count" per line, most recent first.
extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_osfans_trime_core_Rime_getRimeMemories(JNIEnv *env, jclass) {
  std::string lines;
  for (const auto &entry : Learner::instance().personal().all())
    lines += entry.typed + '\t' + entry.text + '\t' + std::to_string(entry.count) + '\n';
  return toBytes(env, lines);
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_forgetRimeMemory(JNIEnv *env, jclass, jbyteArray typed, jbyteArray text) {
  auto &learner = Learner::instance();
  return learner.personal().forget(fromBytes(env, typed), fromBytes(env, text)) && learner.save();
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_clearRimeMemories(JNIEnv *, jclass) {
  Learner::instance().personal().clear();
  return Learner::instance().save();
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_osfans_trime_core_Rime_dumpRimePersonal(JNIEnv *env, jclass) {
  Learner::instance().settle();
  return toBytes(env, Learner::instance().personal().dump());
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_mergeRimePersonal(JNIEnv *env, jclass, jbyteArray contents) {
  auto &learner = Learner::instance();
  return learner.personal().merge(fromBytes(env, contents)) && learner.save();
}

extern "C" JNIEXPORT jobjectArray JNICALL
Java_com_osfans_trime_core_Rime_backupRimeUserDicts(JNIEnv *env, jclass) {
  const auto files = Rime::Instance().backupUserDicts();
  auto result = env->NewObjectArray(static_cast<jsize>(files.size()), GlobalRef->String, nullptr);
  for (size_t i = 0; i < files.size(); ++i)
    env->SetObjectArrayElement(result, static_cast<jsize>(i), JString(env, files[i].c_str()));
  return result;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_osfans_trime_core_Rime_restoreRimeUserDict(JNIEnv *env, jclass, jstring file) {
  return Rime::Instance().restoreUserDict(CString(env, file));
}
