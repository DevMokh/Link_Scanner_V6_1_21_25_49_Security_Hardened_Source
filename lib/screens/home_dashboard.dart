import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/theme.dart';
import '../services/history_store.dart';
import '../services/inbox.dart';
import '../services/settings_store.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common.dart';
import '../widgets/stats_card.dart';

const List<String> _tips = <String>[
  'لو رسالة بتهدّدك بإيقاف حسابك خلال ساعات، دي علامة نصب كلاسيكية. البنوك الحقيقية مش بتستعجلك كده.',
  'محدش رسمي (بنك، محفظة، شركة اتصالات) هيطلب منك كود التحقق أو الـ CVV في مكالمة أو رسالة. اقفل الخط.',
  'اقرأ اسم الدومين من اليمين لليسار قبل الـ.com أو .eg. الجزء الأهم هو أقرب حاجة لنوع الامتداد.',
  'لو حد قالك "رقمي اتغير" وطلب فلوس، اتصل بالرقم القديم أو اسأله سؤال يعرفه هو بس قبل ما تحول.',
  'رمز QR ممكن يتلصق فوق رمز حقيقي في محل أو عداد ركن. راجع اسم الموقع بعد ما تفحصه قبل الدفع.',
  'لا تثبت تطبيق تحكم عن بعد بناءً على طلب حد اتصل بيك وقال إنه دعم فني.',
  'وظيفة بتطلب فلوس تسجيل مقدمًا هي نصب في الأغلب، مهما كان المرتب المعروض مغري.',
  'لو الرسالة فيها رابط ومعاه استعجال أو تهديد، افتراض إنه نصب أأمن ليك من فتحه.',
  'غيّر كلمة السر فورًا لو ضغطت على رابط مشبوه وكتبت بياناتك، وفعّل التحقق بخطوتين لو متاح.',
  'الجهات الحكومية (تموين، تأمينات، كهرباء) مش بترسل روابط دفع أو تهديد بقطع خدمة برسالة SMS.',
];

String _t(String ar, String en) => SettingsStore.instance.english ? en : ar;

String _tipOfDay() {
  final day = DateTime.now().difference(DateTime(2026, 1, 1)).inDays;
  return _tips[day % _tips.length];
}

int countThreats(List<HistoryItem> items) {
  var n = 0;
  for (final it in items) {
    if (it.hasFinalScore &&
        (it.level == RiskLevel.high || it.level == RiskLevel.critical)) {
      n++;
    }
  }
  return n;
}

int countUrlScans(List<HistoryItem> items) {
  var n = 0;
  for (final it in items) {
    if (it.kind == ScanKind.url) n++;
  }
  return n;
}

/// لا تُعرض النتيجة على أنها بلا مؤشرات إلا إذا كان هذا هو الحكم المحفوظ فعلًا.
int countSafeScans(List<HistoryItem> items) {
  var n = 0;
  for (final it in items) {
    if (it.verdict == Verdict.noIndicators) n++;
  }
  return n;
}

/// تشمل الفحوصات الجزئية، وغير الكافية، والمدخلات غير الصالحة، وأخطاء التحليل.
int countIncompleteScans(List<HistoryItem> items) {
  var n = 0;
  for (final it in items) {
    if (!it.hasFinalScore) n++;
  }
  return n;
}

String agoText(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return _t('الآن', 'just now');
  if (d.inMinutes < 60)
    return _t('منذ ${d.inMinutes} دقيقة', '${d.inMinutes} min ago');
  if (d.inHours < 24) return _t('منذ ${d.inHours} ساعة', '${d.inHours} h ago');
  return _t('منذ ${d.inDays} يوم', '${d.inDays} d ago');
}

class HomeDashboard extends StatelessWidget {
  const HomeDashboard({
    super.key,
    required this.onTab,
    required this.onQr,
    required this.onImage,
    required this.onSender,
    required this.onBatch,
    required this.onTrain,
    required this.onLearn,
    required this.onSettings,
    required this.onMenu,
  });

  final void Function(int tabIndex) onTab;
  final VoidCallback onQr;
  final VoidCallback onImage;
  final VoidCallback onSender;
  final VoidCallback onBatch;
  final VoidCallback onTrain;
  final VoidCallback onLearn;
  final VoidCallback onSettings;
  final VoidCallback onMenu;

  Widget _topBar(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 14),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: alpha(C.accentPrimary, 0.12),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: alpha(C.accentPrimary, 0.24),
                width: 0.8,
              ),
            ),
            child: const Center(
              child: LinkScannerLogo(size: 29, glowing: false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t('كاشف الروابط', 'LINK SCANNER'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: C.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _t(
                    'افحص قبل ما تفتح • خصوصيتك أولاً',
                    'INSPECT BEFORE OPENING • PRIVACY FIRST',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: C.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _HeaderAction(
            icon: Icons.grid_view_rounded,
            tooltip: _t('القائمة', 'Menu'),
            onTap: onMenu,
          ),
          const SizedBox(width: 7),
          _HeaderAction(
            icon: Icons.settings_outlined,
            tooltip: _t('الإعدادات', 'Settings'),
            onTap: onSettings,
          ),
        ],
      ),
    );
  }

  Widget _shieldCard(String detail, int total) {
    return GlassCard(
      padding: const EdgeInsets.all(20),
      radius: 26,
      borderColor: alpha(C.accentPrimary, 0.34),
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[
          Color(0xFF1C2C45),
          Color(0xFF142235),
          Color(0xFF171D32),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -34,
            top: -42,
            child: Container(
              width: 154,
              height: 154,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: alpha(C.statusCyan, 0.12),
                  width: 1.2,
                ),
              ),
            ),
          ),
          Positioned(
            right: -12,
            top: -20,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: alpha(C.accentPrimary, 0.14),
                  width: 1.1,
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: alpha(C.statusCyan, 0.12),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: alpha(C.statusCyan, 0.28)),
                    ),
                    child: const Icon(
                      Icons.shield_moon_rounded,
                      color: C.statusCyan,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('مركز الفحص الذكي', 'SECURITY WORKSPACE'),
                          style: const TextStyle(
                            color: C.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _t(
                            'تحليل أولي على جهازك',
                            'ON-DEVICE FIRST ANALYSIS',
                          ),
                          style: const TextStyle(
                            color: C.textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const StatusBadge(label: 'READY', color: C.statusSafe),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                _t('افحص قبل ما تثق', 'INSPECT BEFORE YOU TRUST'),
                style: const TextStyle(
                  color: C.textPrimary,
                  fontSize: 23,
                  height: 1.2,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                detail,
                style: const TextStyle(
                  color: C.textSecondary,
                  fontSize: 11.5,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 19),
              Container(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                decoration: BoxDecoration(
                  color: alpha(C.backgroundPrimary, 0.42),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: alpha(C.borderGlass, 0.85)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 17,
                      color: C.statusSafe,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _t(
                          'سجل الفحوصات محفوظ محليًا',
                          'SCAN HISTORY STAYS ON THIS DEVICE',
                        ),
                        style: const TextStyle(
                          color: C.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    MonospaceText(
                      '$total',
                      color: C.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(
    IconData icon,
    String value,
    String label,
    Color color,
    String code,
  ) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      radius: 17,
      borderColor: alpha(color, 0.24),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: alpha(color, 0.11),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: alpha(color, 0.24)),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MonospaceText(
                  value,
                  color: color,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: C.textSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  code,
                  style: const TextStyle(
                    color: C.textSecondary,
                    fontFamily: 'monospace',
                    fontSize: 7,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.55,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color tint = C.accentPrimary,
    bool featured = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          radius: 18,
          borderColor: featured
              ? alpha(tint, 0.34)
              : alpha(C.borderGlass, 0.82),
          glowColor: featured ? tint : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: alpha(tint, 0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: alpha(tint, 0.22), width: 0.8),
                    ),
                    child: Icon(icon, color: tint, size: 19),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_outward_rounded,
                    color: alpha(tint, 0.82),
                    size: 15,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: C.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: C.textSecondary,
                  fontSize: 9.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recent(HistoryItem item) {
    final hasFinalScore = item.hasFinalScore;
    final color = hasFinalScore ? levelColor(item.level) : C.statusWarning;
    final resultLabel = hasFinalScore ? item.level.label : item.verdict.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        radius: 15,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: alpha(color, 0.12),
                shape: BoxShape.circle,
                border: Border.all(color: alpha(color, 0.28)),
              ),
              child: Center(
                child: Icon(
                  item.kind == ScanKind.url
                      ? Icons.link_rounded
                      : Icons.message_outlined,
                  color: color,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Directionality(
                    textDirection: item.kind == ScanKind.url
                        ? TextDirection.ltr
                        : TextDirection.rtl,
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: C.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$resultLabel • ${agoText(item.time)}',
                    style: TextStyle(
                      color: color,
                      fontSize: 9.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(
              label: hasFinalScore ? '${item.score}%' : '—',
              color: color,
              dot: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipCard() {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      radius: 18,
      borderColor: alpha(C.statusCyan, 0.25),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: alpha(C.statusCyan, 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.lightbulb_outline_rounded,
              color: C.statusCyan,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t('معلومة أمنية', 'SECURITY INSIGHT'),
                  style: const TextStyle(
                    color: C.statusCyan,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.55,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _tipOfDay(),
                  style: const TextStyle(
                    color: C.textPrimary,
                    fontSize: 11.5,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: HistoryStore.instance,
      builder: (context, _) {
        final items = HistoryStore.instance.items;
        final detail = items.isEmpty
            ? _t(
                'محرك التحليل المحلي جاهز. ابدأ بفحص رابط أو رسالة قبل فتحها.',
                'Local analysis is ready. Inspect a link or message before opening it.',
              )
            : '${_t('آخر فحص', 'LAST SCAN')}: ${agoText(items.first.time)}';
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            _topBar(context),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _shieldCard(detail, items.length),
                  const SizedBox(height: 16),
                  SectionTitle(_t('فحص سريع', 'QUICK SCAN')),
                  QuickScanOmnibox(
                    onAnalyze: (url) {
                      Inbox.toUrl.value = Incoming(url);
                      onTab(1);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: C.textSecondary,
                          size: 14,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _t(
                              'الرابط لا يُفتح تلقائيًا. و«لا مؤشرات واضحة» ليست ضمانًا للأمان.',
                              'Links are never opened automatically. "No indicators" is not a safety guarantee.',
                            ),
                            style: const TextStyle(
                              color: C.textSecondary,
                              fontSize: 9.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 9,
                    crossAxisSpacing: 9,
                    childAspectRatio: 2.15,
                    children: [
                      _QuickNode(
                        icon: Icons.link_rounded,
                        label: _t('رابط', 'URL'),
                        tint: C.accentPrimary,
                        onTap: () => onTab(1),
                      ),
                      _QuickNode(
                        icon: Icons.qr_code_2_rounded,
                        label: 'QR',
                        tint: C.statusCyan,
                        onTap: onQr,
                      ),
                      _QuickNode(
                        icon: Icons.document_scanner_outlined,
                        label: _t('صورة / OCR', 'OCR IMAGE'),
                        tint: C.statusWarning,
                        onTap: onImage,
                      ),
                      _QuickNode(
                        icon: Icons.playlist_add_check_rounded,
                        label: _t('مجمّع', 'BATCH'),
                        tint: C.statusSafe,
                        onTap: onBatch,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SectionTitle(_t('ملخص نشاطك', 'YOUR SCAN SUMMARY')),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 9,
                    crossAxisSpacing: 9,
                    childAspectRatio: 2.25,
                    children: [
                      _stat(
                        Icons.shield_outlined,
                        '${countSafeScans(items)}',
                        _t('دون مؤشرات', 'NO FLAGS'),
                        C.statusSafe,
                        'CLEAR',
                      ),
                      _stat(
                        Icons.warning_amber_rounded,
                        '${countThreats(items)}',
                        _t('مخاطر عالية', 'HIGH RISK'),
                        C.statusDanger,
                        'RISK',
                      ),
                      _stat(
                        Icons.link_rounded,
                        '${countUrlScans(items)}',
                        _t('فحوصات الروابط', 'URL SCANS'),
                        C.statusCyan,
                        'URL',
                      ),
                      _stat(
                        Icons.manage_search_rounded,
                        '${items.length}',
                        _t('إجمالي الفحوصات', 'TOTAL SCANS'),
                        C.accentPrimary,
                        'ALL',
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _t(
                      'الأرقام مستمدة من سجل الفحوصات المحفوظ على جهازك، وليست إحصاءات عامة.',
                      'Metrics come from your on-device scan history, not global threat statistics.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: C.textSecondary,
                      fontSize: 9.2,
                    ),
                  ),
                  if (countIncompleteScans(items) > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      _t(
                        'فحوصات غير مكتملة: ${countIncompleteScans(items)} • لا تُحسب ضمن النتائج دون مؤشرات.',
                        'Incomplete scans: ${countIncompleteScans(items)} • not counted as clear results.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: C.statusWarning,
                        fontSize: 9.2,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SectionTitle(_t('أدوات الفحص', 'INSPECTION TOOLS')),
                  Text(
                    _t(
                      'كل أدوات الفحص الأساسية في مكان واحد.',
                      'Core inspection modules in one place.',
                    ),
                    style: const TextStyle(
                      color: C.textSecondary,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(height: 9),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 11,
                    crossAxisSpacing: 11,
                    childAspectRatio: 1.28,
                    children: [
                      _toolTile(
                        icon: Icons.link_rounded,
                        title: _t('فحص رابط', 'URL ANALYZER'),
                        subtitle: _t(
                          'تحليل عنوان الموقع ومؤشرات الخطر',
                          'URL structure and risk indicators',
                        ),
                        onTap: () => onTab(1),
                        tint: C.accentPrimary,
                        featured: true,
                      ),
                      _toolTile(
                        icon: Icons.mark_email_unread_rounded,
                        title: _t('فحص رسالة', 'MESSAGE SCAN'),
                        subtitle: _t(
                          'استخراج الروابط وإشارات الاحتيال',
                          'Extract links and scam indicators',
                        ),
                        onTap: () => onTab(2),
                        tint: C.statusCyan,
                      ),
                      _toolTile(
                        icon: Icons.qr_code_scanner_rounded,
                        title: _t('فحص QR', 'QR INSPECTOR'),
                        subtitle: _t(
                          'قراءة الرمز وفحص محتواه',
                          'Read and inspect the payload',
                        ),
                        onTap: onQr,
                        tint: C.statusSafe,
                      ),
                      _toolTile(
                        icon: Icons.image_search_rounded,
                        title: _t('فحص صورة', 'IMAGE ANALYSIS'),
                        subtitle: _t(
                          'استخراج النصوص والروابط',
                          'Extract text and URLs',
                        ),
                        onTap: onImage,
                        tint: C.statusWarning,
                      ),
                      _toolTile(
                        icon: Icons.alternate_email_rounded,
                        title: _t('فحص المرسل', 'SENDER CHECK'),
                        subtitle: _t(
                          'تحليل بيانات المرسل',
                          'Inspect sender details',
                        ),
                        onTap: onSender,
                        tint: C.orange,
                      ),
                      _toolTile(
                        icon: Icons.playlist_add_check_rounded,
                        title: _t('فحص مجمّع', 'BATCH SCAN'),
                        subtitle: _t(
                          'فحص عدة روابط دفعة واحدة',
                          'Inspect multiple URLs together',
                        ),
                        onTap: onBatch,
                        tint: C.statusCyan,
                      ),
                    ],
                  ),
                  const SizedBox(height: 17),
                  SectionTitle(_t('التوعية الأمنية', 'SECURITY AWARENESS')),
                  Row(
                    children: [
                      Expanded(
                        child: _toolTile(
                          icon: Icons.school_outlined,
                          title: _t('معمل التدريب', 'TRAINING LAB'),
                          subtitle: _t(
                            'تحديات كشف التصيّد',
                            'Phishing detection drills',
                          ),
                          onTap: onTrain,
                          tint: C.statusCyan,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _toolTile(
                          icon: Icons.menu_book_outlined,
                          title: _t('دليل الحماية', 'FIELD GUIDE'),
                          subtitle: _t(
                            'دروس وممارسات آمنة',
                            'Security lessons',
                          ),
                          onTap: onLearn,
                          tint: C.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (items.isNotEmpty) ...[
                    SectionTitle(
                      _t('آخر الفحوصات', 'RECENT SCANS'),
                      trailing: TextButton(
                        onPressed: () => onTab(3),
                        child: Text(_t('عرض الكل', 'VIEW ALL')),
                      ),
                    ),
                    for (final item in items.take(3)) _recent(item),
                    const SizedBox(height: 8),
                    StatsCard(items: items),
                    const SizedBox(height: 16),
                  ] else ...[
                    GlassCard(
                      padding: const EdgeInsets.symmetric(
                        vertical: 20,
                        horizontal: 14,
                      ),
                      radius: 18,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.history_toggle_off_rounded,
                            color: C.textSecondary,
                            size: 27,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              _t(
                                'لا توجد عمليات محفوظة حتى الآن. أول فحص سيظهر هنا.',
                                'No saved scans yet. Your first scan will appear here.',
                              ),
                              style: const TextStyle(
                                color: C.textSecondary,
                                fontSize: 11.5,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _tipCard(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class QuickScanOmnibox extends StatefulWidget {
  const QuickScanOmnibox({super.key, required this.onAnalyze});

  final ValueChanged<String> onAnalyze;

  @override
  State<QuickScanOmnibox> createState() => _QuickScanOmniboxState();
}

class _QuickScanOmniboxState extends State<QuickScanOmnibox> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final value = data?.text?.trim() ?? '';
      if (value.isEmpty) {
        if (mounted) toast(context, _t('الحافظة فارغة', 'Clipboard is empty'));
        return;
      }
      _controller.text = value;
      HapticFeedback.lightImpact();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted)
        toast(context, _t('تعذرت قراءة الحافظة', 'Could not read clipboard'));
    }
  }

  void _analyze() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      toast(
        context,
        _t('اكتب رابطًا أو الصقه أولًا', 'Enter or paste a URL first'),
      );
      return;
    }
    widget.onAnalyze(value);
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      borderColor: alpha(C.accentPrimary, 0.30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.travel_explore_rounded,
                color: C.accentPrimary,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _t(
                    'أدخل رابطًا للتحليل المحلي',
                    'PASTE A URL FOR LOCAL ANALYSIS',
                  ),
                  style: const TextStyle(
                    color: C.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 15),
                label: Text(
                  _t('لصق', 'PASTE'),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: C.statusCyan,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: alpha(C.backgroundPrimary, 0.82),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: alpha(C.borderGlass, 0.85)),
            ),
            child: TextField(
              controller: _controller,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _analyze(),
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                color: C.textPrimary,
                fontFamily: 'monospace',
                fontSize: 12.2,
              ),
              decoration: InputDecoration(
                hintText: 'https://example.com/login',
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 15,
                ),
                prefixIcon: const Icon(
                  Icons.link_rounded,
                  color: C.textSecondary,
                  size: 19,
                ),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: _t('مسح', 'Clear'),
                        onPressed: () {
                          _controller.clear();
                          setState(() {});
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: C.textSecondary,
                          size: 18,
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          CyberButton(
            label: _t('حلّل الرابط', 'ANALYZE LINK'),
            icon: Icons.radar_rounded,
            onPressed: _analyze,
            height: 48,
          ),
        ],
      ),
    );
  }
}

class _QuickNode extends StatelessWidget {
  const _QuickNode({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          radius: 16,
          borderColor: alpha(tint, 0.28),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: alpha(tint, 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: tint, size: 20),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: const TextStyle(
                    color: C.textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: tint, size: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: alpha(C.surfaceGlass, 0.85),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: Container(
            width: 41,
            height: 41,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: alpha(C.borderGlass, 0.8)),
            ),
            child: Icon(icon, color: C.textPrimary, size: 19),
          ),
        ),
      ),
    );
  }
}
