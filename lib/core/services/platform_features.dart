import 'dart:io' show Platform;

// The first iOS runner has no native diary or account services.
bool get isIosDemoOnly => Platform.isIOS;
