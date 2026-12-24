// 32-bit diary/rule frog remains supported; native inference explicitly unavailable.
#include <jni.h>
extern "C" JNIEXPORT jint JNICALL meshup_frog_unsupported_abi() { return 0; }
extern "C" JNIEXPORT jlong JNICALL Java_ru_meshup_meshup_1app_FrogNative_ticket(JNIEnv*,jclass){return 0;}
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_cancel(JNIEnv*,jclass){}
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_release(JNIEnv*,jclass){}
extern "C" JNIEXPORT jlongArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_status(JNIEnv* env,jclass){jlong a[10]={0,0,16,-1,0,0,0,0,0,0};auto r=env->NewLongArray(10);if(r)env->SetLongArrayRegion(r,0,10,a);return r;}
extern "C" JNIEXPORT jbyteArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_answer(JNIEnv*,jclass,jint,jbyteArray,jlong,jlong,jint,jint){return nullptr;}
