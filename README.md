# Safari On-Device Translator

مشروع ترجمة محلي باستخدام إطار **Apple Translation**، دون إرسال النصوص إلى خادم خارجي.

## المكونات

- **Safari Web Extension:** ترجمة نصوص صفحات الويب مباشرة.
- **تطبيق iOS مستقل:** يستقبل طلبات الترجمة ويترجمها بمحرك Apple on-device.
- **مسار iOS عبر App Groups:** تحفظ الإضافة الطلب، يترجمه التطبيق، ثم تعود النتائج إلى Safari تلقائياً.
- **App Groups وURL Scheme:** الجسر بين الإضافة والتطبيق (`odtranslator://`).

## المتطلبات

- Xcode 16+
- macOS 15+ للتطوير
- iOS 18+ للتطبيق والإضافة
- جهاز Apple يدعم حزم اللغات المطلوبة

## بنية المشروع

```text
SafariOnDeviceTranslator/
├── SafariWebExtension/        # ملفات إضافة Safari
│   └── Resources/
├── SafariWebExtensionHost/    # معالج Swift الأصلي
├── ODTranslator/              # تطبيق iOS المستقل
│   ├── ContentView.swift
│   ├── ODTranslatorApp.swift
│   ├── SharedRequestStore.swift
│   ├── PendingRequestHandler.swift
│   └── IOS_APP_SAFARI_ARCHITECTURE.md
└── ARCHITECTURE.md
```

## تشغيل إضافة Safari

1. أنشئ مشروع **Safari Web Extension** في Xcode باسم `SafariOnDeviceTranslator`.
2. أضف محتويات `SafariWebExtension/Resources` إلى Target الإضافة.
3. أضف ملفات `SafariWebExtensionHost` إلى Extension Handler.
4. فعّل App Groups للتطبيق والإضافة عند الحاجة.
5. شغّل على macOS أولاً ونزّل حزم اللغات من Apple Translation.

## تشغيل تطبيق iOS

1. أنشئ مشروع **iOS App** بـ SwiftUI باسم `ODTranslator`.
2. أضف ملفات مجلد `ODTranslator` إلى Target التطبيق.
3. فعّل App Groups للتطبيق والإضافة باستخدام المجموعة نفسها:
   `group.com.yourname.odtranslator`.
4. أضف `SharedRequestStore.swift` إلى Target التطبيق والإضافة.
5. أضف URL Scheme باسم `odtranslator` إلى التطبيق.
6. اربط `PendingRequestHandler.swift` بالتطبيق لمعالجة الطلبات القادمة من Safari.
7. راجع إعدادات `NSExtensionActivationRule` و`onOpenURL` في
   [`ODTranslator/IOS_APP_SAFARI_ARCHITECTURE.md`](ODTranslator/IOS_APP_SAFARI_ARCHITECTURE.md).
8. شغّل على iPhone بنظام iOS 18 أو أحدث.

## دورة الترجمة على iPhone

1. يحدد المستخدم نصوص الصفحة ويبدأ الترجمة من إضافة Safari.
2. تنشئ الإضافة طلباً وتحفظه في App Group.
3. يظهر Banner يفتح التطبيق عبر `odtranslator://`.
4. يترجم التطبيق الدفعات باستخدام `TranslationSession`.
5. تُحفظ النتائج في App Group وتستقصي الإضافة عنها كل 1.5 ثانية.
6. تستبدل الإضافة النصوص الأصلية بالنتائج داخل الصفحة.

## اللغات والحزم دون اتصال

قد يطلب النظام تنزيل حزمة اللغة عند أول استخدام. بعد تنزيلها تصبح الترجمة متاحة محلياً وفق دعم الزوج اللغوي على الجهاز.

## الفروع

- `main`: النسخة الأساسية لإضافة Safari.
- `feature/ios-app-on-device`: تطبيق iOS المستقل وShare Extension.

للتفاصيل التقنية راجع:

- [معمارية إضافة Safari](ARCHITECTURE.md)
- [معمارية التكامل بين iOS وSafari](ODTranslator/IOS_APP_SAFARI_ARCHITECTURE.md)
