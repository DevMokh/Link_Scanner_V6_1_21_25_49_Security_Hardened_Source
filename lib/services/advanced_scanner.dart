import '../core/knowledge.dart';
import '../core/models.dart';
import 'link_expander.dart';
import 'page_behavior_inspector.dart';
import 'network_intelligence.dart';
import 'campaign_correlator.dart';
import 'history_store.dart';
import 'redirect_chain_analyzer.dart';
import 'free_threat_intel_engine.dart';
import 'online_intel.dart';
import 'settings_store.dart';
import 'url_analyzer.dart';
import 'dynamic_sandbox_client.dart';
import 'net_guard.dart';

class AdvancedReport {
  const AdvancedReport({
    required this.expand,
    required this.finalLocal,
    required this.intel,
    required this.combinedScore,
    this.pageBehavior,
    this.network,
    this.campaignFindings = const <Finding>[],
    this.redirectFindings = const <Finding>[],
    this.dynamicSandbox,
    this.networkSkipReason,
  });

  final ExpandResult expand;
  final ScanResult? finalLocal; // تحليل الوجهة النهائية لو اختلفت عن الأصل
  final List<IntelResult> intel;
  final int combinedScore;
  final PageBehaviorReport? pageBehavior;
  final NetworkIntelligenceReport? network;
  final List<Finding> campaignFindings;
  final List<Finding> redirectFindings;
  final DynamicSandboxReport? dynamicSandbox;

  /// سبب تخطي الاتصال عمدًا لحماية الجهاز أو لأن الوجهة نطاق اختبار محجوز.
  final String? networkSkipReason;

  /// مصادر فشلت (مش اللي اتخطت لعدم وجود مفتاح): يعني الفحص ناقص.
  /// التحويلة غير المكتملة تُحسب فشلًا؛ التخطي الوقائي للوجهة الأولى لا يُعد فشلًا.
  List<String> get failedSources => <String>[
    if (expand.error != null && networkSkipReason == null) 'تتبع التحويلات',
    if (pageBehavior != null && !pageBehavior!.complete) 'تحليل سلوك الصفحة',
    if (network != null && !network!.dnsComplete) 'تحليل DNS والشبكة',
    if (dynamicSandbox != null && !dynamicSandbox!.complete)
      'تحليل Chromium المعزول',
    for (final r in intel)
      if (r.status == IntelStatus.error) r.source,
  ];

  /// الفحص المتقدم ما اكتملش: النتيجة مبنية على اللي اشتغل بس.
  bool get partial => failedSources.isNotEmpty;

  /// نتيجة موحدة: درجة مجمّعة + كل المؤشرات بدون تكرار
  ScanResult toResult(ScanResult local) {
    final seen = <String>{};
    final all = <Finding>[];
    void add(Iterable<Finding> list) {
      for (final f in list) {
        // Keep original and final-destination context when two URLs have the
        // same signal title but different evidence/details.
        final identity = f.code.isNotEmpty
            ? '${f.code}|${f.title}|${f.detail}'
            : '${f.title}|${f.detail}';
        if (seen.add(identity)) all.add(f);
      }
    }

    if (networkSkipReason != null) {
      add(<Finding>[
        Finding(
          code: 'advanced_network_skipped',
          severity: Severity.info,
          title: 'تم تخطي الاتصال الشبكي لحماية الجهاز',
          detail: networkSkipReason!,
        ),
      ]);
    }
    if (expand.blockedOnRedirect) {
      add(<Finding>[
        Finding(
          code: 'redirect_to_internal',
          severity: Severity.danger,
          title: 'الرابط بيحوّل لوجهة داخلية أو غير آمنة',
          detail:
              '${expand.error ?? ''}\nرابط خارجي بيوجّه لعنوان محلي/داخلي أسلوب هجوم معروف.',
          points: AdvancedScanner.blockedRedirectPoints,
        ),
      ]);
    }
    if (expand.hostUnreachable) {
      // الموقع غير متاح (DNS/مهلة/اتصال): حالة مستقلة، مش دليل تصيّد ومالهاش نقاط.
      add(<Finding>[
        Finding(
          code: 'host_unreachable',
          severity: Severity.info,
          title: 'تعذّر الوصول للموقع',
          detail:
              '${expand.error ?? ''}\nعدم الوصول للموقع ليس دليلًا على التصيّد (قد يكون الموقع متوقفًا أو الإنترنت ضعيفًا)، وليس دليلًا على الأمان أيضًا: الوجهة النهائية للرابط غير معروفة.',
        ),
      ]);
    } else if (expand.failure == ExpandFailure.tls) {
      add(<Finding>[
        Finding(
          code: 'tls_invalid',
          severity: Severity.info,
          title: 'شهادة الأمان (SSL) غير صالحة',
          detail:
              '${expand.error ?? ''}\nمواقع حقيقية كتير عندها شهادة منتهية أو غلط إعداد، فمش بنعتبره تصيّد لوحده، لكن لا تدخل أي بيانات في موقع شهادته غير صالحة.',
        ),
      ]);
    } else if (AdvancedScanner.isRedirectAnomaly(expand)) {
      add(<Finding>[
        Finding(
          code: 'redirect_anomaly',
          severity: Severity.warn,
          title: 'تحويلات غير طبيعية',
          detail: '${expand.error ?? ''}',
          points: AdvancedScanner.redirectAnomalyPoints,
          family: kFamilyWeak,
        ),
      ]);
    }
    add(pageBehavior?.findings ?? const <Finding>[]);
    add(network?.findings ?? const <Finding>[]);
    add(campaignFindings);
    add(redirectFindings);
    add(dynamicSandbox?.findings ?? const <Finding>[]);
    if (dynamicSandbox != null && !dynamicSandbox!.complete) {
      add(<Finding>[
        Finding(
          code: 'dynamic_sandbox_incomplete',
          severity: Severity.info,
          title: 'التحليل الديناميكي غير مكتمل',
          detail:
              dynamicSandbox!.error ??
              'لم تكتمل جلسة Chromium المعزولة. غياب التحليل الديناميكي لا يعني أن الرابط آمن.',
        ),
      ]);
    }
    if (pageBehavior?.error != null) {
      add(<Finding>[
        Finding(
          code: 'page_behavior_incomplete',
          severity: Severity.info,
          title: 'تحليل سلوك الصفحة غير مكتمل',
          detail: pageBehavior!.error!,
        ),
      ]);
    }
    if (network?.error != null) {
      add(<Finding>[
        Finding(
          code: 'network_intelligence_incomplete',
          severity: Severity.info,
          title: 'معلومات الشبكة غير مكتملة',
          detail: network!.error!,
        ),
      ]);
    }
    if (partial) {
      add(<Finding>[
        Finding(
          severity: Severity.warn,
          title: 'الفحص المتقدم غير مكتمل',
          detail:
              'تعذر: ${failedSources.join('، ')}. النتيجة مبنية على المصادر اللي اشتغلت بس، وفشل مصدر لا يعني إن الرابط آمن.',
        ),
      ]);
    }
    for (final r in intel) {
      add(r.findings);
    }
    // The submitted URL remains relevant after a redirect: its userinfo,
    // query filename, or deceptive wrapper must not disappear just because
    // the destination has a higher local score.
    add(local.findings);
    if (finalLocal != null) add(finalLocal!.findings);
    all.sort((a, b) => b.points.compareTo(a.points));
    return ScanResult(
      kind: ScanKind.url,
      score: aggregateScore(all),
      findings: all,
      parts: finalLocal?.parts ?? local.parts,
      title: local.title,
      partial: partial,
    );
  }
}

/// الفحص المتقدم: تتبع التحويلات ثم الاستعلام من مصادر الفحص الخارجية عن الوجهة النهائية.
class AdvancedScanner {
  AdvancedScanner._();

  static final RegExp _ipLike = RegExp(r'^[\d.]+$');

  /// نقاط الخطر لو رابط خارجي حوّل لوجهة داخلية/غير آمنة.
  static const int blockedRedirectPoints = 30;

  /// حلقة تحويلات / تحويلات أكتر من الحد / عنوان تحويلة غير صالح: إشارة ضعيفة.
  static const int redirectAnomalyPoints = 6;

  static bool isRedirectAnomaly(ExpandResult r) =>
      r.failure == ExpandFailure.loop ||
      r.failure == ExpandFailure.tooManyHops ||
      r.failure == ExpandFailure.badRedirect;

  /// Analyze a redirect destination locally even when its network probe failed.
  /// A dead, expired, or TLS-broken phishing host can still contain a suspicious
  /// brand or payload that should not be discarded with the failed connection.
  static ScanResult? analyzeRedirectedDestination(ExpandResult expand) {
    if (!expand.redirected) return null;
    final analyzed = UrlAnalyzer.analyze(expand.finalUrl);
    if (!analyzed.hasScore || analyzed.parts == null) return null;
    return analyzed;
  }

  /// RDAP and reputation services require the ASCII/Punycode registrable domain.
  /// Keep the Unicode domain for the UI, but never pass raw Unicode to URI builders.
  static String _asciiRegistrableDomain(UrlParts parts) {
    final asciiHost = parts.asciiHost.isEmpty ? parts.host : parts.asciiHost;
    if (parts.registrableDomain.isEmpty) return asciiHost;
    final suffixLabels = parts.publicSuffix
        .split('.')
        .where((label) => label.isNotEmpty)
        .length;
    final labels = asciiHost.split('.');
    final wanted = suffixLabels + 1;
    if (suffixLabels == 0 || labels.length < wanted) return asciiHost;
    return labels.skip(labels.length - wanted).join('.');
  }

  /// سبب التخطي الوقائي الكامل للاتصال الشبكي، أو null لو الفحص المتقدم يكمّل عادي.
  ///
  /// بنتخطى بس لما الوجهة نفسها (اسم المضيف) ما تصحش كموقع عام: localhost / اسم محلي /
  /// IP محلي أو محجوز أو توثيقي، أو نطاق اختبار محجوز (RFC 6761). موانع أخرى (منفذ غير
  /// معتاد، user@، طول الرابط، بروتوكول) ما بتبرّر تخطي مصادر السمعة: المضيف ممكن يكون
  /// موقع تصيّد حقيقي، فبنكمّل ويظهر المنع في تتبع التحويلات كفحص ناقص (partial) بدل ما
  /// يتقدّم كـ"اكتمل التحليل المحلي".
  static String? protectiveSkipReason(
    String normalizedUrl,
    String fallbackHost,
  ) {
    final uri = Uri.tryParse(normalizedUrl);
    // Uri.host بيشيل أقواس IPv6، وهو الشكل اللي NetGuard.hostBlockReason متوقعه.
    final host = (uri != null && uri.host.isNotEmpty)
        ? uri.host.toLowerCase()
        : fallbackHost.toLowerCase();
    final reservedTestHost =
        host == 'invalid' ||
        host.endsWith('.invalid') ||
        host == 'example' ||
        host.endsWith('.example') ||
        host == 'test' ||
        host.endsWith('.test');
    if (reservedTestHost) {
      return 'النطاق $host محجوز للاختبارات والتوثيق؛ لم نرسل طلب DNS أو HTTP ولم نرسل الرابط إلى خدمات السمعة.';
    }
    final hostBlock = NetGuard.hostBlockReason(host);
    if (hostBlock == null) return null;
    return '$hostBlock لم نُجرِ اتصالًا بالوجهة أو نرسل الرابط إلى خدمات خارجية.';
  }

  static Future<AdvancedReport> run(
    ScanResult local, {
    void Function(String step)? onStep,
  }) async {
    final parts = local.parts;
    if (parts == null) {
      throw StateError('no parts');
    }

    final skipReason = protectiveSkipReason(parts.normalizedUrl, parts.host);
    if (skipReason != null) {
      onStep?.call(
        'اكتمل التحليل المحلي؛ تم تخطي الاتصال الشبكي لحماية الجهاز...',
      );
      final expand = ExpandResult(
        chain: <String>[parts.normalizedUrl],
        error: skipReason,
        blockedHop: 0,
        failure: ExpandFailure.blocked,
      );
      return AdvancedReport(
        expand: expand,
        finalLocal: null,
        intel: const <IntelResult>[],
        combinedScore: local.score,
        networkSkipReason: skipReason,
      );
    }

    onStep?.call('تتبع التحويلات مع حماية DNS وNetGuard...');
    final expand = await LinkExpander.expand(parts.normalizedUrl);

    ScanResult? fin;
    var targetUrl = parts.normalizedUrl;
    var target = parts;
    if (expand.redirected) {
      final analyzed = analyzeRedirectedDestination(expand);
      if (analyzed != null) {
        fin = analyzed;
        // Only probe the redirected host when LinkExpander actually reached it.
        // If DNS/TLS/timeout failed, retain its local analysis but do not send
        // additional page, network, Chromium, or reputation requests to it.
        if (expand.error == null) {
          targetUrl = expand.finalUrl;
          target = analyzed.parts!;
        }
      }
    }

    onStep?.call('تحليل HTML وJavaScript دون تنفيذ الكود...');
    final pageFuture = PageBehaviorInspector.inspect(targetUrl);

    onStep?.call('فحص DNS وTLS وبيانات ASN...');
    final networkFuture = NetworkIntelligence.inspect(targetUrl);

    onStep?.call('ربط المؤشرات مع سجل الفحوصات المحلي...');
    await HistoryStore.instance.load();
    final campaignFindings = CampaignCorrelator.analyze(target);
    final redirectFindings = RedirectChainAnalyzer.analyze(expand.chain);

    onStep?.call('الاستعلام من مصادر السمعة المتاحة...');
    final s = SettingsStore.instance;
    Future<DynamicSandboxReport?> dynamicFuture =
        Future<DynamicSandboxReport?>.value(null);
    if (s.dynamicSandboxConfigured && s.dynamicSandboxConsent) {
      onStep?.call(
        'تشغيل الصفحة داخل Chromium معزول (بدون جلسات أو إرسال نماذج)...',
      );
      dynamicFuture = DynamicSandboxClient.inspect(
        targetUrl: targetUrl,
        endpoint: s.dynamicSandboxEndpoint,
        token: s.dynamicSandboxToken,
      );
    }
    final host = target.host;
    final isIp = _ipLike.hasMatch(host) || host.contains(':');
    final skipAge = isIp || kShorteners.contains(host);
    final reputationFuture = FreeThreatIntelEngine.inspect(
      url: targetUrl,
      domain: _asciiRegistrableDomain(target),
      skipDomainAge: skipAge,
    );

    final page = await pageFuture;
    final network = await networkFuture;
    final dynamicSandbox = await dynamicFuture;
    final intel = await reputationFuture;

    final extra = <Finding>[
      if (expand.blockedOnRedirect)
        const Finding(
          code: 'redirect_to_internal',
          severity: Severity.danger,
          title: 'redirect_to_internal',
          detail: '',
          points: blockedRedirectPoints,
        ),
      if (isRedirectAnomaly(expand))
        const Finding(
          code: 'redirect_anomaly',
          severity: Severity.warn,
          title: 'redirect_anomaly',
          detail: '',
          points: redirectAnomalyPoints,
          family: kFamilyWeak,
        ),
      ...page.findings,
      ...network.findings,
      ...campaignFindings,
      ...redirectFindings,
      ...?dynamicSandbox?.findings,
      for (final r in intel) ...r.findings,
    ];
    // Score both the submitted URL and the final destination. aggregateScore
    // de-duplicates stable finding codes, so identical signals are not counted
    // twice while distinct evidence from either URL is retained.
    final baseFindings = <Finding>[
      ...local.findings,
      if (fin != null) ...fin.findings,
    ];
    final combined = aggregateScore(<Finding>[...baseFindings, ...extra]);

    return AdvancedReport(
      expand: expand,
      finalLocal: fin,
      intel: intel,
      combinedScore: combined,
      pageBehavior: page,
      network: network,
      campaignFindings: campaignFindings,
      redirectFindings: redirectFindings,
      dynamicSandbox: dynamicSandbox,
    );
  }
}
