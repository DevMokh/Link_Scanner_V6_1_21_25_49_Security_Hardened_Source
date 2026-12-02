import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/theme.dart';
import '../services/history_store.dart';
import '../services/inbox.dart';
import '../services/message_analyzer.dart';
import '../services/strings.dart';
import '../widgets/common.dart';
import '../widgets/app_header.dart';
import '../widgets/scan_report.dart';
import 'image_scan_screen.dart';

// أمثلة للتجربة (دومينات وهمية)
const List<MapEntry<String, String>> _samples = <MapEntry<String, String>>[
  MapEntry<String, String>(
    'مثال: إيقاف حساب',
    'عاجل: تم إيقاف حسابك البنكي بسبب نشاط مشبوه. سجّل الدخول خلال 24 ساعة وأدخل كود التحقق لتجنب الحظر: http://nbe-secure-login.top/verify',
  ),
  MapEntry<String, String>(
    'مثال: جائزة',
    'مبروك! فزت بجائزة 50,000 جنيه. اضغط هنا لاستلامها الآن: bit.ly/3xYz12',
  ),
  MapEntry<String, String>(
    'مثال: كود رسمي',
    'كود التحقق الخاص بك 482913. لا تشاركه مع أي شخص.',
  ),
];

class MessageScanScreen extends StatefulWidget {
  const MessageScanScreen({super.key});

  @override
  State<MessageScanScreen> createState() => _MessageScanScreenState();
}

class _MessageScanScreenState extends State<MessageScanScreen> {
  final TextEditingController _ctrl = TextEditingController();
  ScanResult? _result;

  @override
  void initState() {
    super.initState();
    Inbox.toMessage.addListener(_onInbox);
  }

  @override
  void dispose() {
    Inbox.toMessage.removeListener(_onInbox);
    _ctrl.dispose();
    super.dispose();
  }

  // نص جاي من المشاركة أو تحديد النص
  void _onInbox() {
    final inc = Inbox.toMessage.value;
    if (inc == null || !mounted) return;
    _ctrl.text = inc.text;
    _scan();
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim();
    if (t == null || t.isEmpty) {
      if (mounted) toast(context, 'الحافظة فاضية');
      return;
    }
    _ctrl.text = t;
    HapticFeedback.lightImpact();
    _scan();
  }

  void _clear() {
    _ctrl.clear();
    setState(() => _result = null);
  }

  void _scan() {
    FocusScope.of(context).unfocus();
    final text = _ctrl.text.trim();
    if (text.isEmpty) {
      toast(context, 'الصق نص الرسالة أولًا');
      return;
    }
    final r = MessageAnalyzer.analyze(text);
    if (r.hasScore && r.effectiveScore >= kBandHigh) {
      HapticFeedback.heavyImpact();
    }
    setState(() => _result = r);
    if (!r.hasScore) return; // مفيش درجة (إدخال غير صالح/فشل): مش بيتسجّل
    final n = r.links.length;
    HistoryStore.instance.add(
      HistoryItem(
        id: DateTime.now().microsecondsSinceEpoch,
        kind: ScanKind.message,
        title: n > 0
            ? 'رسالة (${text.length} حرف) - $n رابط'
            : 'رسالة (${text.length} حرف)',
        score: r.effectiveScore,
        time: DateTime.now(),
        scanVerdict: r.verdict,
      ),
    );
  }

  Widget _inputPanel() {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      radius: 24,
      borderColor: alpha(C.statusCyan, 0.30),
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[
          Color(0xFF182B3B),
          Color(0xFF132333),
          Color(0xFF111B29),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: alpha(C.statusCyan, 0.13),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: alpha(C.statusCyan, 0.30)),
                ),
                child: const Icon(
                  Icons.mark_email_read_rounded,
                  color: C.statusCyan,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تحليل الرسائل والبلاغات',
                      style: TextStyle(
                        color: C.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'SMS  •  WhatsApp  •  Email',
                      style: TextStyle(
                        color: C.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.35,
                      ),
                    ),
                  ],
                ),
              ),
              const StatusBadge(
                label: 'ON-DEVICE',
                color: C.statusSafe,
                dot: false,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'محتوى الرسالة',
                  style: TextStyle(
                    color: C.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _ctrl,
                builder: (context, value, _) => Text(
                  '${value.text.length} حرف',
                  style: const TextStyle(
                    color: C.textSecondary,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: C.surfaceInset,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: alpha(C.borderGlass, 0.95)),
            ),
            child: TextField(
              controller: _ctrl,
              minLines: 6,
              maxLines: 11,
              textDirection: TextDirection.rtl,
              textAlignVertical: TextAlignVertical.top,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(
                color: C.textPrimary,
                fontSize: 13.5,
                height: 1.65,
              ),
              decoration: InputDecoration(
                hintText:
                    'الصق الرسالة هنا للتحقق من الروابط وإشارات الاحتيال...',
                hintStyle: const TextStyle(
                  color: C.textSecondary,
                  fontSize: 11.5,
                  height: 1.5,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                suffixIcon: IconButton(
                  tooltip: 'مسح النص',
                  icon: const Icon(
                    Icons.close_rounded,
                    color: C.textSecondary,
                    size: 19,
                  ),
                  onPressed: _clear,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.science_outlined,
                color: C.statusWarning,
                size: 15,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'أمثلة توضيحية للاختبار فقط — استخدمها دون فتح أي رابط.',
                  style: TextStyle(
                    color: C.textSecondary,
                    fontSize: 10,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final sample in _samples)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 7),
                    child: ActionChip(
                      avatar: const Icon(
                        Icons.bolt_rounded,
                        size: 15,
                        color: C.statusCyan,
                      ),
                      label: Text(
                        sample.key,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      backgroundColor: C.surfaceRaised,
                      side: BorderSide(color: alpha(C.statusCyan, 0.24)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      onPressed: () {
                        _ctrl.text = sample.value;
                        _scan();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            onPressed: _scan,
            icon: Icons.manage_search_rounded,
            label: 'حلّل الرسالة واكتشف المؤشرات',
            height: 54,
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _paste,
                  style: outlineButtonStyle(),
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text(
                    'لصق الرسالة',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ImageScanScreen(),
                      ),
                    );
                  },
                  style: outlineButtonStyle(),
                  icon: const Icon(Icons.image_search_rounded, size: 17),
                  label: const Text(
                    'افحص من صورة أو لقطة شاشة',
                    style: TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: alpha(C.statusSafe, 0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: alpha(C.statusSafe, 0.18)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline_rounded, color: C.statusSafe, size: 15),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'التحليل محلي على الجهاز. نص الرسالة لا يُرسل للخادم ولا يُحفظ في السجل.',
                    style: TextStyle(
                      color: C.textSecondary,
                      fontSize: 10.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linkCard(ScanResult l) {
    // رابط ما اتفحصش (غير صالح/فشل): بدون درجة، بلون التنبيه.
    final c = l.hasScore ? levelColor(l.level) : C.amber;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: alpha(c, 0.4)),
        ),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: C.muted,
          collapsedIconColor: C.muted,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          title: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              l.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: C.text,
                fontFamily: 'monospace',
                fontSize: 12.5,
              ),
            ),
          ),
          subtitle: Text(
            l.hasScore ? '${l.score}/100 - ${l.level.label}' : l.headline,
            style: TextStyle(
              color: c,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
          children: l.findings.map((f) => FindingTile(finding: f)).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        AppHeader(
          title: tr(S.msgTitle),
          subtitle: tr(S.msgSubtitle),
          icon: Icons.mark_email_read_rounded,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _inputPanel(),
              if (r != null) ...[
                const SizedBox(height: 16),
                ScanSummaryCard(result: r),
                const SizedBox(height: 14),
                FindingsList(findings: r.findings),
                if (r.links.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SectionTitle('الروابط داخل الرسالة (${r.links.length})'),
                  ...r.links.map(_linkCard),
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'لا تفتح هذه الروابط من الرسالة. لو كنت تتوقع الرسالة، ادخل الموقع أو التطبيق الرسمي بنفسك.',
                      style: TextStyle(
                        color: C.muted,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
