import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        extractText { [weak self] text in
            if let text, !text.isEmpty {
                UserDefaults(suiteName: "group.com.yourname.odtranslator")?.set(text, forKey: "sharedText")
            }
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
    private func extractText(_ done: @escaping (String?) -> Void) {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?.flatMap { $0.attachments ?? [] } ?? []
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.text.identifier) }
        let group = DispatchGroup(); var texts = [String]()
        for provider in matching { group.enter(); provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { value, _ in
            if let value = value as? String { texts.append(value) }; group.leave()
        }}
        group.notify(queue: .main) { done(texts.joined(separator: "\n")) }
    }
}
