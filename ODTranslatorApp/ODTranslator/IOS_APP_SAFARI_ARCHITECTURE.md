# تطبيق iOS + إضافة Safari: مترجم Apple On-Device (بدون Share Extension)

## الفكرة المعمارية

تطبيق iOS واحد يحوي target إضافة Safari Web Extension. يوزع العمل هكذا:

```
صفحة Safari (content.js يجمع النصوص)
   └─ background.js
        └─ browser.runtime.sendNativeMessage
             └─ SafariWebExtensionHandler
                  ├─ [macOS]: يترجم مباشرة بنافذة غير مرئية ويعيد النتائج فوراً
                  └─ [iOS]: يخزّن الطلب في App Group → banner في الصفحة يفتح التطبيق
                            → التطبيق يترجم بإطار Translation (مع واجهات إذن التنزيل)
                            → يكتب النتائج في App Group → content.js يستقصي ويطبّقها
```

**لماذا هذا التوزيع:** إطار `Translation` يمنح `TranslationSession` فقط عبر `.translationTask` في SwiftUI، وقد يحتاج عرض UI لإذن تنزيل اللغة — وهذا ممكن فقط في التطبيق الحاوي على iOS. عملية الإضافة وحدها لا تستطيع إنشاء نوافذ بحرية على iPhone.

**المتطلبات:** Xcode 16+، iPhone بنظام iOS 18+ (جهاز حقيقي)، macOS 15+ للمسار المباشر إن أضفته لاحقاً.

---

## الخطوة 1: إنشاء المشروع

1. Xcode ← File ← New ← Project ← iOS App (اسم `ODTranslator`).
2. File ← New ← Target ← **Safari Web Extension** (سمِّه `ODTranslatorExtension`) — يولّد مجلد Resources و`SafariWebExtensionHandler.swift` تلقائياً.
3. فعّل **App Groups** في التطبيق والإضافة بنفس المجموعة: `group.com.yourname.odtranslator`.
4. احذف ملفات القالب الافتراضية في Resources وضع مكانها ملفات الخطوات التالية.

---

## الخطوة 2: manifest.json (Resources)

```json
{
  "manifest_version": 3,
  "name": "OD Translator",
  "version": "1.0",
  "description": "ترجمة الصفحات بمحرك Apple on-device",
  "permissions": ["nativeMessaging", "activeTab", "scripting", "storage", "alarms"],
  "background": { "service_worker": "background.js" },
  "content_scripts": [
    { "matches": ["<all_urls>"], "js": ["content.js"], "run_at": "document_idle" }
  ]
}
```

> في السكربتات سنستخدم `browser.*` (Safari يدعمها في الإضافات مباشرة، وFirefox كذلك؛ لChrome استخدم `chrome.*` أو polyfill — الخطوة الأخيرة في background.js تعالج ذلك).

---

## الخطوة 3: content.js — التجميع، الـ banner، والاستقصاء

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

  // banner داخل الصفحة مع رابط فتح التطبيق (إيماءة مستخدم = مسموح نظامياً)
  function showBanner(requestId) {
    const bar = document.createElement('div');
    bar.id = 'odt-banner';
    bar.style.cssText = `position:fixed;top:0;left:0;right:0;z-index:2147483647;
      display:flex;gap:10px;align-items:center;padding:12px 16px;
      background:#1c1c1e;color:#fff;font:14px -apple-system,sans-serif;`;
    const msg = document.createElement('span');
    msg.textContent = 'الترجمة تحتاج التطبيق — اضغط للمتابعة';
    const link = document.createElement('a');
    link.href = `odtranslator://translate?id=${encodeURIComponent(requestId)}`;
    link.textContent = '▶ فتح المترجم';
    link.style.cssText = 'color:#6d4aff;text-decoration:none;font-weight:600;';
    const close = document.createElement('button');
    close.textContent = '✕';
    close.onclick = () => bar.remove();
    bar.append(msg, link, close);
    document.body.appendChild(bar);
  }

  async function translatePage() {
    if (busy) return;
    busy = true;
    try {
      const nodes = collectTextNodes();
      if (!nodes.length) return;

      const SEP = ' ⟦⟧ ';
      const chunks = [];
      const BATCH = 30;
      for (let i = 0; i < nodes.length; i += BATCH)
        chunks.push(nodes.slice(i, i + BATCH).map(n => n.textContent.trim()).join(SEP));

      const settings = await browser.storage.local.get(['target', 'source']);
      const requestId = crypto.randomUUID();

      const start = await browser.runtime.sendMessage({
        type: 'startTranslation',
        id: requestId,
        chunks,
        target: settings.target || 'ar',
        source: settings.source || 'auto'
      });

      if (start.mode === 'direct') {
        applyChunks(nodes, BATCH, start.chunks, SEP);
        return;
      }
      // مسار iOS: فتح التطبيق ثم الاستقصاء
      showBanner(requestId);
      pollResult(requestId, nodes, BATCH, SEP);
    } catch (e) {
      console.error('[ODT]', e);
    } finally { busy = false; }
  }

  function applyChunks(nodes, BATCH, translatedChunks, SEP) {
    let idx = 0;
    for (const translated of translatedChunks) {
      const parts = translated.split(SEP);
      nodes.slice(idx, idx + BATCH).forEach((node, j) => {
        if (parts[j] != null) {
          node.data = parts[j];
          node.parentElement.setAttribute('data-odt-done', '1');
        }
      });
      idx += BATCH;
    }
    document.getElementById('odt-banner')?.remove();
  }

  function pollResult(requestId, nodes, BATCH, SEP) {
    const timer = setInterval(async () => {
      const res = await browser.runtime.sendMessage({ type: 'pollResult', id: requestId });
      if (res.done) { clearInterval(timer); applyChunks(nodes, BATCH, res.chunks, SEP); }
    }, 1500);
    // مهلة 3 دقائق
    setTimeout(() => clearInterval(timer), 180000);
  }

  browser.runtime.onMessage.addListener((msg) => {
    if (msg.type === 'doTranslate') translatePage();
  });
})();
```

---

## الخطوة 4: background.js

```javascript
// background.js
const api = globalThis.browser ?? globalThis.chrome;

api.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (msg.type === 'startTranslation') {
    api.runtime.sendNativeMessage(msg).then(sendResponse)
      .catch(e => sendResponse({ mode: 'error', error: String(e) }));
    return true;
  }
  if (msg.type === 'pollResult') {
    api.runtime.sendNativeMessage(msg).then(sendResponse)
      .catch(e => sendResponse({ done: false, error: String(e) }));
    return true;
  }
});
```

---

## الخطوة 5: SafariWebExtensionHandler.swift — المسار المزدوج

```swift
import SafariServices
import os.log

let SFExtensionMessageKey = "message"

class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]

        switch message["type"] as? String {
        case "startTranslation": handleStart(message, context)
        case "pollResult":       handlePoll(message, context)
        default:
            reply(to: context, ["ok": false, "error": "unknown type"])
        }
    }

    private func handleStart(_ m: [String: Any], _ ctx: NSExtensionContext) {
        guard let id = m["id"] as? String,
              let chunks = m["chunks"] as? [String] else {
            reply(to: ctx, ["mode": "error", "error": "bad request"]); return
        }
        let source = m["source"] as? String ?? "auto"
        let target = m["target"] as? String ?? "ar"

        #if os(macOS)
        // مسار macOS المباشر: ترجمة بنافذة غير مرئية والرد فوراً
        Task {
            do {
                let results = try await TranslationService.shared
                    .translate(chunks: chunks, source: source, target: target)
                reply(to: ctx, ["mode": "direct", "chunks": results])
            } catch {
                reply(to: ctx, ["mode": "error", "error": "\(error)"])
            }
        }
        #else
        // مسار iOS: تخزين الطلب في App Group — التطبيق يتولى الترجمة
        let store = SharedRequestStore()
        store.savePending(id: id, chunks: chunks, source: source, target: target)
        reply(to: ctx, ["mode": "handoff"])
        #endif
    }

    private func handlePoll(_ m: [String: Any], _ ctx: NSExtensionContext) {
        guard let id = m["id"] as? String else {
            reply(to: ctx, ["done": false]); return
        }
        let store = SharedRequestStore()
        if let result = store.readResult(id: id) {
            reply(to: ctx, ["done": true, "chunks": result])
        } else {
            reply(to: ctx, ["done": false])
        }
    }

    private func reply(to ctx: NSExtensionContext, _ payload: [String: Any]) {
        let item = NSExtensionItem()
        item.userInfo = [SFExtensionMessageKey: payload]
        ctx.completeRequest(returningItems: [item], completionHandler: nil)
    }
}
```

---

## الخطوة 6: SharedRequestStore.swift — الجسر عبر App Group

ملف عضو في **الـ targetين معاً** (التطبيق + الإضافة):

```swift
import Foundation

struct SharedRequestStore {
    static let suite = "group.com.yourname.odtranslator"
    private var defaults: UserDefaults? { UserDefaults(suiteName: Self.suite) }

    func savePending(id: String, chunks: [String], source: String, target: String) {
        defaults?.set([
            "chunks": chunks, "source": source, "target": target,
            "status": "pending", "createdAt": Date().timeIntervalSince1970
        ], forKey: "req_\(id)")
    }

    func readPending(id: String) -> [String: Any]? {
        guard let req = defaults?.dictionary(forKey: "req_\(id)") else { return nil }
        return req
    }

    func saveResult(id: String, chunks: [String]) {
        guard var req = defaults?.dictionary(forKey: "req_\(id)") else { return }
        req["result"] = chunks
        req["status"] = "done"
        defaults?.set(req, forKey: "req_\(id)")
    }

    func readResult(id: String) -> [String]? {
        let req = defaults?.dictionary(forKey: "req_\(id)")
        guard (req?["status"] as? String) == "done" else { return nil }
        return req?["result"] as? [String]
    }

    func cleanup(olderThan seconds: TimeInterval = 600) {
        guard let all = defaults?.dictionaryRepresentation() else { return }
        for (key, value) in all where key.hasPrefix("req_") {
            let dict = value as? [String: Any] ?? [:]
            let ts = dict["createdAt"] as? TimeInterval ?? 0
            if Date().timeIntervalSince1970 - ts > seconds {
                defaults?.removeObject(forKey: key)
            }
        }
    }
}
```

---

## الخطوة 7: التطبيق — استقبال الطلب وترجمته وإرجاع النتائج

احتفظ بالملفات من المشروع السابق (`TranslationEngine.swift` وواجهة `ContentView` مع شريط اللغات) وأضف إدارة الطلبات الواردة:

**ODTranslatorApp.swift:**

```swift
import SwiftUI

@main
struct ODTranslatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

**PendingRequestHandler.swift:**

```swift
import SwiftUI
import Translation

/// يراقب طلبات الترجمة الواردة من إضافة Safari ويعالجها بإطار Translation
@Observable
final class PendingRequestHandler {
    var activeId: String?
    var pendingChunks: [String] = []
    var status: String = ""
    private let store = SharedRequestStore()

    /// يُستدعى في onAppear وonChange(of: scenePhase) وعند فتح التطبيق بـ URL scheme
    func pickupNext() {
        store.cleanup()
        // نقرأ آخر طلب معلّق (نمرر الـ id عبر الـ URL scheme عند الافتتاح)
    }

    func begin(id: String) {
        guard let req = store.readPending(id: id),
              (req["status"] as? String) == "pending" else { return }
        activeId = id
        pendingChunks = req["chunks"] as? [String] ?? []
        status = "جارٍ الترجمة…"
    }

    func makeConfiguration(source: String, target: String) -> TranslationSession.Configuration {
        if source == "auto" {
            return .init(target: .init(identifier: target))
        }
        return .init(source: .init(identifier: source), target: .init(identifier: target))
    }
}

struct PendingTranslationView: View {
    @State var handler: PendingRequestHandler
    @State var sessionConfig: TranslationSession.Configuration?

    var body: some View {
        Group {
            if handler.activeId != nil {
                VStack(spacing: 12) {
                    ProgressView(handler.status)
                    Text("يمكنك العودة إلى Safari — ستُطبَّق النتائج تلقائياً بعد اكتمالها.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .translationTask(sessionConfig) { session in
            await translateBatch(with: session)
        }
        .task {
            // تُدفع قيمة id من ContentView عند التقاط الطلب
            // عبر ضبط sessionConfig ثم trigger
        }
    }

    private func translateBatch(with session: TranslationSession) async {
        guard handler.activeId != nil else { return }
        do {
            let requests = handler.pendingChunks
                .map { TranslationSession.Request(sourceText: $0) }
            let batch = try await session.translations(from: requests)
            let results = batch.map { r in
                if case let .success(resp) = r.result { return resp.targetText }
                return "[ untranslated ]"
            }
            store_save(results)
            handler.status = "تم — عُد إلى Safari"
        } catch {
            handler.status = "خطأ: \(error.localizedDescription)"
        }
        handler.activeId = nil
    }

    private func store_save(_ results: [String]) {
        if let id = handler.activeId {
            SharedRequestStore().saveResult(id: id, chunks: results)
        }
    }
}
```

**في ContentView الحالي، اربط الافتتاح بـ URL scheme** (أضف للتطبيق: Target ← Info ← URL Types ← scheme = `odtranslator`)، وفي `onOpenURL`:

```swift
.onOpenURL { url in
    guard url.scheme == "odtranslator",
          let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let id = comps.queryItems?.first(where: { $0.name == "id" })?.value else { return }
    handler.begin(id: id)
    sessionConfig = handler.makeConfiguration(
        source: reqSource(id), target: reqTarget(id))
}
```

---

## الخطوة 8: هيكل المشروع النهائي

```
ODTranslator/
├── ODTranslator/                     (التطبيق)
│   ├── ODTranslatorApp.swift
│   ├── ContentView.swift             (واجهة الترجمة اليدوية — من المشروع السابق)
│   ├── TranslationEngine.swift
│   ├── PendingRequestHandler.swift   (جسر طلبات Safari)
│   └── SharedRequestStore.swift      ◄─ ملف مشترك بين الـ targetين
├── ODTranslatorExtension/            (إضافة Safari)
│   ├── SafariWebExtensionHandler.swift
│   ├── Resources/
│   │   ├── manifest.json
│   │   ├── background.js
│   │   └── content.js
│   └── SharedRequestStore.swift      ◄─ نفس الملف
```

---

## دورة الاستخدام على iPhone

1. فعّل الإضافة: الإعدادات ← التطبيقات ← Safari ← الإضافات ← OD Translator ← اسمح بكل المواقع.
2. في أي صفحة، افتح popup الإضافة (أو أيقونتها) ← اضغط «ترجم الصفحة».
3. يظهر شريط أعلى الصفحة: «اضغط للمتابعة» ← يفتح التطبيق ← يعرض حوار تنزيل اللغة إن لزم ← يترجم.
4. عُد إلى Safari — خلال ثوانٍ تُستبدل النصوص بنسختها المترجمة (الاستقصاء كل 1.5 ثانية، مهلة 3 دقائق).

## ملاحظات هندسية صادقة

- **التطبيق يجب أن يكون حياً أثناء الترجمة** — المستخدم يفتحه عبر الـ banner فيبقى في المقدمة؛ النتائج تُحفظ في App Group فور اكتمالها حتى لو أغلقه، وعندئذ يلتقطها الاستقصاء لاحقاً عند أي poll جديد قبل المهلة.
- **الجلسة الواحدة لكل صفحة:** استدعِ `translations(from:)` بدفعات، وغيّر `Configuration` (أو `invalidate()`) فقط عند تغيّر اللغات — كل تغيير يعيد إنشاء الجلسة.
- **macOS:** نفس الملفات تعمل هناك بالمسار المباشر بدون فتح التطبيق (الفرع `#if os(macOS)` جاهز).
- نظّف سجلات الطلبات القديمة (`cleanup`) كي لا يتضخم App Group مع الاستخدام.
