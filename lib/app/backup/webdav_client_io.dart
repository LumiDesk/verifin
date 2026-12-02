import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'backup_progress.dart';
import 'backup_settings.dart';
import 'webdav_config.dart';

/// WebDAV 操作异常，面向用户可读。
class WebdavException implements Exception {
  const WebdavException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 建立 TCP 连接的超时。服务器不可达 / 连接被黑洞挂起时快速失败，
/// 避免请求无限期挂起（自动备份协调器曾因此永久卡住 `_running`）。
const Duration _connectTimeout = Duration(seconds: 30);

/// 小请求（PROPFIND / MKCOL / DELETE 等，无大体积 body）等待响应的超时。
/// 上传 / 下载因 body 可能很大（含图片附件的大备份）不设总超时，仅靠
/// [_connectTimeout] 与协调器层的兜底超时防挂死。
const Duration _responseTimeout = Duration(seconds: 60);
const int _maxWebdavListingBytes = 4 * 1024 * 1024;

HttpClient _newClient() => HttpClient()..connectionTimeout = _connectTimeout;

/// 连通性测试写入的探针文件：先验证真的能在这里创建文件，再允许保存配置。
const String _writeProbeFilename = 'verifin-write-test.tmp';

/// 应用备份目录不存在/无法创建时的提示。
const String _folderUnavailableMessage = '备份目录不存在或无法创建，请检查服务器地址和账号权限';

/// 应用备份目录没有写权限时的提示。
const String _writeDeniedMessage = '没有写入权限，请检查账号是否有在该目录创建文件的权限';

String _writeStatusMessage(int status) {
  switch (status) {
    case 401:
    case 403:
      return _writeDeniedMessage;
    case 404:
      return _folderUnavailableMessage;
    case 405:
      return '服务器不允许写入文件';
    default:
      return '服务器返回错误（$status）';
  }
}

const String _propfindBody =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<d:propfind xmlns:d="DAV:"><d:prop>'
    '<d:getlastmodified/><d:getcontentlength/><d:resourcetype/>'
    '</d:prop></d:propfind>';

String _authHeader(WebdavConfig config) {
  final raw = '${config.username}:${config.password}';
  return 'Basic ${base64Encode(utf8.encode(raw))}';
}

Future<HttpClientRequest> _open(
  HttpClient client,
  String method,
  Uri uri,
  WebdavConfig config,
) async {
  final request = await client.openUrl(method, uri);
  request.headers.set(HttpHeaders.authorizationHeader, _authHeader(config));
  request.followRedirects = true;
  return request;
}

Never _fail(Object error) {
  if (error is BackupCancelledException) {
    throw error;
  }
  if (error is WebdavException) {
    throw error;
  }
  if (error is TimeoutException) {
    throw const WebdavException('连接服务器超时，请检查地址与网络');
  }
  if (error is SocketException) {
    throw const WebdavException('无法连接服务器，请检查地址与网络');
  }
  if (error is HandshakeException) {
    throw const WebdavException('HTTPS 握手失败，请检查服务器证书');
  }
  throw WebdavException('WebDAV 请求失败：$error');
}

void _throwIfCancelled(bool Function()? isCancelled) {
  if (isCancelled?.call() ?? false) {
    throw const BackupCancelledException();
  }
}

String _statusMessage(int status) {
  switch (status) {
    case 401:
    case 403:
      return '认证失败，请检查账号或密码';
    case 404:
      return '路径不存在，请检查服务器地址';
    case 405:
      return '服务器不支持该操作';
    default:
      return '服务器返回错误（$status）';
  }
}

Uri _collectionUri(WebdavConfig config) {
  final uri = Uri.tryParse(normalizeCollectionUrl(config.url));
  if (uri == null || !uri.hasScheme) {
    throw const WebdavException('WebDAV 地址无效');
  }
  return uri;
}

/// 备份实际写入的应用文件夹 URL（配置地址 + /VeriFin/）。
Uri _folderUri(WebdavConfig config) {
  final uri = Uri.tryParse(webdavBackupFolderUrl(config.url));
  if (uri == null || !uri.hasScheme) {
    throw const WebdavException('WebDAV 地址无效');
  }
  return uri;
}

/// 把 PROPFIND 返回的 href（可能是服务器绝对路径）解析为完整 URL。
Uri _resolveHref(WebdavConfig config, String href) {
  final base = _collectionUri(config);
  return base.resolve(href);
}

Future<void> _ensureCollection(
  HttpClient client,
  Uri uri,
  WebdavConfig config, {
  required Duration responseTimeout,
  bool Function()? isCancelled,
}) async {
  try {
    _throwIfCancelled(isCancelled);
    final request = await _open(client, 'MKCOL', uri, config);
    final response = await request.close().timeout(responseTimeout);
    await response.drain<void>();
    // 201 创建成功；405/301 通常表示已存在，忽略。
  } on BackupCancelledException {
    rethrow;
  } catch (_) {
    // 目录创建失败不阻断上传（多数服务器目录已存在）。
  }
}

Future<void> webdavTestConnection(WebdavConfig config) async {
  final client = _newClient();
  try {
    final folder = _folderUri(config);
    // 与真正上传保持一致：目录不存在就先创建。坚果云等网盘不允许在根目录
    // 创建文件，但在根目录创建文件夹是允许的。
    await _ensureCollection(
      client,
      folder,
      config,
      responseTimeout: _responseTimeout,
    );
    final request = await _open(client, 'PROPFIND', folder, config);
    request.headers.set('Depth', '0');
    request.headers.contentType = ContentType(
      'application',
      'xml',
      charset: 'utf-8',
    );
    request.write(_propfindBody);
    final response = await request.close().timeout(_responseTimeout);
    await response.drain<void>();
    if (response.statusCode >= 400) {
      throw WebdavException(
        response.statusCode == 404
            ? _folderUnavailableMessage
            : _statusMessage(response.statusCode),
      );
    }
    // 只读目录也会「连接成功」，但上传必然失败。这里真的写一个探针文件，
    // 让测试通过等于「能在这里创建备份文件」。
    await _probeWrite(client, config, folder);
  } catch (error) {
    _fail(error);
  } finally {
    client.close(force: true);
  }
}

Future<void> _probeWrite(
  HttpClient client,
  WebdavConfig config,
  Uri folder,
) async {
  final target = Uri.parse(
    joinWebdavUrl(folder.toString(), _writeProbeFilename),
  );
  final body = utf8.encode('verifin');
  try {
    final request = await _open(client, 'PUT', target, config);
    request.headers.contentType = ContentType(
      'text',
      'plain',
      charset: 'utf-8',
    );
    request.contentLength = body.length;
    request.add(body);
    final response = await request.close().timeout(_responseTimeout);
    await response.drain<void>();
    if (response.statusCode >= 400) {
      throw WebdavException(_writeStatusMessage(response.statusCode));
    }
  } finally {
    // 探针只用于写权限探测，尽力删除；清理失败不影响测试结论。
    try {
      final delete = await _open(client, 'DELETE', target, config);
      final response = await delete.close().timeout(_responseTimeout);
      await response.drain<void>();
    } catch (_) {
      // 探针文件不超过几字节，下次测试会覆盖同名文件。
    }
  }
}

Future<Uint8List> _readResponseLimited(
  HttpClientResponse response, {
  required int maxBytes,
  required String tooLargeMessage,
}) async {
  final builder = BytesBuilder(copy: false);
  var total = 0;
  await for (final chunk in response) {
    total += chunk.length;
    if (total > maxBytes) {
      throw WebdavException(tooLargeMessage);
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Future<List<WebdavRemoteFile>> webdavList(WebdavConfig config) async {
  final client = _newClient();
  try {
    final byName = <String, WebdavRemoteFile>{};
    for (final file in await _listCollection(
      client,
      _folderUri(config),
      config,
      allowMissing: true,
    )) {
      byName[file.name] = file;
    }
    // 旧版本直接写在配置目录（没有 VeriFin 子目录）。升级后仍然列出，避免
    // 用户看不到已有备份；只认本应用的备份文件名，不碰网盘里的其它文件。
    try {
      final legacy = await _listCollection(
        client,
        _collectionUri(config),
        config,
        allowMissing: true,
      );
      for (final file in legacy) {
        if (isVerifinBackupFileName(file.name)) {
          byName.putIfAbsent(file.name, () => file);
        }
      }
    } catch (_) {
      // 根目录可能不允许列目录；旧备份不可见不影响新目录。
    }
    return byName.values.toList();
  } catch (error) {
    _fail(error);
  } finally {
    client.close(force: true);
  }
}

Future<List<WebdavRemoteFile>> _listCollection(
  HttpClient client,
  Uri uri,
  WebdavConfig config, {
  required bool allowMissing,
}) async {
  final request = await _open(client, 'PROPFIND', uri, config);
  request.headers.set('Depth', '1');
  request.headers.contentType = ContentType(
    'application',
    'xml',
    charset: 'utf-8',
  );
  request.write(_propfindBody);
  final response = await request.close().timeout(_responseTimeout);
  final body = utf8.decode(
    await _readResponseLimited(
      response,
      maxBytes: _maxWebdavListingBytes,
      tooLargeMessage: 'WebDAV 文件列表响应过大',
    ).timeout(_responseTimeout),
  );
  if (response.statusCode == 404 && allowMissing) {
    return const <WebdavRemoteFile>[];
  }
  if (response.statusCode >= 400) {
    throw WebdavException(_statusMessage(response.statusCode));
  }
  return parsePropfindResponse(body)
      .where(
        (file) =>
            file.name.endsWith('.json') ||
            file.name.endsWith('.zip') ||
            file.name.endsWith('.verifin'),
      )
      .toList();
}

Future<void> webdavDelete(WebdavConfig config, String href) async {
  final client = _newClient();
  try {
    final request = await _open(
      client,
      'DELETE',
      _resolveHref(config, href),
      config,
    );
    final response = await request.close().timeout(_responseTimeout);
    await response.drain<void>();
    // 404 视为已删除，其余 4xx/5xx 报错。
    if (response.statusCode >= 400 && response.statusCode != 404) {
      throw WebdavException(_statusMessage(response.statusCode));
    }
  } catch (error) {
    _fail(error);
  } finally {
    client.close(force: true);
  }
}

/// 上传本地缓存文件（流式请求体）。备份可能上 GB，绝不能整份读进内存。
Future<void> webdavUploadFile(
  WebdavConfig config,
  String filename,
  String cachePath, {
  bool Function()? isCancelled,
  Duration responseTimeout = _responseTimeout,
}) async {
  _throwIfCancelled(isCancelled);
  final client = _newClient();
  try {
    await _ensureCollection(
      client,
      _folderUri(config),
      config,
      responseTimeout: responseTimeout,
      isCancelled: isCancelled,
    );
    _throwIfCancelled(isCancelled);
    final target = Uri.parse(
      joinWebdavUrl(webdavBackupFolderUrl(config.url), filename),
    );
    final request = await _open(client, 'PUT', target, config);
    request.headers.contentType = ContentType('application', 'octet-stream');
    request.headers.contentLength = await File(cachePath).length();
    await request.addStream(_cancellableFileChunks(cachePath, isCancelled));
    _throwIfCancelled(isCancelled);
    final response = await request.close().timeout(responseTimeout);
    await response.drain<void>().timeout(responseTimeout);
    if (response.statusCode >= 400) {
      throw WebdavException(_writeStatusMessage(response.statusCode));
    }
  } catch (error) {
    _fail(error);
  } finally {
    client.close(force: true);
  }
}

/// 把远端备份流式下载到 [cachePath]。不做固定大小上限：落盘由文件系统限制，
/// 内存占用只与传输分块有关。
Future<void> webdavDownloadToFile(
  WebdavConfig config,
  String href,
  String cachePath, {
  bool Function()? isCancelled,
  Duration responseTimeout = _responseTimeout,
}) async {
  _throwIfCancelled(isCancelled);
  final client = _newClient();
  final target = File(cachePath);
  var wroteTarget = false;
  try {
    final request = await _open(
      client,
      'GET',
      _resolveHref(config, href),
      config,
    );
    final response = await request.close().timeout(responseTimeout);
    if (response.statusCode >= 400) {
      throw WebdavException(_statusMessage(response.statusCode));
    }
    final sink = target.openWrite();
    wroteTarget = true;
    try {
      await for (final chunk in response.timeout(responseTimeout)) {
        _throwIfCancelled(isCancelled);
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  } catch (error) {
    if (wroteTarget) {
      try {
        if (await target.exists()) {
          await target.delete();
        }
      } catch (_) {
        // 清理失败不覆盖原始传输错误；残留文件位于应用缓存目录。
      }
    }
    _fail(error);
  } finally {
    client.close(force: true);
  }
}

Stream<List<int>> _cancellableFileChunks(
  String path,
  bool Function()? isCancelled,
) async* {
  await for (final chunk in File(path).openRead()) {
    _throwIfCancelled(isCancelled);
    yield chunk;
  }
}
