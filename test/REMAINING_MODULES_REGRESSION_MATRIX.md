# مصفوفة اختبارات الانحدار — الملفات المتبقية في Link Scanner V6

**المرجع:** مراجعة `REMAINING_FILES_AUDIT_1.21.25_AR.md`  
**Commit المصدر:** `e0070c3fc4a402ebc9123c5e21865bf8e31e8eff`  
**الحالة:** حالات مطلوبة للإضافة. لم تُنفّذ هذه الحالات كاختبارات آلية بعد، ولا يُفترض أنها PASS.

> لا تحذف الاختبارات الموجودة. أضف حالات الانحدار أدناه إلى الملفات المشار إليها، ثم شغّل `dart format`, `flutter analyze`, `flutter test` والـ CI الكامل. أي اختبار موصوف بأنه Pending ليس نجاحًا حاليًا.

| ID | الملف المستهدف | الاختبار المطلوب | السلوك المتوقع | الحالة |
|---|---|---|---|---|
| F-01 | `test/online_intel_test.dart` | `malformedVirusTotalStatsAreNotClean` | إحصاءات ناقصة/أنواع غير صحيحة لا تصبح CLEAN؛ ترجع error/info بلا نقاط | Pending |
| F-01 | `test/online_intel_test.dart` | `virusTotalCountsIncludeAllKnownCategories` | إجمالي المحركات يحسب حالات التحليل المدعومة كلها، ولا يطبع إجماليًا ناقصًا | Pending |
| F-07 | `test/online_intel_test.dart` | `phishTankRejectsUnexpectedNumericFlags` | `verified=2` أو `valid=-1` لا يُقبل كقيمة true | Pending |
| F-12 | `test/campaign_correlator_test.dart` | `partialUrlHistoryDoesNotCorrelateCampaign` | سجل URL جزئي/غير نهائي لا ينتج إشارة ارتباط محلية | Pending |
| F-02 | `test/threat_intel_repository_test.dart` | `processCacheNeverExceeds256Entries` | بعد 300 مفتاح فريد، حجم الكاش في الذاكرة لا يتجاوز 256 | Pending |
| F-06 | `test/sender_analyzer_test.dart` | `incompleteEgyptCountryCodeIsUnknown` | `+20` و`+20abc` لا يصنفان كرقم أرضي/موبايل | Pending |
| F-09 | `test/scan_screens_ui_test.dart` أو ملف SenderTool منفصل | `senderResultClearsWhenInputOrClaimChanges` | تغيير الرقم أو نوع الجهة يخفي النتيجة القديمة حتى إعادة الفحص | Pending |
| F-10 | `test/invisible_chars_test.dart` | `unbalancedEmbeddingListsOnlyUnmatchedMarks` | تضمين متوازن مع آخر غير مغلق يعرض موضع/نوع المحرف غير المتوازن فقط | Pending |
| F-03 | `test/scan_screens_ui_test.dart` | `urlResultInvalidatesWhenInputChanges` | بعد فحص A وتعديل الحقل إلى B، تُمسح نتيجة A ويتعطل الفحص المتقدم حتى فحص B | Pending |
| F-03 | `test/scan_screens_ui_test.dart` | `cleanUrlInvalidatesPreviousScan` | تنظيف رابط بعد فحص سابق لا يترك التقرير القديم مرتبطًا بالنص الجديد | Pending |
| F-04 | `test/scan_screens_ui_test.dart` | `ocrEditDoesNotImplyFullReview` | تعديل حرف واحد لا يزيل partial تلقائيًا؛ الإكمال يتطلب تأكيد مراجعة صريح | Pending |
| F-05 | `test/scan_screens_ui_test.dart` / `test/qr_scan_screen_test.dart` | `lateQrDetectionAfterCloseDoesNotPopParent` | إغلاق الماسح ثم وصول callback متأخر لا يغلق الصفحة السابقة ولا يستعمل State غير mounted | Pending |
| F-08 | `test/ocr_service_test.dart` | `nonFiniteConfidenceDoesNotEscapeParse` | NaN/Infinity أو قيمة خارج 0..100 لا ترمي استثناءً غير معالج ولا تُعتمد كثقة | Pending |
| F-11 | `test/scan_screens_ui_test.dart` | `historyRescanBracketsIpv6Host` | إعادة فحص مضيف IPv6 من السجل تنتج URL صحيحًا بين أقواس مربعة | Pending |
| F-08 | `test/ocr_text_test.dart` | `ocrConfidenceRangeValidation` | جودة OCR لا تعتمد قيمة ثقة غير finite أو خارج المدى | Pending |
| F-08 | اختبار Android أصلي جديد | `orientationExifMirroredVariants` | تحقق القراءة مع EXIF Rotate/Transpose/Transverse/Flip عند دعمها، أو وثّق عدم دعمها | Pending |
| F-01 | `test/firestore_threat_lookup_test.dart` | `malformedFirestoreRecordNeverBecomesHitOrClean` | schema ناقص/ثقة غير finite/حقل expiry خاطئ لا يصبح تطابقًا معتمدًا ولا clean | Pending |
| F-01 | `test/free_threat_intel_engine_test.dart` | `firestoreFailureDoesNotMaskOtherSources` | فشل Firestore لا يمنع RDAP وPhishTank ولا يُحوّل الكل إلى clean | Pending |
| — | `test/network_intelligence_test.dart` | DNS mixed public/private, timeout, TLS mismatch, RIPE failure | رفض مجموعة DNS المختلطة، وتسجيل فشل TLS/RIPE كغير مكتمل دون ادعاء أمان | Pending |
| — | اختبار جديد `test/page_behavior_inspector_test.dart` | HTML parsing, external scripts, truncation, redirect, UA variation | حد الحجم/الوقت والتحميل الجزئي لا يظهران كتحليل مكتمل | Pending |
| — | `test/scan_screens_ui_test.dart` | `englishModeLocalizesTrainingAndLessons` | شاشات Learn/Train/Quiz وTip of day تتبع اختيار اللغة أو تُعلن أنها عربية فقط | Pending |

## ترتيب التنفيذ المقترح

1. **منع حكم CLEAN غير المستند إلى بيانات:** F-01 وF-07.
2. **حماية الحالة والذاكرة:** F-02 وF-03 وF-04 وF-05 وF-09.
3. **صحة المدخلات وتفاصيل التقرير:** F-06 وF-08 وF-10 وF-11.
4. **توسيع اختبارات التكامل:** Firestore وDNS/TLS وPageBehaviorInspector وAndroid OCR الحقيقي.

## معيار الإغلاق

لا تغلق أي حالة بمجرد إضافة اسم الاختبار. يلزم:
- اختبار يفشل قبل الإصلاح ويثبت إعادة الإنتاج.
- إصلاح محدد لا يغيّر منطق الفحص غير المرتبط.
- نجاح الاختبار الجديد والاختبارات الحالية.
- نجاح `flutter analyze` و`flutter test` وOSV وبناء APK في GitHub Actions.
- تحديث حالة السطر من Pending إلى PASS مع رقم التشغيل/الـ commit الذي أثبت النجاح.
