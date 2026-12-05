import 'dart:async';
import 'dart:io';

import 'package:cobra_shield/services/http_util.dart';
import 'package:cobra_shield/services/net_guard.dart';
import 'package:flutter_test/flutter_test.dart';

// اختبار مسار httpRequest الحقيقي (مش الـ override) على خادم https محلي بشهادة اختبار:
// التحويلات بتتفحص يدويًا ومبتتبعش لـ http أو وجهة داخلية أو user@.
// (اتكتب من غير تشغيل في بيئة التعديل؛ محتاج Flutter SDK. انظر test/fixtures/README.md.)
void main() {
  late HttpServer server;
  var serverStarted = false;
  var hits = 0;
  late FutureOr<void> Function(HttpRequest req) handler;

  setUp(() async {
    serverStarted = false;
    NetGuard.allowLoopbackForTesting = true;
    httpSecurityContextForTesting = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificates('test/fixtures/test_cert.pem');
    hits = 0;
    final ctx = SecurityContext()
      ..useCertificateChain('test/fixtures/test_cert.pem')
      ..usePrivateKey('test/fixtures/test_key.pem');
    server = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
    serverStarted = true;
    server.listen((req) async {
      hits++;
      await handler(req);
    });
  });

  tearDown(() async {
    NetGuard.allowLoopbackForTesting = false;
    httpSecurityContextForTesting = null;
    if (serverStarted) await server.close(force: true);
  });

  Uri url([String path = '/']) =>
      Uri.parse('https://localhost:${server.port}$path');

  Future<void> redirect(HttpRequest req, String to, {int code = 302}) async {
    req.response.statusCode = code;
    req.response.headers.set(HttpHeaders.locationHeader, to);
    await req.response.close();
  }

  test('200 عادي: بيرجّع الجسم', () async {
    handler = (req) async {
      req.response.statusCode = 200;
      req.response.write('hello');
      await req.response.close();
    };
    final r = await httpRequest('GET', url());
    expect(r.status, 200);
    expect(r.body, 'hello');
    expect(r.truncated, isFalse);
  });

  test('تحويلة https عادية بتتتبع', () async {
    handler = (req) async {
      if (req.uri.path == '/a') return redirect(req, '/b');
      req.response.statusCode = 200;
      req.response.write('final');
      await req.response.close();
    };
    final r = await httpRequest('GET', url('/a'));
    expect(r.status, 200);
    expect(r.body, 'final');
    expect(hits, 2);
  });

  test('same-origin redirect keeps caller headers', () async {
    final receivedHeader = Completer<String?>();
    handler = (req) async {
      if (req.uri.path == '/start') return redirect(req, '/next');
      if (!receivedHeader.isCompleted) {
        receivedHeader.complete(req.headers.value('x-api-key'));
      }
      req.response.statusCode = 200;
      req.response.write('same-origin');
      await req.response.close();
    };
    final result = await httpRequest(
      'GET',
      url('/start'),
      headers: const <String, String>{'x-api-key': 'same-origin-test-value'},
    );
    expect(result.body, 'same-origin');
    expect(await receivedHeader.future, 'same-origin-test-value');
    expect(hits, 2);
  });

  test('HTTPS to HTTP downgrade on the same host is refused', () async {
    handler = (req) => redirect(
      req,
      'http://localhost:${server.port}/next',
    );
    await expectLater(
      httpRequest(
        'GET',
        url('/start'),
        headers: const <String, String>{'x-api-key': 'must-not-leak'},
      ),
      throwsA(isA<HttpException>()),
    );
    expect(hits, 1);
  });

  test('follow=false: بيرجّع الـ 3xx زي ما هو', () async {
    handler = (req) => redirect(req, '/b');
    final r = await httpRequest('GET', url('/a'), follow: false);
    expect(r.status, 302);
    expect(hits, 1);
  });

  test('تحويلة لـ http:// مرفوضة', () async {
    handler = (req) => redirect(req, 'http://example.com/x');
    await expectLater(httpRequest('GET', url()), throwsA(isA<HttpException>()));
    expect(hits, 1);
  });

  test('تحويلة لعنوان metadata مرفوضة من غير اتصال', () async {
    handler = (req) =>
        redirect(req, 'https://169.254.169.254/latest/meta-data/');
    await expectLater(
      httpRequest('GET', url()),
      throwsA(isA<BlockedTargetException>()),
    );
    expect(hits, 1);
  });

  test('تحويلة بـ user@ مرفوضة', () async {
    handler = (req) => redirect(req, 'https://user:pw@example.com/');
    await expectLater(
      httpRequest('GET', url()),
      throwsA(isA<BlockedTargetException>()),
    );
  });

  test('حلقة تحويلات: بتقف عند الحد وبترمي استثناء', () async {
    handler = (req) => redirect(req, '/loop');
    await expectLater(
      httpRequest('GET', url('/loop'), maxRedirects: 3),
      throwsA(isA<HttpException>()),
    );
    expect(hits, 4); // الطلب الأصلي + 3 تحويلات
  });

  test('رد أكبر من الحد: يتم قطع الجسم عند الحد بالضبط', () async {
    handler = (req) async {
      try {
        req.response.statusCode = 200;
        req.response.write('x' * 5000);
        await req.response.close();
      } on SocketException {
        // The client intentionally cancels once the configured byte cap is hit.
      }
    };
    final r = await httpRequest('GET', url(), maxBytes: 1000);
    expect(r.truncated, isTrue);
    expect(r.body.length, 1000);
  });

  test(
    'يرفض تحويل POST عبر 307 إلى أصل مختلف حتى لا يتسرب جسم الطلب',
    () async {
      final ctx = SecurityContext()
        ..useCertificateChain('test/fixtures/test_cert.pem')
        ..usePrivateKey('test/fixtures/test_key.pem');
      final secondServer = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        ctx,
      );
      var secondHits = 0;
      secondServer.listen((req) async {
        secondHits++;
        await req.drain();
        req.response.statusCode = 200;
        await req.response.close();
      });

      handler = (req) async {
        await req.drain();
        await redirect(
          req,
          'https://localhost:${secondServer.port}/capture',
          code: 307,
        );
      };
      try {
        await expectLater(
          httpRequest(
            'POST',
            url('/submit'),
            headers: const <String, String>{
              'x-api-key': 'sensitive-test-value',
            },
            body: 'private-request-payload',
          ),
          throwsA(isA<HttpException>()),
        );
        expect(hits, 1);
        expect(secondHits, 0);
      } finally {
        await secondServer.close(force: true);
      }
    },
  );

  test('يرفض تحويل GET الذي يحمل جسمًا عبر 307 إلى أصل مختلف', () async {
    final ctx = SecurityContext()
      ..useCertificateChain('test/fixtures/test_cert.pem')
      ..usePrivateKey('test/fixtures/test_key.pem');
    final secondServer = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      ctx,
    );
    var secondHits = 0;
    secondServer.listen((req) async {
      secondHits++;
      await req.drain();
      req.response.statusCode = 200;
      await req.response.close();
    });

    handler = (req) async {
      await req.drain();
      await redirect(
        req,
        'https://localhost:${secondServer.port}/capture',
        code: 307,
      );
    };
    try {
      await expectLater(
        httpRequest('GET', url('/submit'), body: 'private-get-body'),
        throwsA(isA<HttpException>()),
      );
      expect(hits, 1);
      expect(secondHits, 0);
    } finally {
      await secondServer.close(force: true);
    }
  });

  test('لا يسرّب الترويسات إلى منفذ آخر على نفس المضيف', () async {
    final ctx = SecurityContext()
      ..useCertificateChain('test/fixtures/test_cert.pem')
      ..usePrivateKey('test/fixtures/test_key.pem');
    final secondServer = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      ctx,
    );
    final receivedHeader = Completer<String?>();
    secondServer.listen((req) async {
      if (!receivedHeader.isCompleted) {
        receivedHeader.complete(req.headers.value('x-api-key'));
      }
      req.response.statusCode = 200;
      req.response.write('ok');
      await req.response.close();
    });

    handler = (req) =>
        redirect(req, 'https://localhost:${secondServer.port}/next');
    try {
      final result = await httpRequest(
        'GET',
        url('/start'),
        headers: const <String, String>{'x-api-key': 'sensitive-test-value'},
      );
      expect(result.status, 200);
      expect(await receivedHeader.future, isNull);
    } finally {
      await secondServer.close(force: true);
    }
  });

  test(
    'مهلة كلية تمنع الخادم من إبقاء الرد مفتوحًا بإرسال أجزاء متتابعة',
    () async {
      handler = (req) async {
        try {
          req.response.statusCode = 200;
          req.response.write('a');
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          req.response.write('b');
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          req.response.write('c');
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await req.response.close();
        } on SocketException {
          // The client intentionally closes the connection at its total deadline.
        }
      };
      await expectLater(
        httpRequest(
          'GET',
          url(),
          timeout: const Duration(seconds: 2),
          totalTimeout: const Duration(milliseconds: 250),
        ),
        throwsA(isA<TimeoutException>()),
      );
    },
  );

  test('httpRequest يرفض أي رابط غير https', () {
    expect(
      () => httpRequest('GET', Uri.parse('http://example.com/resource')),
      throwsA(isA<ArgumentError>()),
    );
  });
}
