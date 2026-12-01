import Foundation

struct SharedRequestStore {
    static let suite = "group.com.yourname.odtranslator"
    private var defaults: UserDefaults? { UserDefaults(suiteName: Self.suite) }
    func savePending(id: String, chunks: [String], source: String, target: String) { defaults?.set(["chunks":chunks,"source":source,"target":target,"status":"pending","createdAt":Date().timeIntervalSince1970], forKey:"req_\(id)") }
    func readPending(id: String) -> [String: Any]? { defaults?.dictionary(forKey:"req_\(id)") }
    func saveResult(id: String, chunks: [String]) { guard var r=readPending(id:id) else{return};r["result"]=chunks;r["status"]="done";defaults?.set(r,forKey:"req_\(id)") }
    func readResult(id: String) -> [String]? { guard let r=readPending(id:id),r["status"] as? String == "done" else{return nil};return r["result"] as? [String] }
    func cleanup(olderThan seconds: TimeInterval = 600) { for (k,v) in defaults?.dictionaryRepresentation() ?? [:] where k.hasPrefix("req_") { let t=(v as? [String:Any])?["createdAt"] as? TimeInterval ?? 0;if Date().timeIntervalSince1970-t > seconds { defaults?.removeObject(forKey:k) } } }
}
