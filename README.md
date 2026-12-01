# Safari On-Device Translator

Safari Web Extension للترجمة محلياً باستخدام إطار Apple Translation، دون إرسال محتوى الصفحات إلى خادم خارجي.

## المتطلبات
- Xcode 16+
- macOS 15+ للتطوير
- iOS 18+ / macOS 15+

## البدء
1. أنشئ مشروع **Safari Web Extension** جديداً في Xcode باسم `SafariOnDeviceTranslator`.
2. أضف ملفات `SafariWebExtension/Resources` إلى Target الإضافة.
3. أضف ملفات Swift إلى Extension Handler، وفعّل App Groups عند الحاجة.
4. شغّل على macOS أولاً ونزّل حزم اللغات من Apple Translation.

راجع [ARCHITECTURE.md](ARCHITECTURE.md) للتفاصيل والكود المرجعي.
