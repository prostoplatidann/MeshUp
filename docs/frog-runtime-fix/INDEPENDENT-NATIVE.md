# Final independent review, exact immutable snapshots
FrogModels.kt e7b5795ebec4970054daf0391645c2873d7e4819d678f0f536aa574a97863216
FrogRuntimePolicy.kt cd1fa530bc966bc0cd844aaab85e55cabd175a60306fd8eb66a26132a671b34c
frog_engine.cpp 2b8374a9ea3fe1b986100bfdc7e604785f5e886f9128f5d34eb1edab4dc36853
no_engine.cpp 3037d3ac7c09208419fe8bd7c3520b9db2ba87f322edec4318de7ce986738f3c

PASS actual Kotlin 2.2.21 JVM target17, on real Android-all API36, Flutter embedding and lifecycle-common. PASS host compile of both C++ JNI translation units using authentic AOSP JNI header; all five expected exported names. Kotlin native static descriptors identical to previous verified ABI: answer(I[BJJII)[B, ticket()J, status()[J, cancel()V, release()V. C++ and Kotlin compiler logs are zero bytes. PASS production FrogRuntimePolicy + frog_runtime_policy_truth actual JVM execution reports 19 groups, exact policy and test hashes unchanged between runs. Includes monotonic phase timeout, stale phase rejection, inode metadata, owner ticket and RAM policy. All source copies stored under src; results do not depend on later repo edits.

Previously identified demo receipt persistence corrected: demo-only consent is in-memory, reset close/forget including null owner. Real-owner revoked marker consulted before disk, AtomicFile.delete on forget, current-owner and supported-device gating on accept; native answer still separately gated. No observed cross-owner leak or race; in-memory revoked marker cannot guarantee persistent revocation if filesystem deletion physically fails and process later dies. Terms/Prohibited Use document hashes and manifest independently matched Kotlin/Dart. No new terms accepted by assessor, no model bytes accessed, no inference.

API24+ guard review unchanged: O_CLOEXEC and subsecond stat fields API27 guard; no cross-request cache reuse API24–26; Process.isIsolated() API28 guard, separate UID and private non-exported isolated service, Messenger caller UID checked. Source compile only, no Android/ARM linkage/runtime, no signed APK. See ../NATIVE-CHECK-README.md for public artifact provenance and exact API links. No production modification or remote writes.
