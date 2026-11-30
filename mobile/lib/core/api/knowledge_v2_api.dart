// KnowledgeV2Api 的 Dart 迁移：与 KnowledgeV2Api.kt 1:1。
//
// 知识库 v2 接口（资料库 / 文件夹 / 文档 / 搜索 / 回收站 / 索引任务）。
// 路径、HTTP 方法、query、请求体字段严格按 Kotlin 源保留：
//   GET    /api/knowledge-v2/overview
//   POST   /api/knowledge-v2/collections
//   PATCH  /api/knowledge-v2/collections/{id}
//   DELETE /api/knowledge-v2/collections/{id}?delete_files=false
//   GET    /api/knowledge-v2/collections/{id}/tree
//   POST   /api/knowledge-v2/collections/{id}/folders
//   POST   /api/knowledge-v2/collections/{id}/documents   (multipart)
//   DELETE /api/knowledge-v2/collections/{id}/documents/{document_id}
//   GET    /api/knowledge-v2/search
//   GET    /api/knowledge-v2/recycle
//   POST   /api/knowledge-v2/recycle/{id}/restore
//   DELETE /api/knowledge-v2/recycle/{id}
//   GET    /api/knowledge-v2/jobs/{job_id}
//
// Kotlin 的路径变量用 URLEncoder.encode，这里对应 Uri.encodeComponent。
// uploadDocument 在 Kotlin 走 OctopClient.uploadMultipart；为避免改动
// octop_client.dart，本文件内按同一 multipart 格式自行组包发送。

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../auth/native_auth.dart';
import 'octop_client.dart';

class KnowledgeV2Api {
  KnowledgeV2Api(this.c);

  final OctopClient c;

  Future<OctopResponse> overview() =>
      c.request('GET', '/api/knowledge-v2/overview');

  Future<OctopResponse> createCollection(
    String name, [
    String description = '',
  ]) {
    final body = <String, Object?>{'name': name.trim()};
    if (description.trim().isNotEmpty) {
      body['description'] = description.trim();
    }
    return c.request('POST', '/api/knowledge-v2/collections', body: body);
  }

  Future<OctopResponse> updateCollection(
    String collectionId, [
    String? name,
    String? description,
    String? state,
  ]) {
    final body = <String, Object?>{};
    if (name != null) body['name'] = name.trim();
    if (description != null) body['description'] = description.trim();
    if (state != null) body['state'] = state;
    return c.request(
      'PATCH',
      '/api/knowledge-v2/collections/${_enc(collectionId)}',
      body: body,
    );
  }

  Future<OctopResponse> deleteCollection(
    String collectionId, [
    bool deleteFiles = false,
  ]) => c.request(
    'DELETE',
    '/api/knowledge-v2/collections/${_enc(collectionId)}'
        '?delete_files=$deleteFiles',
  );

  Future<OctopResponse> tree(String collectionId) => c.request(
    'GET',
    '/api/knowledge-v2/collections/${_enc(collectionId)}/tree',
  );

  Future<OctopResponse> createFolder(
    String collectionId,
    String name, [
    String? parentId,
  ]) {
    final body = <String, Object?>{'name': name.trim()};
    if (parentId != null && parentId.trim().isNotEmpty) {
      body['parent_id'] = parentId;
    }
    return c.request(
      'POST',
      '/api/knowledge-v2/collections/${_enc(collectionId)}/folders',
      body: body,
    );
  }

  Future<OctopResponse> uploadDocument(
    String collectionId,
    List<int> bytes,
    String filename,
    String mime, [
    String? title,
    String? folderId,
  ]) {
    final fields = <MapEntry<String, String>>[
      if (title != null && title.trim().isNotEmpty)
        MapEntry('title', title.trim()),
      if (folderId != null && folderId.trim().isNotEmpty)
        MapEntry('folder_id', folderId),
    ];
    return _uploadMultipart(
      path: '/api/knowledge-v2/collections/${_enc(collectionId)}/documents',
      fields: fields,
      fileField: 'file',
      filename: filename,
      mime: mime,
      bytes: bytes,
    );
  }

  Future<OctopResponse> deleteDocument(
    String collectionId,
    String documentId,
  ) => c.request(
    'DELETE',
    '/api/knowledge-v2/collections/${_enc(collectionId)}'
        '/documents/${_enc(documentId)}',
  );

  Future<OctopResponse> search(
    String q, [
    String? collectionId,
    int limit = 20,
  ]) {
    final parts = <String>['q=${_enc(q)}'];
    if (collectionId != null && collectionId.trim().isNotEmpty) {
      parts.add('collection_id=${_enc(collectionId)}');
    }
    parts.add('limit=${limit.clamp(1, 100)}');
    return c.request('GET', '/api/knowledge-v2/search?${parts.join('&')}');
  }

  Future<OctopResponse> recycle() =>
      c.request('GET', '/api/knowledge-v2/recycle');

  Future<OctopResponse> restore(String recycleId) =>
      c.request('POST', '/api/knowledge-v2/recycle/${_enc(recycleId)}/restore');

  Future<OctopResponse> purge(String recycleId) =>
      c.request('DELETE', '/api/knowledge-v2/recycle/${_enc(recycleId)}');

  Future<OctopResponse> job(String jobId) =>
      c.request('GET', '/api/knowledge-v2/jobs/${_enc(jobId)}');

  /// 与 Kotlin OctopClient.uploadMultipart 相同的 multipart 组包方式。
  Future<OctopResponse> _uploadMultipart({
    required String path,
    required List<MapEntry<String, String>> fields,
    required String fileField,
    required String filename,
    required String mime,
    required List<int> bytes,
  }) async {
    final boundary = '----octop${DateTime.now().millisecondsSinceEpoch}';
    var safeName = filename.replaceAll('"', '_');
    if (safeName.trim().isEmpty) safeName = 'file';

    final out = BytesBuilder();
    void writeText(String s) => out.add(utf8.encode(s));
    for (final field in fields) {
      writeText('--$boundary\r\n');
      writeText('Content-Disposition: form-data; name="${field.key}"\r\n\r\n');
      writeText(field.value);
      writeText('\r\n');
    }
    writeText('--$boundary\r\n');
    writeText(
      'Content-Disposition: form-data; name="$fileField"; '
      'filename="$safeName"\r\n',
    );
    writeText('Content-Type: $mime\r\n\r\n');
    out.add(bytes);
    writeText('\r\n--$boundary--\r\n');
    final body = out.takeBytes();

    final url = '${c.baseUrl}$path';
    try {
      final headers = <String, Object?>{};
      try {
        headers.addAll(await c.authHeaders(method: 'POST', urlOrPath: url));
      } on DeviceKeyUnavailable catch (e) {
        return OctopResponse(-1, '设备密钥不可用：${e.message}');
      }

      final dio = Dio();
      final response = await dio.request<String>(
        url,
        data: body,
        options: Options(
          method: 'POST',
          headers: headers,
          contentType: 'multipart/form-data; boundary=$boundary',
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 120),
          sendTimeout: const Duration(seconds: 120),
        ),
      );
      return OctopResponse(response.statusCode ?? -1, response.data ?? '');
    } on DioException catch (e) {
      return OctopResponse(-1, e.message ?? e.error?.toString() ?? '网络错误');
    } catch (e) {
      return OctopResponse(-1, e.toString());
    }
  }
}

String _enc(String s) => Uri.encodeComponent(s);
