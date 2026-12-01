import SafariServices
import os.log

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private let service = TranslationService.shared
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        guard message["type"] as? String == "translateBatch", let chunks = message["chunks"] as? [String] else { reply(context, ["ok": false, "error": "bad request"]); return }
        Task { do { let out = try await service.translate(chunks: chunks, source: message["source"] as? String ?? "auto", target: message["target"] as? String ?? "ar"); reply(context, ["ok": true, "chunks": out]) } catch { os_log("Translation error: %@", "\(error)"); reply(context, ["ok": false, "error": "\(error)"]) } }
    }
    private func reply(_ context: NSExtensionContext, _ payload: [String: Any]) { let r=NSExtensionItem(); r.userInfo=[SFExtensionMessageKey:payload]; context.completeRequest(returningItems:[r]) }
}
