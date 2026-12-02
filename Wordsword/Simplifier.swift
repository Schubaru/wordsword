import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns dictionary wording into the wordsword voice (see ~/.claude/skills/wordsword):
/// one plain sentence, no jargon, never defines the word with itself.
/// Uses Apple's on-device model when the toolchain/device has it; otherwise honest heuristics.
enum Simplifier {
    /// The headline is the model's plain, 10th-grade rewrite of the dictionary's first sense, checked
    /// by `passes`: the model once turned cleft's "An opening, fissure, or V-shaped indentation…" into
    /// "A crack is an opening…" — it defined the synonym. Without the model (or a failed check) the
    /// dictionary's own wording, tidied, is the headline.
    static func simplify(_ d: Definition) async -> String {
        await plainRewrite(d) ?? heuristic(d.senses.first ?? "")
    }

    /// Just the model's rewrite, or nil — for showing the dictionary line first and swapping this in.
    static func plainRewrite(_ d: Definition) async -> String? {
        guard let sense = d.senses.first, !sense.isEmpty,
              let s = await ask("Rewrite this dictionary definition of \"\(d.word)\" (\(d.partOfSpeech)) as ONE plain-English sentence at a 10th-grade reading level, so it clicks instantly. Start with the meaning itself, not with another word followed by \"is\". Do not use the word itself. Reply with only the sentence.\n\nDefinition: \(sense)"),
              passes(s, for: d.word) else { return nil }
        return s
    }

    /// A model one-liner we'll show: one short sentence about this word. Not one that names another
    /// word as its subject ("A crack is…"), says the word itself, or talks about the request.
    static func passes(_ s: String, for word: String) -> Bool {
        let lower = s.lowercased()
        guard (8...160).contains(s.count),
              !lower.split(whereSeparator: { !$0.isLetter }).contains(Substring(word)),
              !lower.hasPrefix("here"), !lower.hasPrefix("sure") else { return false }
        if let m = lower.firstMatch(of: #/^(?:(?:a|an|the)\s+)?([a-z-]+)\s+(?:is|are|means|refers)\b/#),
           !["it", "this", "that", "someone", "something", "anyone", "anything", "when", "what"].contains(String(m.1)) { return false }
        return true
    }

    #if DEBUG
    static func selfCheck() {
        assert(!passes("A crack is an opening or indentation that is made by splitting or cracking.", for: "cleft"))
        assert(!passes("Cleft means split in two.", for: "cleft"))
        assert(passes("A long, narrow opening made by splitting something.", for: "cleft"))
        assert(passes("It means feeling hopeful that things will go well.", for: "sanguine"))
        assert(tidy("Sure! Here's a sentence using \"sanguine\": \"She stayed sanguine.\"") == "She stayed sanguine.")
        assert(tidy("here's a different way to explain 'cleft': A split.") == "A split.")
        assert(tidy("This term is used to describe something very thin.") == "Something very thin.")
        assert(uses("Her hopes stayed sanguine.", "sanguine") && uses("She was happier.", "happy") && !uses("A split.", "cleft"))
        let gossamer = Definition(word: "gossamer", partOfSpeech: "noun", senses: ["Anything delicate, light and flimsy."], synonyms: [])
        assert(examples(gossamer).first == "Gossamer shading through his playing.")
        let sanguine = Definition(word: "sanguine", partOfSpeech: "adjective", senses: ["Anticipating the best; optimistic"], synonyms: [])
        assert(examples(sanguine).isEmpty)   // WordNet's only example is the complexion sense
    }
    #endif

    /// Not a simpler version — a different way in. Each tap takes a new angle; once they're used up,
    /// the dictionary's own wording, then round again.
    static func explainDifferently(_ d: Definition, tried: Int) async -> String {
        let sense = d.senses.first ?? ""
        let dictionary = "Here's how the dictionary puts it: " + sense
        let gloss = await Dictionary.rarestGloss(in: keyWords(sense, skipping: d.word))
        if modelReady {
            let i = tried % (lenses.count + 1)
            if i == lenses.count { return dictionary }
            // The small on-device model invents facts when pushed for an analogy; hand it the hard word's meaning.
            let fact = gloss.map { "\nFor reference, \"\($0.word)\" means: \($0.sense)" } ?? ""
            if let s = await ask("""
                Someone read this definition of "\(d.word)" (\(d.partOfSpeech)) and it didn't click: "\(sense)"\(fact)
                Explain it again through \(lenses[i]). Don't just reword or shorten the definition; give them a new way in. \
                Stay accurate: if a comparison would be a stretch, use a plain real example instead. \
                End by making clear what "\(d.word)" means. \
                Two or three short sentences in plain words. Reply with only the explanation.
                """), uses(s, d.word) { return firstSentences(s, 3) }
        }
        var angles: [String] = []
        if let r = rephrase(sense) { angles.append(r) }
        if let g = gloss {
            angles.append("It hinges on “\(g.word)”, which means \(g.sense.prefix(1).lowercased() + g.sense.dropFirst())")
        }
        angles += d.senses.dropFirst().map { "It can also mean: " + heuristic($0) }
        if !d.synonyms.isEmpty { angles.append("It sits close to \(d.synonyms.prefix(3).joined(separator: ", ")).") }
        let i = tried % (angles.count + 1)
        return i < angles.count ? angles[i] : dictionary
    }

    /// What the model looks through on each tap, in order. Concrete first: the on-device model
    /// is most accurate grounded in a real situation and loosest with analogies.
    private static let lenses = [
        "where someone would actually run into it in real life",
        "a two-sentence scene where the word comes up naturally",
        "what it is not: its opposite, or a word it's easily confused with",
        "where the word comes from, if that makes the meaning click",
        "an everyday comparison",
    ]

    /// Dictionary formulas, said the way a person would.
    private static let formulas = [
        ("of or pertaining to ", "It describes anything to do with "), ("of or relating to ", "It describes anything to do with "),
        ("pertaining to ", "It describes anything to do with "), ("relating to ", "It describes anything to do with "),
        ("the act or process of ", "It's the name for "), ("the act of ", "It's the name for "),
        ("the state of being ", "It's what it's like to be "), ("the quality of being ", "It's what it's like to be "),
        ("the condition of being ", "It's what it's like to be "),
        ("one who ", "It's someone who "), ("a person who ", "It's someone who "),
        ("characterized by ", "It describes something marked by "), ("having ", "It describes something with "),
        ("to cause to ", "It means making something "),
    ]

    private static func rephrase(_ sense: String) -> String? {
        let s = sense.trimmingCharacters(in: .whitespaces)
        guard let (from, to) = formulas.first(where: { s.lowercased().hasPrefix($0.0) }) else { return nil }
        return to + s.dropFirst(from.count).trimmingCharacters(in: CharacterSet(charactersIn: " .")) + "."
    }

    private static let filler: Set<String> = ["pertaining", "relating", "especially", "something", "someone", "having",
        "being", "which", "that", "with", "from", "into", "than", "their", "other", "more", "about", "very", "such", "used"]

    /// The on-device model ignores length limits and "no markdown", and opens with "Sure!" or a
    /// "Scene:" label — tidy all of that here.
    private static func firstSentences(_ raw: String, _ n: Int) -> String {
        var s = raw.replacingOccurrences(of: "*", with: "")
        for filler in [#"^\s*(Sure|Of course|Okay|OK)[!.,]\s*"#, #"^\s*[A-Z][a-z]+:\s+"#] {
            s = s.replacingOccurrences(of: filler, with: "", options: .regularExpression)
        }
        var out: [String] = []
        s.enumerateSubstrings(in: s.startIndex..., options: .bySentences) { sub, _, _, stop in
            if let sub { out.append(sub.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if out.count == n { stop = true }
        }
        return out.isEmpty ? s : out.joined(separator: " ")
    }

    /// The content words of a definition, for finding the one that's doing the heavy lifting.
    private static func keyWords(_ sense: String, skipping word: String) -> [String] {
        let ws = sense.lowercased().split { !$0.isLetter }.map(String.init)
        return Array(ws.filter { $0.count >= 4 && $0 != word && !filler.contains($0) }.prefix(5))
    }

    /// A fresh sentence from the model, or nil when it's unavailable or doesn't really use the word.
    /// A made-up template ("It was so sanguine that everyone noticed") misuses more words than it helps.
    static func modelSentence(_ d: Definition) async -> String? {
        let reply = await ask("Write one natural, modern example sentence using the word \"\(d.word)\" as a \(d.partOfSpeech), in the sense \"\(d.senses.first ?? "")\", the kind you'd find in a novel. Reply with only the sentence.")
        guard let s = reply, uses(s, d.word) else { return nil }
        return firstSentences(s, 1)
    }

    /// The last resort, for a phone without the model and a word without an example: wordsword's own
    /// server (server/api/sentence.js) writes one. Only the word, its part of speech and the dictionary's
    /// sense are sent. Nil when offline, slow, or the reply doesn't use the word.
    static func serverSentence(_ d: Definition) async -> String? {
        var u = URLComponents(string: "https://wordsword-api.vercel.app/api/sentence")!
        u.queryItems = [.init(name: "word", value: d.word.lowercased()), .init(name: "pos", value: d.partOfSpeech),
                        .init(name: "sense", value: String((d.senses.first ?? "").prefix(300)))]
        var req = URLRequest(url: u.url!, timeoutInterval: 8)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        struct Reply: Decodable { let sentence: String }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let s = try? JSONDecoder().decode(Reply.self, from: data).sentence, uses(s, d.word) else { return nil }
        return firstSentences(tidy(s), 1)
    }

    /// Real usage from the dictionary and WordNet, for this word and the sense on screen, best first.
    /// WordNet's examples belong to a sense, so one for another sense (sanguine's "a fresh and sanguine
    /// complexion" under "optimistic") is left out rather than shown wrong.
    static func examples(_ d: Definition) -> [String] {
        let sense = stems(d.senses.first ?? "")
        var out = d.example.map { [$0] } ?? []
        // Same meaning in another part of speech still shows the word in use ("gossamer shading" for the
        // noun sense "anything delicate, light"), so it counts, after the same part of speech.
        out += WordNetExamples.lookup(d.word)
            .map { ($0.example, $0.pos == d.partOfSpeech ? 1 : 0, sense.intersection(stems($0.gloss)).count) }
            .filter { $0.2 > 0 }
            .sorted { ($0.1, $0.2, $0.0.count) > ($1.1, $1.2, $1.0.count) }
            .map(\.0)
        var seen = Set<String>()
        return out.map(sentenceCase).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Content words cut to five letters, so "delicate" meets "delicacy" and "light" meets "lightness".
    private static func stems(_ s: String) -> Set<String> {
        Set(s.lowercased().split { !$0.isLetter }.filter { $0.count >= 4 && !filler.contains(String($0)) }.map { String($0.prefix(5)) })
    }

    private static func sentenceCase(_ e: String) -> String {
        let t = e.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let f = t.first else { return "" }
        let s = f.uppercased() + t.dropFirst()
        return ".!?".contains(s.last!) ? s : s + "."
    }

    /// The reply mentions the word, allowing a changed ending (happy → happier, sanguine → sanguinely).
    static func uses(_ s: String, _ word: String) -> Bool {
        let w = word.lowercased()
        let stem = w.count > 4 && (w.hasSuffix("e") || w.hasSuffix("y")) ? String(w.dropLast()) : w
        return s.lowercased().contains(stem)
    }

    /// The on-device model opens by echoing the request ("Sure! Here's a sentence using…:") and
    /// wraps its answer in quotes. Strip both, so every caller sees only the answer.
    static func tidy(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for preamble in [#"(?i)^(sure|of course|okay|ok|certainly)[!.,]\s*"#, #"(?i)^(here(?:'|’)s|here is)[^:\n]*:\s*"#,
                         // "This term is used to describe something thin…" → "Something thin…"
                         #"(?i)^(this|the) (term|word) (is used to describe|is used for|describes|refers to)\s+"#] {
            s = s.replacingOccurrences(of: preamble, with: "", options: .regularExpression)
        }
        if let f = s.first, f.isLowercase { s = f.uppercased() + s.dropFirst() }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”' \n"))
    }

    // MARK: - heuristics
    /// Dictionary senses often chain clauses with ";" or pile on qualifiers. Keep the first clause, tidy it.
    static func heuristic(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = s.firstIndex(of: ";") { s = String(s[..<i]) }
        for sep in [", especially", ", typically", ", usually", " (", ", as ", ", or "] where s.count > 90 {
            if let r = s.range(of: sep) { s = String(s[..<r.lowerBound]) }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " .,"))
        guard let f = s.first else { return raw }
        return f.uppercased() + s.dropFirst() + "."
    }

    // MARK: - on-device model
    static var modelReady: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    /// The simulator's model misses 8s on a cold start; the screenshot tour sets MODEL_TIMEOUT=30.
    private static var timeout: Double {
        #if DEBUG
        if let t = ProcessInfo.processInfo.environment["MODEL_TIMEOUT"].flatMap(Double.init) { return t }
        #endif
        return 8
    }

    private static func ask(_ prompt: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26, *) {
            #if DEBUG
            let start = Date()
            print("[model] availability:", SystemLanguageModel.default.availability)
            #endif
            guard SystemLanguageModel.default.isAvailable else { return nil }
            // A reply that hasn't landed in 8s isn't coming in time to help; nil lets the fallbacks answer.
            return await withTaskGroup(of: String?.self) { g in
                g.addTask {
                    let session = LanguageModelSession(instructions: "You are wordsword, a sharp friend who explains words in plain English. Be brief. Never use markdown.")
                    do { return tidy(try await session.respond(to: prompt).content) }
                    catch {
                        #if DEBUG
                        print("[model] error after \(Date().timeIntervalSince(start))s:", error)
                        #endif
                        return nil
                    }
                }
                g.addTask { try? await Task.sleep(for: .seconds(timeout)); return nil }
                let first = await g.next() ?? nil
                g.cancelAll()
                #if DEBUG
                print("[model] \(first == nil ? "nil" : "reply") in \(String(format: "%.1f", Date().timeIntervalSince(start)))s for:", prompt.prefix(50))
                #endif
                return first
            }
        }
        #endif
        return nil
    }
}

/// WordNet 3.0's usage examples, bundled as examples.tsv (word, pos, example, sense gloss; built by
/// Scripts/make-examples.py). Read once, searched in place: no index, no parse of the whole file.
enum WordNetExamples {
    private static let text: String = {
        guard let url = Bundle.main.url(forResource: "examples", withExtension: "tsv"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return "\n" + s
    }()

    static func lookup(_ word: String) -> [(pos: String, example: String, gloss: String)] {
        text.ranges(of: "\n\(word.lowercased())\t").compactMap { r in
            let end = text[r.upperBound...].firstIndex(of: "\n") ?? text.endIndex
            let cols = text[r.upperBound..<end].split(separator: "\t", omittingEmptySubsequences: false)
            return cols.count == 3 ? (String(cols[0]), String(cols[1]), String(cols[2])) : nil
        }
    }
}
