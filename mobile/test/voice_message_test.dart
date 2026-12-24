import 'package:flutter_test/flutter_test.dart';
import 'package:minepro_app/models/models.dart';

void main() {
  test('ChatMessageItem parses voice message metadata and preview text', () {
    final msg = ChatMessageItem.fromJson({
      'id': 'msg-1',
      'sender_id': 'u1',
      'recipient_id': 'u2',
      'body': '',
      'media_url': 'https://media.minepro.cloud/minepro-media/voice/2026/12/a.m4a',
      'media_type': 'audio',
      'media_duration_ms': 75000,
      'created_at': '2026-12-23T15:00:00Z',
    });

    expect(msg.isAudio, isTrue);
    expect(msg.isImage, isFalse);
    expect(msg.isMediaExpired, isFalse);
    expect(msg.formattedDuration, '1:15');
    expect(msg.previewText, '🎤 Pesan suara (1:15)');
  });

  test('ChatMessageItem handles expired voice message and legacy image fallback', () {
    final expired = ChatMessageItem.fromJson({
      'id': 'msg-2',
      'sender_id': 'u1',
      'recipient_id': 'u2',
      'body': '',
      'media_url': '',
      'media_type': 'audio',
      'media_duration_ms': 120000,
      'media_expired_at': '2027-01-23T15:00:00Z',
      'created_at': '2026-12-23T15:00:00Z',
    });

    expect(expired.isAudio, isTrue);
    expect(expired.isMediaExpired, isTrue);
    expect(expired.formattedDuration, '2:00');
    expect(expired.previewText, '🎤 Pesan suara (2:00)');

    final legacyImage = ChatMessageItem.fromJson({
      'id': 'msg-3',
      'sender_id': 'u1',
      'recipient_id': 'u2',
      'body': '',
      'media_url': 'https://media.minepro.cloud/minepro-media/uploads/2026/12/a.jpg',
      'created_at': '2026-12-23T15:00:00Z',
    });

    expect(legacyImage.isAudio, isFalse);
    expect(legacyImage.isImage, isTrue);
    expect(legacyImage.previewText, '📷 Foto');

    final expiredImage = ChatMessageItem.fromJson({
      'id': 'msg-4',
      'sender_id': 'u1',
      'recipient_id': 'u2',
      'body': '',
      'media_url': '',
      'media_type': 'image',
      'media_expired_at': '2027-01-23T15:00:00Z',
      'created_at': '2026-12-23T15:00:00Z',
    });

    expect(expiredImage.isImage, isTrue);
    expect(expiredImage.isMediaExpired, isTrue);
    expect(expiredImage.previewText, '📷 Foto');
  });
}
