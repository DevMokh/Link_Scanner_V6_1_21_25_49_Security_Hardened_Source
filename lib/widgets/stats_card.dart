import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/theme.dart';
import 'common.dart';

/// ملخص السجل الحقيقي: لا يعرض أرقامًا عامة أو نتائج افتراضية.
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
    final flagged = high + mid;

    Widget segment(Color color, int count) {
      if (count == 0) return const SizedBox.shrink();
      return Expanded(
        flex: count,
        child: Container(height: 9, color: color),
      );
    }

    Widget stat(String label, int count, Color color, IconData icon) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        decoration: BoxDecoration(
          color: alpha(color, 0.07),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: alpha(color, 0.20)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 17),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: C.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            MonospaceText(
              '$count',
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      borderColor: alpha(C.accentPrimary, 0.25),
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[Color(0xFF19283D), Color(0xFF132132)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: alpha(C.accentPrimary, 0.14),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: alpha(C.accentPrimary, 0.27)),
                ),
                child: const Icon(
                  Icons.query_stats_rounded,
                  color: C.accentPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مؤشرات السجل',
                      style: TextStyle(
                        color: C.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'ملخص الفحوصات المحفوظة على هذا الجهاز',
                      style: TextStyle(
                        color: C.textSecondary,
                        fontSize: 9.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MonospaceText(
                    '$total',
                    color: C.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                  const Text(
                    'TOTAL',
                    style: TextStyle(
                      color: C.textSecondary,
                      fontSize: 7.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                segment(C.statusSafe, low),
                segment(C.statusWarning, mid),
                segment(C.statusDanger, high),
                segment(C.textSecondary, incomplete),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.7,
            children: [
              stat('دون مؤشرات', low, C.statusSafe, Icons.shield_outlined),
              stat('مشبوه', mid, C.statusWarning, Icons.warning_amber_rounded),
              stat('خطير / مؤكد', high, C.statusDanger, Icons.gpp_bad_rounded),
              stat(
                'غير مكتمل',
                incomplete,
                C.textSecondary,
                Icons.pending_actions_rounded,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'روابط $urls',
                style: const TextStyle(
                  color: C.statusCyan,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 14),
              Text(
                'رسائل $msgs',
                style: const TextStyle(
                  color: C.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 14),
              Text(
                'مريبة أو خطيرة $flagged',
                style: const TextStyle(
                  color: C.statusWarning,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
