# Shizuku starts the user service by class name (ComponentName), and AIDL stubs are
# looked up by their raw names, so release shrinking must keep them verbatim.
-keep class ru.meshup.meshup_app.ShizukuShellService { *; }
-keep class ru.meshup.meshup_app.IMeshupShell { *; }
-keep class ru.meshup.meshup_app.IMeshupShell$Stub { *; }
-keep class ru.meshup.meshup_app.IMeshupShell$Stub$Proxy { *; }
-keep class rikka.shizuku.ShizukuProvider { *; }
-keep class ru.meshup.meshup_app.FrogNative { *; }
-keep class ru.meshup.meshup_app.FrogInferenceService { *; }
