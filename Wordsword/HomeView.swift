import SwiftUI
import SwiftData

/// Home = a sheet of ruled paper (the word of the day, and whatever else gets written on the page)
/// with the search floating at the bottom: the bar, the mic, and a clock that slides your past words
/// up on a sheet behind them. Natural-AI layout, wordsword content.
/// The mic in the search field listens for a spoken word instead (see `Voice.swift`).
struct HomeView: View {
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Word.lastLookedUp, order: .reverse) private var words: [Word]
    @State private var input = ""
    @State private var limit = 10
    /// The history sheet is up. Only the clock opens it; the clock, the handle, the paper or a trip to
    /// a word puts it away. Typing doesn't touch it.
    @State private var expanded = false
    /// Bumped each time the clock opens history: its hands wind back.
    @State private var rewind = 0
    @State private var voice = VoiceListener()
    @State private var hint: String?
    @State private var hintOffersSettings = false
    @State private var alternates: [String] = []
    @State private var voiceText = ""          // what the mic put in the field; edits past this drop the chips
    @State private var hintTask: Task<Void, Never>?
    @State private var beat = 0
    @State private var beatKind = SensoryFeedback.warning
    /// The chain from the last lookup, re-read on every return to Home. Oldest first.
    @State private var trail: [String] = []
    @FocusState private var focused: Bool

    /// The search row's height, the bar's (`SearchFieldShell`), so the clock is the mic's size.
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 44
    /// Room under the history list for the search row floating over it, the home indicator, and a gap.
    @ScaledMetric(relativeTo: .body) private var underRow: CGFloat = 140

    /// College rule, scaled with the text size — the writing grows, so the lines it sits on grow with
    /// it. Everything written on the paper is a whole number of these.
    @ScaledMetric(relativeTo: .body) private var rule: CGFloat = 28
    /// The knight swings when you come back from a word you typed or said — not from a tap on a word
    /// you already had. Set on the way out, spent on the way home.
    @State private var swingOnReturn = false
    @State private var swing = 0
    /// Where the writing starts, in screen coordinates. The rules are phased to it rather than the
    /// content being nudged onto them: the paper moves by up to a line and nobody sees it, whereas
    /// moving the writing would show.
    @State private var gridTop: CGFloat = 0
    /// The day the word-of-the-day banner was put away (✕, a flick up, or a tap that looked it up).
    /// It comes back with the next day's word.
    @AppStorage("wotd.dismissedOn") private var wotdDismissedOn = ""
    /// Today, re-read whenever the app comes back, so a banner put away last night returns this morning.
    @State private var day = Self.today
    /// The banner is only down while the page shows: the search sheet up hides it, the sheet coming
    /// down brings it back. A plain @State drives it, not the @AppStorage flag — changes to that
    /// arrive outside `withAnimation`, so the banner used to blink out instead of leaving.
    @State private var showBanner = false
    @State private var bannerHeight: CGFloat = 0
    private var bannerWanted: Bool { !expanded && !focused && wotdDismissedOn != day }

    /// 0 → typing, 1 → mic committed. Everything that recedes for voice reads this directly, so the
    /// whole transition tracks the finger instead of snapping when a timer fires.
    private var toVoice: CGFloat { voice.hold }

    /// Two strings share the input slot and the line below it. Fading them linearly leaves both
    /// half-lit on top of each other in the middle of every hold, so they dissolve out of phase:
    /// the old one is gone before the new one starts.
    private func fadeOut(_ t: CGFloat, by end: CGFloat = 0.4) -> Double { Double(1 - min(1, t / end)) }
    private func fadeIn(_ t: CGFloat, from start: CGFloat = 0.55) -> Double {
        Double(max(0, (t - start) / (1 - start)))
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.path) {
            ZStack(alignment: .top) {
                PaperBackground(spacing: rule, topInset: gridTop.truncatingRemainder(dividingBy: rule) - rule)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = false; closeHistory() }
                    .ignoresSafeArea(.keyboard)

                VStack(alignment: .leading, spacing: 0) {
                    // Under the banner the header is hidden, not just covered: the knight's plume
                    // rides above his frame and would peek over the banner's edge.
                    header.opacity(showBanner ? 0 : 1 - 0.85 * toVoice)
                        .allowsHitTesting(!showBanner)
                    paperContent
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { gridTop = $0 }
                        // Clear of the banner too, when it's floating over the header (52pt tall).
                        .padding(.top, showBanner ? max(16, 8 + bannerHeight + 12 - 52) : 16)
                        .opacity(fadeOut(toVoice))
                        .allowsHitTesting(toVoice == 0)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                // The page stays put under the keyboard. The games run taller than what's left above
                // it; without a zero minimum they hold Home open past the keyboard and the whole
                // screen re-centres, shoving the header under the status bar and the search row
                // under the keys.
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)

                // History: off screen until the clock calls it, then up under the header, sliding in
                // behind the search row, which stays where it is.
                BottomSheet(expanded: $expanded) {
                    sheetContent
                        // Voice gets the screen: the list recedes and only the field and its line stay.
                        .opacity(1 - toVoice)
                        .allowsHitTesting(toVoice == 0)
                } onGrab: {
                    // Reaching for the handle IS the request to stop typing.
                    focused = false
                }

                // Whatever's under the row fades out behind it (the history list, or the games while
                // the row rides the keyboard), so no words read through the glass or peek out below it.
                // At rest over the page there's nothing under it to hide.
                let under = expanded ? Color.sheet : Color.page
                LinearGradient(stops: [.init(color: under.opacity(0), location: 0),
                                       .init(color: under, location: 0.45)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: underRow)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(.container, edges: .bottom)
                    .opacity(expanded || focused ? 1 : 0)
                    .animation(reduceMotion ? nil : Motion.state, value: expanded || focused)
                    .allowsHitTesting(false)

                // Voice takes the middle of the page, and the whole screen is the "done" button: a tap
                // anywhere defines what was heard, same as the mic.
                if toVoice > 0 {
                    VoiceStage(voice: voice)
                        .opacity(fadeIn(toVoice, from: 0.2))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { voice.finish() }
                        .accessibilityAction { voice.finish() }
                        .transition(.opacity)
                }

                // The search row floats at the bottom over everything, page or history, and rides up
                // on the keyboard (this layer keeps the keyboard's safe area; the paper ignores it).
                searchBlock
                    .frame(maxHeight: .infinity, alignment: .bottom)

                // Always laid out, parked above the screen when it isn't down: it's measured and its
                // meaning is fetched before the first drop, so it never grows on the way in, and it
                // can leave with an animation because it never leaves the tree.
                wordOfTheDay
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bannerHeight = $0 }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    // Parked clear of the top edge: its height, the 8 above it, the tallest top safe
                    // area (~62) and its shadow (~28). Not measured on screen — a global frame read
                    // under this offset includes it, and the two chase each other.
                    .offset(y: showBanner || reduceMotion ? 0 : -(bannerHeight + 110))
                    .opacity(showBanner ? fadeOut(toVoice) : reduceMotion ? 0 : 1)
                    .allowsHitTesting(showBanner && toVoice == 0)
                    .accessibilityHidden(!showBanner)
                    .zIndex(1)
            }
            // Keyboard up, a flick down anywhere above it (page or bar) puts it away. Not while the
            // history sheet is up: its list already drags the keys down with the scroll.
            .flickDownDismissesKeyboard(focused && !expanded) { focused = false }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .define(let w):        DefineView(word: w).id(w)   // fresh chat per word, even on in-place route swaps (deep links)
                case .resume(let saved):    DefineView(word: saved.last ?? "", trail: saved).id(saved.joined(separator: ">"))
                case .library:              LibraryView()
                case .wordlist(let id):     WordlistDetailView(listID: id)
                case .flashcards(let id):   FlashcardsView(listID: id)
                case .settings:             SettingsView()
                case .games:                GamesHubView()
                case .wordWheel:            WordWheelView()
                case .linkingWords:         LinkingWordsView()
                case .plexicon:             PlexiconView()
                case .haikuzy:              HaikuzyView()
                case .wordsFound:           WordsFoundView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        // The app icon opens on the page, the sheet at rest. Only the search widget's link
        // (`wordsword://define`) opens with the keyboard up. A link that landed before Home existed is
        // satisfied here; focus can't be taken on the tick the view is inserted — the assignment is
        // silently dropped and the keyboard never comes up — so wait out the splash's reveal first.
        .task {
            trail = LastSearch.chain
            for w in words { w.repairHeadline() }   // local and instant: library and flashcards read this line too
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, router.focusInput else { return }
            router.focusInput = false
            focused = true
        }
        // Up and away at once when the sheet rises (it has to clear before the sheet gets there), on
        // ✕, a flick or a new day; down only once the sheet has settled, as its own beat.
        .task(id: bannerWanted) {
            guard bannerWanted else {
                withAnimation(reduceMotion ? Motion.state : Motion.lift) { showBanner = false }
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? Motion.state : Motion.drop) { showBanner = true }
        }
        .onChange(of: router.focusInput) { _, f in if f { router.focusInput = false; raiseKeyboard() } }
        .onChange(of: router.path) { _, p in
            if p.isEmpty {
                if swingOnReturn {
                    swingOnReturn = false
                    // Wait out the pop so the swing lands on a page that's already there.
                    if !reduceMotion { Task { try? await Task.sleep(for: .milliseconds(320)); swing += 1 } }
                }
                input = ""; alternates = []; clearHint()
                withAnimation(reduceMotion ? nil : Motion.state) { trail = LastSearch.chain }
                // Back from a definition with no keyboard: the page, with the sheet at rest.
                withAnimation(reduceMotion ? nil : Motion.sheet) { expanded = false }
            }
        }
        .onChange(of: input) { _, v in
            if !alternates.isEmpty, v != voiceText { withAnimation(Motion.state) { alternates = [] } }
        }
        // A call, or the app going away mid-listen: drop the mic, navigate nowhere.
        // Back after midnight: a new day, so tomorrow's banner is today's.
        .onChange(of: scenePhase) { _, p in
            if p != .active { voice.abort() } else { withAnimation(reduceMotion ? nil : Motion.sheet) { day = Self.today } }
        }
        .onDisappear { voice.abort() }
        // The keyboard leaves only when the mic actually commits.
        .onChange(of: voice.live) { _, live in if live { focused = false } }
        .sensoryFeedback(trigger: voice.live) { _, live in live ? .impact(flexibility: .soft) : nil }
        .sensoryFeedback(trigger: beat) { _, _ in beatKind }
        #if DEBUG
        .onChange(of: router.debug) { _, d in
            switch d {
            case "voice:idle":      voice.debugPose(hold: 0); clearHint(); alternates = []; input = ""
            case "voice:arming":    voice.debugPose(hold: 0.45); focused = false
            case "voice:listening": voice.debugPose(hold: 1, loud: true); focused = false
            case "voice:speaking":  voice.debugPose(hold: 1, heard: "ephemeral", loud: true); focused = false
            case "voice:settled":   voice.debugPose(hold: 1, heard: "ephemeral", settled: true, loud: true); focused = false
            case "voice:uncertain": voice.debugPose(hold: 0); handle(.uncertain("cognitive dissonance", ["cognitive", "dissonance", "dissonant"]))
            case "voice:nothing":   voice.debugPose(hold: 0); input = ""; handle(.nothing)
            case "voice:denied":    voice.debugPose(hold: 0); input = ""; handle(.blocked(.micOff))
            default: break
            }
        }
        #endif
    }

    // MARK: header — the knight, library, settings
    private var header: some View {
        HStack {
            // Listening, he's down in the middle of the page instead.
            KnightMark(swing: swing).frame(width: 44, height: 44).opacity(1 - toVoice)
            Spacer()
            GlassIcon("books.vertical", "Library") { router.path.append(.library) }
            GlassIcon("gearshape", "Settings") { router.path.append(.settings) }
        }
        .padding(.top, 8)
    }

    // MARK: the paper — what's written on the page under the header
    /// The search moved into the sheet and the word of the day floats above as a banner, so the page
    /// opens on the games. Rows go on the grid with `.onRule(_:spacing: rule)`. One block, not a
    /// group: the padding and the grid probe hung on it must land on the whole column, or each row
    /// gets its own padding and the rules phase to the last one.
    private var paperContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            GamesEntry(rule: rule)
        }
    }

    // MARK: the search — floating at the bottom of the screen. The whole point of the home page.
    /// The row (bar · mic · clock), and above it whatever the field has to say: the listening line, a
    /// voice hint, did-you-mean. At rest that's nothing.
    private var searchBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            caption
            // Listening, the bar folds into the mic and the clock steps out, so the mic is alone,
            // centred under the knight.
            HStack(spacing: 12) {
                searchField
                if toVoice == 0 { historyButton.transition(.opacity.combined(with: .scale(scale: 0.6))) }
            }
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : Motion.merge, value: toVoice > 0)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    /// The clock: past words. Switched on (pen glass) while the history sheet is up, and its hands
    /// wind back as the sheet rises. Same size and ink as the mic beside it.
    private var historyButton: some View {
        Button {
            if !expanded { focused = false; rewind += 1 }
            withAnimation(reduceMotion ? nil : Motion.sheet) { expanded.toggle() }
        } label: {
            Image(systemName: "clock")
                .font(.body.weight(.medium))
                .foregroundStyle(expanded ? Color.onPen : Color.ink)
                .windBack(rewind, active: !reduceMotion)
                .frame(width: barHeight, height: barHeight)
                .contentShape(Circle())
                .glassy(Circle(), tint: expanded ? .pen : nil)
        }
        .glassPress()
        .accessibilityLabel("History")
        .accessibilityHint(expanded ? "Hides your past words" : "Shows your past words")
        .accessibilityAddTraits(expanded ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: expanded)
    }

    private func closeHistory() {
        guard expanded else { return }
        withAnimation(reduceMotion ? nil : Motion.sheet) { expanded = false }
    }

    /// The search bar (`SearchFieldShell`): at rest a shorter pill with the mic beside it, and one wide
    /// bar while you type, talk, or have something in it. No submit button: the keyboard's "go" does it.
    private var searchField: some View {
        let listening = toVoice > 0
        return SearchFieldShell(focused: focused,
                         merged: (focused || !input.isEmpty) && !listening,
                         hasText: !input.isEmpty && !listening,
                         listening: listening,
                         // The row already holds the clock inside Home's margin: no extra inset at rest.
                         margin: SearchFieldShell<EmptyView>.restMargin,
                         neon: true,
                         collapsed: listening) {
            inputLine
        } mic: {
            if listening { voice.finish() } else { listen() }
        } clear: {
            input = ""; alternates = []
        }
        // The live mic swells a little, so it reads as the one thing on the screen.
        .scaleEffect(listening && !reduceMotion ? 1.18 : 1)
        .animation(reduceMotion ? nil : Motion.state, value: input.isEmpty)
    }

    /// Word of the day, floating over the header (`WordOfTheDayBanner`). The meaning comes from your
    /// library when you've looked the word up before, so a known word never costs a fetch. A tap is
    /// a search like any typed word (the knight swings on the way back), and puts the banner away.
    private var wordOfTheDay: some View {
        let word = WordOfTheDay.today
        return WordOfTheDayBanner(word: word,
                                  known: words.first { $0.text.caseInsensitiveCompare(word) == .orderedSame }?.definition) {
            swingOnReturn = true
            router.path.append(.define(word))
            wotdDismissedOn = day
        } dismiss: {
            wotdDismissedOn = day       // `bannerWanted` flips and the banner lifts away
        }
        .id(word)       // a new day is a new word
    }

    private static var today: String { Date.now.formatted(.iso8601.year().month().day()) }

    /// The system search bar's type: body, regular. A long phrase scrolls inside the field.
    private let inputFont = Font.body

    private var inputLine: some View {
        ZStack(alignment: .leading) {
            // What the mic hears shows under the knight (`VoiceStage`); the bar is folded away by then.
            if input.isEmpty {
                Text("Search a word").font(inputFont).foregroundStyle(Color.ink2.opacity(0.8))
            }
            TextField("", text: $input)
                .font(inputFont).foregroundStyle(Color.ink)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.go)
                .focused($focused)
                .onSubmit(go)
                .accessibilityLabel("Word to define")
        }
        .animation(reduceMotion ? nil : Motion.state, value: input.isEmpty)
    }

    /// What the field has to say, above it. Listening, it's the pen line that moves with your voice
    /// plus a caption that says so — motion is never the only signal the mic is live (the page has
    /// already faded, so it's written straight on the paper). A voice miss, a blocked mic or
    /// did-you-mean lands on a small sheet, since the page under it is still showing. At rest it's
    /// nothing at all.
    @ViewBuilder private var caption: some View {
        if toVoice == 0, hint != nil || !alternates.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let hint {
                    // Side by side while it fits; stacked once the text size says it doesn't.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { hintText(hint); settingsLink }
                        VStack(alignment: .leading, spacing: 4) { hintText(hint); settingsLink }
                    }
                }
                if !alternates.isEmpty { didYouMean }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheetSurface(radius: 20)
            .transition(.opacity.combined(with: .offset(y: 6)))
        }
    }

    private func hintText(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Color.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var settingsLink: some View {
        if hintOffersSettings {
            Button("Open Settings", action: openSettings)
                .font(.footnote.weight(.semibold)).foregroundStyle(Color.pen)
                .fixedSize()
        }
    }

    /// Speech that didn't come back as one clean word: the text lands in the input, and whatever
    /// else was in there is offered rather than guessed at. Same language as the chat's did-you-mean.
    private var didYouMean: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Not sure I caught that. Did you mean:").font(.body).foregroundStyle(Color.ink2)
            FlowChips(items: alternates, style: .primary) { pick in
                input = pick
                alternates = []
                go()
            }
        }
    }

    // MARK: - keyboard
    // The search row sits above the keyboard by itself (its layer keeps the keyboard safe area), so
    // there is no choreography: focus the field.
    private func raiseKeyboard() { focused = true }

    private func go() {
        let w = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return }
        alternates = []
        swingOnReturn = true
        router.path.append(.define(w))
    }

    // MARK: - voice
    /// The mic button. Listens until you stop talking or tap it again.
    private func listen() {
        guard toVoice == 0 else { return }
        clearHint()
        withAnimation(Motion.state) { alternates = [] }
        focused = false
        Task {
            UIAccessibility.post(notification: .announcement, argument: "Listening")
            handle(await voice.listenHandsFree())
        }
    }

    private func handle(_ outcome: VoiceOutcome) {
        switch outcome {
        case .cancelled:
            break                                           // stopped before the mic came up
        case .word(let w):
            pulse(.impact(flexibility: .rigid))
            input = ""
            swingOnReturn = true
            router.path.append(.define(w))
            return                                          // the chat takes over; nothing to type into here
        case .uncertain(let text, let picks):
            pulse(.warning)
            voiceText = text
            input = text
            withAnimation(Motion.state) { alternates = picks }
            UIAccessibility.post(notification: .announcement, argument: "Heard \(text). Check it, or pick another.")
        case .nothing:
            pulse(.warning)
            show("Didn't catch that — tap the mic and speak a little closer.")   // wraps to two lines on narrow screens
        case .blocked(let b):
            pulse(.warning)
            show(b.message, settings: b.offersSettings)
        }
        // Every outcome that stays on this screen hands the line back, keyboard and all. Without this,
        // a denied mic left the input looking live with no way to type into it.
        raiseKeyboard()
    }

    private func show(_ text: String, settings: Bool = false) {
        hintTask?.cancel()
        withAnimation(Motion.state) { hint = text; hintOffersSettings = settings }
        UIAccessibility.post(notification: .announcement, argument: text)
        hintTask = Task {
            try? await Task.sleep(for: .seconds(settings ? 8 : 3.4))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.state) { hint = nil; hintOffersSettings = false }
        }
    }

    private func clearHint() {
        hintTask?.cancel()
        hint = nil
        hintOffersSettings = false
    }

    private func pulse(_ kind: SensoryFeedback) { beatKind = kind; beat += 1 }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: the history sheet — your past words, where you left off first
    @ViewBuilder private var sheetContent: some View {
        history
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, underRow)      // the last row scrolls clear of the search row over it
    }

    private func accessibleTrail(_ last: String) -> String {
        trail.count > 1
            ? "Your previous word: \(last), from \(trail.dropLast().joined(separator: ", "))"
            : "Your previous word: \(last)"
    }

    /// Newest first, minus the newest itself — that one is the first row, and repeating it a row
    /// later just reads as a duplicate. Matched by word rather than dropping the first row, so an
    /// empty trail (nothing to resume) still lists everything.
    private var recent: [Word] {
        words.filter { $0.text.caseInsensitiveCompare(trail.last ?? "") != .orderedSame }
    }

    @ViewBuilder private var history: some View {
        if words.isEmpty {
            HStack(alignment: .top, spacing: 14) {
                KnightDoodle(pose: .idle, color: .ink, accent: .pen).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your words will collect here.").font(.body.weight(.medium)).foregroundStyle(Color.ink)
                    Text("Every word you look up is saved to All — no more losing them in your search history.")
                        .font(.subheadline).foregroundStyle(Color.ink2)
                }
            }
            .padding(.top, 16)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                // Where the last lookup stopped, as the first row: same row as every other word, plus
                // the chain it came from when there is one. Tapping it reopens that chat with the whole
                // trail restored, so `sanguine › optimistic › rosy` comes back as those three tokens
                // with `rosy` current — the breadcrumb the user left, not a fresh lookup.
                if let last = trail.last {
                    wordRow(last, words.first { $0.text.caseInsensitiveCompare(last) == .orderedSame },
                            // Truncated from the head: the words nearest this one are the ones that explain it.
                            subline: trail.count > 1 ? "from " + trail.dropLast().joined(separator: " › ") : nil) {
                        router.path.append(.resume(trail))
                    }
                    .accessibilityLabel(accessibleTrail(last))
                    .accessibilityHint("Opens where you left off")
                }
                ForEach(recent.prefix(limit)) { w in
                    wordRow(w.text, w) { router.path.append(.define(w.text)) }
                        .onAppear { if w == recent.prefix(limit).last, limit < recent.count { limit += 10 } }
                }
                allWords
            }
        }
    }

    /// One recent word: the word, its part of speech, and the start of its definition pushed to the
    /// trailing edge. `record` is nil only when a word in the trail never made it into the library.
    private func wordRow(_ text: String, _ record: Word?, subline: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(text).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(Color.ink)
                        .layoutPriority(1)
                    if let record {
                        Text(record.partOfSpeech).font(.caption).foregroundStyle(Color.ink2)
                            .layoutPriority(1)
                        // Whatever the row has left, not a fixed column: wide phones and small type show more.
                        Text(record.definition).font(.subheadline).foregroundStyle(Color.ink2)
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.leading, 8)
                    } else {
                        Spacer(minLength: 8)
                    }
                }
                if let subline {
                    Text(subline).font(.footnote).foregroundStyle(Color.ink2)
                        .lineLimit(1).truncationMode(.head)
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The list's last line, not a control sitting above it: same left edge, same rhythm, one step
    /// quieter than a word. The count is of everything, the previous word included, because "all" means all.
    private var allWords: some View {
        Button { router.path.append(.wordlist(nil)) } label: {
            HStack(spacing: 6) {
                Text("All ^[\(words.count) word](inflect: true)")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.pen)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Color.ink2)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens your full word list")
    }
}

// MARK: - History sheet: parked under the screen edge until called, then up to just under the header.
/// It slides up behind Home's floating search row (which never moves) and scrolls its list. The
/// handle drags it back down or, tapped, puts it away.
struct BottomSheet<Content: View>: View {
    @Binding var expanded: Bool
    /// Where the open sheet's top edge stops, below the top safe area: just under the header.
    var top: CGFloat = 72
    @ViewBuilder var content: Content
    /// The handle was touched — dragged or tapped. Either way the user is done with the keyboard.
    var onGrab: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A drag that doesn't close springs back rather than snapping.
    @GestureState(resetTransaction: Transaction(animation: Motion.sheet)) private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            // Closed, it's parked past its own shadow below the bottom edge (or the keyboard's top).
            let y = expanded ? top + max(-24, drag) : h + 40

            VStack(spacing: 0) {
                Capsule().fill(Color.rule).frame(width: 40, height: 5)
                    .frame(maxWidth: .infinity, minHeight: 27)
                    .contentShape(Rectangle())
                    .gesture(dragGesture)
                    .accessibilityLabel("Close history")
                    .accessibilityAddTraits(.isButton)
                    .onTapGesture { onGrab(); withAnimation(anim) { expanded = false } }
                ScrollView {
                    content
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(height: h - top + 24, alignment: .top)
            .frame(maxWidth: .infinity)
            .sheetSurface(corners: [.topLeft, .topRight])
            .offset(y: y)
            // Keyed to open/closed, not to `y`: the keyboard moves the parked sheet with its own
            // curve, and a spring of ours there would lag it into view as the keyboard drops.
            .animation(anim, value: expanded)
            .allowsHitTesting(expanded)
            .accessibilityHidden(!expanded)
        }
        .ignoresSafeArea(.container, edges: .bottom)   // sit on the screen edge, but still rise above the keyboard
    }

    private var anim: Animation? { reduceMotion ? .linear(duration: 0.12) : Motion.sheet }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($drag) { v, s, _ in s = v.translation.height }
            .onChanged { _ in onGrab() }
            .onEnded { v in
                if v.predictedEndTranslation.height > 60 { withAnimation(anim) { expanded = false } }
            }
    }
}

private extension View {
    /// The history clock winding back: its hands sweep a turn backwards (iOS 18), a bounce before that.
    @ViewBuilder func windBack(_ trigger: Int, active: Bool) -> some View {
        if !active { self }
        else if #available(iOS 18, *) { symbolEffect(.rotate.counterClockwise.byLayer, value: trigger) }
        else { symbolEffect(.bounce, value: trigger) }
    }
}

// MARK: - voice: the knight listens in the middle of the page

/// The knight, the pen line that moves with your voice just under him, what he's heard so far, and a
/// caption — motion is never the only sign the mic is live. Its own view so the ~30 level updates a
/// second redraw this, not all of Home.
private struct VoiceStage: View {
    let voice: VoiceListener
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            ListeningKnight(level: voice.levels.last ?? 0, sure: voice.settled)
                .frame(width: 120, height: 120)
            ListeningRule(levels: voice.levels, draw: 1)
                .doodle(.pen, width: 2)
                .frame(width: 220, height: 22)       // a Shape is greedy; pin it
            // Grey while it's still a guess, ink once the recogniser commits: the "I got that" cue.
            Text(voice.heard.isEmpty ? " " : voice.heard)
                .font(.logo)
                .foregroundStyle(voice.settled ? Color.ink : Color.ink2)
                .lineLimit(1).minimumScaleFactor(0.5)
                .animation(reduceMotion ? nil : Motion.feedback, value: voice.settled)
            Text("Listening — tap anywhere when you're done")
                .font(.caption).foregroundStyle(Color.ink2)
        }
        .padding(.horizontal, 40)
        .offset(y: -32)        // optical centre: the mic row weighs down the bottom
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Double-tap when you're done")
    }
}

/// He sways the whole time the mic is open, so the page reads as live even in silence; leans in and
/// lifts with how loud you are; and raises his sword once the recogniser is sure of the word.
private struct ListeningKnight: View {
    var level: CGFloat
    var sure: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let lift = reduceMotion ? 0 : level
        KnightDoodle(pose: sure ? .cheer : .idle, color: .ink, accent: .pen)
            .rotationEffect(.degrees(Double(lift) * 8), anchor: .bottom)
            .offset(y: -lift * 10)
            .animation(.spring(response: 0.2, dampingFraction: 0.55), value: lift)
            .phaseAnimator(reduceMotion ? [false] : [false, true]) { knight, right in
                knight.rotationEffect(.degrees(right ? 3 : -3), anchor: .bottom)
            } animation: { _ in .easeInOut(duration: 0.7) }
            .accessibilityHidden(true)
    }
}
