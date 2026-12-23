import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Persists downloaded and sent voice messages in app support storage so they
/// play instantly without re-downloading and survive 30-day server media expiry.
class VoiceCacheService {
  VoiceCacheService._();

  static final VoiceCacheService instance = VoiceCacheService._();

  Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/voice_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _extFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final path = (uri?.path ?? url).toLowerCase();
    for (final ext in const ['.m4a', '.mp4', '.aac', '.ogg', '.opus']) {
      if (path.endsWith(ext)) return ext;
    }
    return '.m4a';
  }

  Future<File?> getCachedFile(String messageId, {String mediaUrl = ''}) async {
    if (kIsWeb || messageId.isEmpty) return null;
    final dir = await _cacheDir();
    final safeId = messageId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final preferredExt = _extFromUrl(mediaUrl);

    for (final ext in <String>{preferredExt, '.m4a', '.aac', '.ogg', '.opus', '.mp4'}) {
      final candidate = File('${dir.path}/$safeId$ext');
      if (await candidate.exists() && await candidate.length() > 0) {
        return candidate;
      }
    }
    return null;
  }

  Future<File?> saveLocalRecording(String messageId, String sourcePath) async {
    if (kIsWeb || messageId.isEmpty || sourcePath.isEmpty) return null;
    final source = File(sourcePath);
    if (!await source.exists()) return null;

    final dir = await _cacheDir();
    final safeId = messageId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final target = File('${dir.path}/$safeId.m4a');
    await source.copy(target.path);
    return target;
  }

  Future<File> downloadAndCache(String messageId, String mediaUrl) async {
    final existing = await getCachedFile(messageId, mediaUrl: mediaUrl);
    if (existing != null) return existing;

    final dir = await _cacheDir();
    final safeId = messageId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final ext = _extFromUrl(mediaUrl);
    final target = File('${dir.path}/$safeId$ext');
    final part = File('${target.path}.part');

    final res = await http.get(Uri.parse(mediaUrl));
    if (res.statusCode < 200 || res.statusCode >= 300 || res.bodyBytes.isEmpty) {
      throw HttpException('Gagal mengunduh pesan suara (${res.statusCode})');
    }

    await part.writeAsBytes(res.bodyBytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    return part.rename(target.path);
  }
}
