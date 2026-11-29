import 'package:flutter/services.dart';

class GalleryImage {
  const GalleryImage({
    required this.id,
    required this.name,
    required this.mime,
    required this.date,
    required this.width,
    required this.height,
    this.thumb,
  });

  final int id;
  final String name;
  final String mime;
  final int date;
  final int width;
  final int height;
  final Uint8List? thumb;
}

/// 相册 / 拍照：原生 MediaStore 桥，全屏相册页用。
class GalleryBucket {
  const GalleryBucket({
    required this.id,
    required this.name,
    required this.count,
    this.thumb,
  });

  final int id;
  final String name;
  final int count;
  final Uint8List? thumb;
}

class NativeMedia {
  static const _channel = MethodChannel('octop/media');

  static Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('media.permission') ?? false;

  static Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('media.requestPermission') ?? false;

  static Future<List<GalleryImage>> recent({
    int limit = 60,
    int offset = 0,
    int? bucketId,
  }) async {
    final list =
        await _channel.invokeListMethod<Object?>('media.recent', {
      'limit': limit,
      'offset': offset,
      if (bucketId != null) 'bucketId': bucketId,
    });
    if (list == null) return const [];
    final out = <GalleryImage>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, Object?>.from(raw);
      out.add(
        GalleryImage(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: '${map['name'] ?? ''}',
          mime: '${map['mime'] ?? 'image/jpeg'}',
          date: (map['date'] as num?)?.toInt() ?? 0,
          width: (map['width'] as num?)?.toInt() ?? 0,
          height: (map['height'] as num?)?.toInt() ?? 0,
          thumb: map['thumb'] is Uint8List ? map['thumb'] as Uint8List : null,
        ),
      );
    }
    return out;
  }

  static Future<List<GalleryBucket>> buckets() async {
    final list = await _channel.invokeListMethod<Object?>('media.buckets');
    if (list == null) return const [];
    final out = <GalleryBucket>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, Object?>.from(raw);
      out.add(
        GalleryBucket(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: '${map['name'] ?? ''}',
          count: (map['count'] as num?)?.toInt() ?? 0,
          thumb: map['thumb'] is Uint8List ? map['thumb'] as Uint8List : null,
        ),
      );
    }
    return out;
  }

  static Future<Uint8List?> imageBytes(int id) async {
    final value = await _channel.invokeMethod<Uint8List>('media.bytes', {
      'id': id,
    });
    return value;
  }

  /// 打开系统相机；用户取消返回 null。
  static Future<({String name, Uint8List bytes})?> capture() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
      'camera.capture',
    );
    if (value == null) return null;
    final bytes = value['bytes'];
    if (bytes is! Uint8List || bytes.isEmpty) return null;
    return (name: '${value['name'] ?? 'photo.jpg'}', bytes: bytes);
  }
}
