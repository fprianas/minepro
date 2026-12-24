import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Persists sent and downloaded chat images in app support storage so they load
/// instantaneously and stay viewable even after 30-day server media expiry.
class ChatImageCacheService {
  ChatImageCacheService._();

  static final ChatImageCacheService instance = ChatImageCacheService._();

  Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/chat_image_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _safeId(String messageId) =>
      messageId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  String _extFromPathOrUrl(String value) {
    final uri = Uri.tryParse(value);
    final path = (uri?.path ?? value).toLowerCase();
    for (final ext in const ['.jpg', '.jpeg', '.png', '.webp']) {
      if (path.endsWith(ext)) return ext;
    }
    return '.jpg';
  }

  Future<File?> getCachedFile(String messageId, {String mediaUrl = ''}) async {
    if (kIsWeb || messageId.isEmpty) return null;
    final dir = await _cacheDir();
    final safe = _safeId(messageId);
    final preferred = _extFromPathOrUrl(mediaUrl);

    for (final ext in <String>{preferred, '.jpg', '.jpeg', '.png', '.webp'}) {
      final candidate = File('${dir.path}/$safe$ext');
      if (await candidate.exists() && await candidate.length() > 0) {
        return candidate;
      }
    }
    return null;
  }

  Future<File?> saveLocalImage(String messageId, String sourcePath) async {
    if (kIsWeb || messageId.isEmpty || sourcePath.isEmpty) return null;
    final source = File(sourcePath);
    if (!await source.exists()) return null;

    final dir = await _cacheDir();
    final ext = _extFromPathOrUrl(sourcePath);
    final target = File('${dir.path}/${_safeId(messageId)}$ext');
    await source.copy(target.path);
    return target;
  }

  Future<File> downloadAndCache(String messageId, String mediaUrl) async {
    final existing = await getCachedFile(messageId, mediaUrl: mediaUrl);
    if (existing != null) return existing;

    final dir = await _cacheDir();
    final ext = _extFromPathOrUrl(mediaUrl);
    final target = File('${dir.path}/${_safeId(messageId)}$ext');
    final part = File('${target.path}.part');

    final res = await http.get(Uri.parse(mediaUrl));
    if (res.statusCode < 200 || res.statusCode >= 300 || res.bodyBytes.isEmpty) {
      throw HttpException('Gagal mengunduh gambar (${res.statusCode})');
    }

    await part.writeAsBytes(res.bodyBytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    return part.rename(target.path);
  }
}
