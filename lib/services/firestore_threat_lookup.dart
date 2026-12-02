import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:firebase_core/firebase_core.dart';

import '../core/models.dart';
import 'online_intel.dart';

/// Read-only Firestore lookup. Only a SHA-256 fingerprint is used as the
/// document ID; the raw URL is never sent to Firestore by this service.
///
/// Feed ingestion contract: SHA-256(UTF-8(url.trim())).
/// This is pseudonymization, not encryption; common URLs may be guessable.
class FirestoreThreatLookup {
  FirestoreThreatLookup._();

  static const String collectionName = 'threat_indicators';
  static const double minimumConfidence = 0.80;

  static String fingerprintForUrl(String url) {
    return crypto.sha256.convert(utf8.encode(url.trim())).toString();
  }

  static String _safeLabel(Object? value, String fallback) {
    if (value is! String) return fallback;
    final cleaned = value
        .replaceAll(String.fromCharCode(10), ' ')
        .replaceAll(String.fromCharCode(13), ' ')
        .replaceAll(String.fromCharCode(9), ' ')
        .trim();
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 72 ? cleaned.substring(0, 72) : cleaned;
  }

  static Future<IntelResult> inspect(String url) async {
    const sourceName = 'قاعدة التهديدات (Firestore)';

    if (!Platform.isAndroid || Firebase.apps.isEmpty) {
      return const IntelResult(
        source: sourceName,
        status: IntelStatus.notConfigured,
        message:
            'قاعدة التهديدات السحابية غير متاحة على هذا الجهاز أو لم يكتمل إعداد Firebase؛ لم يتم التحقق من الرابط بها.',
      );
    }

    final parsed = Uri.tryParse(url.trim());
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty ||
        parsed.userInfo.isNotEmpty ||
        url.length > 8192) {
      return const IntelResult(
        source: sourceName,
        status: IntelStatus.skipped,
        message: 'الرابط غير مناسب لاستعلام قاعدة التهديدات.',
      );
    }

    try {
      final id = fingerprintForUrl(url);
      final snapshot = await FirebaseFirestore.instance
          .collection(collectionName)
          .doc(id)
          .get();

      if (!snapshot.exists) {
        return const IntelResult(
          source: sourceName,
          status: IntelStatus.clean,
          message:
              'لم يظهر تطابق في مؤشرات قاعدة التهديدات الحالية؛ عدم وجود تطابق لا يثبت أن الرابط آمن.',
        );
      }

      final data = snapshot.data();
      if (data == null || data['active'] != true) {
        return const IntelResult(
          source: sourceName,
          status: IntelStatus.info,
          message:
              'وُجد سجل غير نشط أو غير مكتمل؛ لم يتم اعتباره تهديدًا مؤكدًا.',
        );
      }

      final expiresAt = data['expiresAt'];
      final confidenceValue = data['confidence'];
      if (expiresAt is! Timestamp || confidenceValue is! num) {
        return const IntelResult(
          source: sourceName,
          status: IntelStatus.info,
          message:
              'وُجد سجل لكن بيانات الصلاحية أو الثقة غير مكتملة؛ لم يتم اعتماد النتيجة.',
        );
      }

      final confidence = confidenceValue.toDouble();
      if (confidence < 0 || confidence > 1) {
        return const IntelResult(
          source: sourceName,
          status: IntelStatus.info,
          message:
              'قيمة الثقة في سجل التهديد غير صالحة؛ لم يتم اعتماد النتيجة.',
        );
      }

      if (!expiresAt.toDate().toUtc().isAfter(DateTime.now().toUtc())) {
        return const IntelResult(
          source: sourceName,
          status: IntelStatus.info,
          message: 'وُجد مؤشر منتهي الصلاحية؛ لم يتم اعتباره تهديدًا نشطًا.',
        );
      }

      if (confidence < minimumConfidence) {
        return IntelResult(
          source: sourceName,
          status: IntelStatus.info,
          message:
              'وُجد مؤشر بثقة أقل من حد الاعتماد (${(minimumConfidence * 100).round()}%)؛ يحتاج مراجعة ولا يرفع درجة الخطر.',
        );
      }

      final source = _safeLabel(data['source'], 'مصدر غير محدد');
      final threatType = _safeLabel(data['threatType'], 'تهديد معروف');
      final percent = (confidence * 100).round();

      return IntelResult(
        source: sourceName,
        status: IntelStatus.hit,
        message:
            'قاعدة التهديدات تطابق الرابط: $threatType (المصدر: $source، الثقة: $percent%).',
        findings: <Finding>[
          Finding(
            severity: Severity.danger,
            title: 'الرابط موجود في قاعدة التهديدات',
            detail:
                'نوع المؤشر: $threatType. المصدر: $source. مستوى الثقة: $percent%.',
            points: 85,
            confirmed: true,
            code: 'firestore_threat_indicator',
            family: threatType.toLowerCase(),
          ),
        ],
      );
    } catch (_) {
      return const IntelResult(
        source: sourceName,
        status: IntelStatus.error,
        message:
            'تعذر الاستعلام من قاعدة التهديدات؛ الفحص السحابي غير مكتمل ولا يعني ذلك أن الرابط آمن.',
      );
    }
  }
}
