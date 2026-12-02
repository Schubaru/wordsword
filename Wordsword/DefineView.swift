import SwiftUI
import SwiftData

/// The contained chat. No composer — every next step is a tap.
/// Layout (Natural-AI style): the query lives at the top as tappable tokens (the chain), the answer arrives on a
/// white sheet stacked over the ruled paper, and the follow-ups sit in the chat under the newest answer.
/// Glass is only on what floats above the chat: back and the wordlist icon up top, the search pill at the bottom.
struct DefineView: View {
    let word: String
    /// A chain being picked back up, oldest first, ending in `word`. Empty for a fresh lookup.
    var trail: [String] = []
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    @State private var chain: [String] = []
    @State private var messages: [Message] = []
    @State private var current: Definition?
    @State private var currentWord: Word?
    @State private var altsTried = 0
    /// How far into the ranked synonyms "More like" has got. The headword shows none of its own.
    @State private var synonymsShown = 0
    @State private var dictionaryShown = false
    /// Real usage for the word on screen (dictionary, then WordNet), and how many of them are shown.
    @State private var examples: [String] = []
    @State private var examplesShown = 0
    /// The server's sentence is asked for once per word: it answers the same way each time (cached).
    @State private var serverAsked = false
    @State private var showLists = false
    @State private var sheetUp = false
    /// The word being looked up while the chain is still empty: `word`, or what the search pill asked for.
    @State private var lookingUp: String?
    /// Which set of follow-up chips is on screen. Each answer deals a new round, so a chip's matched id
    /// never collides with the bubble an earlier round's chip turned into.
    @State private var round = 0
    @State private var sends = 0
    @State private var scrollAsk: UUID?
    @State private var scrollTick = 0
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var voice = VoiceListener()
    @Namespace private var sent

    struct Message: Identifiable {
        enum Kind { case headword(Definition), user(String), text(String), senses([String]), didYouMean([String]), synonyms([String]), loading(knight: Bool), end(String), miss(String) }
        let id = UUID()
        var kind: Kind
        /// A user bubble that was a follow-up chip: the chip's matched-geometry id, so the chip becomes it.
        var chip: String? = nil
    }

    /// `rawValue` is the chip's stable key; `title` is what it says.
    enum FollowUp: String, CaseIterable {
        case explain = "Explain it differently", sentence = "Use it in a sentence", more = "More like", dictionary = "Dictionary definition"

        func title(_ word: String) -> String { self == .more ? "More like \(word)" : rawValue }
    }

    var body: some View {
        ZStack(alignment: .top) {
            PaperBackground()
            VStack(spacing: 0) {
                header
                sheet
                    .offset(y: sheetUp ? 0 : 420)
            }
        }
        .safeAreaInset(edge: .bottom) { searchPill.flickDownDismissesKeyboard(searching) { searching = false } }
        .toolbar(.hidden, for: .navigationBar)
        .swipeBack()
        .sheet(isPresented: $showLists) {
            if let w = currentWord { AddToWordlistSheet(word: w, chain: chain) }
        }
        .sensoryFeedback(.selection, trigger: sends)
        .sensoryFeedback(trigger: voice.live) { _, live in live ? .impact(flexibility: .soft) : nil }
        .onChange(of: voice.live) { _, live in if live { searching = false } }
        .onChange(of: scenePhase) { _, p in if p != .active { voice.abort() } }
        .onDisappear { voice.abort() }
        .task {
            withAnimation(anim(Motion.reveal)) { sheetUp = true }
            // Restore the trail before the lookup, so the tokens are already right while it loads
            // rather than popping in behind the definition. `finish` sees its own word already at
            // the end of the chain and leaves it alone.
            if chain.isEmpty { chain = trail }
            if messages.isEmpty { await define(word) }
        }
        // Wherever the chain ends up — a synonym followed, a token jumped back to — that's where
        // Home offers to pick it up again.
        .onChange(of: chain) { _, c in LastSearch.chain = c }
        #if DEBUG
        .onChange(of: router.debug) { _, d in
            Task {
                switch d {
                case "sentence": await send(.sentence)
                case "explain":  await send(.explain)
                case "more":     await send(.more)
                case "sheet":    showLists = true
                case "unsheet":  showLists = false
                case let s where s.hasPrefix("follow:"): await follow(String(s.dropFirst(7)))
                case let s where s.hasPrefix("search:"): query = String(s.dropFirst(7)); search()
                default: break
                }
            }
        }
        #endif
    }

    // MARK: - header: glass back + the chain as tokens + glass wordlist
    private var header: some View {
        HStack(spacing: 10) {
            GlassIcon("chevron.left", "Back") { dismiss() }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(chain.enumerated()), id: \.offset) { i, w in
                            if i > 0 { Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Color.ink2) }
                            token(w, current: i == chain.count - 1) { Task { await jump(to: i) } }
                                .id(i)
                        }
                        if chain.isEmpty { token((lookingUp ?? word).lowercased(), current: true) {} }
                    }
                    .padding(.vertical, 2)
                }
                // A resumed chain arrives fully formed, so there's nothing for the scrollTo below to
                // animate from — and at that point the tokens have no frames yet, so it silently does
                // nothing and the current word stays clipped off the trailing edge. Anchoring the
                // scroll view itself means it's *born* showing the end of the chain, at any length.
                // Only past one token: a lone word doesn't overflow, and anchoring it trailing just
                // strands it against the wordlist icon with a hole after the back button.
                .defaultScrollAnchor(chain.count > 1 ? .trailing : .leading)
                .onChange(of: chain.count) { _, n in withAnimation(anim(Motion.state)) { proxy.scrollTo(max(0, n - 1), anchor: .trailing) } }
            }

            // Every word is already in All, so this only files it into a list — a top-bar action, not
            // the page's loudest button. It fills in once the word is in one. Saving the chain lives in
            // the same sheet.
            GlassIcon(inAList ? "text.badge.checkmark" : "text.badge.plus",
                      inAList ? "In a wordlist" : "Add to wordlist") { showLists = true }
                .disabled(currentWord == nil)
                .opacity(currentWord == nil ? 0.4 : 1)
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 12)
        .animation(anim(Motion.state), value: chain.count)
    }

    private static let end = "end"

    private var inAList: Bool { !(currentWord?.wordlists.isEmpty ?? true) }

    private func token(_ w: String, current: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(w)
                .font(.system(.subheadline, design: .rounded).weight(current ? .bold : .semibold))
                .foregroundStyle(current ? Color.onPen : Color.pen)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(current ? Color.pen : Color.penWash, in: Capsule())
        }
        .buttonStyle(PressStyle())
        .disabled(current)
        .accessibilityLabel(current ? "\(w), current word" : "Back to \(w)")
    }

    /// Tap an earlier token: the chain is a breadcrumb — cut back to it and define it again in the same chat.
    private func jump(to i: Int) async {
        guard i < chain.count - 1 else { return }
        let w = chain[i]
        withAnimation(anim(Motion.state)) { chain = Array(chain.prefix(i + 1)) }
        await define(w, ask: ask(w))
    }

    // MARK: - the sheet: the chat, on a white sheet over the paper
    private var sheet: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(messages) { m in bubble(m).id(m.id) }
                    if !followUps.isEmpty { followUpChips.transition(.opacity) }
                    // The end of the chat. The sheet runs under the floating search pill (that's what the
                    // glass is for), which sits ~84pt off the screen's bottom edge, so the end has to be
                    // taller than that or the last chips park under the pill.
                    Color.clear.frame(height: 96).id(Self.end)
                }
                .padding(.horizontal, 20).padding(.top, 26)
            }
            .scrollDismissesKeyboard(.interactively)
            // A new turn scrolls to its question, so the answer reads from its first line. `scrollTo`
            // with a top anchor does nothing when there isn't enough below the question to lift it that
            // far, so go to the end first (always possible, and then the question is on screen anyway),
            // then try the top. Asked again when the answer lands, a beat late so it's laid out first.
            .onChange(of: scrollTick) {
                guard let id = scrollAsk else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(60))
                    withAnimation(anim(Motion.state)) {
                        proxy.scrollTo(Self.end, anchor: .bottom)
                        proxy.scrollTo(id, anchor: .top)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheetSurface(corners: [.topLeft, .topRight])
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - follow-ups: the next taps, under the newest answer only
    /// Only when the newest thing in the chat is an answer about `current`: nothing while one is on its
    /// way (so taps can't stack), nothing after a miss or a did-you-mean. "More like" only while there are
    /// more; a sentence only while there's a new one to give; the dictionary only until it's been shown,
    /// and never when it would just repeat the headline.
    private var followUps: [FollowUp] {
        guard let d = current, !busy, let last = messages.last else { return [] }
        switch last.kind {
        case .didYouMean, .miss: return []
        default:
            return FollowUp.allCases.filter {
                switch $0 {
                case .more: d.synonyms.count > synonymsShown
                case .dictionary: !dictionaryShown && !d.senses.isEmpty && !(d.senses.count == 1 && same(d.senses[0], d.simple))
                case .sentence: Simplifier.modelReady || examplesShown < examples.count || !serverAsked
                default: true
                }
            }
        }
    }

    /// Same words, ignoring case and punctuation: "Anything delicate, light and flimsy" vs its tidied line.
    private func same(_ a: String, _ b: String?) -> Bool {
        let letters = { (s: String) in s.lowercased().filter { $0.isLetter || $0 == " " } }
        return b.map { letters(a).hasPrefix(letters($0)) || letters($0).hasPrefix(letters(a)) } ?? false
    }

    private var busy: Bool {
        messages.contains { if case .loading = $0.kind { return true }; return false }
    }

    /// Stacked on the trailing edge, one per line like replies you could send: these are things you could
    /// say. Ink on paper, not glass — they're part of the conversation, not controls floating over it.
    /// The one you tap becomes your bubble.
    private var followUpChips: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(followUps, id: \.self) { f in
                Button { Task { await send(f) } } label: {
                    Text(f.title(current?.word ?? ""))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.pen)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(Color.sheet, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.rule))
                        .matchedGeometryEffect(id: "\(round)-\(f.rawValue)", in: sent)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: - bubbles
    @ViewBuilder private func bubble(_ m: Message) -> some View {
        switch m.kind {
        case .headword(let d):
            HeadwordBubble(definition: d, reduceMotion: reduceMotion)
        case .user(let t):
            HStack { Spacer(minLength: 48)
                Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(Color.onPen)
                    .padding(.horizontal, 14).frame(minHeight: 36)
                    .background(Color.pen, in: .rect(cornerRadius: 18, style: .continuous))
                    .matchedGeometryEffect(id: m.chip ?? m.id.uuidString, in: sent)
            }
            .transition(m.chip == nil ? .scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity) : .opacity)
        case .text(let t):
            Text(t).font(.define).foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity.combined(with: .offset(y: 6)))
        case .senses(let s):
            SensesList(senses: s)
                .transition(.opacity.combined(with: .offset(y: 6)))
        case .miss(let t):
            HStack(alignment: .top, spacing: 12) {
                KnightDoodle(pose: .slump, color: .ink, accent: .pen).frame(width: 52, height: 52)
                Text(t).font(.define).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity.combined(with: .offset(y: 6)))
        case .didYouMean(let s):
            VStack(alignment: .leading, spacing: 10) {
                Text("Not sure about that one. Did you mean:").font(.body).foregroundStyle(Color.ink2)
                FlowChips(items: s, style: .primary) { pick in Task { await follow(pick, asUser: false) } }
            }
        case .synonyms(let s):
            FlowChips(items: s, style: .quiet, staggered: !reduceMotion) { syn in Task { await follow(syn) } }
        case .loading(let knight):
            ThinkingKnight(knight: knight, reduceMotion: reduceMotion)
        case .end(let t):
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.footnote.weight(.bold))
                Text(t).font(.footnote.weight(.medium))
            }
            .foregroundStyle(Color.ink2)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .transition(.opacity)
        }
    }

    // MARK: - the search pill: a new word, right here
    /// The same bar as Home's search, floating on glass over the chat. Submitting starts a fresh chat
    /// for that word — a new search, not another link in this chain.
    private var searchPill: some View {
        SearchFieldShell(focused: searching,
                         merged: searching || !query.isEmpty || voice.hold > 0,
                         hasText: !query.isEmpty,
                         listening: voice.hold > 0,
                         margin: 16) {
            ZStack(alignment: .leading) {
                TextField("", text: $query, prompt: Text(voice.hold > 0 ? "Listening…" : "Search a word").foregroundStyle(Color.ink2.opacity(0.8)))
                    .font(.body).foregroundStyle(Color.ink)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searching)
                    .onSubmit(search)
                    .opacity(voice.heard.isEmpty ? 1 : 0)
                    .accessibilityLabel("Look up another word")
                // What the mic has so far: grey while it's a guess, ink once the recogniser commits.
                if !voice.heard.isEmpty {
                    Text(voice.heard).font(.body).foregroundStyle(voice.settled ? Color.ink : Color.ink2)
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .accessibilityHidden(true)
                }
            }
        } mic: {
            if voice.hold > 0 { voice.finish() } else { listen() }
        } clear: {
            query = ""
        }
        .animation(anim(Motion.state), value: query.isEmpty)
        .padding(.horizontal, 16).padding(.bottom, 6)
    }

    /// Tap to speak; tap again when you're done (or just stop talking). A clean word is a new search;
    /// anything less lands in the field to check, and a miss is the knight's to say, in the chat.
    private func listen() {
        guard voice.hold == 0 else { return }
        searching = false
        Task {
            UIAccessibility.post(notification: .announcement, argument: "Listening")
            switch await voice.listenHandsFree() {
            case .cancelled: break
            case .word(let w): query = w; search()
            case .uncertain(let text, _): query = text; searching = true
            case .nothing: say("Didn't catch that — tap the mic and speak a little closer.")
            case .blocked(let b): say(b.offersSettings ? b.message + " You can turn it on in Settings." : b.message)
            }
        }
    }

    private func say(_ t: String) {
        let m = Message(kind: .miss(t))
        withAnimation(anim(Motion.reveal)) { messages.append(m) }
        UIAccessibility.post(notification: .announcement, argument: t)
        scroll(to: m.id)
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        query = ""; searching = false
        withAnimation(anim(Motion.state)) {
            messages = []; chain = []; current = nil; currentWord = nil; lookingUp = q
        }
        Task { await define(q) }
    }

    // MARK: - actions
    private func anim(_ a: Animation) -> Animation { reduceMotion ? .linear(duration: 0.12) : a }

    /// Your side of the chat. Returns its id so the answer can scroll back to it.
    private func ask(_ t: String, chip: String? = nil) -> UUID {
        let m = Message(kind: .user(t), chip: chip)
        withAnimation(anim(Motion.reveal)) { messages.append(m) }
        scroll(to: m.id); sends += 1
        return m.id
    }

    private func scroll(to id: UUID) { scrollAsk = id; scrollTick += 1 }

    /// Holds the answer's place: whatever happens in the meantime, the answer lands right here.
    private func placeholder(knight: Bool) -> UUID {
        let m = Message(kind: .loading(knight: knight))
        withAnimation(anim(Motion.reveal)) { messages.append(m) }
        return m.id
    }

    /// Fills a placeholder in place (or drops it), deals the next round of follow-ups, and brings the
    /// question that asked for it back to the top.
    private func resolve(_ slot: UUID, _ kind: Message.Kind?, ask: UUID? = nil) {
        withAnimation(anim(Motion.reveal)) {
            if let i = messages.firstIndex(where: { $0.id == slot }) {
                if let kind { messages[i].kind = kind } else { messages.remove(at: i) }
            }
            round += 1
        }
        if let ask { scroll(to: ask) }
        if let kind { announce(kind) }
    }

    private func announce(_ k: Message.Kind) {
        let s: String? = switch k {
        case .headword(let d): "\(d.word). \(d.simple ?? "")"
        case .text(let t), .end(let t), .miss(let t): t
        case .senses(let s): s.joined(separator: ". ")
        case .synonyms(let s): s.joined(separator: ", ")
        case .didYouMean(let s): "Did you mean " + s.joined(separator: " or ")
        default: nil
        }
        if let s { AccessibilityNotification.Announcement(s).post() }
    }

    private func define(_ raw: String, ask: UUID? = nil) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let slot = placeholder(knight: true)
        altsTried = 0; synonymsShown = 0; dictionaryShown = false; examplesShown = 0; serverAsked = false

        // Already in the library → instant & offline.
        if let w = Word.find(text, in: context) {
            w.lastLookedUp = Date(); w.lookupCount += 1
            // Saved before pronunciation or ranked synonyms existed: fetch them once, capped at 2s so a
            // slow or absent network can't delay a word that's supposed to open instantly.
            w.repairHeadline()
            if w.respelling == nil || !w.hasRankedSynonyms, let fresh = await Dictionary.refresh(text) {
                if w.respelling == nil, let r = fresh.respelling {
                    w.addTag("pron", r, in: context)
                    if let a = fresh.audio { w.addTag("audio", a.absoluteString, in: context) }
                }
                if !w.hasRankedSynonyms, fresh.partOfSpeech == w.partOfSpeech {
                    w.setSynonyms(Array(fresh.synonyms.prefix(12)), in: context)
                }
            }
            let d = Definition(word: w.text, partOfSpeech: w.partOfSpeech, senses: [w.rawDefinition],
                               example: w.example, synonyms: w.synonyms,
                               respelling: w.respelling, audio: w.audioURL)
            finish(d, w, slot, ask)
            await deepen(d, w, slot: slot)
            return
        }
        switch await Dictionary.lookup(text) {
        case .found(var d):
            d.word = text
            // The dictionary's line goes up now; `deepen` swaps in the plain rewrite when the model has it.
            let simple = Simplifier.heuristic(d.senses.first ?? "")
            let w = Word(text: text, partOfSpeech: d.partOfSpeech, definition: simple,
                         rawDefinition: d.senses.first ?? "", example: d.example)
            context.insert(w)
            w.addTag("pos", d.partOfSpeech, in: context)
            if let r = d.respelling { w.addTag("pron", r, in: context) }
            if let a = d.audio { w.addTag("audio", a.absoluteString, in: context) }
            w.setSynonyms(Array(d.synonyms.prefix(12)), in: context)
            finish(d, w, slot, ask)
            await deepen(d, w, slot: slot)
        case .suggestions(let s):
            resolve(slot, .didYouMean(s), ask: ask)
        case .notFound:
            resolve(slot, .miss("I couldn't find \"\(text)\" anywhere. Try another spelling, or a different word."), ask: ask)
        case .offline:
            resolve(slot, .miss("You're offline — I can only show words already in your library right now."), ask: ask)
        }
    }

    private func finish(_ d: Definition, _ w: Word, _ slot: UUID, _ ask: UUID?) {
        var d = d; d.simple = w.definition
        current = d; currentWord = w
        examples = Simplifier.examples(d)
        Speaker.shared.prefetch(d.audio)   // warm it while they read, so the tap plays instead of waiting
        if chain.last != d.word { withAnimation(anim(Motion.state)) { chain.append(d.word) } }
        resolve(slot, .headword(d), ask: ask)
    }

    /// Once the headword is up: every sense (the library keeps only the first), then the model's plain
    /// rewrite crossfaded into the headline. Lands only while this word is still the one on screen.
    private func deepen(_ d: Definition, _ w: Word, slot: UUID) async {
        var d = d
        if d.senses.count <= 1, let fresh = await Dictionary.refresh(d.word, within: 3), fresh.partOfSpeech == d.partOfSpeech {
            d.senses += fresh.senses.filter { !same($0, d.senses.first) }
        }
        if !Simplifier.passes(w.definition, for: w.text) || w.definition == Simplifier.heuristic(d.senses.first ?? ""),
           let plain = await Simplifier.plainRewrite(d) {
            w.definition = plain
        }
        d.simple = w.definition
        guard current?.word == d.word else { return }
        current = d
        if let i = messages.firstIndex(where: { $0.id == slot }), case .headword(let shown) = messages[i].kind,
           shown.word == d.word, shown.simple != d.simple {
            withAnimation(anim(Motion.reveal)) { messages[i].kind = .headword(d) }
        }
    }

    /// A synonym tap or a "did you mean" pick: continue in the same chat.
    private func follow(_ next: String, asUser: Bool = true) async {
        await define(next, ask: asUser ? ask(next) : nil)
    }

    /// A follow-up chip. The answer is about the word it was asked about, wherever the chat has gone since.
    private func send(_ f: FollowUp) async {
        guard let d = current else { return }
        let chip = "\(round)-\(f.rawValue)"
        switch f {
        case .more:
            // The ranked list is the whole pool: anything Datamuse has past it belongs to another sense.
            let next = Array(d.synonyms.dropFirst(synonymsShown).prefix(6))
            guard !next.isEmpty else { return }
            let q = ask(f.title(d.word), chip: chip)
            synonymsShown += next.count
            resolve(placeholder(knight: false), .synonyms(next), ask: q)   // tappable, so the chain can keep going
            return
        case .dictionary:
            guard !d.senses.isEmpty else { return }
            let q = ask(f.title(d.word), chip: chip)
            dictionaryShown = true
            resolve(placeholder(knight: false), .senses(d.senses), ask: q)
            return
        default: break
        }
        let q = ask(f.title(d.word), chip: chip)
        let slot = placeholder(knight: false)
        if f == .explain {
            let t = await Simplifier.explainDifferently(d, tried: altsTried); altsTried += 1
            resolve(slot, .text(t), ask: q)
        } else if let t = await sentence(d) {
            resolve(slot, .text(t), ask: q)
        } else {
            resolve(slot, .end("No example sentence for \(d.word) yet"), ask: q)
        }
    }

    /// The model's own, else the next real example, else (once) the server's.
    private func sentence(_ d: Definition) async -> String? {
        if let t = await Simplifier.modelSentence(d) ?? nextExample() { return t }
        guard !serverAsked else { return nil }
        serverAsked = true
        return await Simplifier.serverSentence(d)
    }

    private func nextExample() -> String? {
        guard examplesShown < examples.count else { return nil }
        defer { examplesShown += 1 }
        return examples[examplesShown]
    }
}

// MARK: - loading: the knight thinks (jabs) while we look a word up; a follow-up just gets the pulse
private struct ThinkingKnight: View {
    var knight = true
    let reduceMotion: Bool
    @State private var jab = false
    var body: some View {
        HStack(spacing: 12) {
            if knight {
                KnightDoodle(pose: jab ? .jab : .idle, color: .ink, accent: .pen)
                    .frame(width: 52, height: 52)
                    .animation(Motion.state, value: jab)
            }
            Text("…").font(.title3.weight(.bold)).foregroundStyle(Color.ink2)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Color.penWash, in: Capsule())
                .opacity(knight || !jab ? 1 : 0.45)
                .animation(Motion.state, value: jab)
        }
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(420))
                jab.toggle()
            }
        }
        .accessibilityLabel(knight ? "Looking it up" : "Thinking")
        .transition(.opacity)
    }
}

// MARK: - the hero bubble
private struct HeadwordBubble: View {
    let definition: Definition
    let reduceMotion: Bool
    @State private var slash: CGFloat = 0
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(definition.word)
                        .font(.headword).foregroundStyle(Color.ink)
                    Text(definition.partOfSpeech).font(.pos).foregroundStyle(Color.ink2)
                }
                .accessibilityElement(children: .combine)
                // Rides the slash in with the headword rather than fading with the definition:
                // it's part of the word, not part of the answer.
                PronunciationLine(word: definition.word, respelling: definition.respelling, audio: definition.audio)
            }
            Text(simple).font(.define).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)   // the plain rewrite fades in over the dictionary's line
                .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .slashReveal(slash, edge: .pen)   // the sword slash: the answer is cut into the page
        .task {
            if reduceMotion { slash = 1; shown = true; return }
            withAnimation(Motion.slash) { slash = 1 }
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(Motion.reveal) { shown = true }
        }
    }

    private var simple: String { definition.simple ?? Simplifier.heuristic(definition.senses.first ?? "") }
}

// MARK: - the dictionary's own entry
/// Every sense, word for word, numbered. Long entries ("run" has dozens) show six and fold the rest
/// behind one quiet line, so the sheet doesn't turn into the dense dictionary page we're avoiding.
private struct SensesList: View {
    let senses: [String]
    @State private var all = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let fold = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array((all ? senses : Array(senses.prefix(fold))).enumerated()), id: \.offset) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if senses.count > 1 {
                        Text("\(i + 1)").font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.ink2).frame(minWidth: 16, alignment: .trailing)
                    }
                    Text(s.trimmingCharacters(in: .whitespacesAndNewlines)).font(.body).foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
            }
            HStack(spacing: 12) {
                Text("Wiktionary & WordNet").foregroundStyle(Color.ink2)
                if senses.count > fold && !all {
                    Button("\(senses.count - fold) more") {
                        withAnimation(reduceMotion ? .linear(duration: 0.12) : Motion.reveal) { all = true }
                    }
                    .foregroundStyle(Color.pen).fontWeight(.semibold)
                }
            }
            .font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Wrapping row of tappable chips. `.quiet` = synonym tags (low-priority), `.primary` = did-you-mean picks.
struct FlowChips: View {
    enum Style { case quiet, primary }
    let items: [String]
    var style: Style = .quiet
    var staggered = false
    let action: (String) -> Void
    @State private var visible = 0

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.element) { i, s in
                Button { action(s) } label: {
                    Text(s)
                        .font(style == .quiet ? .footnote : .subheadline.weight(.semibold))
                        .foregroundStyle(style == .quiet ? Color.ink2 : Color.pen)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(style == .quiet ? Color.clear : Color.penWash, in: Capsule())
                        .overlay(Capsule().strokeBorder(style == .quiet ? Color.rule : Color.clear))
                }
                .buttonStyle(PressStyle())
                .opacity(!staggered || i < visible ? 1 : 0)
                .accessibilityHint(style == .quiet ? "Define \(s) in this chat" : "")
            }
        }
        .task(id: items.count) {
            guard staggered else { return }
            for i in 0...min(items.count, 8) {   // cap the stagger at 8 × 40ms
                withAnimation(Motion.state) { visible = i + 1 }
                try? await Task.sleep(for: .milliseconds(40))
            }
            visible = items.count
        }
    }
}

/// Minimal wrapping layout (no dependency needed).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, p) in arrange(bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: fit(bounds.width))
        }
    }
    /// Offered the row's width, not an unbounded one, so a chip longer than the row (big Dynamic Type)
    /// wraps its text instead of running off the edge.
    private func fit(_ width: CGFloat) -> ProposedViewSize { ProposedViewSize(width: width.isFinite ? width : nil, height: nil) }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var pts: [CGPoint] = []; var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        func endRow() {
            widest = max(widest, x - spacing)
        }
        for s in subviews {
            let sz = s.sizeThatFits(fit(width))
            if x + sz.width > width, x > 0 { endRow(); x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y)); x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        if !pts.isEmpty { endRow() }
        return (CGSize(width: width.isFinite ? width : widest, height: y + rowH), pts)
    }
}
