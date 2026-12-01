import SwiftUI
import Translation

@Observable final class PendingRequestHandler {
    var activeId: String?
    var pendingChunks = [String]()
    var status = ""
    private let store = SharedRequestStore()
    func begin(id: String) { guard let r=store.readPending(id:id),r["status"] as? String == "pending" else{return};activeId=id;pendingChunks=r["chunks"] as? [String] ?? [];status="جارٍ الترجمة…" }
    func configuration(source: String, target: String) -> TranslationSession.Configuration { source == "auto" ? .init(target:.init(identifier:target)) : .init(source:.init(identifier:source),target:.init(identifier:target)) }
    func translate(with session: TranslationSession) async { guard let id=activeId else{return};do{let rs=try await session.translations(from:pendingChunks.map{TranslationSession.Request(sourceText:$0)});let out=rs.map{if case let .success(x)=$0.result{return x.targetText};return "[untranslated]"};store.saveResult(id:id,chunks:out);status="تم — عُد إلى Safari"}catch{status="خطأ: \(error.localizedDescription)"};activeId=nil }
}
