import 'package:flutter_test/flutter_test.dart';

import 'package:cobra_shield/core/models.dart';
import 'package:cobra_shield/services/advanced_scanner.dart';
import 'package:cobra_shield/services/link_expander.dart';
import 'package:cobra_shield/services/online_intel.dart';

void main() {
  test(
    'advanced report retains findings from submitted URL and final redirect',
    () {
      const submitted = ScanResult(
        kind: ScanKind.url,
        score: 30,
        title: 'submitted URL',
        findings: <Finding>[
          Finding(
            code: 'executable_download',
            severity: Severity.danger,
            title: 'تحميل ملف تنفيذي أو حزمة تثبيت (.apk)',
            detail: 'ملف APK موجود في معامل تنزيل صريح.',
            points: 30,
          ),
        ],
      );
      const destination = ScanResult(
        kind: ScanKind.url,
        score: 40,
        title: 'redirect destination',
        findings: <Finding>[
          Finding(
            code: 'brand_impersonation',
            severity: Severity.danger,
            title: 'انتحال علامة تجارية',
            detail: 'الوجهة النهائية تنتحل علامة معروفة.',
            points: 40,
          ),
        ],
      );
      const report = AdvancedReport(
        expand: ExpandResult(
          chain: <String>[
            'https://submitted.example/download.php?file=update.apk',
            'https://destination.example/login',
          ],
        ),
        finalLocal: destination,
        intel: <IntelResult>[],
        combinedScore: 70,
      );

      final result = report.toResult(submitted);
      expect(
        result.findings.any((finding) => finding.code == 'executable_download'),
        isTrue,
      );
      expect(
        result.findings.any((finding) => finding.code == 'brand_impersonation'),
        isTrue,
      );
      expect(result.score, 70);
    },
  );
}
