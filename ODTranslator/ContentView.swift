import SwiftUI
import Translation
import NaturalLanguage

@Observable
final class TranslationEngine {
    enum Status: Equatable { case idle, translating, done, error(String) }
    var status: Status = .idle
    var input = ""
    var output = ""
    private let defaults = UserDefaults(suiteName: "group.com.yourname.odtranslator")
    var targetLanguage: String { get { defaults?.string(forKey: "target") ?? "ar" } set { defaults?.set(newValue, forKey: "target") } }
    var sourceLanguage: String { get { defaults?.string(forKey: "source") ?? "auto" } set { defaults?.set(newValue, forKey: "source") } }
    func configuration() -> TranslationSession.Configuration {
        if sourceLanguage == "auto" { return .init(target: .init(identifier: targetLanguage)) }
        return .init(source: .init(identifier: sourceLanguage), target: .init(identifier: targetLanguage))
    }
}

struct ContentView: View {
    @State private var engine = TranslationEngine()
    @State private var config: TranslationSession.Configuration?
    var body: some View {
        NavigationStack { VStack(spacing: 16) {
            TextEditor(text: $engine.input).frame(minHeight: 160).padding(8)
            HStack { Button("لصق") { engine.input = UIPasteboard.general.string ?? "" }; Spacer(); Button("مسح") { engine.input = ""; engine.output = "" } }
            Button("ترجم") { config = engine.configuration() }.buttonStyle(.borderedProminent).disabled(engine.input.isEmpty)
            switch engine.status { case .translating: ProgressView("جارٍ الترجمة on-device…"); case .error(let e): Text(e).foregroundStyle(.red); default: EmptyView() }
            if !engine.output.isEmpty { ScrollView { Text(engine.output).frame(maxWidth: .infinity, alignment: .leading).padding() } }
            Spacer()
        }.padding().navigationTitle("OD Translator").translationTask(config) { session in
            guard !engine.input.isEmpty else { return }; engine.status = .translating
            do { engine.output = try await session.translate(engine.input).targetText; engine.status = .done }
            catch { engine.status = .error(error.localizedDescription) }
        }}
    }
}
