import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';

import '../../core/models/auth_session.dart';

import 'reader_model.dart';

String? readerOwnerForSession(AuthSession? session) {
  if (session == null || !session.isAuthenticated) return null;
  if (session.isDemo) return 'demo';
  if (session.profileId <= 0 ||
      session.studentId <= 0 ||
      session.personGuid.isEmpty) return null;
  return sha256
      .convert(
        utf8.encode(
          '${session.profileId}:${session.studentId}:${session.personGuid}',
        ),
      )
      .toString();
}

class ReaderShelf {
  ReaderShelf(
      {List<ReaderBook>? books,
      this.theme = 0,
      this.scale = 1,
      this.leading = 1.75,
      this.margin = 24,
      this.lastReadIndex})
      : books = books ?? [];
  final List<ReaderBook> books;
  int theme;
  double scale, leading, margin;

  /// One local pointer, not a reading log or a timestamp. Unknown in old JSON.
  int? lastReadIndex;
  ReaderBook? get continueBook {
    final index = lastReadIndex;
    return index != null && index >= 0 && index < books.length
        ? books[index]
        : null;
  }

  String encode() {
    final payload = jsonEncode({
      'books': books.map((b) => b.toJson()).toList(),
      'theme': theme,
      'scale': scale,
      'leading': leading,
      'margin': margin,
      if (continueBook != null) 'lastReadIndex': lastReadIndex,
    });
    if (books.length > readerMaxBooks ||
        utf8.encode(payload).length > readerMaxShelf) {
      throw const FormatException();
    }
    return payload;
  }

  factory ReaderShelf.decode(String? raw) {
    if (raw == null) return ReaderShelf();
    if (utf8.encode(raw).length > readerMaxShelf) throw const FormatException();
    final data = jsonDecode(raw) as Map;
    final books = data['books'];
    final theme = data['theme'];
    final scale = data['scale'];
    final last = data['lastReadIndex'];
    if (books is! List ||
        books.length > readerMaxBooks ||
        theme is! int ||
        theme < 0 ||
        theme > 4 ||
        scale is! num ||
        scale < 0.9 ||
        scale > 1.5) {
      throw const FormatException();
    }
    return ReaderShelf(
      books: books.map((b) => ReaderBook.fromJson(b as Map)).toList(),
      theme: theme,
      scale: scale.toDouble(),
      leading: (data['leading'] is num ? data['leading'] as num : 1.75)
          .clamp(1.25, 2.25)
          .toDouble(),
      margin: (data['margin'] is num ? data['margin'] as num : 24)
          .clamp(12, 40)
          .toDouble(),
      lastReadIndex:
          last is int && last >= 0 && last < books.length ? last : null,
    );
  }
}

class ReaderStore {
  ReaderStore(this.owner);
  final String owner;
  static const channel = MethodChannel('ru.meshup/local_reader');
  bool get demo => owner == 'demo';

  Future<ReaderShelf> load() async => demo
      ? ReaderShelf()
      : ReaderShelf.decode(
          await channel.invokeMethod<String>('load', {'owner': owner}),
        );

  Future<void> save(ReaderShelf shelf) async {
    final payload = shelf.encode();
    if (!demo &&
        await channel.invokeMethod<bool>('save', {
              'owner': owner,
              'payload': payload,
            }) !=
            true) {
      throw StateError('Не удалось сохранить полку');
    }
  }

  Future<Map<dynamic, dynamic>?> pick() => channel.invokeMapMethod('pick');

  static Future<Uint8List?> readAttachmentPin(
    String owner,
    String id,
    int limit,
  ) =>
      channel.invokeMethod<Uint8List>('readAttachmentPin', {
        'owner': owner,
        'id': id,
        'limit': limit,
      });

  static Future<Map<dynamic, dynamic>> prepareAttachment(
    String owner,
    String name,
    Uint8List bytes,
  ) async {
    final format = readerAttachmentFormat(name);
    if (format == null ||
        bytes.isEmpty ||
        bytes.length > readerAttachmentLimit(format)) {
      throw const FormatException();
    }
    if (format != 'epub') return {'name': name, 'bytes': bytes};
    final result = await channel.invokeMapMethod<dynamic, dynamic>(
      'decodeAttachmentEpub',
      {'owner': owner, 'name': name, 'bytes': bytes},
    );
    if (result == null) throw const FormatException();
    return result;
  }

  static Future<bool> openExternalAttachment(
      String owner, String name, Uint8List bytes,
      {int ttlMs = 120000}) async {
    final format = readerAttachmentFormat(name);
    if (format == null) return false;
    if (owner == 'demo') {
      if (format != 'txt' && format != 'fb2') return false;
      // The native bridge independently supplies its hardcoded sample.
      return await channel.invokeMethod<bool>('openDemoAttachmentExternal', {
            'format': format,
            'ttlMs': ttlMs.clamp(1000, 120000),
          }) ==
          true;
    }
    return await channel.invokeMethod<bool>('openAttachmentExternal', {
          'owner': owner,
          'name': 'document.$format',
          'bytes': bytes,
          'ttlMs': ttlMs.clamp(1000, 120000),
        }) ==
        true;
  }

  // A cancellation from lock/profile change is best-effort immediately;
  // eraseAccount() is still awaited and fail-closed on secure logout.
  static Future<void> revokeAttachmentAccess() async {
    try {
      await channel.invokeMethod<bool>('revokeAttachmentAccess');
    } catch (_) {}
  }

  static Future<void> eraseAccount() async {
    try {
      if (await channel.invokeMethod<bool>('erase') != true) {
        throw StateError('Не удалось очистить полку');
      }
    } on MissingPluginException {
      if (Platform.isAndroid) rethrow;
    }
  }
}
