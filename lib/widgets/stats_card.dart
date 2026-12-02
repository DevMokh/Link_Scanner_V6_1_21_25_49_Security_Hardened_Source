import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/theme.dart';
import 'common.dart';

/// ملخص إحصائي بسيط لكل الفحوصات المحفوظة على الجهاز.
class StatsCard extends StatelessWidget {
  const StatsCard({super.key, required this.items});

  final List<HistoryItem> items;

  @override
  Widget build(BuildContext context) {
    var low = 0;
    var mid = 0;
    var high = 0;
    var urls = 0;
    var msgs = 0;
    var incomplete = 0;
    for (final it in items) {
      switch (it.verdict) {
        case Verdict.noIndicators:
          low++;
          break;
        case Verdict.suspicious:
          if (it.level == RiskLevel.medium) {
            mid++;
          } else {
            high++;
          }
          break;
        case Verdict.confirmedThreat:
          high++;
          break;
        case Verdict.partialScan:
        case Verdict.insufficient:
        case Verdict.invalidInput:
        case Verdict.analysisFailed:
          incomplete++;
          break;
      }
      if (it.kind == ScanKind.url) {
        urls++;
      } else {
        msgs++;
      }
    }
    final total = items.length;
    final blocked = high + mid;

    Widget bar(Color c, int n) {
      if (n == 0) return const SizedBox.shrink();
      return Expanded(
        flex: n,
        child: Container(height: 8, color: c),
      );
    }

    Widget stat(String label, int n, Color c) {
      return Expanded(
        child: Column(
          children: [
            Text(
              '$n',
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w900,
                fontSize: 23,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: C.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_moon_rounded, color: C.accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  blocked == 0
                      ? (incomplete == 0
                            ? 'فحصت $total - لا مؤشرات واضحة'
                            : 'نتائج بلا مؤشرات: $low - غير مكتمل: $incomplete')
                      : 'كشفت $blocked نتيجة مريبة من أصل $total',
                  style: const TextStyle(
                    color: C.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Row(
              children: [
                bar(C.green, low),
                bar(C.amber, mid),
                bar(C.red, high),
                bar(C.muted, incomplete),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('لا مؤشرات', low, C.green),
              stat('مشبوه', mid, C.amber),
              stat('خطير', high, C.red),
              stat('غير مكتمل', incomplete, C.muted),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'روابط: $urls - رسائل: $msgs',
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
