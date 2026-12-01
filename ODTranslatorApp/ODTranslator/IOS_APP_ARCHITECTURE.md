# تطبيق iOS مستقل: مترجم Apple On-Device

## الفكرة والحدود أولاً

تطبيق iOS مستقل لا يستطيع قراءة محتوى صفحة Safari مباشرة (عزل النظام يمنع أي تطبيق من ذلك). لذا يعمل التطبيق على النصوص عبر ثلاث بوابات:

1. **إدخال يدوي** — كتابة/لصق نص في التطبيق.
2. **مشاركة من Safari** — Highlight نص في الصفحة ← مشاركة ← «OD Translator» (Share Extension).
3. **زر «ترجم ما في الحافظة»** — يلتقط آخر نص منسوخ.

المحرك هو إطار `Translation` من Apple — نفس محرك تطبيق «ترجمة»، ونفس النماذج المشتركة نظامياً. النسخة الكاملة للترجمة الفورية لصفحات كاملة تبقى إضافة Safari (المشروع السابق)؛ يمكنك دمج الاثنين في تطبيق واحد وسأشير لموضع الدمج.

**المتطلبات:** Xcode 16+، iPhone بنظام iOS 18+.

---

## الخطوة 1: إنشاء المشروع

Xcode ← File ← New ← Project ← **iOS App** (SwiftUI، اسم `ODTranslator`).

Targets مطلوبة:
- `ODTranslator` (التطبيق الرئيسي)
- `ODTranslatorShare` — File ← New ← Target ← **Share Extension** (للإرسال من Safari)
- *(اختياري)* target إضافة Safari من المشروع السابق لتغطية ترجمة الصفحات كاملة.

فعّل **App Groups** لجميع الـ Targets بنفس المجموعة: `group.com.yourname.odtranslator`.

---

## الخطوة 2: ODTranslatorApp.swift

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

---

## الخطوة 3: TranslationEngine.swift — منطق الترجمة والحالات

```swift
import SwiftUI
import Translation
import NaturalLanguage

enum EngineStatus: Equatable {
    case idle
    case translating
    case done
    case needsDownload(source: String, target: String)
    case unsupportedPair(source: String, target: String)
    case error(String)
}

@Observable
final class TranslationEngine {
    var status: EngineStatus = .idle
    var input: String = ""
    var output: String = ""

    // الإعدادات تُحفظ مشتركة مع الـ Share Extension عبر App Group
    private let defaults = UserDefaults(suiteName: "group.com.yourname.odtranslator")

    var targetLanguage: String {
        get { defaults?.string(forKey: "target") ?? "ar" }
        set { defaults?.set(newValue, forKey: "target") }
    }

    var sourceLanguage: String {
        get { defaults?.string(forKey: "source") ?? "auto" }
        set { defaults?.set(newValue, forKey: "source") }
    }

    /// فحص توفّر الزوج اللغوي قبل البدء
    static func availability(source: String?, target: String) -> LanguageAvailability.Status {
        let availability = LanguageAvailability()
        let src = source.map { Locale.Language(identifier: $0) }
        return availability.status(src, to: Locale.Language(identifier: target))
    }

    func configuration() -> TranslationSession.Configuration {
        if sourceLanguage == "auto" {
            // source = nil → اكتشاف آلي على مستوى النظام (نفس آلية Apple)
            return TranslationSession.Configuration(target: .init(identifier: targetLanguage))
        }
        return TranslationSession.Configuration(
            source: .init(identifier: sourceLanguage),
            target: .init(identifier: targetLanguage)
        )
    }

    /// الترجمة إلى مصفوفة أسطر (تُترجم كل أسطر النص دفعة واحدة)
    func linesToTranslate() -> [String] {
        input
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// نسخة العرض: كل النص مرة واحدة أبسط وأدق لمخرجات متطابقة
    func singleRequestText() -> String { input }
}
```

---

## الخطوة 4: ContentView.swift — الواجهة الكاملة

```swift
import SwiftUI
import Translation
import NaturalLanguage

struct ContentView: View {
    @State private var engine = TranslationEngine()
    @State private var sessionConfig: TranslationSession.Configuration?
    @State private var detectedSource: String = "—"
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // ── إدخال النص ──
                TextEditor(text: $engine.input)
                    .focused($inputFocused)
                    .frame(minHeight: 120)
                    .padding(8)
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .bottomTrailing) {
                        Text("اكتشاف آلي: \(detectedSource)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(6)
                    }

                HStack {
                    Button {
                        UIPasteboard.general.string.map { engine.input = $0 }
                    } label: {
                        Label("لصق", systemImage: "doc.on.doc")
                    }
                    Button {
                        Task { await pasteAndTranslateFromClipboard() }
                    } label: {
                        Label("ترجم الحافظة", systemImage: "globe")
                    }
                    Spacer()
                    Button("مسح") {
                        engine.input = ""
                        engine.output = ""
                        engine.status = .idle
                    }
                }
                .buttonStyle(.bordered)

                // ── اختيار اللغات ──
                LanguageBar(engine: engine) {
                    // تغيير اللغة يبطل الجلسة الحالية
                    sessionConfig?.invalidate()
                    sessionConfig = engine.configuration()
                }

                // ── زر الترجمة ──
                Button {
                    sessionConfig = engine.configuration()
                } label: {
                    Label("ترجم", systemImage: "arrow.left.arrow.right")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(engine.input.trimmingCharacters(in: .whitespaces).isEmpty)

                // ── النتيجة ──
                Group {
                    switch engine.status {
                    case .idle:
                        Text("أدخل نصاً أو شاركه من Safari")
                            .foregroundStyle(.secondary)
                    case .translating:
                        ProgressView("جارٍ الترجمة on-device…")
                    case .needsDownload(let s, let t):
                        Label("يلزم تنزيل حزمة اللغة \(s) → \(t). اضغط ترجمة مجدداً ووافق على التنزيل.", systemImage: "icloud.and.arrow.down")
                            .font(.footnote)
                    case .unsupportedPair(let s, let t):
                        Label("زوج اللغات \(s) → \(t) غير مدعوم على الجهاز.", systemImage: "xmark.octagon")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    case .error(let msg):
                        Text(msg).font(.footnote).foregroundStyle(.red)
                    case .done:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !engine.output.isEmpty {
                    ScrollView {
                        Text(engine.output)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(12)
                            .background(.quaternary.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                Spacer()
            }
            .padding()
            .navigationTitle("OD Translator")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await predownload() }
                    } label: {
                        Label("تنزيل اللغات مسبقاً", systemImage: "arrow.down.circle")
                    }
                }
            }
            // ── ربط جلسة الترجمة ──
            .translationTask(sessionConfig) { session in
                await translate(with: session)
            }
            // ── استقبال النص من Share Extension ──
            .onAppear(perform: readSharedText)
            .onChange(of: scenePhase) { _, _ in readSharedText() }
        }
    }

    // MARK: - منطق الترجمة

    private func translate(with session: TranslationSession) async {
        let text = engine.singleRequestText()
        guard !text.isEmpty else { return }
        engine.status = .translating
        do {
            let response = try await session.translate(text)
            engine.output = response.targetText
            engine.status = .done
            if let lang = response.sourceLanguage {
                detectedSource = Locale.current.localizedString(forLanguageCode: lang.languageCode ?? "") ?? lang.languageCode?.identifier ?? "?"
            }
        } catch {
            engine.status = .error("خطأ: \(error.localizedDescription)")
        }
    }

    private func pasteAndTranslateFromClipboard() async {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        engine.input = text
        detectPreview(text)
        sessionConfig = engine.configuration()
    }

    /// اكتشاف معاينة فوري (عرض فقط) عبر NLLanguageRecognizer
    private func detectPreview(_ text: String) {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        if let lang = recognizer.dominantLanguage {
            detectedSource = Locale.current.localizedString(forLanguageCode: lang.rawValue) ?? lang.rawValue
        }
    }

    /// تنزيل الأزواج اللغوية مسبقاً دون ترجمة (للاستخدام دون اتصال)
    private func predownload() async {
        // prepareTranslation يعمل عبر تكوين غير nil؛ سيظهر حوار إذن التنزيل
        sessionConfig = engine.configuration()
        engine.status = .idle
        // بعد منح الإذن تكون الحزمة متاحة دون اتصال للجلسات القادمة
    }

    /// قراءة النص المشترك من الـ Share Extension (App Group)
    private func readSharedText() {
        let defaults = UserDefaults(suiteName: "group.com.yourname.odtranslator")
        if let shared = defaults?.string(forKey: "sharedText"), !shared.isEmpty {
            engine.input = shared
            detectPreview(shared)
            defaults?.removeObject(forKey: "sharedText")
            sessionConfig = engine.configuration()
        }
    }
}

// MARK: - شريط اللغات

struct LanguageBar: View {
    let engine: TranslationEngine
    let onChange: () -> Void

    private let languages: [(code: String, name: String)] = [
        ("ar", "العربية"), ("en", "English"), ("fr", "Français"),
        ("es", "Español"), ("de", "Deutsch"), ("it", "Italiano"),
        ("pt", "Português"), ("ru", "Русский"), ("tr", "Türkçe"),
        ("zh", "中文"), ("ja", "日本語"), ("ko", "한국어"),
        ("hi", "हिन्दी"), ("ur", "اردو")
    ]

    var body: some View {
        HStack {
            Picker("من", selection: Binding(
                get: { engine.sourceLanguage },
                set: { engine.sourceLanguage = $0; onChange() })) {
                Text("اكتشاف آلي").tag("auto")
                ForEach(languages, id: \.code) { Text($0.name).tag($0.code) }
            }
            Image(systemName: "arrow.right")
            Picker("إلى", selection: Binding(
                get: { engine.targetLanguage },
                set: { engine.targetLanguage = $0; onChange() })) {
                ForEach(languages.filter { $0.code != "ar" || engine.sourceLanguage != "ar" },
                        id: \.code) { Text($0.name).tag($0.code) }
            }
        }
        .pickerStyle(.menu)
    }
}
```

---

## الخطوة 5: Share Extension — المشاركة من Safari

**Info.plist** للـ target `ODTranslatorShare` (تأكد من `NSExtensionActivationRule` لدعم النص):

```xml
<key>NSExtension</key>
<dict>
  <key>NSExtensionAttributes</key>
  <dict>
    <key>NSExtensionActivationRule</key>
    <dict>
      <key>NSExtensionActivationSupportsText</key>
      <true/>
      <key>NSExtensionActivationSupportsWebURLWithMaxCount</key>
      <integer>1</integer>
    </dict>
  </dict>
  <key>NSExtensionMainStoryboard</key>
  <string>MainInterface</string>
  <key>NSExtensionPointIdentifier</key>
  <string>com.apple.share-services</string>
</dict>
```

**ShareViewController.swift:**

```swift
import Social
import UIKit
import UniformTypeIdentifiers

class ShareViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        extractText { [weak self] text in
            guard let self, let text, !text.isEmpty else {
                self?.complete()
                return
            }
            // حفظ في App Group ليلتقطه التطبيق عند فتحه
            if let defaults = UserDefaults(suiteName: "group.com.yourname.odtranslator") {
                defaults.set(text, forKey: "sharedText")
            }
            // إن كان النص URL فقط (مشاركة صفحة)، خزّنه أيضاً للمرجع
            self.complete()
        }
    }

    private func extractText(_ done: @escaping (String?) -> Void) {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            done(nil); return
        }
        var texts: [String] = []
        let group = DispatchGroup()

        for item in items {
            for provider in item.attachments ?? [] where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { value, _ in
                    if let s = value as? String { texts.append(s) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { done(texts.joined(separator: "\n")) }
    }

    private func complete() {
        // افتح التطبيق تلقائياً ليترجم النص (بإكمال الاستخدام دون واجهة)
        let openURL = NSExtensionItem()
        // التطبيق يستقبل النص من App Group ويترجم فور الظهور
        extensionContext?.completeRequest(returningItems: [openURL], completionHandler: nil)
    }
}
```

> **لفتح التطبيق تلقائياً بعد المشاركة:** أضف Custom URL Scheme للتطبيق (مثل `odtranslator://`) وانتقل إليه من الـ Share Extension عبر كائن افتح — أو الأبسط: يظهر أيقونة التطبيق في تلميح النظام فوراً بعد الإكمال، ويترجم عند الفتح لأن `ContentView` يقرأ `sharedText` في `onAppear`.

---

## الخطوة 6: ترجمة فورية بصف واحد (بديل بسيط)

لكل نص تظهره في التطبيق، يمكنك استبدال كل منطق الجلسة بسطر واحد يعرض نافذة Apple للترجمة مع مبدّل لغة مدمج:

```swift
.translationPresentation(isPresented: $showSheet, text: engine.input) { translated in
    engine.output = translated
}
```

هذا يستخدم واجهة Apple الجاهزة — أسرع تنفيذاً وأقل تحكماً. استخدم النسخة المرنة أعلاه إن أردت تحكم كامل بلغة المصدر/الهدف.

---

## هيكل المشروع النهائي

```
ODTranslator/
├── ODTranslator/            (التطبيق الرئيسي)
│   ├── ODTranslatorApp.swift
│   ├── ContentView.swift
│   └── TranslationEngine.swift
├── ODTranslatorShare/       (Share Extension)
│   ├── ShareViewController.swift
│   └── Info.plist           (activation rule للنص)
└── (اختياري) Safari Extension من المشروع السابق
```

## اختبار سريع

1. Build على جهاز iPhone حقيقي (المحاكي قد لا يوفر نماذج الترجمة).
2. ترجمة أول نص إلى لغة غير مثبتة ← وافق على التنزيل؛ من بعدها تعمل دون اتصال.
3. من Safari: حدّد نصاً ← مشاركة ← OD Translator ← افتح التطبيق ← النص يظهر مترجماً.
4. إعدادات iOS ← عام ← اللغة والمنطقة: تحقق من حزم الترجمة المثبتة — هذا فعلياً مخزون «لغات Apple on-device» الذي يشاركه التطبيق وتطبيق «ترجمة».

## ملاحظات دقيقة

- `LanguageAvailability.status(_:to:)` يعيد `.installed` / `.supported` (يحتاج تنزيلاً) / `.unsupported` — استخدمه لعرض حالات زوج اللغات قبل الترجمة بدل فشل الجلسة.
- كشف اللغة الافتراضي في `TranslationSession` يختلف عن `NLLanguageRecognizer`؛ الأول مضبوط للترجمة، والثاني أسرع للمعاينة الفورية أثناء الكتابة. الاثنان مستخدمان هنا لذاك الغرض.
- المصفوفة `languages` مرآة للغات مدعومة معروفة — إطار Translation يدعم لغات أكثر وقد يتوسع، فلا تعتبرها حصرية.
