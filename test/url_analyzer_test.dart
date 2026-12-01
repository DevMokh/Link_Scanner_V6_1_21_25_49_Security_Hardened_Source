import 'package:flutter_test/flutter_test.dart';

import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/url_analyzer.dart';
import 'package:cobra_shield/services/url_report.dart';

// اختبارات المحلل: روابط معروفة بأنها احتيال لازم تتصنف "متوسط" أو أعلى،
// وروابط سليمة معروفة لازم تفضل "منخفض". لو غيرت القواعد وفشل اختبار،
// يبقى التعديل كسر حالة قديمة.
//
// ملاحظة معايرة (1.11): الإشارات الضعيفة (HTTP، امتداد شائع في الاحتيال، شرطات، طول، كلمات
// عادية) مجموعها محدود بـ kWeakFamilyCap (12) أقل من حد "مشبوه" (20)، فرابط بإشارات ضعيفة
// بس مبقاش "مشبوه". ده تقليل إنذارات كاذبة مقصود؛ الروابط دي بتتعرض "لا مؤشرات واضحة"
// (مع تنبيه إنها مش آمنة بالضرورة) وقد تظهر مؤشرات إضافية في الفحص المتقدم أو تحليل الرسالة.
void main() {
  group('روابط مشبوهة', () {
    const suspicious = <String>[
      'https://evil-site.com/paypal/login',
      'https://xkqzrtvbnmpl.top/a',
      'https://a8392kd04x1zq.com/verify',
      'http://vodafone-egypt.update-line.xyz',
      'https://paypal.com.account-verify.xyz/login',
      'https://paypa1.com/signin',
      'https://secure-amazon.eg.login-check.com/ap/signin',
      'https://www.arnazon.com/orders',
      'https://googel-login.example/signin',
      'https://sites.google.com/view/bank-login-update',
      'https://mail.google.com@evil-login.com/inbox',
      'http://nbe-secure-login.top/verify',
      'https://google.pw/login',
      'https://аpple.com/id',
      'https://dhl-parcel-redelivery.top/pay',
      'https://noon-verify-account.xyz/login',
      // DGA-like: high entropy / low vowel ratio without a long consonant run.
      'https://bcdfghalmnpqr7st.top/',
    ];
    for (final u in suspicious) {
      test(u, () {
        final r = UrlAnalyzer.analyze(u);
        expect(r.level, isNot(RiskLevel.low), reason: 'score=${r.score}');
      });
    }
  });

  group('حدود الاسم المشابه للعلامة', () {
    test('شرح الدومين الفرعي يعرض الدومين المسجّل حسب Public Suffix List', () {
      final result = UrlAnalyzer.analyze(
        'https://login.foo.example.co.uk/account',
      );
      final finding = result.findings.firstWhere(
        (item) => item.code == 'multi_subdomain',
      );
      expect(finding.detail, contains('example.co.uk'));
      expect(finding.detail, contains('قائمة اللاحقات العامة'));
      expect(finding.detail, isNot(contains('آخر جزأين')));
    });

    test('يرصد خطأ داخليًا ويستثني إضافة حرف في نهاية كلمة عادية', () {
      final internalTypo = UrlAnalyzer.analyze(
        'https://gogle-login.example/signin',
      );
      expect(
        internalTypo.findings.any((finding) => finding.code == 'brand_typo'),
        isTrue,
      );

      final ordinaryWord = UrlAnalyzer.analyze('https://googley.example/news');
      expect(
        ordinaryWord.findings.any((finding) => finding.code == 'brand_typo'),
        isFalse,
      );
    });

    test('يميز اسم العلامة قبل الدومين المسجل عن النطاق الرسمي', () {
      final deceptive = UrlAnalyzer.analyze(
        'https://paypal.com.evil.example/login',
      );
      expect(
        deceptive.findings.any(
          (finding) => finding.code == 'brand_impersonation',
        ),
        isTrue,
      );

      final official = UrlAnalyzer.analyze(
        'https://accounts.google.com/signin',
      );
      expect(
        official.findings.any(
          (finding) => finding.code == 'brand_impersonation',
        ),
        isFalse,
      );
    });
  });

  group('انتحال العلامات التجارية بتبديل حرفين متجاورين', () {
    test('يرصد googel بدل google مع سياق تسجيل الدخول', () {
      final result = UrlAnalyzer.analyze('https://googel-login.example/signin');
      expect(
        result.findings.any((finding) => finding.code == 'brand_transposition'),
        isTrue,
        reason: '${result.findings.map((finding) => finding.code).toList()}',
      );
      expect(result.score, greaterThanOrEqualTo(60));
      expect(result.level, isNot(RiskLevel.low));
    });

    test('لا يعتبر النطاق الرسمي Google انتحالًا بسبب اسم العلامة', () {
      final result = UrlAnalyzer.analyze('https://accounts.google.com/signin');
      expect(
        result.findings.any((finding) => finding.code == 'brand_transposition'),
        isFalse,
      );
    });

    test('يتجاهل تبديل الحروف في العلامات الملتبسة مثل Apple', () {
      final result = UrlAnalyzer.analyze('https://aplpe-login.example/signin');
      expect(
        result.findings.any((finding) => finding.code == 'brand_transposition'),
        isFalse,
      );
    });
  });

  group('انتحال العلامات داخل مسار الرابط', () {
    test('يرصد اسم PayPal المكتوب بحروف سيريلية داخل المسار', () {
      final result = UrlAnalyzer.analyze('https://evil.example/раураl/login');
      final finding = result.findings.where(
        (item) => item.code == 'brand_in_path',
      );
      expect(
        finding,
        isNotEmpty,
        reason: '${result.findings.map((item) => item.code).toList()}',
      );
      expect(finding.first.detail, contains('حروف متشابهة'));
      expect(result.score, greaterThanOrEqualTo(20));
    });

    test(
      'لا يعتبر نصًا غير لاتينيًا عاديًا اسم علامة لمجرد وجوده في المسار',
      () {
        final result = UrlAnalyzer.analyze('https://example.com/مرحبا/login');
        expect(
          result.findings.any((item) => item.code == 'brand_in_path'),
          isFalse,
        );
      },
    );

    test('لا يطابق اسم العلامة داخل كلمة أطول غير مرتبطة', () {
      final result = UrlAnalyzer.analyze(
        'https://evil.example/notpaypalish/login',
      );
      expect(
        result.findings.any((item) => item.code == 'brand_in_path'),
        isFalse,
      );
    });
  });

  group('روابط سليمة', () {
    const legit = <String>[
      'https://www.bbc.com/news/facebook-account-changes',
      'https://www.theguardian.com/technology/amazon-prime-day',
      'https://medium.com/@x/why-paypal-won',
      'https://ar.wikipedia.org/wiki/مصر',
      'https://www.amazon.eg/gp/help/customer/display.html',
      'https://support.apple.com/ar-eg',
      'https://www.google.com',
      'https://www.google.de/search?q=x',
      'https://amazon.co.uk/orders',
      'https://apple-pie-recipes.com/best',
      'https://orange-juice-shop.com',
      'https://accounts.google.com/signin/v2',
      'https://www.paypal.com/myaccount/summary',
      'https://www.facebook.com/login',
      'https://www.microsoft.com/en-us/security',
      'https://news.ycombinator.com/item?id=1',
      'https://stackoverflow.com/questions/1',
      'https://dhl.de/track',
      'https://www.noon.com/egypt-ar/',
      'https://zoom.us/j/123',
    ];
    for (final u in legit) {
      test(u, () {
        final r = UrlAnalyzer.analyze(u);
        expect(r.level, RiskLevel.low, reason: 'score=${r.score}');
      });
    }
  });

  group('إشارات ضعيفة فقط: مش "مشبوه" (ومش "آمن" برضه)', () {
    const weakOnly = <String>[
      'http://win-prize-now.top/claim',
      'http://parcel-fee-check.click/pay',
      'https://traffic-pay.top/fine',
      'http://example.xyz/',
    ];
    for (final u in weakOnly) {
      test(u, () {
        final r = UrlAnalyzer.analyze(u);
        expect(r.hasScore, isTrue);
        expect(r.level, RiskLevel.low, reason: 'score=${r.score}');
        expect(r.score, lessThanOrEqualTo(kWeakFamilyCap));
        // لا يُقال "آمن": الحكم "لا مؤشرات واضحة" ومعاه تنبيه إنه مش ضمان.
        expect(r.verdict, Verdict.noIndicators);
        expect(Verdict.noIndicators.advice, contains('لا يعني أنه آمن'));
        // السبب ظاهر للمستخدم (مش درجة مجهولة المصدر).
        expect(r.findings.any((f) => f.code == 'risky_tld'), isTrue);
      });
    }

    test(
      'الإشارات الضعيفة المتراكمة بتتقصّ عند السقف (rawScore أعلى من score)',
      () {
        // http (3) + امتداد .top (5) + دومين فرعي متعدد (3) + شرطات (3) = 14 > سقف 12
        final rep = UrlAnalyzer.report('http://a-b-c-d.x.y.top/');
        expect(rep.rawScore, 14);
        expect(rep.score, kWeakFamilyCap);
        expect(rep.level, RiskLevel.low);
        expect(rep.tier, ThreatTier.safe);
      },
    );

    test(
      'إشارة ضعيفة + إشارة قوية = المجموع بيتحسب (الضعيفة ما بتلغيش القوية)',
      () {
        // دومين عشوائي (15 قوية) + .top (5 ضعيفة) = 20 = حد "مشبوه"
        final r = UrlAnalyzer.analyze('https://xkqzrtvbnmpl.top/a');
        expect(r.score, 20);
        expect(r.level, RiskLevel.medium);
      },
    );
  });

  group('علامات الاتجاه (LRM/RLM) في الروابط: السبب الحقيقي بيظهر', () {
    test('LRM/RLM طبيعية في المسار: مش تهديد (درجة 0) وبتتعرض كمعلومة', () {
      final r = UrlAnalyzer.analyze('https://example.com/a\u200Eb\u200F');
      expect(r.score, 0);
      expect(r.level, RiskLevel.low);
      expect(r.findings.any((f) => f.code == 'hidden_chars'), isFalse);
      final info = r.findings.where((f) => f.code == 'direction_marks');
      expect(info, isNotEmpty);
      expect(info.first.points, 0);
    });

    test('LRM جوه اسم الموقع: تمويه (+20) وبيذكر الحرف بالكود', () {
      final r = UrlAnalyzer.analyze('https://exam\u200Eple.com/');
      final hid = r.findings.where((f) => f.code == 'hidden_chars');
      expect(hid, isNotEmpty);
      expect(hid.first.points, 20);
      expect(hid.first.detail, contains('U+200E'));
      expect(r.level, RiskLevel.medium);
    });

    test('RLO في المسار: بيذكر U+202E ومش بيتعامل معاه كعلامة طبيعية', () {
      final r = UrlAnalyzer.analyze('https://example.com/a\u202Eb');
      final hid = r.findings.where((f) => f.code == 'hidden_chars');
      expect(hid, isNotEmpty);
      expect(hid.first.detail, contains('U+202E'));
    });

    test('نص العرض ما بيتغيّرش: الرابط الأصلي محفوظ كما هو', () {
      final rep = UrlAnalyzer.report('https://example.com/a\u200Eb');
      expect(rep.input, 'https://example.com/a\u200Eb');
    });
  });

  test('رابط جافاسكربت خطير', () {
    final r = UrlAnalyzer.analyze('javascript:alert(1)');
    expect(r.level, isNot(RiskLevel.low));
  });

  test('نص فاضي: إدخال غير صالح (مش درجة 0 ولا "لا مؤشرات")', () {
    final r = UrlAnalyzer.analyze('   ');
    expect(r.state, ScanState.invalidInput);
    expect(r.issueCode, 'empty');
    expect(r.hasScore, isFalse);
    expect(r.verdict, Verdict.invalidInput);
  });

  // -------------------------------------------------------------------
  // محرك التطبيع وكشف التمويه (v1.10)
  // -------------------------------------------------------------------

  group('تمويه وتهرّب (لازم يبان)', () {
    // [الرابط، أقل مستوى مقبول]
    final evasive = <List<Object>>[
      <Object>['http://0x7f000001/login', RiskLevel.high],
      <Object>['http://3232235777/', RiskLevel.high],
      <Object>['http://0177.0.0.1/', RiskLevel.high],
      // عنوان loopback محلي؛ الإشارة وصفية ولا تتحول إلى حكم تصيّد.
      <Object>['http://[::1]/admin', RiskLevel.low],
      <Object>['https://8.8.8.8/login', RiskLevel.medium],
      <Object>['http://user:pass@192.168.1.1/admin', RiskLevel.medium],
      <Object>['https://paypal.com%2F@evil.com/login', RiskLevel.high],
      <Object>['https://evil.com\\@google.com/x', RiskLevel.medium],
      <Object>['https://@evil.com', RiskLevel.medium],
      <Object>['https://goo\u200Bgle.com/login', RiskLevel.medium],
      // حرف تحكم مشفّر داخل اسم الموقع: حروف خفية (20) + اسم موقع مرمّز (5 فقط لأن السبب
      // الفعلي اتحسب في الحروف الخفية، من غير عدّ مزدوج) + HTTP (3) = 28 → "مشبوه".
      <Object>['http://exa%0Ample.com/', RiskLevel.medium],
      <Object>['https://xn--80ak6aa92e.com', RiskLevel.high],
      <Object>['https://аррӏе.com', RiskLevel.high],
      <Object>['https://paypàl.com/login', RiskLevel.critical],
      <Object>['hxxps://paypal-login[.]xyz/verify', RiskLevel.high],
      <Object>['https://paypal.com∕evil.com/login', RiskLevel.critical],
      <Object>['javascript:alert(1)', RiskLevel.critical],
      <Object>['java\nscript:alert(1)', RiskLevel.critical],
      <Object>['JaVaScRiPt:alert(1)', RiskLevel.critical],
      <Object>['javascript%3Aalert(1)', RiskLevel.critical],
    ];
    for (final e in evasive) {
      final u = e[0] as String;
      final min = e[1] as RiskLevel;
      test(u.replaceAll('\n', r'\n'), () {
        final r = UrlAnalyzer.analyze(u);
        expect(
          r.level.index,
          greaterThanOrEqualTo(min.index),
          reason: 'score=${r.score} ${r.findings.map((f) => f.code).toList()}',
        );
        expect(r.findings.any((f) => f.code == 'analysis_failed'), isFalse);
      });
    }
  });

  group('روابط دولية سليمة (لا إنذار)', () {
    const legitIdn = <String>[
      'https://münchen.de/',
      'https://مصر.eg/',
      'https://www.google.com/url?q=https%3A%2F%2Fexample.com%2F',
      'https://ar.wikipedia.org/wiki/%D9%85%D8%B5%D8%B1',
    ];
    for (final u in legitIdn) {
      test(u, () {
        final r = UrlAnalyzer.analyze(u);
        expect(r.level, RiskLevel.low, reason: 'score=${r.score}');
        expect(r.findings.any((f) => f.code == 'analysis_failed'), isFalse);
      });
    }
  });

  test(
    'الفشل الداخلي مش بيتحسب آمن: كل الأمثلة القديمة بدون analysis_failed',
    () {
      const all = <String>[
        'https://www.google.com',
        'https://evil-site.com/paypal/login',
        'https://аpple.com/id',
        'https://mail.google.com@evil-login.com/inbox',
      ];
      for (final u in all) {
        expect(
          UrlAnalyzer.analyze(
            u,
          ).findings.any((f) => f.code == 'analysis_failed'),
          isFalse,
          reason: u,
        );
      }
    },
  );

  group('أوزان المحرك', () {
    int w(String url, String code) {
      final r = UrlAnalyzer.analyze(url);
      final hits = r.findings.where((f) => f.code == code).toList();
      expect(
        hits,
        isNotEmpty,
        reason: '$url -> ${r.findings.map((f) => f.code).toList()}',
      );
      return hits.first.points;
    }

    test('IP مباشر +30', () => expect(w('https://8.8.8.8/', 'ip_host'), 30));
    test(
      'IP مموّه +35',
      () => expect(w('https://0x08080808/', 'ip_obfuscated'), 35),
    );
    test('@ +35', () => expect(w('https://a@evil.com/', 'userinfo_at'), 35));
    test(
      'Homograph +25',
      () => expect(w('https://аpple.com/', 'homograph'), 25),
    );
    test('مستويات فرعية كثيرة +15', () {
      expect(w('https://a.b.c.d.e.evil.com/', 'many_subdomains'), 15);
    });
    test('8443 و8080 منافذ ويب بديلة شائعة ولا تضيف نقاط وحدها', () {
      bool hasCode(ScanResult r, String code) =>
          r.findings.any((finding) => finding.code == code);
      final https = UrlAnalyzer.analyze('https://example.com:8443/account');
      final http = UrlAnalyzer.analyze('http://example.com:8080/login');
      expect(hasCode(https, 'alternate_port'), isTrue);
      expect(hasCode(https, 'odd_port'), isFalse);
      expect(https.score, 0);
      expect(hasCode(http, 'alternate_port'), isTrue);
      expect(hasCode(http, 'odd_port'), isFalse);
      expect(http.score, 3); // HTTP فقط، بدون نقاط للمنفذ البديل.
      for (final port in <int>[3000, 9443]) {
        final common = UrlAnalyzer.analyze('https://example.com:$port/');
        expect(hasCode(common, 'alternate_port'), isTrue);
        expect(hasCode(common, 'odd_port'), isFalse);
        expect(common.score, 0);
      }
      final unusual = UrlAnalyzer.analyze('https://example.com:9000/');
      expect(hasCode(unusual, 'odd_port'), isTrue);
      expect(unusual.score, 10);
    });
    test('كلمات حساسة كثيرة +15', () {
      expect(
        w('https://evil.com/login/verify/account/update', 'keyword_stuffing'),
        15,
      );
    });
  });

  group('التقرير المنظم', () {
    test('بنية التقرير', () {
      final rep = UrlAnalyzer.report('http://0x7f000001/login');
      expect(rep.tier, ThreatTier.dangerous);
      expect(rep.cleanUrl, 'http://127.0.0.1/login');
      expect(rep.valid, isTrue);
      expect(rep.score, lessThanOrEqualTo(100));
      expect(rep.rawScore, greaterThanOrEqualTo(rep.score));
      final f = rep.flags.firstWhere((x) => x.code == 'ip_obfuscated');
      expect(f.weight, 35);
      expect(f.explanation, contains('127.0.0.1'));
      expect(f.title, isNotEmpty);
    });

    test('JSON', () {
      final j = UrlAnalyzer.report(
        'https://paypal.com%2F@evil.com/login',
      ).toJson();
      expect(j['tier'], 'dangerous');
      expect(j['clean_url'], contains('evil.com'));
      final flags = j['flags'] as List<Object?>;
      expect(flags, isNotEmpty);
      final first = flags.first as Map<String, Object?>;
      expect(
        first.keys,
        containsAll(<String>[
          'code',
          'severity',
          'title',
          'explanation',
          'weight',
        ]),
      );
    });

    test(
      'رابط مكسور: إدخال غير صالح (بدون درجة ولا tier) وما بيرميش استثناء',
      () {
        const cases = <String, String>{
          'https://': 'incomplete_url',
          'http://exa<mple.com': 'invalid_host',
          'http://a.com:99999': 'invalid_port',
          'http://[::1': 'invalid_host',
        };
        cases.forEach((u, code) {
          final rep = UrlAnalyzer.report(u);
          expect(rep.valid, isFalse, reason: u);
          expect(rep.status, ScanState.invalidInput, reason: u);
          expect(rep.issueCode, code, reason: u);
          expect(rep.tier, isNull, reason: u);
          expect(rep.level, isNull, reason: u);
          expect(rep.score, 0, reason: u);
          expect(
            rep.flags.any((x) => x.code == 'invalid_input_$code'),
            isTrue,
            reason: u,
          );
        });
      },
    );

    test('رابط نضيف: safe بدون إشارات تحذير', () {
      final rep = UrlAnalyzer.report('https://www.google.com');
      expect(rep.tier, ThreatTier.safe);
      expect(rep.flags.where((x) => x.weight > 0), isEmpty);
    });

    test('النص الفاضي: إدخال غير صالح بدون tier', () {
      final rep = UrlAnalyzer.report('   ');
      expect(rep.status, ScanState.invalidInput);
      expect(rep.issueCode, 'empty');
      expect(rep.tier, isNull);
      expect(rep.score, 0);
    });

    test('رابط ضخم بيتقطع ويتعلّم partial', () {
      final rep = UrlAnalyzer.report('https://example.com/${'a' * 6000}');
      expect(rep.partial, isTrue);
    });
  });

  // -------------------------------------------------------------------
  // 1.11.1: حدود دنيا لتجمعات الخطر، فك الوجهة المخبّأة، كلمات عربية، منصات المحتوى
  // (القيم اتحسبت يدويًا من الأوزان؛ بنستخدم حدود دنيا مش أرقام ثابتة. أول تشغيل فعلي في الـ CI)
  // -------------------------------------------------------------------
  group('1.11.1: حدود دنيا لتجمعات الخطر (combo_floor)', () {
    bool has(ScanResult r, String code) =>
        r.findings.any((f) => f.code == code);

    test('الجزء قبل @ مكتوب كاسم موقع: لا يقل عن 75 (خطير جدًا)', () {
      final r = UrlAnalyzer.analyze(
        'https://www.google.com@evil-login.com/inbox',
      );
      expect(has(r, 'userinfo_at'), isTrue);
      expect(
        r.score,
        greaterThanOrEqualTo(75),
        reason: '${r.findings.map((f) => f.code).toList()}',
      );
      expect(r.level, RiskLevel.critical);
    });

    test('الجزء قبل @ اسم عادي (مش دومين): مفيش رفع', () {
      final r = UrlAnalyzer.analyze('https://ahmed@evil.com/');
      expect(has(r, 'userinfo_at'), isTrue);
      expect(has(r, 'combo_floor'), isFalse);
    });

    test('علامة معروفة داخل دومين مش ليها + كلمة دخول: لا يقل عن 70', () {
      final r = UrlAnalyzer.analyze('https://paypal-login.evil.com/verify');
      expect(
        has(r, 'brand_impersonation'),
        isTrue,
        reason: '${r.findings.map((f) => f.code).toList()}',
      );
      expect(r.score, greaterThanOrEqualTo(70));
      expect(r.level, RiskLevel.critical);
    });

    test('علامة معروفة + حروف متشابهة (Homograph): فوق حد "خطير"', () {
      final r = UrlAnalyzer.analyze('https://аpple.com/id'); // а سيريلية
      expect(
        r.score,
        greaterThanOrEqualTo(65),
        reason: '${r.findings.map((f) => f.code).toList()}',
      );
      expect(r.level.index, greaterThanOrEqualTo(RiskLevel.high.index));
    });

    test('IP مموّه لا يقل عن 55، ومع كلمات حساسة لا يقل عن 70', () {
      final plain = UrlAnalyzer.analyze('http://0x08080808/');
      expect(plain.score, greaterThanOrEqualTo(55));
      final words = UrlAnalyzer.analyze('http://0x08080808/login/verify');
      expect(words.score, greaterThanOrEqualTo(70));
    });

    test('IP عام مباشر + كلمات حساسة: لا يقل عن 50', () {
      final r = UrlAnalyzer.analyze('http://8.8.8.8/login/verify');
      expect(r.score, greaterThanOrEqualTo(50));
    });

    test('IP داخلي (راوتر) مع login: تصنيف محلي بلا حكم تصيّد خطير', () {
      final r = UrlAnalyzer.analyze('http://192.168.1.1/login');
      expect(has(r, 'combo_floor'), isFalse);
      expect(has(r, 'ip_internal'), isTrue);
      expect(r.score, lessThan(kBandMedium));
      expect(r.level, RiskLevel.low);
    });

    test('IPv4/IPv6 المخصصان للتوثيق لا يأخذان وزن IP عام', () {
      final v4 = UrlAnalyzer.analyze('http://192.0.2.10/login');
      expect(has(v4, 'ip_documentation'), isTrue);
      expect(has(v4, 'ip_host'), isFalse);
      expect(v4.score, lessThan(kBandMedium));

      final v6 = UrlAnalyzer.analyze('https://[2001:db8::10]/account');
      expect(has(v6, 'ip_documentation'), isTrue);
      expect(has(v6, 'ip_host'), isFalse);
      expect(v6.score, lessThan(kBandMedium));

      // IPv4-mapped, compatible, NAT64 and 6to4 forms must inherit the
      // classification of their embedded private IPv4 address.
      for (final address in <String>[
        '::ffff:c0a8:0101',
        '::c0a8:0101',
        '64:ff9b::c0a8:0101',
        '2002:c0a8:0101::',
      ]) {
        final embedded = UrlAnalyzer.analyze('https://[$address]/login');
        expect(has(embedded, 'ip_internal'), isTrue, reason: address);
        expect(
          embedded.findings
              .where((f) => f.code == 'ip_host')
              .every((f) => f.points == 0),
          isTrue,
          reason: address,
        );
        expect(embedded.score, lessThan(kBandMedium), reason: address);
      }
    });

    test(
      'أسماء الشبكة المحلية مثل router.local تُحلل دون اعتبارها موقعًا عامًا',
      () {
        final r = UrlAnalyzer.analyze('http://router.local/login');
        expect(has(r, 'local_host'), isTrue);
        expect(has(r, 'http_plain'), isFalse);
        expect(r.score, 0);
      },
    );

    test('نطاقات .invalid مميزة كاختبارات وليست مواقع عامة', () {
      final r = UrlAnalyzer.analyze('https://does-not-exist.invalid/');
      expect(has(r, 'reserved_test_domain'), isTrue);
      expect(r.score, 0);
    });

    test('صفحة اختبار AMTSO معروفة ولا تُعامل كتصيّد حقيقي', () {
      final r = UrlAnalyzer.analyze(
        'https://www.amtso.org/check-android-phishing-page/',
      );
      expect(has(r, 'amtso_phishing_test'), isTrue);
      expect(r.score, 0);
    });

    test(
      'الإشارة المضافة بتخلّي مجموع النقاط المعروضة = الدرجة (بدون رقم غامض)',
      () {
        const urls = <String>[
          'https://www.google.com@evil-login.com/inbox',
          'https://paypal-login.evil.com/verify',
          'http://0x08080808/',
          'http://exa%0Ample.com/',
          'https://example.com/go?url=aHR0cDovLzEuMi4zLjQvc3RlYWw=',
        ];
        for (final u in urls) {
          final r = UrlAnalyzer.analyze(u);
          expect(aggregateScore(r.findings), r.score, reason: u);
        }
      },
    );

    test('روابط سليمة معروفة ما بيتفعّلش عليها أي رفع', () {
      const ok = <String>[
        'https://www.paypal.com/myaccount/summary',
        'https://accounts.google.com/signin/v2',
        'https://www.facebook.com/login',
        'https://www.bbc.com/news/facebook-account-changes',
      ];
      for (final u in ok) {
        expect(has(UrlAnalyzer.analyze(u), 'combo_floor'), isFalse, reason: u);
      }
    });
  });

  group('1.11.1: لا عدّ مزدوج (حرف خفي مرمّز داخل المضيف)', () {
    test('hidden_chars (20) + host_encoded (5 رمزية) + http (3)', () {
      final r = UrlAnalyzer.analyze('http://exa%0Ample.com/');
      final hid = r.findings.where((f) => f.code == 'hidden_chars');
      final enc = r.findings.where((f) => f.code == 'host_encoded');
      expect(hid, isNotEmpty);
      expect(enc, isNotEmpty);
      expect(hid.first.points, 20);
      expect(enc.first.points, 5);
      expect(r.score, 28);
    });
  });

  group('1.11.1: الوجهة المخبّأة داخل الرابط', () {
    bool has(ScanResult r, String code) =>
        r.findings.any((f) => f.code == code);

    test('وجهة تحويل خارجية سليمة لا تضيف نقاط خطورة وحدها', () {
      const urls = <String>[
        'https://httpbin.org/redirect-to?url=https%3A%2F%2Fexample.com&status_code=301',
        'https://httpbin.org/redirect-to?url=https%3A%2F%2Fexample.com&status_code=302',
        'https://httpbin.org/redirect-to?url=https%3A%2F%2Fexample.com&status_code=307',
        'https://httpbin.org/redirect-to?url=https%3A%2F%2Fexample.com&status_code=308',
      ];

      for (final url in urls) {
        final result = UrlAnalyzer.analyze(url);
        expect(
          result.findings.any((item) => item.code == 'nested_url'),
          isTrue,
          reason: url,
        );
        final finding = result.findings.firstWhere(
          (item) => item.code == 'nested_url',
        );
        expect(finding.severity, Severity.info, reason: url);
        expect(finding.points, 0, reason: url);
        expect(result.score, 0, reason: url);
        expect(finding.detail, contains('example.com'), reason: url);
        expect(finding.detail, contains('لا يؤكد'), reason: url);
      }
    });

    test('الوجهة الخطرة تظل ترفع الدرجة بعد تحليلها المستقل', () {
      final result = UrlAnalyzer.analyze(
        'https://example.com/go?url=https%3A%2F%2F1.2.3.4%2Fsteal',
      );
      expect(
        result.findings.any((item) => item.code == 'nested_target_risk'),
        isTrue,
      );
      expect(result.score, greaterThanOrEqualTo(kBandMedium));
    });

    test('base64 بيتفك لرابط IP: الوجهة بتتفحص وبتظهر في الدرجة', () {
      // aHR0cDovLzEuMi4zLjQvc3RlYWw= = http://1.2.3.4/steal
      final r = UrlAnalyzer.analyze(
        'https://example.com/go?url=aHR0cDovLzEuMi4zLjQvc3RlYWw=',
      );
      expect(has(r, 'nested_url'), isTrue);
      expect(has(r, 'nested_url_encoded'), isTrue);
      expect(has(r, 'nested_target_risk'), isTrue);
      // 1.21.15: وجود وجهة مضمّنة وحده = 0 نقطة (كان 15). فالدرجة هنا = nested_url_encoded
      // (10) + nested_target_risk (حد أدنى kBandMedium = 20) = 30 على الأقل، يعني "مشبوه".
      // (العتبة القديمة 45 كانت محسوبة على الـ 15 نقطة اللي اتشالت.)
      expect(r.score, greaterThanOrEqualTo(kBandMedium + 10));
      expect(r.verdict, Verdict.suspicious);
      final t = r.findings.firstWhere((f) => f.code == 'nested_target_risk');
      expect(t.detail, contains('1.2.3.4'));
    });

    test('وجهة صريحة (مرمّزة %) لـ IP: nested_target_risk من غير base64', () {
      final r = UrlAnalyzer.analyze(
        'https://example.com/go?url=https%3A%2F%2F1.2.3.4%2Fsteal',
      );
      expect(has(r, 'nested_url'), isTrue);
      expect(has(r, 'nested_target_risk'), isTrue);
      expect(has(r, 'nested_url_encoded'), isFalse);
    });

    test(
      'نفس الموقع (continue لدومين فرعي من نفسه): تنقّل عادي، مفيش nested_url',
      () {
        final r = UrlAnalyzer.analyze(
          'https://accounts.google.com/signin?continue=https://mail.google.com/',
        );
        expect(has(r, 'nested_url'), isFalse);
        expect(r.level, RiskLevel.low);
      },
    );

    test('توكن أو base64 مش رابط: مفيش إنذار كاذب', () {
      const urls = <String>[
        'https://example.com/page?token=aGVsbG8gd29ybGQgdGhpcyBpcyBhIHRlc3Q',
        'https://example.com/?next=aGVsbG8gd29ybGQ=', // hello world
        'https://example.com/?r=1',
        'https://example.com/?u=ahmed.eg',
      ];
      for (final u in urls) {
        expect(has(UrlAnalyzer.analyze(u), 'nested_url'), isFalse, reason: u);
      }
    });

    test(
      'اسم دومين من غير http في باراميتر صريح (?redirect=evil.com) بيتلقط',
      () {
        final r = UrlAnalyzer.analyze(
          'https://example.com/out?redirect=evil-login.top/verify',
        );
        expect(has(r, 'nested_url'), isTrue);
      },
    );
  });

  group('Deep URL inspection: payloads and hidden destinations', () {
    bool has(ScanResult r, String code) =>
        r.findings.any((f) => f.code == code);

    test('extracts a phishing URL from a base64 JSON state parameter', () {
      // {"continue":"https://paypa1.com/login"}
      const payload = 'eyJjb250aW51ZSI6Imh0dHBzOi8vcGF5cGExLmNvbS9sb2dpbiJ9';
      final r = UrlAnalyzer.analyze(
        'https://example.com/oauth/callback?state=$payload',
      );
      expect(has(r, 'unlabeled_nested_url'), isTrue);
      expect(has(r, 'encoded_destination_payload'), isTrue);
      expect(has(r, 'deep_payload_target_risk'), isTrue);
      expect(r.score, greaterThanOrEqualTo(45));
    });

    test('extracts a JSON-escaped URL from an unrelated parameter', () {
      final r = UrlAnalyzer.analyze(
        r'https://example.com/callback?state={"next":"https:\/\/paypa1.com\/login"}',
      );
      expect(has(r, 'unlabeled_nested_url'), isTrue);
      expect(has(r, 'deep_payload_target_risk'), isTrue);
    });

    test(
      'defanged URL inside an opaque state field is decoded and inspected',
      () {
        final r = UrlAnalyzer.analyze(
          'https://example.com/callback?state=hxxps[:]//paypa1[.]com/login',
        );
        expect(has(r, 'unlabeled_nested_url'), isTrue);
        expect(has(r, 'encoded_destination_payload'), isTrue);
        expect(has(r, 'deep_payload_target_risk'), isTrue);
      },
    );

    test('extracts a destination placed in the fragment', () {
      final r = UrlAnalyzer.analyze(
        'https://example.com/#/continue?target=https%3A%2F%2Fpaypa1.com%2Flogin',
      );
      expect(has(r, 'unlabeled_nested_url'), isTrue);
      expect(has(r, 'deep_payload_target_risk'), isTrue);
    });

    test('reports multiple destinations concealed in one parameter', () {
      final r = UrlAnalyzer.analyze(
        'https://example.com/route?state={"a":"https://evil-one.top/login","b":"https://evil-two.xyz/verify"}',
      );
      expect(has(r, 'multiple_embedded_destinations'), isTrue);
    });

    test('opaque base64 token that does not contain a URL stays unflagged', () {
      const tokens = <String>[
        'aGVsbG8gd29ybGQgdGhpcyBpcyBhIHRlc3Q=',
        'dGhpcy1pcy1qdXN0LWEtdG9rZW4=',
      ];
      for (final token in tokens) {
        final r = UrlAnalyzer.analyze('https://example.com/?state=$token');
        expect(has(r, 'unlabeled_nested_url'), isFalse, reason: token);
        expect(has(r, 'encoded_destination_payload'), isFalse, reason: token);
      }
    });
  });

  group('1.11.1: كلمات عربية في الرابط', () {
    bool has(ScanResult r, String code) =>
        r.findings.any((f) => f.code == code);

    test('تسجيل الدخول + حساب + بنك في المسار = كلمات حساسة كثيرة', () {
      final r = UrlAnalyzer.analyze(
        'https://example.com/تسجيل-الدخول/حساب/بنك',
      );
      expect(
        has(r, 'keyword_stuffing'),
        isTrue,
        reason: '${r.findings.map((f) => f.code).toList()}',
      );
    });

    test('نفس الكلمات مرمّزة (%): نفس النتيجة', () {
      final r = UrlAnalyzer.analyze(
        'https://example.com/${Uri.encodeFull('تسجيل-الدخول/حساب/بنك')}',
      );
      expect(has(r, 'keyword_stuffing'), isTrue);
    });

    test('كلمة عامة واحدة (حساب) لوحدها: إشارة ضعيفة ولا ترفع المستوى', () {
      final r = UrlAnalyzer.analyze('https://example.com/حساب');
      expect(has(r, 'keyword_stuffing'), isFalse);
      expect(r.level, RiskLevel.low);
    });

    test('رابط ويكيبيديا بالعربي: لا إنذار', () {
      final r = UrlAnalyzer.analyze('https://ar.wikipedia.org/wiki/حساب_بنكي');
      expect(r.level, RiskLevel.low);
    });
  });

  group('1.11.1: منصات المحتوى المفتوح والمختصرات', () {
    bool has(ScanResult r, String code) =>
        r.findings.any((f) => f.code == code);

    test('رابط S3 / GitHub raw: إشارة منصة مفتوحة وتفضل منخفضة لوحدها', () {
      for (final u in <String>[
        'https://mybucket.s3.amazonaws.com/file.pdf',
        'https://raw.githubusercontent.com/user/repo/main/readme.txt',
      ]) {
        final r = UrlAnalyzer.analyze(u);
        expect(has(r, 'free_host'), isTrue, reason: u);
        expect(r.level, RiskLevel.low, reason: '$u score=${r.score}');
      }
    });

    test('تيليجرام وواتساب: منصة مفتوحة', () {
      expect(
        has(UrlAnalyzer.analyze('https://t.me/some_channel'), 'free_host'),
        isTrue,
      );
    });

    test('رابط مختصر: shortener بدون "دومين رسمي"', () {
      final r = UrlAnalyzer.analyze('https://bit.ly/3xYz12');
      expect(has(r, 'shortener'), isTrue);
      expect(has(r, 'official_domain'), isFalse);
    });
  });
  test(
    'IDN label mixing Latin and Arabic scripts is surfaced as contextual evidence',
    () {
      final result = UrlAnalyzer.analyze('https://paypaل.com/login');
      expect(
        result.findings.any((f) => f.code == 'mixed_unicode_scripts'),
        isTrue,
      );
    },
  );

  group('1.21.18: ملفات قابلة للتنفيذ والخصوصية في الاستعلام', () {
    bool has(ScanResult result, String code) =>
        result.findings.any((finding) => finding.code == code);

    test('يرصد الامتداد المزدوج الذي يخفي ملفًا تنفيذيًا', () {
      final result = UrlAnalyzer.analyze(
        'https://downloads.example/invoice.pdf.exe',
      );
      expect(has(result, 'executable_download'), isTrue);
      expect(has(result, 'double_extension'), isTrue);
      final signal = result.findings.firstWhere(
        (finding) => finding.code == 'double_extension',
      );
      expect(signal.detail, isNot(contains('invoice.pdf.exe')));
      expect(signal.points, 10);
    });

    test('يرصد امتدادات تنفيذية إضافية في اسم الملف النهائي', () {
      for (final extension in <String>[
        '.pif',
        '.hta',
        '.cpl',
        '.wsf',
        '.wsh',
        '.msp',
        '.appx',
        '.msix',
        '.msixbundle',
        '.appxbundle',
        '.ipa',
        '.elf',
        '.sh',
        '.command',
        '.xll',
      ]) {
        final result = UrlAnalyzer.analyze(
          'https://downloads.example/files/payload$extension',
        );
        expect(has(result, 'executable_download'), isTrue, reason: extension);
      }
    });

    test('لا يصنّف أسماء نطاقات .com و.app كملفات تنفيذية', () {
      for (final url in <String>[
        'https://www.virustotal.com/gui/domain/example.com',
        'https://example.app/gui/domain/example.app',
      ]) {
        final result = UrlAnalyzer.analyze(url);
        expect(has(result, 'executable_download'), isFalse, reason: url);
      }
    });

    test('يرصد ملفًا تنفيذيًا عبر معامل تنزيل صريح', () {
      final result = UrlAnalyzer.analyze(
        'https://downloads.example/download.php?file=update.apk',
      );
      expect(has(result, 'executable_download'), isTrue);
    });

    test('رابط المستخدم: يكتشف APK في قيمة file على example.net', () {
      final result = UrlAnalyzer.analyze(
        'https://example.net/download.php?file=update.apk',
      );
      expect(has(result, 'executable_download'), isTrue);
      expect(
        result.findings
            .firstWhere((finding) => finding.code == 'executable_download')
            .points,
        30,
      );
      expect(result.score, greaterThanOrEqualTo(30));
    });

    test('يفك ترميز اسم الملف ومفتاح معامل التنزيل', () {
      for (final url in <String>[
        'https://example.net/download.php?file=update%2Eapk',
        'https://example.net/download.php?file=update%252Eapk',
        'https://example.net/download.php?f%69le=Update.APK',
      ]) {
        expect(
          has(UrlAnalyzer.analyze(url), 'executable_download'),
          isTrue,
          reason: url,
        );
      }
    });

    test('يفحص كل معاملات التنزيل الصريحة ولا يتوقف عند PDF أولًا', () {
      final result = UrlAnalyzer.analyze(
        'https://example.net/download.php?file=manual.pdf&filename=update.apk',
      );
      expect(has(result, 'executable_download'), isTrue);
    });

    test('يرصد الامتداد المزدوج داخل معامل filename', () {
      final result = UrlAnalyzer.analyze(
        'https://example.net/download.php?filename=invoice.pdf.exe',
      );
      expect(has(result, 'executable_download'), isTrue);
      expect(has(result, 'double_extension'), isTrue);
    });

    test('يفصل ملف PDF العادي داخل معامل تنزيل عن الملفات التنفيذية', () {
      final result = UrlAnalyzer.analyze(
        'https://example.net/download.php?file=manual.pdf',
      );
      expect(has(result, 'executable_download'), isFalse);
      expect(has(result, 'double_extension'), isFalse);
    });

    test('يتعرف على بقية أنواع الملفات من معامل التنزيل الصريح', () {
      final script = UrlAnalyzer.analyze(
        'https://example.net/download.php?file=payload.js',
      );
      expect(has(script, 'script_download'), isTrue);
      expect(has(script, 'executable_download'), isFalse);

      final archive = UrlAnalyzer.analyze(
        'https://example.net/download.php?file=backup.tar.gz',
      );
      expect(has(archive, 'archive_download'), isTrue);
      expect(has(archive, 'executable_download'), isFalse);
    });

    test('لا يستنتج ملفًا تنفيذيًا من معاملات إعادة التوجيه العامة', () {
      final result = UrlAnalyzer.analyze(
        'https://example.com/go?redirect=https%3A%2F%2Fcdn.example%2Fupdate.apk',
      );
      expect(has(result, 'executable_download'), isFalse);
    });

    test('يفصل ملفات JavaScript عن الملفات التنفيذية', () {
      for (final extension in <String>['.js', '.mjs', '.cjs']) {
        final result = UrlAnalyzer.analyze(
          'https://downloads.example/files/payload$extension',
        );
        expect(has(result, 'script_download'), isTrue, reason: extension);
        expect(has(result, 'executable_download'), isFalse, reason: extension);
        expect(result.score, 8, reason: extension);
      }
    });

    test('يفصل صور الأقراص عن الملفات التنفيذية', () {
      for (final extension in <String>['.iso', '.img', '.dmg']) {
        final result = UrlAnalyzer.analyze(
          'https://downloads.example/files/payload$extension',
        );
        expect(has(result, 'disk_image_download'), isTrue, reason: extension);
        expect(has(result, 'executable_download'), isFalse, reason: extension);
        expect(result.score, 8, reason: extension);
      }
    });

    test('يرصد صيغ الأرشيف الشائعة بما فيها tar.gz', () {
      for (final extension in <String>[
        '.zip',
        '.rar',
        '.7z',
        '.tar.gz',
        '.tar.bz2',
        '.tar.xz',
        '.tgz',
        '.tar',
        '.gz',
        '.bz2',
        '.xz',
      ]) {
        final result = UrlAnalyzer.analyze(
          'https://downloads.example/files/backup$extension',
        );
        expect(has(result, 'archive_download'), isTrue, reason: extension);
        expect(has(result, 'executable_download'), isFalse, reason: extension);
      }
    });

    test('يرصد مستندات Office التي تدعم الماكرو ولا يسميها ملفات تنفيذية', () {
      for (final extension in <String>[
        '.docm',
        '.dotm',
        '.xlsm',
        '.xlsb',
        '.xltm',
        '.xlam',
        '.pptm',
        '.ppsm',
        '.potm',
        '.ppam',
        '.sldm',
      ]) {
        final result = UrlAnalyzer.analyze(
          'https://downloads.example/files/report$extension',
        );
        expect(
          has(result, 'macro_document_download'),
          isTrue,
          reason: extension,
        );
        expect(has(result, 'executable_download'), isFalse, reason: extension);
      }
    });

    test('ملف PDF عادي لا يُصنّف تنفيذيًا أو داعمًا للماكرو', () {
      final result = UrlAnalyzer.analyze(
        'https://downloads.example/files/report.pdf',
      );
      expect(has(result, 'executable_download'), isFalse);
      expect(has(result, 'double_extension'), isFalse);
      expect(has(result, 'macro_document_download'), isFalse);
    });

    test('مجلد ينتهي باسم شبيه بامتداد لا يُعامل كملف للتنزيل', () {
      final result = UrlAnalyzer.analyze(
        'https://downloads.example/releases/installer.exe/',
      );
      expect(has(result, 'executable_download'), isFalse);
      expect(has(result, 'macro_document_download'), isFalse);
    });

    test('يرصد أسماء معاملات الأسرار دون حفظ أو عرض القيم', () {
      const secret = 'very-private-access-token-value';
      final result = UrlAnalyzer.analyze(
        'https://example.com/callback?access_token=$secret&client_secret=second-secret',
      );
      expect(has(result, 'sensitive_query_parameter'), isTrue);
      final finding = result.findings.firstWhere(
        (item) => item.code == 'sensitive_query_parameter',
      );
      expect(finding.points, 0);
      expect(finding.detail, contains('access_token'));
      expect(finding.detail, isNot(contains(secret)));
      expect(finding.detail, isNot(contains('second-secret')));
    });

    test('يرصد بريدًا مرمّزًا في الاستعلام دون إظهاره', () {
      const email = 'person.name+test@example.org';
      final result = UrlAnalyzer.analyze(
        'https://example.com/callback?recipient=person.name%2Btest%40example.org',
      );
      expect(has(result, 'email_in_query'), isTrue);
      final finding = result.findings.firstWhere(
        (item) => item.code == 'email_in_query',
      );
      expect(finding.points, 0);
      expect(finding.detail, isNot(contains(email)));
      expect(finding.detail, isNot(contains('person.name')));
    });

    test('معاملات token/email الفارغة لا تنتج إشارات خصوصية', () {
      final result = UrlAnalyzer.analyze(
        'https://example.com/callback?token=&email=',
      );
      expect(has(result, 'sensitive_query_parameter'), isFalse);
      expect(has(result, 'email_in_query'), isFalse);
    });

    test('الإشارات الخصوصية لا ترفع درجة الرابط ولا تغيّر حكمه', () {
      final baseline = UrlAnalyzer.analyze(
        'https://example.com/callback?state=ready',
      );
      final withPrivateData = UrlAnalyzer.analyze(
        'https://example.com/callback?access_token=secret&email=user%40example.org',
      );
      expect(withPrivateData.score, baseline.score);
      expect(withPrivateData.verdict, baseline.verdict);
    });
  });
}
