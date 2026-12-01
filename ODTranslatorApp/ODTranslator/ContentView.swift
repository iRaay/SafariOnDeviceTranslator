import SwiftUI
import Translation
import Observation

@MainActor
@Observable
final class TranslationEngine {
    enum Status: Equatable { case idle, translating, done, error(String) }

    var status: Status = .idle
    var input = ""
    var output = ""
    var sourceLanguage = "auto"
    var targetLanguage = "ar"

    private let defaults = UserDefaults(suiteName: "group.com.yourname.odtranslator")

    init() {
        sourceLanguage = defaults?.string(forKey: "source") ?? "auto"
        targetLanguage = defaults?.string(forKey: "target") ?? "ar"
    }

    func saveLanguages() {
        defaults?.set(sourceLanguage, forKey: "source")
        defaults?.set(targetLanguage, forKey: "target")
    }

    func swapLanguages() {
        guard sourceLanguage != "auto" else { return }
        let previousSource = sourceLanguage
        sourceLanguage = targetLanguage
        targetLanguage = previousSource
        saveLanguages()
    }

    func configuration() -> TranslationSession.Configuration {
        if sourceLanguage == "auto" {
            return .init(target: .init(identifier: targetLanguage))
        }
        return .init(source: .init(identifier: sourceLanguage), target: .init(identifier: targetLanguage))
    }
}

struct ContentView: View {
    @State private var engine = TranslationEngine()
    @State private var sessionConfiguration: TranslationSession.Configuration?
    @State private var isShowingSettings = false
    @FocusState private var inputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let languages = [
        ("auto", "اكتشاف تلقائي"), ("ar", "العربية"), ("en", "English"),
        ("fr", "Français"), ("es", "Español"), ("de", "Deutsch"),
        ("it", "Italiano"), ("tr", "Türkçe"), ("ja", "日本語"),
        ("zh", "中文"), ("ko", "한국어")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    languagePicker
                    inputCard
                    translateButton
                    resultCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isShowingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("الإعدادات")
                }
            }
            .sheet(isPresented: $isShowingSettings) { SettingsView(engine: engine, languages: languages) }
            .translationTask(sessionConfiguration) { session in await translate(using: session) }
            .onAppear { inputFocused = false }
        }
        .tint(.indigo)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("على الجهاز", systemImage: "checkmark.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.indigo)
            Text("ترجم بخصوصية")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("ترجمة محلية سريعة دون إرسال نصوصك إلى خادم خارجي.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var languagePicker: some View {
        HStack(spacing: 10) {
            LanguageMenu(title: "من", selection: $engine.sourceLanguage, languages: languages)
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                    engine.swapLanguages()
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.footnote.weight(.bold))
                    .frame(width: 44, height: 44)
                    .background(.background, in: Circle())
            }
            .disabled(engine.sourceLanguage == "auto")
            .accessibilityLabel("تبديل اللغات")
            LanguageMenu(title: "إلى", selection: $engine.targetLanguage, languages: languages.filter { $0.0 != "auto" })
        }
        .onChange(of: engine.sourceLanguage) { _, _ in engine.saveLanguages() }
        .onChange(of: engine.targetLanguage) { _, _ in engine.saveLanguages() }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("النص الأصلي", systemImage: "text.alignright")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button { engine.input = UIPasteboard.general.string ?? "" } label: {
                    Label("لصق", systemImage: "doc.on.clipboard")
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.borderless)
                .accessibilityHint("يلصق النص الموجود في الحافظة")
            }
            TextEditor(text: $engine.input)
                .focused($inputFocused)
                .frame(minHeight: 145)
                .scrollContentBackground(.hidden)
                .overlay(alignment: .topLeading) {
                    if engine.input.isEmpty {
                        Text("اكتب أو الصق النص هنا…")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                }
            HStack {
                Text("\(engine.input.count) حرف")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !engine.input.isEmpty {
                    Button("مسح") { withAnimation { engine.input = ""; engine.output = ""; engine.status = .idle } }
                        .font(.caption.weight(.medium))
                }
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 18, y: 8)
    }

    private var translateButton: some View {
        Button {
            inputFocused = false
            sessionConfiguration = engine.configuration()
        } label: {
            Label("ترجم الآن", systemImage: "sparkles")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
        }
        .buttonStyle(.borderedProminent)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .disabled(engine.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || engine.status == .translating)
        .sensoryFeedback(.impact, trigger: engine.status == .translating)
    }

    @ViewBuilder private var resultCard: some View {
        if case .translating = engine.status {
            ProgressView("جارٍ الترجمة محلياً…")
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(28)
        } else if !engine.output.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("الترجمة", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                    Spacer()
                    Button { UIPasteboard.general.string = engine.output } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .accessibilityLabel("نسخ الترجمة")
                }
                Text(engine.output)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        } else if case .error(let message) = engine.status {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private func translate(using session: TranslationSession) async {
        engine.status = .translating
        do {
            engine.output = try await session.translate(engine.input).targetText
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.9)) { engine.status = .done }
        } catch {
            engine.status = .error(error.localizedDescription)
        }
    }
}

private struct LanguageMenu: View {
    let title: String
    @Binding var selection: String
    let languages: [(String, String)]

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(languages.first(where: { $0.0 == selection })?.1 ?? selection)
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .accessibilityLabel("لغة \(title)")
    }
}

private struct SettingsView: View {
    let engine: TranslationEngine
    let languages: [(String, String)]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("اللغات الافتراضية") {
                    Picker("من", selection: Binding(get: { engine.sourceLanguage }, set: { engine.sourceLanguage = $0; engine.saveLanguages() })) {
                        ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    Picker("إلى", selection: Binding(get: { engine.targetLanguage }, set: { engine.targetLanguage = $0; engine.saveLanguages() })) {
                        ForEach(languages.filter { $0.0 != "auto" }, id: \.0) { Text($0.1).tag($0.0) }
                    }
                }
                Section { Label("تتم الترجمة باستخدام Apple Translation على جهازك.", systemImage: "lock.shield.fill")
                    .font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("الإعدادات")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("تم") { dismiss() } } }
        }
    }
}
