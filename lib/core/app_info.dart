/// اسم التطبيق الظاهر للمستخدم: "كاشف الروابط | Link Scanner".
///
/// معرف Android الذي تستخدمه بنايات CI المتحققة هو `com.company.linkscannerv8`.
/// اسم المشروع الداخلي في pubspec هو `cobra_shield`، ومفاتيح SharedPreferences هي `cobra.*`.
/// حافظ على معرف Android نفسه بعد أول نشر على Google Play حتى تظل التحديثات متوافقة.
const String kAppNameAr = 'كاشف الروابط';
const String kAppNameEn = 'Link Scanner';
const String kAppName = '$kAppNameAr | $kAppNameEn';

/// رقم إصدار التطبيق (اسم الإصدار فقط، من غير build number).
///
/// لازم يطابق `version:` في pubspec.yaml، وفيه اختبار (`app_info_test.dart`) بيفشل لو اتخالفوا.
/// مرجع إصدار التطبيق المستخدم في تقارير الفحص وتوافق الخدمات الخارجية.
const String kAppVersion = '1.21.25';

/// رقم البناء (الجزء بعد `+` في `version:` في pubspec.yaml). بيظهر في القائمة الجانبية فقط،
/// ومتغطّي بنفس اختبار [kAppVersion].
const int kAppBuild = 49;
