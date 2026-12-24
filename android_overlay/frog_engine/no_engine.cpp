// 32-bit runtime deliberately cannot load notebook-size LLM weights. Keep the
// JNI ABI safe even if an old Dart/native caller reaches this fallback.
#include <jni.h>
extern "C" JNIEXPORT jint JNICALL meshup_frog_unsupported_abi() { return 0; }
extern "C" JNIEXPORT jlong JNICALL Java_ru_meshup_meshup_1app_FrogNative_ticket(JNIEnv*, jclass) { return 0; }
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_cancel(JNIEnv*, jclass) {}
extern "C" JNIEXPORT jbyteArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_answer(JNIEnv*, jclass, jstring, jbyteArray, jlong) { return nullptr; }
