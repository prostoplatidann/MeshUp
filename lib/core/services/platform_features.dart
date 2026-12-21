import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';

// On a real iPhone this is always true. Debug tests may additionally restrict
// a Linux host to the demo; an override can never unlock live iOS sign-in.
bool get isIosDemoOnly =>
    Platform.isIOS ||
    (kDebugMode && debugDefaultTargetPlatformOverride == TargetPlatform.iOS);
