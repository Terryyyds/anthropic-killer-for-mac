import Foundation
import CryptoKit

private struct Feed: Decodable {
    struct Logs: Decodable { let prefixes_ipv4, prefixes_ipv6: [String] }
    let logs: Logs
}

private func normalized(_ raw: [String], six: Bool) throws -> [String] {
    guard (1...128).contains(raw.count) else { throw Invalid.input }
    return try raw.map { try cidr($0, v6: six) }
}

// Only trust address blocks under Inbound. Never harvest CIDRs from surrounding prose.
func coreRanges(_ doc: String) throws -> [String] {
    var inbound: Int?, family: Bool?, fence: String?
    var blocks = [Bool: [String]]()
    for raw in doc.components(separatedBy: "\n") {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let delimiter = fence {
            if line == delimiter { fence = nil; family = nil }
            else if let six = family, !line.isEmpty { blocks[six, default: []].append(line) }
            continue
        }
        if line.hasPrefix("```") || line.hasPrefix("~~~") {
            fence = String(line.prefix(3))
            continue
        }
        let depth = line.prefix { $0 == "#" }.count
        guard depth > 0 else { continue }
        let name = line.dropFirst(depth).lowercased().split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn:"*: #"))
        if let level = inbound, depth <= level { break }
        if inbound == nil {
            if name == "inbound ip addresses" { inbound = depth }
        } else {
            family = nil
            for six in [false,true] {
                let title = six ? "ipv6" : "ipv4"
                if name == title || name == title+" addresses" {
                    guard blocks[six] == nil else { throw Invalid.input }
                    family = six
                }
            }
        }
    }
    guard fence == nil else { throw Invalid.input }
    return try normalized(blocks[false] ?? [], six:false) + normalized(blocks[true] ?? [], six:true)
}

func logRanges(_ raw: Data) throws -> [String] {
    let logs = try JSONDecoder().decode(Feed.self, from:raw).logs
    return try normalized(logs.prefixes_ipv4,six:false) + normalized(logs.prefixes_ipv6,six:true)
}

func merged(_ nets: [String]) -> String {
    let unique = Set(nets)
    return [false,true].map { six in
        unique.filter { $0.contains(":") == six }.sorted().joined(separator:", ")+"\n"
    }.joined()
}

private enum Change: Error { case review }
private func checked(_ new: [String], against old: [String], core: Bool) throws -> [String] {
    for six in [false,true] {
        let before = Set(old.filter { $0.contains(":") == six })
        let after = Set(new.filter { $0.contains(":") == six })
        // Count address space as well as entries, so one wide prefix cannot replace many hosts.
        func size(_ values: Set<String>) -> Double {
            values.reduce(0.0) { $0 + exp2(Double(six ? 128 : 32) - Double($1.split(separator:"/").last!)!) }
        }
        let cap = six ? (core ? exp2(83.0) : 65536.0) : (core ? 8192.0 : 1024.0)
        guard !after.isEmpty, size(after) <= cap, size(after) <= 2 * size(before),
              size(after) >= size(before)/2, after.count <= max(4, before.count*2),
              before.subtracting(after).count * 2 < before.count else { throw Change.review }
    }
    return Set(new).sorted()
}

private struct Supplement: Codable {
    struct Entry: Codable { let cidr, source, purpose, reviewBy: String }
    let schema, revision: Int
    let entries: [Entry]
}

private struct Snapshot: Codable {
    var core, logs: [String]
    var extra: Supplement?
    var checked, changed: Int?
    var report: [String]?
    var lastGood: [String:Int]?
    var legacy: [String]?
}

func verifySignature(key: Data, signature: Data, payload: Data) throws {
    let raw = String(decoding:key, as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
    guard let bytes=Data(base64Encoded:raw),
          try Curve25519.Signing.PublicKey(rawRepresentation:bytes).isValidSignature(signature, for:payload)
    else {throw Invalid.input}
}

private func dateParser() -> DateFormatter {
    let f=DateFormatter()
    f.locale=Locale(identifier:"en_US_POSIX")
    f.timeZone=TimeZone(secondsFromGMT:0)
    f.dateFormat="yyyy-MM-dd"
    return f
}

// A missing source keeps its own last verified data. Never cache unvalidated remote strings.
func plan(_ directory: String) throws {
    let dir=URL(fileURLWithPath:directory)
    let decoder=JSONDecoder(), fm=FileManager.default
    func read(_ name:String) throws -> Data { try Data(contentsOf:dir.appendingPathComponent(name)) }
    func local(_ name:String) throws -> Data { try Data(contentsOf:URL(fileURLWithPath:name)) }
    let active=try String(contentsOfFile:"ranges",encoding:.utf8)
    let fresh = !fm.fileExists(atPath:"feeds.json")
    var state=try decoder.decode(Snapshot.self,from:local(fresh ? "baseline.json":"feeds.json"))
    let now=Int(Date().timeIntervalSince1970)
    var good=state.lastGood ?? [:], issues=[String:String]()
    if fresh {
        // Legacy versions stored a single table without provenance. Preserve additions
        // until both original sources can be refreshed in the same run.
        let old=try active.split(whereSeparator:{ $0=="," || $0.isWhitespace }).map {
            try cidr(String($0), v6:$0.contains(":"))
        }
        state.legacy=Set(old).subtracting(state.core+state.logs).sorted()
        state.changed=(try fm.attributesOfItem(atPath:"ranges")[.modificationDate] as? Date).map {Int($0.timeIntervalSince1970)}
    }
    for name in ["Anthropic","Datadog US5"] {
        do {
            if name=="Anthropic" {
                let raw=try read("ip")
                guard let doc=String(data:raw, encoding:.utf8) else {throw Invalid.input}
                state.core=try checked(coreRanges(doc),against:state.core,core:true)
            } else {
                state.logs=try checked(logRanges(read("dd")),against:state.logs,core:false)
            }
            good[name]=now
        } catch Change.review {issues[name]="Review"}
          catch {issues[name]="Cached"}
    }
    if issues.isEmpty {state.legacy=nil}
    let dates=dateParser(), today=dates.string(from:Date())
    let supplemental="Supplementary"
    do {
        let raw=try read("supplementary.json")
        try verifySignature(key:local("public.key"),signature:read("supplementary.json.sig"),payload:raw)
        let list=try decoder.decode(Supplement.self,from:raw)
        guard list.schema==1, list.revision>0, list.entries.count<=64,
              list.revision >= (state.extra?.revision ?? 0) else {throw Change.review}
        if let previous=state.extra, previous.revision==list.revision {
            let encoder=JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            guard try encoder.encode(previous)==encoder.encode(list) else {throw Change.review}
        }
        for item in list.entries {
            let six=item.cidr.contains(":")
            guard (try? cidr(item.cidr,v6:six))==item.cidr, item.cidr.hasSuffix(six ? "/128":"/32"),
                  let url=URL(string:item.source), url.scheme=="https", url.host != nil,
                  !item.purpose.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  let date=dates.date(from:item.reviewBy), dates.string(from:date)==item.reviewBy
            else {throw Change.review}
        }
        state.extra=list
        good[supplemental]=now
    } catch Change.review {issues[supplemental]="Review"}
      catch {issues[supplemental]="Cached"}
    let entries=state.extra?.entries ?? []
    let extra=entries.filter { $0.reviewBy >= today }.map { $0.cidr }
    if extra.count != entries.count {issues[supplemental]="Expired"}
    let all=Set(state.core+state.logs+extra+(state.legacy ?? []))
    let output=merged(Array(all))
    if output != active {state.changed=now}
    state.checked=now
    state.lastGood=good
    var report=[String]()
    for (name,count) in [("Anthropic",state.core.count),("Datadog US5",state.logs.count),(supplemental,extra.count)] {
        var label=issues[name] ?? "Current"
        if issues[name]=="Cached" {
            if let last=good[name] {
                if now-last>172800 {label="Outdated"}
            } else {label="Unavailable"}
        }
        report.append("\(name): \(count) · \(label)")
    }
    if let legacy=state.legacy, !legacy.isEmpty { report.append("Legacy: \(legacy.count)") }
    let six=all.filter{$0.contains(":")}.count
    report.append("IPv4: \(all.count-six) · IPv6: \(six)")
    state.report=report
    try output.write(to:dir.appendingPathComponent("ranges"),atomically:true,encoding:.utf8)
    try JSONEncoder().encode(state).write(to:dir.appendingPathComponent("feeds.json"))
    if issues.values.contains("Review") || issues.values.contains("Expired") {print("Review needed")}
    else if !issues.isEmpty {
        let stale=issues.keys.contains {now-(good[$0] ?? 0)>172800}
        print(stale ? "Outdated":"Partial")
    }
}
