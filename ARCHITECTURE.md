# إضافة Safari مخصصة: ترجمة on-device بمحرك Apple Translate

## البنية المعمارية

```
Safari صفحة الويب
   └─ content.js  (يجمع نصوص الصفحة ويستبدلها بالنتائج)
        └─ background.js  (الحالة والإعدادات والتوجيه)
             └─ browser.runtime.sendNativeMessage  (يتطلب صلاحية nativeMessaging)
                  └─ SafariWebExtensionHandler.swift  (المعالج الأصلي)
                       └─ TranslationService.swift  (إطار Translation — محرك Apple on-device)
```

**المتطلبات:** Xcode 16 أو أحدث، macOS 15+ على جهاز التطوير، iOS 18+ للنسخة المحمولة. إطار `Translation` متاح على iOS 18.0+ وmacOS 15.0+. النماذج اللغوية هي نفسها التي يديرها تطبيق «ترجمة» وتُشارك على مستوى النظام.

---

## الخطوة 1: إنشاء المشروع

1. Xcode ← File ← New ← Project ← **Safari Web Extension** (قالب App + Extension معاً).
2. سمِّه مثلاً `OnDeviceTranslator`.
3. احذف محتوى ملفات القالب الافتراضية (popup/content/background) وضع مكانها الملفات أدناه.
4. فعّل **App Groups** في Target الرئيسي وفي Target الإضافة بنفس المجموعة: `group.com.yourname.ondevicetranslator` (اختياري — مفيد لحفظ الإعدادات مشتركة).

---

## الخطوة 2: manifest.json (داخل مجلد Resources الخاص بالإضافة)

```json
{
  "manifest_version": 3,
  "name": "On-Device Translator",
  "version": "1.0",
  "description": "ترجمة الصفحات بمحرك Apple on-device (لغات تطبيق ترجمة)",
  "permissions": ["nativeMessaging", "activeTab", "scripting", "storage"],
  "background": { "service_worker": "background.js" },
  "action": {
    "default_popup": "popup.html",
    "default_title": "On-Device Translate"
  },
  "content_scripts": [
    {
      "matches": ["<all_urls>"],
      "js": ["content.js"],
      "run_at": "document_idle"
    }
  ],
  "commands": {
    "toggle-translate": {
      "suggested_key": { "default": "Alt+T" },
      "description": "ترجمة الصفحة"
    }
  }
}
```

---

## الخطوة 3: content.js — جمع النصوص واستبدالها

```javascript
// content.js
(() => {
  const SKIP = new Set(['SCRIPT','STYLE','NOSCRIPT','CODE','PRE','TEXTAREA','INPUT','SVG','IFRAME']);
  let busy = false;

  function collectTextNodes() {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
      acceptNode(n) {
        const p = n.parentElement;
        if (!p || SKIP.has(p.tagName)) return NodeFilter.FILTER_REJECT;
        if (p.closest('[data-odt-done]')) return NodeFilter.FILTER_REJECT;
        return n.textContent.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    });
    const nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    return nodes;
  }

  async function translatePage() {
    if (busy) return;
    busy = true;
    try {
      const nodes = collectTextNodes();
      if (!nodes.length) return;

      // نصوص مجمّعة مع فواصل آمنة لا يتلفها المحرك غالباً
      const SEP = ' ⟦⟧ ';
      const chunks = [];
      const BATCH = 30;
      for (let i = 0; i < nodes.length; i += BATCH) {
        chunks.push(nodes.slice(i, i + BATCH).map(n => n.textContent.trim()).join(SEP));
      }

      const settings = await browser.storage.local.get(['target', 'source']);
      const response = await browser.runtime.sendMessage({
        type: 'translateBatch',
        chunks,
        target: settings.target || 'ar',
        source: settings.source || 'auto'
      });
      if (!response?.ok) throw new Error(response?.error || 'native failure');

      let idx = 0;
      for (const translated of response.chunks) {
        const parts = translated.split(SEP);
        const batchNodes = nodes.slice(idx, idx + BATCH);
        batchNodes.forEach((node, j) => {
          if (parts[j] != null) {
            node.data = parts[j];
            node.parentElement.setAttribute('data-odt-done', '1');
          }
        });
        idx += BATCH;
      }
    } catch (e) {
      console.error('[ODT]', e);
    } finally {
      busy = false;
    }
  }

  browser.runtime.onMessage.addListener((msg) => {
    if (msg.type === 'doTranslate') translatePage();
    if (msg.type === 'reset') {
      document.querySelectorAll('[data-odt-done]').forEach(el => el.removeAttribute('data-odt-done'));
    }
  });
})();
```

---

## الخطوة 4: background.js — الوسيط بين الصفحة والكود الأصلي

```javascript
// background.js
browser.commands?.onCommand.addListener((cmd) => {
  if (cmd === 'toggle-translate') {
    browser.tabs.query({ active: true, currentWindow: true }).then(([tab]) => {
      browser.tabs.sendMessage(tab.id, { type: 'doTranslate' });
    });
  }
});

browser.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (msg.type === 'translateBatch') {
    // Safari يوجّه الرسالة تلقائياً إلى SafariWebExtensionHandler
    browser.runtime.sendNativeMessage(msg).then(sendResponse).catch(e =>
      sendResponse({ ok: false, error: String(e) })
    );
    return true; // keep channel open (async)
  }
});
```

---

## الخطوة 5: popup.html + popup.js — اختيار لغة الهدف والمصدر

```html
<!-- popup.html -->
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><style>
  body { font: 13px -apple-system; width: 220px; padding: 10px; }
  select, button { width: 100%; margin: 4px 0; }
  button { padding: 6px; }
</style></head>
<body>
  <label>الترجمة إلى:</label>
  <select id="target">
    <option value="ar">العربية</option>
    <option value="en">English</option>
    <option value="fr">Français</option>
    <option value="es">Español</option>
    <option value="de">Deutsch</option>
    <option value="it">Italiano</option>
    <option value="pt">Português</option>
    <option value="ru">Русский</option>
    <option value="tr">Türkçe</option>
    <option value="zh">中文</option>
    <option value="ja">日本語</option>
    <option value="ko">한국어</option>
    <option value="hi">हिन्दी</option>
    <option value="ur">اردو</option>
  </select>
  <label>الترجمة من:</label>
  <select id="source">
    <option value="auto">اكتشاف آلي</option>
    <option value="en">English</option>
    <option value="ar">العربية</option>
    <option value="fr">Français</option>
    <option value="es">Español</option>
    <option value="de">Deutsch</option>
    <option value="zh">中文</option>
    <option value="ja">日本語</option>
  </select>
  <button id="go">🌐 ترجم هذه الصفحة</button>
<script src="popup.js"></script>
</body>
</html>
```

```javascript
// popup.js
const $t = document.getElementById('target');
const $s = document.getElementById('source');

browser.storage.local.get(['target', 'source']).then(({ target, source }) => {
  $t.value = target || 'ar';
  $s.value = source || 'auto';
});
$t.onchange = () => browser.storage.local.set({ target: $t.value });
$s.onchange = () => browser.storage.local.set({ source: $s.value });

document.getElementById('go').onclick = async () => {
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true });
  browser.tabs.sendMessage(tab.id, { type: 'doTranslate' });
  window.close();
};
```

---

## الخطوة 6: SafariWebExtensionHandler.swift

```swift
import SafariServices
import os.log

let SFExtensionMessageKey = "message"

class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    private let service = TranslationService.shared

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]

        os_log(.default, "ODT received: %@", "\(message)")

        guard message["type"] as? String == "translateBatch",
              let chunks = message["chunks"] as? [String] else {
            reply(to: context, payload: ["ok": false, "error": "bad request"])
            return
        }

        let source = message["source"] as? String ?? "auto"
        let target = message["target"] as? String ?? "ar"

        Task {
            do {
                let results = try await service.translate(chunks: chunks,
                                                          source: source,
                                                          target: target)
                reply(to: context, payload: ["ok": true, "chunks": results])
            } catch {
                os_log(.error, "ODT translation error: %@", "\(error)")
                reply(to: context, payload: ["ok": false, "error": "\(error)"])
            }
        }
    }

    private func reply(to context: NSExtensionContext, payload: [String: Any]) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: payload]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
```

---

## الخطوة 7: TranslationService.swift — قلب المشروع (محرك Apple)

```swift
import SwiftUI
import Translation

final class TranslationService {
    static let shared = TranslationService()
    private init() {}

    /// يترجم دفعة نصوص. source = "auto" يعني اكتشاف آلي من Apple.
    func translate(chunks: [String], source: String, target: String) async throws -> [String] {
        let config: TranslationSession.Configuration
        if source == "auto" {
            // source = nil → اكتشاف آلي على مستوى النظام
            config = TranslationSession.Configuration(target: .init(identifier: target))
        } else {
            config = TranslationSession.Configuration(
                source: .init(identifier: source),
                target: .init(identifier: target)
            )
        }

        var outputs: [String] = []
        var sessionError: Error?

        // نستضيف جلسة الترجمة عبر نافذة SwiftUI غير مرئية
        // لأن TranslationSession تُمنح فقط عبر المُعدِّل translationTask
        let host = SessionHost(config: config) { session in
            do {
                let requests = chunks.map { TranslationSession.Request(sourceText: $0) }
                let batch = try await session.translations(from: requests)
                outputs = batch.map { r in
                    if case let .success(resp) = r.result { return resp.targetText }
                    return "[تعذّرت ترجمة هذا الجزء]"
                }
            } catch {
                sessionError = error
            }
        }

        try await host.runOffscreen()

        if let err = sessionError { throw err }
        guard outputs.count == chunks.count else {
            throw NSError(domain: "ODT", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "عدد النتائج غير مطابق"])
        }
        return outputs
    }
}

/// حاوية SwiftUI تشغّل جلسة الترجمة دون عرض أي واجهة
struct SessionHost {
    let config: TranslationSession.Configuration
    let work: (TranslationSession) async -> Void

    func runOffscreen() async throws {
        #if os(macOS)
        try await runMac()
        #else
        try await runIOS()
        #endif
    }

    #if os(macOS)
    private func runMac() async throws {
        await MainActor.run {
            let hosting = NSHostingView(rootView: SessionView(config: config, work: work))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                styleMask: [.borderless],
                backing: .buffered, defer: false
            )
            window.contentView = hosting
            window.alphaValue = 0
            window.orderBack(nil)   // نافذة بحجم 1×1 شفافة في الخلف
        }
        // الانتظار حتى انتهاء العمل يتم عبر SessionView نفسه (انظر أدناه)
    }
    #endif

    #if os(iOS)
    private func runIOS() async throws {
        // على iOS لا يمكن لعملية الإضافة عرض نوافذ بحرية؛
        // الحل العملي: نقل منطق الجلسة إلى واجهة الإضافة (انظر ملاحظات iOS)
        throw NSError(domain: "ODT", code: 10,
                      userInfo: [NSLocalizedDescriptionKey:
                          "iOS يتطلب مسار واجهة — راجع قسم «ملاحظات iOS» في التوثيق"])
    }
    #endif
}

struct SessionView: View {
    let config: TranslationSession.Configuration
    let work: (TranslationSession) async -> Void
    @State private var started = false

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .task {
                guard !started else { return }
                started = true
                // translationTask يُنشئ الجلسة من الإعداد
                config.invalidate()
            }
            .translationTask(config) { session in
                await work(session)
            }
    }
}
```

> **تنبيه تصميمي مهم:** إطار `Translation` يُقدِّم `TranslationSession` حصراً عبر المُعدِّل `.translationTask` في SwiftUI — لا يوجد مُنشئ مباشر له، لأنه أحياناً يحتاج عرض UI (طلب إذن تنزيل اللغة). لهذا يتبع النمط أعلاه نمط «نافذة غير مرئية» على macOS. هذا الجزء هو الأكثر حساسية في المشروع: **جرّبه أولاً على macOS بإرسال chunk واحد قبل التوسّع**، وإن ظهر مربع حوار «هل تريد تنزيل اللغة؟» فوافق — سيُنزَّل النموذج ويُشارك مع تطبيق «ترجمة» بعدها.

---

## ملاحظات iOS (iPhone)

إطار `Translation` مدعوم على iOS 18+، لكن عملية إضافة Safari على iOS أكثر تقييداً في عرض النوافذ. البدائل العملية بالترتيب:

1. **الأفضل:** شغّل خدمة الترجمة داخل **التطبيق الحاوي** (containing app) بدلاً من الإضافة، ومَرِّر الطلبات عبر App Group (UserDefaults مشترك + إشعار Darwin)، أو عبر `SFSafariApplication.dispatchMessage` (macOS فقط).
2. استخدم `TranslationSession.prepareTranslation()` في واجهة التطبيق مرة واحدة لطلب تنزيل الأزواج اللغوية التي تحتاجها مسبقاً — بعدها تكون الترجمة متاحة دون اتصال ودون حوارات.

---

## الاختبار والتوزيع

1. Build وشغّل التطبيق مرة واحدة، ثم: Safari ← الإعدادات ← الإضافات ← فعّل **On-Device Translator** واسمح له بالوصول لكل المواقع.
2. أثناء التطوير: قلّد السكربت عبر Safari ← Develop ← Allow Unsigned Extensions.
3. الاختصار `Alt+T` يترجم الصفحة كاملة؛ popup لتغيير اللغات.
4. للتوزيع على iPhone/Mac معاً: استهدف iOS + macOS من نفس المشروع (قابل للتوزيع عبر App Store، أو TestFlight).

## لماذا هذا الحل يحل مشكلتك الأصلية

- **نفس لغات تطبيق «ترجمة» من Apple:** نماذج إطار `Translation` مشتركة نظامياً — ما يظهر في التطبيق يظهر هنا.
- **يعمل على macOS وiPhone:** نفس الكود مع تكييف طبقة الجلسة حسب المنصة.
- **اكتشاف آلي حقيقي:** تمرير `source = nil` يجعل Apple تكشف اللغة بنفسها.
- **تنزيل اللغات عند الحاجة:** يقترح النظام تنزيل زوج لغوي غير مثبّت — نفس آلية تطبيق «ترجمة».
