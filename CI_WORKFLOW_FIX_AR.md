# مراجعة CI وتهيئة البناء — Link Scanner V6 1.21.21+45

## تغييرات هذا الإصدار
- تم الاحتفاظ بخطوة التحقق من وجود `pubspec.lock` ورفعه كـArtifact إلزامي، ثم تنزيل نفس الملف في وظيفة بناء APK حتى تستخدم الوظيفتان حل الاعتماديات نفسه داخل تشغيل workflow الواحد.
- تحديث Flutter stable الافتراضي إلى `3.50.1`.
- الحد الأدنى المعلن في `pubspec.yaml` أصبح Dart `3.12.0` وFlutter `3.44.0` بما يتوافق مع `google_mlkit_text_recognition 0.17.1`.
- إجراءات `actions/download-artifact@v8` و`actions/upload-artifact@v7` موجودة رسميًا؛ لم يتم تغييرها عشوائيًا.

## ملاحظة مهمة عن lockfile
الحزمة المصدرية الحالية لا تحتوي `pubspec.lock`. يولّد CI الملف من `flutter pub get` وينقله بين مرحلتي التحقق والبناء، لكن ذلك لا يضمن ثبات الاعتماديات بين تشغيل وآخر. يوصى بإنشاء `pubspec.lock` باستخدام Flutter `3.50.1` ثم إضافته للمستودع ومراجعته مع تغييرات `pubspec.yaml`.

## حدود التحقق
- اختبارات Python: 9 اختبارات Unicode + اختباران لطبقة Android Gradle + 30 اختبار sandbox، وكلها نجحت في بيئة المراجعة.
- نجحت `compileall`، وتحليل YAML، وفحص Shell، والتحقق من سلامة أرشيف ZIP.
- لم تتوفر أدوات Flutter/Dart/Android؛ لذلك لم يتم تشغيل `dart format` أو `flutter analyze` أو `flutter test` أو بناء APK.
- نسخة المصدر مرشحة للاختبار وليست شهادة نجاح CI أو APK.
