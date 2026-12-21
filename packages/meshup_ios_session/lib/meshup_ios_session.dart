import 'package:flutter/services.dart';

/// The native implementation registers only on iOS. Never falls back to disk,
/// preferences or another session provider. Not an interactive login API.
class MeshUpIosSession {
  static const channel = MethodChannel('ru.meshup/ios-session');

  static Future<bool> write(String payload) async =>
      await channel.invokeMethod<bool>('write', {'payload': payload}) == true;

  static Future<String?> read() => channel.invokeMethod<String>('read');

  static Future<void> erase() async {
    if (await channel.invokeMethod<bool>('erase') != true) {
      throw StateError('iOS не подтвердил удаление сессии.');
    }
  }
}
