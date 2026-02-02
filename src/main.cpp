#include <jni.h>
#include <android/log.h>

#define LOG_TAG "HelloWorld"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

extern "C" JNIEXPORT void JNICALL
Java_com_example_helloworld_MainActivity_initializeFromNative(
    JNIEnv* env, jobject activity) {

    LOGI("Native initialization started");

    // Get TextView class and constructor
    jclass textViewClass = env->FindClass("android/widget/TextView");
    if (!textViewClass) {
        LOGE("Failed to find TextView class");
        return;
    }

    jmethodID textViewInit = env->GetMethodID(textViewClass, "<init>",
        "(Landroid/content/Context;)V");
    if (!textViewInit) {
        LOGE("Failed to find TextView constructor");
        return;
    }

    // Create TextView instance
    jobject textView = env->NewObject(textViewClass, textViewInit, activity);
    if (!textView) {
        LOGE("Failed to create TextView");
        return;
    }

    // Set text
    jmethodID setText = env->GetMethodID(textViewClass, "setText",
        "(Ljava/lang/CharSequence;)V");
    if (!setText) {
        LOGE("Failed to find setText method");
        return;
    }

    jstring text = env->NewStringUTF("Hello from C++!");
    env->CallVoidMethod(textView, setText, text);

    // Set text size (optional, for better visibility)
    jmethodID setTextSize = env->GetMethodID(textViewClass, "setTextSize",
        "(IF)V");
    if (setTextSize) {
        // TypedValue.COMPLEX_UNIT_SP = 2
        env->CallVoidMethod(textView, setTextSize, 2, 32.0f);
    }

    // Set gravity to center
    jmethodID setGravity = env->GetMethodID(textViewClass, "setGravity", "(I)V");
    if (setGravity) {
        // Gravity.CENTER = 17
        env->CallVoidMethod(textView, setGravity, 17);
    }

    // Set content view on activity
    jclass activityClass = env->GetObjectClass(activity);
    jmethodID setContentView = env->GetMethodID(activityClass,
        "setContentView", "(Landroid/view/View;)V");
    if (!setContentView) {
        LOGE("Failed to find setContentView method");
        return;
    }

    env->CallVoidMethod(activity, setContentView, textView);

    LOGI("Native initialization complete");
}
