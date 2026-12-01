import SafariServices
import os.log

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item=context.inputItems.first as? NSExtensionItem
        let m=item?.userInfo?[SFExtensionMessageKey] as? [String:Any] ?? [:]
        switch m["type"] as? String { case "startTranslation": start(m,context); case "pollResult": poll(m,context); default: reply(context,["mode":"error","error":"unknown type"]) }
    }
    private func start(_ m:[String:Any],_ c:NSExtensionContext) {
        guard let id=m["id"] as? String,let chunks=m["chunks"] as? [String] else { reply(c,["mode":"error","error":"bad request"]);return }
        #if os(macOS)
        Task { do { let r=try await TranslationService.shared.translate(chunks:chunks,source:m["source"] as? String ?? "auto",target:m["target"] as? String ?? "ar");reply(c,["mode":"direct","chunks":r]) } catch { reply(c,["mode":"error","error":"\(error)"]) } }
        #else
        SharedRequestStore().savePending(id:id,chunks:chunks,source:m["source"] as? String ?? "auto",target:m["target"] as? String ?? "ar");reply(c,["mode":"handoff"])
        #endif
    }
    private func poll(_ m:[String:Any],_ c:NSExtensionContext) { guard let id=m["id"] as? String else {reply(c,["done":false]);return};if let r=SharedRequestStore().readResult(id:id){reply(c,["done":true,"chunks":r])}else{reply(c,["done":false])} }
    private func reply(_ c:NSExtensionContext,_ p:[String:Any]) { let r=NSExtensionItem();r.userInfo=[SFExtensionMessageKey:p];c.completeRequest(returningItems:[r]) }
}
