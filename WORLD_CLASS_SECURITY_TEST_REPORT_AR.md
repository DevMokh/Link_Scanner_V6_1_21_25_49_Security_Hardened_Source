# تقرير اختبار أمني موسّع — Link Scanner V6 1.21.24+48

## ملخص النتيجة
- اجتازت الحزمة **62 اختبارًا من 62** في جولة Pytest النهائية.
- اجتاز `compileall`، وفحص Bash syntax لثلاثة سكربتات، وتحليل YAML لملفي GitHub Actions وDocker Compose.
- لم يُبنَ APK، ولم يُشغّل Chromium أو Docker أو قواعد iptables على نظام Linux حي؛ لذلك هذه نتيجة اختبارات مصدر/وحدات وليست شهادة اعتماد إنتاجية.

## الثغرات والتحسينات التي عالجها هذا الإصدار
1. **الوصول من الحاوية إلى خدمات المضيف:** إضافة قواعد INPUT لكل من IPv4 وIPv6 لإسقاط الاتصالات الجديدة الصادرة من عنوان الحاوية، مع الإبقاء على قواعد DOCKER-USER التي تمنع نطاقات IPv4/IPv6 الخاصة والمحجوزة. تظل الردود على الاتصالات التي بدأها المضيف مسموحة عبر conntrack ESTABLISHED.
2. **اختلاف تطبيع URL:** رفض محارف ASCII control (بما فيها CR/LF/TAB وDEL) قبل `urlsplit` لأن محلل Python قد يزيل بعضها قبل التحقق.
3. **إبقاء اتصال API مفتوحًا ببطء:** إضافة مهلة كلية قدرها 5 ثوانٍ لقراءة جسم طلب `/v1/analyze`، إلى جانب حد الحجم 4KB.
4. **اختبارات API وطلبات المتصفح:** إضافة اختبارات لمسار التحقق من Bearer token، ورفض localhost قبل DNS، ورفض POST قبل DNS، وقيود عدد الطلبات، والحد الأقصى للتوازي، وإطلاق slot بعد النجاح، وعدم إضافة iframe إلى سلسلة تحويل الصفحة الرئيسية.

## تفصيل الاختبارات
- **62/62 اختبارًا ناجحًا** بالأمر:
  `python3 -m pytest -q sandbox_service/tests tool/test_update_unicode_confusables.py android_overlay/test_patch_build_gradle.py`
- تتضمن الحزمة اختبار Fuzz حتميًا لـ **12,000 مدخل URL**، وفحص تصنيف لـ **10,000 عنوان IPv4 و10,000 عنوان IPv6**، دون استثناءات parser غير متوقعة.
- تغطي الاختبارات: HTTP/HTTPS والـuserinfo والمنافذ، localhost والنقطة النهائية، عناوين IP الخاصة والمحجوزة، NAT64 وعناوين الانتقال، خلط DNS العام والخاص، مهلة DNS، حجم جسم API ومهلة قراءته، API key وrate limit، مسارات GET/POST والموارد، عدّ الطلبات، سلسلة التحويل، النماذج الخارجية وحقول كلمات المرور وiframes وصفحات CAPTCHA، وحدود التوازي.
- أُضيف اختبار مزامنة للإصدار يطابق `pubspec.yaml` مع `lib/core/app_info.dart` وعنوان README.
- أُضيف اختبار تكاملي **بأدوات وهمية** يشغّل سكربت الجدار ويتحقق من إصدار أوامر INPUT وDOCKER-USER على IPv4 وIPv6. هذا يختبر سلوك السكربت وترتيب قواعده، وليس أثر iptables الفعلي على نواة Linux.
- فحوص إضافية نجحت: `python3 -m compileall -q sandbox_service android_overlay tool`، وثلاثة أوامر `bash -n`، وتحليل YAML لملفي `.github/workflows/main.yml` و`sandbox_service/compose.yaml`.

## حدود الاختبار والبيئة
- Python متاح، لكن إصدارات بعض الحزم لا تطابق الإصدارات المقفولة في `sandbox_service/requirements.txt`: FastAPI **0.128.2** مقابل 0.115.12، Uvicorn **0.48.0** مقابل 0.34.0، Playwright **1.57.0** مقابل 1.65.0، وPydantic **2.13.5** مقابل 2.10.6. تعذر تنزيل الإصدارات المقفولة في بيئة الفحص؛ لذا يجب إعادة الاختبار في CI على الإصدارات المثبتة.
- يوجد **41 ملف اختبار Dart** في المشروع، لكن لم تتوفر Flutter أو Dart لتشغيل `dart format` و`flutter analyze` و`flutter test`.
- لم تتوفر Docker أو iptables/ip6tables أو Gradle في بيئة الفحص؛ لم يتم تشغيل الحاوية، ولم تُختبر قواعد INPUT/DOCKER-USER على مضيف فعلي.
- لم يتم تشغيل Chromium الفعلي أو اختبار DNS Rebinding على شبكة حية، ولم يتم إنتاج APK.
- لم يُعثر على ملفات `.env` فعلية أو ملفات مفاتيح/شهادات خاصة ضمن مسح أسماء الملفات في الحزمة؛ ملف `.env.example` فقط هو المقصود وجوده.

## ملفات التغيير الأساسية
- `sandbox_service/app/main.py`
- `sandbox_service/deploy/block-private-egress.sh`
- `sandbox_service/tests/test_analysis.py`
- `sandbox_service/tests/test_egress_firewall.py`
- `sandbox_service/README.md`
- `README.md`
- `lib/core/app_info.dart`
- `DYNAMIC_CHROMIUM_SETUP_AR.md`
- `pubspec.yaml`
- `CHANGELOG.md`

## معيار الإطلاق
لا تعتبر النسخة معتمدة للإنتاج قبل أن تنجح GitHub Actions بالكامل، وتُختبر خدمة Chromium داخل Docker على VM معزولة مع التحقق من منع الوصول إلى خدمات المضيف عبر IPv4 وIPv6 وDNS Rebinding، ثم تثبيت APK الناتج وتجربته على Android.
