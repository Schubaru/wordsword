import SwiftUI

/// Today's Haikuzy: the haiku written on the paper with one word cut out, four guess lines under
/// it, and the field at the bottom. The game lives in `Haikuzy`; this draws it and reacts. What
/// you type is pencilled into the blank as you type it; a miss is struck out there and lands on
/// its line with its score and a bar as long as the score, the best one so far in the pen. The
/// only colour is the highlighter: green when you found the word, purple when it was given.
struct HaikuzyView: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var rule: CGFloat = 28
    @State private var game = Haikuzy()
    @State private var input = ""
    @FocusState private var focused: Bool

    @State private var beat = 0
    @State private var beatKind = SensoryFeedback.success
    @State private var reaction: KnightPose = .idle
    @State private var shake: CGFloat = 0
    /// The guess that just landed: its bar draws in; the others are already drawn.
    @State private var fresh: Int?
    /// The word is being written into the blank on this screen, not reloaded already written.
    @State private var writing = false
    @State private var showResults = false
    @State private var showRules = false
    @State private var showRecord = false
    /// Which bought hint the hint row is showing; a new hint jumps it to the newest.
    @State private var hintAt: Int?
    /// The miss that was just scored, struck out in the blank for a beat before it clears.
    @State private var struck: String?
    /// The found word's meaning, for the results. Nil until it's fetched, and when offline.
    @State private var definition: Definition?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let h = game.haiku {
                        HaikuPoem(haiku: h, font: .poem, rule: rule, reveal: reveal, animate: writing,
                                  clue: game.clue, draft: game.finished ? "" : HaikuzyWords.clean(input), struck: struck) {
                            focused = true
                        }
                        .padding(.top, compact ? 0 : rule)
                        HaikuCredit(haiku: h).onRule(spacing: rule)
                        if !compact { Color.clear.frame(height: rule) }
                        // Keyboard up, the empty slots aren't drawn: the fifth guess ends the game and
                        // drops the keyboard, so there's never a guess to show past the fourth here.
                        ForEach(0..<(compact ? game.guesses.count : HaikuzyRules.maxGuesses), id: \.self) { i in
                            GuessLine(index: i,
                                      guess: i < game.guesses.count ? game.guesses[i] : nil,
                                      mark: i < game.guesses.count ? HaikuzyRules.mark(game.guesses[i].score, after: i > 0 ? game.guesses[i - 1].score : nil) : nil,
                                      best: game.bestIndex == i,
                                      fresh: fresh == i,
                                      rule: rule,
                                      compact: compact)
                                .id(i)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, compact ? 0 : rule)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(reduceMotion ? nil : Motion.state, value: compact)
            }
            // Everything fits at standard text sizes, so nothing moves. Only at the largest
            // Dynamic Type sizes, where it can't fit, does the page scroll. Keyboard up, it gives
            // under a downward drag so the keys follow the finger away (Messages-style).
            .scrollBounceBehavior(focused ? .always : .basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: game.guesses.count) { _, n in
                guard n > 0 else { return }
                withAnimation(reduceMotion ? nil : Motion.state) { proxy.scrollTo(n - 1, anchor: .bottom) }
            }
        }
        // A plain inset, not the system bar: the bar's scroll-edge wash painted a band behind the
        // hint and the field. Nothing scrolls under them now, so there's nothing to soften.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The page drags the keyboard down; a flick on the bar itself does too.
            if game.haiku != nil { bottomBar.flickDownDismissesKeyboard(focused) { focused = false } }
        }
        .allowsHitTesting(!showResults)
        .paperScreen("Haiklu") { trailing }
        .overlay(alignment: .bottom) { if showResults { results } }
        .animation(reduceMotion ? nil : Motion.reveal, value: showResults)
        .animation(reduceMotion ? nil : Motion.state, value: game.choices)
        .animation(reduceMotion ? nil : Motion.state, value: game.hintsUsed)
        .sheet(isPresented: $showRules, onDismiss: focusField) { HaikuzyRulesSheet() }
        .sheet(isPresented: $showRecord) { HaikuzyRecordSheet(record: game.save.record()) }
        .task(id: game.finished) {
            guard game.finished, definition == nil, let a = game.answer else { return }
            if case .found(let d) = await Dictionary.lookup(a) { definition = d }
        }
        .task {
            await game.load()
            if !game.save.rulesSeen { showRules = true; game.markRulesSeen() } else { focusField() }
        }
        // Midnight passed while the app was away: back in the foreground means the new day's poem.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, game.isStale else { return }
            showResults = false; writing = false; fresh = nil; input = ""; struck = nil; definition = nil
            Task { await game.load(); focusField() }
        }
        .sensoryFeedback(trigger: beat) { _, _ in beatKind }
        .onChange(of: game.flash?.id) { _, _ in if let f = game.flash { react(f) } }
        .onChange(of: game.phase) { _, p in finish(p) }
        .onChange(of: game.caption) { _, c in if let c { UIAccessibility.post(notification: .announcement, argument: c) } }
        .onChange(of: game.clue) { _, c in
            if let said = c.spoken { UIAccessibility.post(notification: .announcement, argument: "The missing word has " + said) }
        }
        .onChange(of: game.hintsUsed) { old, n in
            guard n > old, let l = game.hintLines.last else { return }
            hintAt = nil
            pulse(.impact(flexibility: .soft))
            UIAccessibility.post(notification: .announcement, argument: "\(l.label): \(l.text)")
        }
    }

    // MARK: Hints
    /// The bought hints, one at a time on a paper slip above the lightbulb that bought them. It
    /// opens on the newest; with more than one, up steps back to older hints and down forward.
    private var hintRow: some View {
        let lines = game.hintLines
        let i = hintAt.map { min(max($0, 0), lines.count - 1) } ?? lines.count - 1
        let l = lines[i]
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(l.label).font(.pron).foregroundStyle(Color.ink2)
                Text(l.text).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(Color.ink)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .id(i).transition(.opacity)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background { shape.fill(Color.sheet).shadow(color: .shadow, radius: 8, y: 3) }
            .overlay { shape.stroke(Color.rule, lineWidth: 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lines.count > 1 ? "Hint \(i + 1) of \(lines.count): \(l.label), \(l.text)" : "Hint: \(l.label), \(l.text)")
            if lines.count > 1 {
                Spacer(minLength: 0)
                hintStep("chevron.up", "Earlier hint", enabled: i > 0) { hintAt = i - 1 }
                hintStep("chevron.down", "Later hint", enabled: i < lines.count - 1) { hintAt = i + 1 }
            }
        }
        .animation(reduceMotion ? nil : Motion.state, value: hintAt)
    }

    private func hintStep(_ icon: String, _ label: String, enabled: Bool, _ step: @escaping () -> Void) -> some View {
        Button(action: step) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(enabled ? Color.ink : Color.ink2.opacity(0.5))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .glassy(Circle())
        }
        .glassPress()
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// The lightbulb and what the next hint costs, beside the field: being stuck happens down
    /// here, with the thumb. Short of coins, it dims and a tap says how many more; nothing is spent.
    /// Once every hint is bought it stays put, lit and spent, so the field never shifts.
    private var hintButton: some View {
        let price = game.nextHintPrice
        let short = game.coinsShort
        return Button { game.buyHint() } label: {
            HStack(spacing: 6) {
                Image(systemName: price == nil ? "lightbulb.fill" : "lightbulb")
                if let price { Text("\(price)").monospacedDigit() }
            }
            .font(.pos)
            .foregroundStyle(price == nil || short > 0 ? Color.ink2 : Color.ink)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Capsule())
            .glassy(Capsule())
        }
        .glassPress()
        .disabled(price == nil)
        .accessibilityLabel(price.map { short > 0 ? "Hint, \($0) coins, \(short) more needed" : "Hint, \($0) coins" } ?? "All hints used")
    }

    private var reveal: HaikuPoem.Reveal { game.finished ? .written(found: game.phase == .won) : .hidden }

    /// Keyboard up: the guess lines close to one rule each so the poem and all five fit without scrolling.
    private var compact: Bool { focused && !game.finished }

    // MARK: Caption
    /// What a guess just earned ("Warmer", "Not a word I know", "Already guessed"), floated over the
    /// page just above the bar for a beat. It takes no room, so nothing on the page moves.
    private var caption: some View {
        Text(game.caption ?? "")
            .font(.pron).foregroundStyle(Color.ink)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 14).frame(minHeight: 32)
            .background { Capsule().fill(Color.sheet).shadow(color: .shadow, radius: 8, y: 3) }
            .overlay { Capsule().stroke(Color.rule, lineWidth: 1) }
            .opacity(game.caption == nil ? 0 : 1)
            .animation(reduceMotion ? nil : Motion.state, value: game.caption)
            .allowsHitTesting(false)
            .accessibilityHidden(true)   // already announced as it lands
    }

    // MARK: The field
    @ViewBuilder private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if game.finished {
                Button("Results") { showResults = true }
                    .buttonStyle(CTAStyle(weight: .outlined))
            } else {
                if !game.hintLines.isEmpty { hintRow.transition(.opacity.combined(with: .move(edge: .bottom))) }
                if !game.choices.isEmpty { choicesRow.transition(.opacity.combined(with: .move(edge: .bottom))) }
                // Not in a glass group: grouped glass is drawn over anything laid on it, and the
                // field's neon rim has to sit on top. The two never meet, so there's nothing to melt.
                HStack(spacing: 8) {
                    if game.canBuyHint || !game.hintLines.isEmpty { hintButton.transition(.opacity) }
                    field.offset(x: shake)
                }
                .animation(reduceMotion ? nil : Motion.state, value: game.canBuyHint)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .overlay(alignment: .topLeading) {
            caption.padding(.leading, 20).alignmentGuide(.top) { $0[.bottom] + 4 }
        }
    }

    /// Home's search field, for a guess: system body type on the same Liquid Glass capsule with
    /// its `rule` hairline (material before iOS 26). Autocorrect is off — the game fixes typos itself and shows
    /// the fix, so iOS swapping the word first would hide it. Once there's a word, the trailing
    /// button is the pen: the move to make (the keyboard's Go does the same).
    private var field: some View {
        HStack(spacing: 8) {
            TextField("", text: $input, prompt: Text(placeholder).foregroundStyle(Color.ink2))
                .font(.body).foregroundStyle(Color.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($focused)
                .onSubmit(submit)
                .onChange(of: input) { _, _ in if !game.choices.isEmpty { game.dismissChoices() } }
                .accessibilityLabel("Your guess")
                .accessibilityHint("Guess \(game.guesses.count + 1) of \(HaikuzyRules.maxGuesses)")
            if !input.trimmingCharacters(in: .whitespaces).isEmpty {
                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.onPen)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.pen))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .disabled(game.busy)
                .accessibilityLabel("Guess")
                .transition(.opacity)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 44)
        .glassy(Capsule())
        // Waiting for a tap: the neon goes round the rim until the field has focus or a word in it.
        .overlay { NeonRim(shape: Capsule(), lit: !focused && input.isEmpty) }
        .animation(reduceMotion ? nil : Motion.state, value: input.isEmpty)
    }

    private var placeholder: String { "Guess \(game.guesses.count + 1) of \(HaikuzyRules.maxGuesses)" }

    /// A typo that could be more than one word. Same words and chips as Home's did-you-mean; a
    /// pick is the guess, and nothing is spent until then.
    private var choicesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Did you mean").font(.pron).foregroundStyle(Color.ink2)
            HStack(spacing: 8) {
                ForEach(game.choices, id: \.self) { w in
                    Button {
                        Task { await game.pick(w); input = "" }
                    } label: {
                        Text(w).font(.pos).foregroundStyle(Color.ink)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Capsule().fill(Color.penWash))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Did you mean")
    }

    private func submit() {
        let text = input
        let before = game.guesses.count
        Task {
            await game.submit(text)
            // A guess that counted clears the field; a miss or a repeat leaves it to fix.
            if game.guesses.count > before { input = "" }
            if !game.finished { focused = true }
        }
    }

    private func focusField() {
        guard !game.finished else { return }
        #if DEBUG
        // `SIMCTL_CHILD_HAIKUZY_NOFOCUS=1` leaves the field idle, to see it waiting.
        if ProcessInfo.processInfo.environment["HAIKUZY_NOFOCUS"] != nil { return }
        #endif
        // Focus can't be taken on the tick the view appears; wait out the push.
        Task { try? await Task.sleep(for: .milliseconds(450)); focused = true }
    }

    private var trailing: some View {
        HStack(spacing: 10) {
            KnightDoodle(pose: reaction, color: .ink, accent: .pen)
                .frame(width: 44, height: 44)
                .animation(reduceMotion ? nil : Motion.state, value: reaction)
                .accessibilityHidden(true)
            CoinPill(coins: Wallet.shared.coins)
            GlassIcon("questionmark", "How to play") { showRules = true }
        }
    }

    // MARK: Results
    private var results: some View {
        ViewThatFits(in: .vertical) {
            resultsBody
            ScrollView { resultsBody }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            GlassIcon("xmark", "See the poem") { showResults = false }
                .padding(.top, 12).padding(.trailing, 12)
        }
        .background {
            Color.clear.sheetSurface(corners: [.topLeft, .topRight])
                .ignoresSafeArea(edges: .bottom)
        }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .gesture(DragGesture(minimumDistance: 20).onEnded { g in
            if g.translation.height > 60 || g.predictedEndTranslation.height > 160 { showResults = false }
        })
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { showResults = false }
    }

    /// The day's total, the number players compare. Just the number: the rules say fewer guesses
    /// score higher, so it needs no working shown.
    private var total: some View {
        Text("\(game.save.total)").font(.system(.largeTitle, design: .rounded).weight(.bold))
            .monospacedDigit().foregroundStyle(Color.ink)
            .accessibilityLabel("Total \(game.save.total)")
    }

    /// The total, paid into the wallet as coins, and the hints it took.
    private var payout: some View {
        let h = game.hintsUsed
        return HStack(spacing: 6) {
            CoinDoodle().frame(width: 16, height: 16)
            Text("+\(game.save.total) coins" + (h == 0 ? "" : " · \(h) hint\(h == 1 ? "" : "s") used"))
                .font(.pron).foregroundStyle(Color.ink2).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.save.total) coins added" + (h == 0 ? "" : ", \(h) hint\(h == 1 ? "" : "s") used"))
    }

    private var resultsBody: some View {
        VStack(spacing: 12) {
            KnightDoodle(pose: game.phase == .won ? .cheer : .idle, color: .ink, accent: .pen)
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text(game.verdict).font(.headword).foregroundStyle(Color.ink)
            if let h = game.haiku {
                VStack(alignment: .leading, spacing: 0) {
                    HaikuPoem(haiku: h, font: .define, rule: rule, reveal: .written(found: game.phase == .won), ruled: true)
                    HaikuCredit(haiku: h).frame(height: rule, alignment: .bottom)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            meaning
            Text(game.guesses.map { "\($0.score)" }.joined(separator: "  ·  "))
                .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.ink2)
                .accessibilityLabel("Scores: " + game.guesses.map { "\($0.word) \($0.score)" }.joined(separator: ", "))
            if let c = game.closest {
                Text("Closest: \(c.word), \(c.score)").font(.pron).foregroundStyle(Color.ink2)
            }
            total
            payout
            // The point of every game here: the word you found is a word you can look up.
            if let a = game.answer {
                Button("Look up \u{201C}\(a)\u{201D}") { router.path.append(.define(a)) }
                    .buttonStyle(CTAStyle())
            }
            ShareLink(item: game.shareText) { Text("Share") }
                .buttonStyle(CTAStyle(weight: .outlined))
            Button("Your record") { showRecord = true }
                .buttonStyle(CTAStyle(weight: .quiet))
            TimelineView(.everyMinute) { ctx in
                Text("Next haiku in \(countdown(from: ctx.date))")
                    .font(.pron).foregroundStyle(Color.ink2)
            }
        }
        .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 16)
        .animation(reduceMotion ? nil : Motion.state, value: definition?.word)
    }

    /// What the word means, in the dictionary's own words: the reason the game is in this app.
    /// It arrives when the lookup does and is simply absent offline; "Look up" has the rest.
    @ViewBuilder private var meaning: some View {
        if let d = definition, let sense = d.simple ?? d.senses.first {
            VStack(alignment: .leading, spacing: 4) {
                Text(d.partOfSpeech).font(.pron).foregroundStyle(Color.ink2)
                Text(sense).font(.body).foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
            .accessibilityElement(children: .combine)
        }
    }

    private func countdown(from date: Date) -> String {
        let s = max(0, Int(LinkingPuzzle.nextPuzzle(after: date).timeIntervalSince(date)))
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    // MARK: Reacting
    private func react(_ f: Haikuzy.Flash) {
        switch f.kind {
        case .invalid:
            pulse(.warning); pose(.slump); wobble(6)
        case .repeated:
            pulse(.impact(flexibility: .soft)); wobble(2)
        case .scored(let best):
            fresh = game.guesses.count - 1
            let score = game.guesses.last?.score ?? 0
            strike(game.guesses.last?.word)
            if best { pulse(.impact(flexibility: .rigid)); if score >= 70 { pose(.cheer) } }
            else { pulse(.impact(flexibility: .soft)); if score < 40 { pose(.slump) } }
        case .won:
            fresh = game.guesses.count - 1
        }
    }

    private func finish(_ p: Haikuzy.Phase) {
        // A finish replayed from the save when the screen opens is history, not news.
        guard game.justFinished else { return }
        focused = false
        writing = !reduceMotion
        switch p {
        case .won:
            pulse(.success); pose(.cheer, hold: 3)
            Task { try? await Task.sleep(for: .milliseconds(1600)); showResults = true }
        case .lost:
            pose(.slump, hold: 1.5)
            Task { try? await Task.sleep(for: .milliseconds(1400)); showResults = true }
        case .playing: break
        }
    }

    /// The miss stays in the blank, struck out, for a beat — then the blank is a blank again.
    private func strike(_ word: String?) {
        guard !game.finished else { return }
        struck = word
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if struck == word { withAnimation(reduceMotion ? nil : Motion.state) { struck = nil } }
        }
    }

    private func pulse(_ kind: SensoryFeedback) { beatKind = kind; beat += 1 }

    private func pose(_ p: KnightPose, hold seconds: Double = 0.9) {
        withAnimation(reduceMotion ? nil : Motion.state) { reaction = p }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            withAnimation(reduceMotion ? nil : Motion.state) { reaction = .idle }
        }
    }

    private func wobble(_ amount: CGFloat) {
        guard !reduceMotion else { return }
        withAnimation(Motion.feedback.repeatCount(4, autoreverses: true)) { shake = amount }
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            shake = 0
        }
    }
}

extension Font {
    /// The poem on the game screen: Define's serif, a size up — it's the page you're reading.
    static let poem = Font.system(.title2, design: .serif)
}

// MARK: - The poem
/// A haiku written on the rules. Each line is a flow of words in rows one rule tall, every row's
/// baseline on its rule, so a line that wraps at a large text size wraps onto the next rule the
/// way handwriting would. The hidden word is a pen line — the same length whatever the word,
/// until two misses turn it into a dash per letter and a third writes the first letter. What's
/// being typed is pencilled over it. When the day is done the word is written in, cut in by the
/// slash and swept with the green highlighter when it was found, purple when it was given.
struct HaikuPoem: View {
    enum Reveal: Equatable { case hidden, written(found: Bool) }

    let haiku: Haiku
    let font: Font
    let rule: CGFloat
    var reveal: Reveal = .hidden
    /// Write the word in now (slash, then the highlighter) rather than show it already written.
    var animate = false
    /// Draw its own hairlines — on a card, where the paper's rules are covered.
    var ruled = false
    var clue: HaikuzyRules.Clue = .line
    /// The guess being typed, pencilled into the blank; and the miss just scored, struck out there.
    var draft = ""
    var struck: String?
    /// A tap on the blank: the game screen puts the cursor in the field.
    var onBlank: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(haiku.lines.enumerated()), id: \.offset) { _, text in
                RuledFlow(rule: rule, spacing: rule * 0.22) {
                    ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, t in token(String(t)) }
                }
                .background { if ruled { Hairlines(rule: rule) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(text))
            }
        }
        .font(font)
        .foregroundStyle(Color.ink)
    }

    @ViewBuilder private func token(_ t: String) -> some View {
        if let r = t.range(of: Haiku.blank) {
            let before = String(t[..<r.lowerBound]), after = String(t[r.upperBound...])
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                if !before.isEmpty { Text(before) }
                HiddenWord(word: haiku.answer, reveal: reveal, animate: animate, clue: clue, draft: draft, struck: struck)
                    .contentShape(Rectangle())
                    .onTapGesture { onBlank?() }
                    .allowsHitTesting(onBlank != nil && reveal == .hidden)
                if !after.isEmpty { Text(after) }
            }
        } else {
            Text(t)
        }
    }

    private func spoken(_ text: String) -> String {
        switch reveal {
        case .hidden:  text.replacingOccurrences(of: Haiku.blank, with: "blank" + (clue.spoken.map { ", " + $0 + "," } ?? ""))
        case .written: text.replacingOccurrences(of: Haiku.blank, with: haiku.answer)
        }
    }
}

/// The gap in the poem. Hidden: a hand-drawn pen line on the baseline, the same length whatever
/// the word — then a dash per letter, then the first letter, as the misses add up. Over it, in
/// pencil, whatever is being typed; a miss is struck out there for a beat. Written: the word, cut
/// in by the slash when `animate`, then swept with the green highlighter if it was found, purple
/// if it was given.
private struct HiddenWord: View {
    let word: String
    let reveal: HaikuPoem.Reveal
    let animate: Bool
    var clue: HaikuzyRules.Clue = .line
    var draft = ""
    var struck: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var width: CGFloat = 76
    @ScaledMetric(relativeTo: .title3) private var dash: CGFloat = 11
    @State private var cut: CGFloat = 0
    @State private var sweep: CGFloat = 0

    var body: some View {
        Group {
            switch reveal {
            case .hidden:
                if let struck {
                    Text(struck).strikethrough(color: .ink2).foregroundStyle(Color.ink2)
                        .transition(.opacity)
                } else if !draft.isEmpty {
                    // Pencil, on the pen's line: yours to rub out until you send it.
                    Text(draft).foregroundStyle(Color.ink2)
                        .frame(minWidth: dash * 3, alignment: .leading)
                        .overlay(alignment: .bottom) { stroke }
                } else {
                    blank
                }
            case .written(let found):
                Text(word)
                    // Green: you found it. Purple: you ran out and it was given.
                    .background { HighlighterSwipe(color: found ? .highlighterGreen : .highlighterPurple, progress: sweep) }
                    .slashReveal(cut, edge: .pen)
                    .onAppear { write() }
            }
        }
    }

    private var stroke: some View {
        DoodleStroke(progress: 1)
            .stroke(Color.pen, style: .init(lineWidth: 2, lineCap: .round))
            .frame(height: 6)
    }

    /// An invisible letter keeps the baseline and the height of the words around it.
    private func gap(_ width: CGFloat) -> some View {
        Text("M").hidden().frame(width: width, alignment: .leading).overlay(alignment: .bottom) { stroke }
    }

    /// One letter's dash: straight and apart from the next, so they can be counted at a glance.
    private var letter: some View {
        Text("M").hidden().frame(width: dash, alignment: .leading)
            .overlay(alignment: .bottom) { Capsule().fill(Color.pen).frame(height: 2).padding(.bottom, 2) }
    }

    @ViewBuilder private var blank: some View {
        switch clue {
        case .line:
            gap(width)
        case .length(let n):
            HStack(alignment: .lastTextBaseline, spacing: 5) { ForEach(0..<n, id: \.self) { _ in letter } }
                .transition(.opacity)
        case .letter(let first, let n):
            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Text(String(first))
                ForEach(1..<max(1, n), id: \.self) { _ in letter }
            }
            .transition(.opacity)
        }
    }

    private func write() {
        guard animate, !reduceMotion else { cut = 1; sweep = 1; return }
        cut = 0; sweep = 0
        withAnimation(Motion.slash) { cut = 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(Motion.slash) { sweep = 1 }
        }
    }
}

/// Who wrote it, signed under the poem the way a notebook would: the poet on a classic day, or
/// that it's one of ours.
struct HaikuCredit: View {
    let haiku: Haiku
    var body: some View {
        Text(haiku.credit).font(.pron).foregroundStyle(Color.ink2)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel(haiku.author.map { "By \($0)" } ?? "A wordsword original")
    }
}

extension HaikuzyRules.Clue {
    /// "5 letters", "5 letters, starting with h"; nil while the blank gives nothing away.
    var spoken: String? {
        switch self {
        case .line: nil
        case .length(let n): "\(n) letters"
        case .letter(let c, let n): "\(n) letters, starting with \(c)"
        }
    }
}

/// Words in rows exactly one rule tall, each word's baseline on its row's rule. The block is a
/// whole number of rules, so whatever follows it stays on the grid.
private struct RuledFlow: Layout {
    let rule: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let widest = rows.map(\.width).max() ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? widest
        return CGSize(width: width, height: CGFloat(max(1, rows.count)) * rule)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (r, row) in arrange(subviews, width: bounds.width).enumerated() {
            let baseline = bounds.minY + CGFloat(r + 1) * rule
            var x = bounds.minX
            for i in row.items {
                let d = subviews[i].dimensions(in: .unspecified)
                subviews[i].place(at: CGPoint(x: x, y: baseline - d[VerticalAlignment.lastTextBaseline]), proposal: .unspecified)
                x += d.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let w = subviews[i].sizeThatFits(.unspecified).width
            let needed = rows[rows.count - 1].items.isEmpty ? w : rows[rows.count - 1].width + spacing + w
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row(items: [i], width: w))
            } else {
                rows[rows.count - 1].items.append(i)
                rows[rows.count - 1].width = needed
            }
        }
        return rows
    }
}

/// The paper's rule, drawn once per row at the baseline, for a poem lying on a sheet.
private struct Hairlines: View {
    let rule: CGFloat
    var body: some View {
        GeometryReader { g in
            Path { p in
                var y = rule
                while y <= g.size.height + 0.5 {
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y))
                    y += rule
                }
            }
            .stroke(Color.paperRule, lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - A guess, on its line
/// Two rules: the word (and the typo it was fixed from, struck through) with its score, then a bar
/// as long as the score. The best so far is in the pen; the rest in `ink-2`. The word itself gets
/// the green highlighter. An empty slot is just paper.
private struct GuessLine: View {
    let index: Int
    let guess: HaikuzySave.Guess?
    /// 🔥 warmer than the guess before, 🧊 colder, 🎉 the word.
    var mark: String?
    let best: Bool
    let fresh: Bool
    let rule: CGFloat
    /// One rule, not two: the bar runs just under the word's baseline instead of on a line of its own.
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fill: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let g = guess, compact {
                row(g).onRule(spacing: rule)
                    .overlay(alignment: .bottom) { bar(g, height: 3).offset(y: 7) }
            } else if let g = guess {
                row(g).onRule(spacing: rule)
                bar(g, height: 5)
                    .padding(.top, 7)
                    .frame(height: rule, alignment: .top)
            } else {
                Color.clear.frame(height: (compact ? 1 : 2) * rule)
            }
        }
        .animation(Motion.state, value: best)
        .onAppear { if !fresh { fill = guess == nil ? 0 : 1 } }
        .onChange(of: guess) { _, g in
            guard g != nil else { fill = 0; return }
            fill = 0
            withAnimation(reduceMotion ? nil : Motion.reveal.delay(0.05)) { fill = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func row(_ g: HaikuzySave.Guess) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(g.word)
                .font(.system(.body, design: .rounded).weight(.semibold))
                .foregroundStyle(Color.ink)
                .background { if g.score == 100 { HighlighterSwipe(color: .highlighterGreen, progress: fill) } }
            if let typo = g.typed {
                Text(typo).font(.pron).strikethrough(color: .ink2).foregroundStyle(Color.ink2)
            }
            Spacer(minLength: 8)
            if let mark { Text(mark).font(.body).accessibilityHidden(true) }
            Text("\(g.score)")
                .font(.system(.title3, design: .rounded).weight(best ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(best ? Color.ink : Color.ink2)
        }
    }

    private func bar(_ g: HaikuzySave.Guess, height: CGFloat) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.rule)
                Capsule().fill(best ? Color.pen : Color.ink2)
                    .frame(width: max(height, geo.size.width * CGFloat(g.score) / 100 * fill))
            }
        }
        .frame(height: height)
    }

    private var label: String {
        guard let g = guess else { return "Guess \(index + 1), not yet" }
        var s = "Guess \(index + 1), \(g.word)"
        if let t = g.typed { s += ", fixed from \(t)" }
        s += ", \(g.score) of 100"
        if mark == "🔥" { s += ", warmer" } else if mark == "🧊" { s += ", colder" }
        if best && g.score < 100 { s += ", best so far" }
        return s
    }
}

// MARK: - How to play
struct HaikuzyRulesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var rule: CGFloat = 28

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                line("One word is missing from today's haiku. Guess it in five tries.")
                line("Every guess scores 1 to 100 for how close it is in meaning. Miss twice and the blank shows how long the word is; miss again and you get its first letter.")
                line("Fewer guesses, higher total. Your total turns into coins, and coins buy hints.")
                line("A new haiku every midnight. Sundays are for the classics: Bashō, Issa and friends. The rest are ours, and don't always count 5-7-5.")
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .paperScreen("How to play", back: false) {
            GlassIcon("xmark", "Done") { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.body).foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onRule(2, spacing: rule)
    }
}

// MARK: - Your record
/// The days so far, written on the rules like How to play: no badges, no flame. Days in a row is
/// only said once there's a run to speak of, and never mourned when it ends.
struct HaikuzyRecordSheet: View {
    let record: HaikuzySave.Record
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var rule: CGFloat = 28

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if record.played == 0 {
                    Text("Nothing yet. Finish a haiku and it lands here.").font(.body).foregroundStyle(Color.ink2)
                        .onRule(2, spacing: rule)
                } else {
                    row("Haiku played", record.played)
                    row("Average total", record.average)
                    row("Best total", record.best)
                    if record.run >= 2 { row("Days in a row", record.run) }
                    if record.solvedIn.contains(where: { $0 > 0 }) {
                        Text("Solved in").font(.pron).foregroundStyle(Color.ink2).onRule(2, spacing: rule)
                        ForEach(Array(record.solvedIn.enumerated()), id: \.offset) { i, n in bar(i + 1, n) }
                    }
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .paperScreen("Your record", back: false) {
            GlassIcon("xmark", "Done") { dismiss() }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ label: String, _ value: Int) -> some View {
        HStack(alignment: .lastTextBaseline) {
            Text(label).font(.body).foregroundStyle(Color.ink)
            Spacer(minLength: 8)
            Text("\(value)").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit().foregroundStyle(Color.ink)
        }
        .onRule(spacing: rule)
        .accessibilityElement(children: .combine)
    }

    /// One row of the solved-in chart: the guess count, a bar as long as its share, the days.
    private func bar(_ guesses: Int, _ days: Int) -> some View {
        let most = max(1, record.solvedIn.max() ?? 1)
        return HStack(alignment: .lastTextBaseline, spacing: 10) {
            Text("\(guesses)").font(.pos).monospacedDigit().foregroundStyle(Color.ink2)
            GeometryReader { geo in
                Capsule().fill(days > 0 ? Color.pen : Color.rule)
                    .frame(width: max(5, geo.size.width * CGFloat(days) / CGFloat(most)), height: 5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 12)
            Text("\(days)").font(.pos).monospacedDigit().foregroundStyle(days > 0 ? Color.ink : Color.ink2)
        }
        .onRule(spacing: rule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Solved in \(guesses): \(days) day\(days == 1 ? "" : "s")")
    }
}

// MARK: - The featured card on Home
/// Haikuzy on Home, above the other games and bigger than them: the card *is* today's haiku. Its
/// header is the one every game card has — doodle, name, where you are, chevron — and under it
/// the poem in Define's serif, written on ruled hairlines with the blank in it. Once the day is
/// done the word is written in (swept green if you found it, purple if not). The whole card is one tap. It's a
/// sheet lying on the paper like the others, and a whole number of rules tall with its bottom
/// edge resting on a rule.
struct HaikuzyCard: View {
    let rule: CGFloat
    let save: HaikuzySave
    let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var mark: CGFloat = 48

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let state = Haikuzy.cardState(save)
        let haiku = HaikuzyBank.haiku(number: HaikuzyBank.number())
        let detail = Haikuzy.cardDetail(save)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    HaikuDoodle(color: .ink, accent: .highlighterPink).frame(width: mark, height: mark)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("Haiklu").font(.system(.headline, design: .rounded)).foregroundStyle(Color.ink)
                            Text("Featured")
                                .font(.system(.caption2, design: .rounded).weight(.semibold))
                                .foregroundStyle(Color.pen)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.penWash, in: Capsule())
                        }
                        Text(detail).font(.subheadline).foregroundStyle(Color.ink2)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.ink2)
                }
                if let haiku {
                    HaikuPoem(haiku: haiku, font: .define, rule: rule,
                              reveal: state.finished ? .written(found: state.solved) : .hidden, ruled: true,
                              clue: state.finished ? .line : HaikuzyRules.clue(misses: save.number == HaikuzyBank.number() ? save.guesses.count : 0, answer: haiku.answer))
                        .padding(.top, 4)
                    HaikuCredit(haiku: haiku).frame(height: rule, alignment: .bottom)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Color.sheet))
            .overlay(shape.strokeBorder(Color.rule, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(SurfacePressStyle(shape: shape))
        .shadow(color: .shadow, radius: 16, y: 6)
        .modifier(OnRules(rule: rule))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(haiku, state: state, detail: detail))
        .accessibilityHint("Opens the game")
        .accessibilityAddTraits(.isButton)
    }

    private func accessibilityText(_ h: Haiku?, state: (finished: Bool, solved: Bool), detail: String) -> String {
        guard let h else { return "Haiklu, featured, \(detail)" }
        let poem = h.lines.map { $0.replacingOccurrences(of: Haiku.blank, with: state.finished ? h.answer : "blank") }
        return "Haiklu, featured, today's haiku: " + poem.joined(separator: ", ") + ", " + (h.author.map { "by \($0)" } ?? "a wordsword original") + ". " + detail
    }
}

/// Rounds a block up to a whole number of rules and sets it on the bottom one, leaving the gap
/// above it — the way `GameCard` sits on the grid, for a card whose height isn't known ahead.
private struct OnRules: ViewModifier {
    let rule: CGFloat
    func body(content: Content) -> some View { RuleSnap(rule: rule) { content } }
}

private struct RuleSnap: Layout {
    let rule: CGFloat
    /// The gap above the card, under whatever was written on the line before.
    var gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first?.sizeThatFits(proposal) else { return .zero }
        return CGSize(width: proposal.width ?? s.width, height: ((s.height + gap) / rule).rounded(.up) * rule)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let v = subviews.first else { return }
        let s = v.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        v.place(at: CGPoint(x: bounds.minX, y: bounds.maxY - s.height), proposal: ProposedViewSize(width: bounds.width, height: s.height))
    }
}
