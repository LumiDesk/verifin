import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/backup/backup_progress.dart';
import 'package:verifin/app/backup/webdav_client.dart';
import 'package:verifin/app/backup/webdav_config.dart';

void main() {
  Future<HttpServer> startServer(
    Future<void> Function(HttpRequest request) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        await handler(request);
      } catch (_) {
        // 客户端取消或超时会主动断开，连接异常由被测逻辑负责处理。
      }
    });
    addTearDown(() => server.close(force: true));
    return server;
  }

  WebdavConfig configFor(HttpServer server) {
    return WebdavConfig(
      url: 'http://127.0.0.1:${server.port}/dav/',
      username: 'user',
      password: 'secret',
    );
  }

  Future<File> temporaryFile(String prefix, int bytes) async {
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}',
    );
    await file.writeAsBytes(Uint8List(bytes));
    addTearDown(() async {
      if (await file.exists()) {
        await file.delete();
      }
    });
    return file;
  }

  String multistatus(Iterable<String> hrefs) {
    final responses = hrefs
        .map((href) => '<d:response><d:href>$href</d:href></d:response>')
        .join();
    return '<?xml version="1.0" encoding="utf-8"?>'
        '<d:multistatus xmlns:d="DAV:">$responses</d:multistatus>';
  }

  test('测试连接在 VeriFin 目录写入探针并删除', () async {
    final requests = <String>[];
    final server = await startServer((request) async {
      requests.add('${request.method} ${request.uri.path}');
      switch (request.method) {
        case 'MKCOL':
          request.response.statusCode = HttpStatus.created;
        case 'PROPFIND':
          request.response.statusCode = 207;
          request.response.headers.contentType = ContentType(
            'application',
            'xml',
            charset: 'utf-8',
          );
          request.response.write(multistatus(const <String>[]));
        case 'PUT':
          await request.drain<void>();
          request.response.statusCode = HttpStatus.created;
        case 'DELETE':
          request.response.statusCode = HttpStatus.noContent;
        default:
          request.response.statusCode = HttpStatus.methodNotAllowed;
      }
      await request.response.close();
    });

    await webdavTestConnection(configFor(server));

    expect(requests, <String>[
      'MKCOL /dav/VeriFin/',
      'PROPFIND /dav/VeriFin/',
      'PUT /dav/VeriFin/verifin-write-test.tmp',
      'DELETE /dav/VeriFin/verifin-write-test.tmp',
    ]);
  });

  test('测试连接在目录不可写时给出可操作错误', () async {
    final server = await startServer((request) async {
      switch (request.method) {
        case 'MKCOL':
          request.response.statusCode = HttpStatus.created;
        case 'PROPFIND':
          request.response.statusCode = 207;
          request.response.headers.contentType = ContentType(
            'application',
            'xml',
            charset: 'utf-8',
          );
          request.response.write(multistatus(const <String>[]));
        case 'PUT':
          await request.drain<void>();
          request.response.statusCode = HttpStatus.notFound;
        default:
          request.response.statusCode = HttpStatus.noContent;
      }
      await request.response.close();
    });

    await expectLater(
      webdavTestConnection(configFor(server)),
      throwsA(
        isA<WebdavException>().having(
          (error) => error.message,
          'message',
          contains('备份目录'),
        ),
      ),
    );
  });

  test('上传写入 VeriFin 目录', () async {
    final paths = <String>[];
    final server = await startServer((request) async {
      paths.add('${request.method} ${request.uri.path}');
      if (request.method == 'PUT') {
        await request.drain<void>();
      }
      request.response.statusCode = request.method == 'MKCOL'
          ? HttpStatus.created
          : HttpStatus.created;
      await request.response.close();
    });
    final file = await temporaryFile('verifin_upload_folder', 16);

    await webdavUploadFile(
      configFor(server),
      'verifin-backup-20260101-000000.zip',
      file.path,
    );

    expect(
      paths,
      contains('PUT /dav/VeriFin/verifin-backup-20260101-000000.zip'),
    );
  });

  test('恢复列表合并 VeriFin 目录，并只挑出旧目录里的本应用备份', () async {
    final server = await startServer((request) async {
      if (request.method != 'PROPFIND') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType(
        'application',
        'xml',
        charset: 'utf-8',
      );
      switch (request.uri.path) {
        case '/dav/VeriFin/':
          request.response.statusCode = 207;
          request.response.write(
            multistatus(const <String>[
              '/dav/VeriFin/verifin-backup-20260102-000000.zip',
            ]),
          );
        case '/dav/':
          request.response.statusCode = 207;
          request.response.write(
            multistatus(const <String>[
              '/dav/verifin-backup-20260101-000000.zip',
              '/dav/other.zip',
            ]),
          );
        default:
          request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });

    final files = await webdavList(configFor(server));
    final names = files.map((file) => file.name).toList();
    expect(names, contains('verifin-backup-20260101-000000.zip'));
    expect(names, contains('verifin-backup-20260102-000000.zip'));
    expect(names, isNot(contains('other.zip')));
  });

  test('upload can be cancelled while streaming the request body', () async {
    final server = await startServer((request) async {
      if (request.method == 'MKCOL') {
        request.response.statusCode = HttpStatus.created;
        await request.response.close();
        return;
      }
      await request.drain<void>();
      request.response.statusCode = HttpStatus.created;
      await request.response.close();
    });
    final file = await temporaryFile('verifin_upload_cancel', 2 * 1024 * 1024);
    var checks = 0;

    await expectLater(
      webdavUploadFile(
        configFor(server),
        'backup.zip',
        file.path,
        isCancelled: () {
          checks++;
          return checks > 3;
        },
      ),
      throwsA(isA<BackupCancelledException>()),
    );
    expect(checks, greaterThan(3));
  });

  test('upload fails when the server never answers PUT', () async {
    final server = await startServer((request) async {
      if (request.method == 'MKCOL') {
        request.response.statusCode = HttpStatus.created;
        await request.response.close();
        return;
      }
      await request.drain<void>();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      request.response.statusCode = HttpStatus.created;
      await request.response.close();
    });
    final file = await temporaryFile('verifin_upload_timeout', 32);

    await expectLater(
      webdavUploadFile(
        configFor(server),
        'backup.zip',
        file.path,
        responseTimeout: const Duration(milliseconds: 50),
      ),
      throwsA(
        isA<WebdavException>().having(
          (error) => error.message,
          'message',
          contains('超时'),
        ),
      ),
    );
  });

  test(
    'download can be cancelled and removes the partial cache file',
    () async {
      final server = await startServer((request) async {
        request.response.statusCode = HttpStatus.ok;
        for (var index = 0; index < 20; index++) {
          request.response.add(Uint8List(64 * 1024));
          await request.response.flush();
        }
        await request.response.close();
      });
      final target = await temporaryFile('verifin_download_cancel', 0);
      var checks = 0;

      await expectLater(
        webdavDownloadToFile(
          configFor(server),
          '/dav/backup.zip',
          target.path,
          isCancelled: () {
            checks++;
            return checks > 2;
          },
        ),
        throwsA(isA<BackupCancelledException>()),
      );
      expect(await target.exists(), isFalse);
    },
  );

  test('download times out when the response body stalls', () async {
    final server = await startServer((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = 1024;
      await request.response.flush();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        request.response.add(Uint8List(1024));
        await request.response.close();
      } catch (_) {
        // 客户端超时关闭连接后服务端写入失败是预期行为。
      }
    });
    final target = await temporaryFile('verifin_download_timeout', 0);
    await target.delete();

    await expectLater(
      webdavDownloadToFile(
        configFor(server),
        '/dav/backup.zip',
        target.path,
        responseTimeout: const Duration(milliseconds: 50),
      ),
      throwsA(
        isA<WebdavException>().having(
          (error) => error.message,
          'message',
          contains('超时'),
        ),
      ),
    );
    expect(await target.exists(), isFalse);
  });
}
