import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'reader_model.dart';

class ReaderShelf {
  ReaderShelf({List<ReaderBook>? books, this.theme = 0, this.scale = 1})
      : books = books ?? [];
  final List<ReaderBook> books;
  int theme;
  double scale;

  String encode() {
    final payload = jsonEncode({
      'books': books.map((b) => b.toJson()).toList(),
      'theme': theme,
      'scale': scale,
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
    if (books is! List ||
        books.length > readerMaxBooks ||
        theme is! int ||
        theme < 0 ||
        theme > 2 ||
        scale is! num ||
        scale < 0.9 ||
        scale > 1.5) {
      throw const FormatException();
    }
    return ReaderShelf(
      books: books.map((b) => ReaderBook.fromJson(b as Map)).toList(),
      theme: theme,
      scale: scale.toDouble(),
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
