# Safari On-Device Translator

مشروع ترجمة محلي باستخدام إطار **Apple Translation**، دون إرسال النصوص إلى خادم خارجي.

## المكونات

- **Safari Web Extension:** ترجمة نصوص صفحات الويب مباشرة.
- **تطبيق iOS مستقل:** إدخال النص أو لصقه وترجمته on-device.
- **Share Extension:** إرسال نص محدد من Safari إلى التطبيق.
- **App Groups:** مشاركة النص والإعدادات بين التطبيق والإضافة.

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
│   ├── ShareViewController.swift
│   └── IOS_APP_ARCHITECTURE.md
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
3. أضف Target من نوع **Share Extension** باسم `ODTranslatorShare`.
4. أضف `ShareViewController.swift` إلى Target المشاركة.
5. فعّل App Group نفسه لجميع الـ Targets:
   `group.com.yourname.odtranslator`
6. أضف إعدادات `NSExtensionActivationRule` الموضحة في
   [`ODTranslator/IOS_APP_ARCHITECTURE.md`](ODTranslator/IOS_APP_ARCHITECTURE.md).
7. شغّل على iPhone بنظام iOS 18 أو أحدث.

## اللغات والحزم دون اتصال

قد يطلب النظام تنزيل حزمة اللغة عند أول استخدام. بعد تنزيلها تصبح الترجمة متاحة محلياً وفق دعم الزوج اللغوي على الجهاز.

## الفروع

- `main`: النسخة الأساسية لإضافة Safari.
- `feature/ios-app-on-device`: تطبيق iOS المستقل وShare Extension.

للتفاصيل التقنية راجع:

- [معمارية إضافة Safari](ARCHITECTURE.md)
- [معمارية تطبيق iOS](ODTranslator/IOS_APP_ARCHITECTURE.md)
