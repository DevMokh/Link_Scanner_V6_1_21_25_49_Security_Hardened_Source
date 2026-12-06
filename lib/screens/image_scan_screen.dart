import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/models.dart';
import '../core/theme.dart';
import '../services/history_store.dart';
import '../services/message_analyzer.dart';
import '../services/ocr_service.dart';
import '../services/ocr_text.dart';
import '../widgets/common.dart';
import '../widgets/app_header.dart';
import '../widgets/scan_report.dart';

/// فحص رسالة من صورة (سكرين شوت): استخراج النص بالكاميرا/المعرض محليًا،
/// ثم إتاحة تعديله قبل تحليله - لأن القراءة الآلية ممكن تخطئ (راجع OcrService).
class ImageScanScreen extends StatefulWidget {
  const ImageScanScreen({super.key});

  @override
  State<ImageScanScreen> createState() => _ImageScanScreenState();
}

class _ImageScanScreenState extends State<ImageScanScreen> {
  final TextEditingController _ctrl = TextEditingController();
  File? _image;
  bool _busy = false;
  ScanResult? _result;
  OcrOutcome? _ocr;
  bool _ocrFailed = false;
  bool _ocrReviewed = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final XFile? x = await ImagePicker().pickImage(
        source: src,
        maxWidth: 2000,
        imageQuality: 92,
      );
      if (x == null || !mounted) return;
      setState(() {
        _image = File(x.path);
        _busy = true;
        _result = null;
        _ocr = null;
        _ocrFailed = false;
        _ocrReviewed = false;
      });
      OcrOutcome? outcome;
      try {
        outcome = await OcrService.extract(x.path);
      } catch (_) {
        outcome = null;
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _ocr = outcome;
        _ocrFailed = outcome == null;
        _ctrl.text = outcome?.text ?? '';
      });
      if (outcome == null) {
        toast(
          context,
          'فشلت قراءة الصورة. ده مش معناه إنها آمنة. اكتب النص يدويًا.',
        );
      } else if (outcome.quality == OcrQuality.empty) {
        toast(context, 'ما قدرناش نقرأ نص واضح من الصورة. اكتب النص يدويًا.');
      } else if (outcome.quality == OcrQuality.low) {
        toast(context, 'جودة القراءة منخفضة. راجع النص وصحّحه قبل الفحص.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, 'تعذر فتح الكاميرا أو المعرض.');
    }
  }

  void _scan() {
    FocusScope.of(context).unfocus();
    final text = _ctrl.text.trim();
    if (text.isEmpty) {
      toast(context, 'مفيش نص للفحص. اكتب أو استخرج من صورة أولًا');
      return;
    }
    final r = MessageAnalyzer.analyze(text, partialReason: _partialReason());
    setState(() => _result = r);
    if (!r.hasScore) return;
    HistoryStore.instance.add(
      HistoryItem(
        id: DateTime.now().microsecondsSinceEpoch,
        kind: ScanKind.message,
        title: 'من صورة (${text.length} حرف)',
        score: r.effectiveScore,
        time: DateTime.now(),
      ),
    );
  }

  /// تعديل النص وحده لا يثبت أن المستخدم راجع الصورة كاملة؛ يظل الفحص جزئيًا
  /// حتى يقرّ المستخدم صراحةً أنه قارن النص المستخرج بالصورة وراجعه بالكامل.
  String? _partialReason() {
    final o = _ocr;
    if (o == null || _ocrReviewed) return null;
    if (!o.readsArabic) {
      return 'النص اتقرا بمحرك لاتيني فقط: أي كلام عربي في الصورة ممكن ما يكونش اتقرا، فالنتيجة قد لا تغطي الرسالة كلها.';
    }
    if (o.quality == OcrQuality.low) {
      return 'جودة قراءة الصورة منخفضة: النص ممكن يكون فيه أخطاء أو نقص، فالنتيجة قد لا تغطي الرسالة كلها.';
    }
    return null;
  }

  /// رسالة الحالة: بتقول للمستخدم الحقيقة عن المحرك اللي قرأ النص.
  Widget _ocrNotice() {
    final OcrOutcome? o = _ocr;
    String text;
    Color color = C.amber;
    if (_ocrFailed) {
      text =
          'فشلت قراءة الصورة. ده مش معناه إنها آمنة: اكتب النص يدويًا في الخانة تحت وافحصه.';
      color = C.red;
    } else if (o == null) {
      text =
          'القراءة بتتم على جهازك بالكامل (عربي + إنجليزي). قراءة العربي تجريبية ودقتها بتعتمد على وضوح الصورة وحجم الخط، فراجع النص قبل الفحص.';
    } else if (o.quality == OcrQuality.empty) {
      text =
          'ما لقيناش نص واضح في الصورة. جرّب صورة أوضح أو اكتب النص يدويًا. غياب النص المقروء مش معناه إن الصورة آمنة.';
    } else if (o.readsArabic && o.quality == OcrQuality.low) {
      text =
          'جودة القراءة منخفضة${o.confidence != null ? ' (ثقة المحرك ${o.confidence}%)' : ''}: على الأغلب فيه كلمات غلط أو ناقصة. صحّح النص يدويًا قبل الفحص، ولو تركته كما هو هتتعامل النتيجة كفحص جزئي.';
      color = C.amber;
    } else if (o.readsArabic) {
      text =
          'اتقرأ النص على جهازك بمحرك يدعم العربي والإنجليزي${o.invertedPass ? ' (بعد عكس ألوان الصورة الداكنة)' : ''}. القراءة الآلية ممكن تخطئ (خصوصًا في الروابط والحروف المتشابهة)، فراجعه قبل الفحص.';
      color = C.muted;
    } else {
      text =
          'محرك قراءة العربي مش متاح دلوقتي، فاتقرا الإنجليزي والأرقام والروابط بس. أي كلام عربي في الصورة ممكن يكون ناقص: كمّله يدويًا قبل الفحص.';
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: alpha(color, 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: alpha(color, 0.35)),
      ),
      child: Text(
        text,
        style: const TextStyle(color: C.muted, fontSize: 12, height: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: <Color>[
                  Color(0xFF111E2E),
                  Color(0xFF0A111B),
                  Color(0xFF0B1420),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const AppHeader(
                  title: 'فحص صورة ورسالة',
                  subtitle: 'استخراج النص محليًا ثم مراجعته وتحليله',
                  icon: Icons.document_scanner_rounded,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassCard(
                        padding: const EdgeInsets.all(17),
                        radius: 23,
                        borderColor: alpha(C.statusCyan, 0.30),
                        gradient: const LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: <Color>[Color(0xFF182B3B), Color(0xFF132333)],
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
                                    color: alpha(C.statusCyan, 0.13),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: alpha(C.statusCyan, 0.28),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.image_search_rounded,
                                    color: C.statusCyan,
                                    size: 23,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'حوّل لقطة الشاشة إلى دليل قابل للفحص',
                                    style: TextStyle(
                                      color: C.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                const StatusBadge(
                                  label: 'LOCAL OCR',
                                  color: C.statusSafe,
                                  dot: false,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'استخرج النص من الرسالة، راجعه وصحّح أي أخطاء، ثم شغّل تحليل الاحتيال.',
                              style: TextStyle(
                                color: C.textSecondary,
                                fontSize: 11,
                                height: 1.55,
                              ),
                            ),
                            const SizedBox(height: 14),
                            _ocrNotice(),
                            const SizedBox(height: 13),
                            if (_image != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(15),
                                child: Image.file(
                                  _image!,
                                  height: 205,
                                  fit: BoxFit.contain,
                                  alignment: Alignment.center,
                                  errorBuilder: (_, __, ___) => Container(
                                    height: 120,
                                    alignment: Alignment.center,
                                    color: C.surfaceInset,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      color: C.textSecondary,
                                      size: 30,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ] else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 22,
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: alpha(C.backgroundPrimary, 0.40),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: alpha(C.borderGlass, 0.85),
                                  ),
                                ),
                                child: const Column(
                                  children: [
                                    Icon(
                                      Icons.add_photo_alternate_outlined,
                                      color: C.statusCyan,
                                      size: 32,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'أضف صورة رسالة أو لقطة شاشة',
                                      style: TextStyle(
                                        color: C.textPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      'PNG / JPG من المعرض أو صورة جديدة بالكاميرا',
                                      style: TextStyle(
                                        color: C.textSecondary,
                                        fontSize: 9.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _pick(ImageSource.gallery),
                                    style: outlineButtonStyle(),
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'اختيار صورة',
                                      style: TextStyle(fontSize: 10.5),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _pick(ImageSource.camera),
                                    style: outlineButtonStyle(),
                                    icon: const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 17,
                                    ),
                                    label: const Text(
                                      'فتح الكاميرا',
                                      style: TextStyle(fontSize: 10.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_busy) ...[
                              const SizedBox(height: 13),
                              const Row(
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: C.statusCyan,
                                    ),
                                  ),
                                  SizedBox(width: 9),
                                  Text(
                                    'جارٍ استخراج النص على الجهاز...',
                                    style: TextStyle(
                                      color: C.statusCyan,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),
                            const SectionTitle('راجع النص المستخرج'),
                            TextField(
                              controller: _ctrl,
                              onChanged: (_) {
                                if (_result != null || _ocrReviewed) {
                                  setState(() {
                                    _result = null;
                                    _ocrReviewed = false;
                                  });
                                }
                              },
                              minLines: 5,
                              maxLines: 9,
                              textDirection: TextDirection.rtl,
                              textAlignVertical: TextAlignVertical.top,
                              style: const TextStyle(
                                color: C.textPrimary,
                                fontSize: 13.5,
                                height: 1.6,
                              ),
                              decoration: fieldDecoration(
                                hint:
                                    'النص المستخرج هيظهر هنا. راجعه وصحّح الروابط قبل الفحص...',
                              ),
                            ),
                            if (_ocr != null &&
                                !_ocrReviewed &&
                                (_ocr!.quality == OcrQuality.low ||
                                    !_ocr!.readsArabic)) ...[
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                value: _ocrReviewed,
                                onChanged: (value) {
                                  setState(() {
                                    _ocrReviewed = value ?? false;
                                    _result = null;
                                  });
                                },
                                title: const Text(
                                  'راجعت النص كاملًا وقارنته بالصورة، وصححت أي كلمات أو روابط ناقصة',
                                  style: TextStyle(
                                    color: C.textSecondary,
                                    fontSize: 11.5,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 13),
                            PrimaryButton(
                              onPressed: _busy ? null : _scan,
                              icon: Icons.manage_search_rounded,
                              label: 'حلّل النص المستخرج',
                              height: 53,
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: alpha(C.statusSafe, 0.07),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: alpha(C.statusSafe, 0.18),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    color: C.statusSafe,
                                    size: 15,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'الصورة والنص لا يغادران جهازك. لا يُحفظ نص الرسالة في السجل.',
                                      style: TextStyle(
                                        color: C.textSecondary,
                                        fontSize: 10.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (r != null) ...[
                        const SizedBox(height: 16),
                        ScanSummaryCard(result: r),
                        const SizedBox(height: 14),
                        FindingsList(findings: r.findings),
                        if (r.links.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          SectionTitle('الروابط داخل النص (${r.links.length})'),
                          for (final l in r.links)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: GlassCard(
                                padding: const EdgeInsets.all(12),
                                radius: 14,
                                borderColor: alpha(
                                  l.hasScore ? levelColor(l.level) : C.amber,
                                  0.36,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          l.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: C.textPrimary,
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      l.hasScore
                                          ? '${l.score}/100'
                                          : l.headline,
                                      style: TextStyle(
                                        color: l.hasScore
                                            ? levelColor(l.level)
                                            : C.statusWarning,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
