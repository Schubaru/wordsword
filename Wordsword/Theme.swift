import SwiftUI

// Tokens from DESIGN.md (OKLCH → sRGB). Light / dark resolved by the system.
extension Color {
    private static func dyn(_ light: UInt32, _ dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark).withAlphaComponent(darkAlpha) : UIColor(hex: light) })
    }
    static let page        = dyn(0xFFFFFF, 0x0B0D12)   // the paper
    static let sheet       = dyn(0xFFFFFF, 0x151922)   // a sheet lying on the paper (Natural-style stacked surface)
    static let ink         = dyn(0x151B24, 0xE9EBEF)
    static let ink2        = dyn(0x575E69, 0xA1A5AB)
    static let pen         = dyn(0x000000, 0xFFFFFF)   // primary: black on paper, inverted in dark
    static let highlighter = dyn(0xFFE244, 0xD6B529, darkAlpha: 0.5)   // yellow: the first of the four highlighters — Linking words' easiest group
    /// The rest of the pencil case. Only ever marks a solved group in Linking words; in dark mode each
    /// sits at half strength over `sheet` so `ink` on it stays past 4.5:1.
    static let highlighterGreen = dyn(0xB7F0A2, 0x6FB04A, darkAlpha: 0.5)
    static let highlighterBlue  = dyn(0xA6DCFF, 0x4A9BE0, darkAlpha: 0.5)
    static let highlighterPink  = dyn(0xFFB7DC, 0xD05C9A, darkAlpha: 0.5)
    /// Haiklu's "the word, given": what you ran out of guesses on. Green is what you found.
    static let highlighterPurple = dyn(0xD9C4FF, 0x9466E8, darkAlpha: 0.5)
    static let rule        = dyn(0xDADEE5, 0x1C1F24)   // hairline dividers
    static let edge        = dyn(0xC3C8D1, 0x343B48)   // the outline on grouped-list sections: white-on-white needs a real edge
    static let paperRule   = dyn(0xE4E7EC, 0x1B2536)   // college-rule lines (decorative, under everything)
    static let margin      = dyn(0xF0837A, 0x6E3A38)   // the red margin line
    static let penWash: Color = .pen.opacity(0.10)
    static let shadow: Color = .black.opacity(0.10)
    /// Text/icons sitting ON pen: white on the black button, near-black on the inverted dark-mode one.
    static let onPen       = dyn(0xFFFFFF, 0x0B1220)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    static let headword = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let ghost    = Font.system(size: 38, weight: .bold, design: .rounded)   // the home input: giant, no box
    static let logo     = Font.system(.title2, design: .rounded).weight(.bold)
    static let define   = Font.system(.title3, design: .serif)          // it's a book
    static let pos      = Font.system(.subheadline, design: .rounded).weight(.semibold)
    static let pron     = Font.system(.footnote, design: .rounded).weight(.semibold)   // SANG-gwin
}

// MARK: - Motion (DESIGN.md: feedback 120 · state 220 · reveal 350; no bounce)
enum Motion {
    static let feedback = Animation.smooth(duration: 0.12)
    static let state    = Animation.smooth(duration: 0.22)
    static let reveal   = Animation.smooth(duration: 0.35)
    /// Sheets settling after a drag: critically damped, no overshoot.
    static let sheet    = Animation.spring(response: 0.42, dampingFraction: 0.9)
    /// A sheet clearing out before the keyboard arrives: ease-out-quint, gone by 150ms.
    static let sheetExit = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.18)
    /// The word of the day coming down, the way a notification does: a hair past, then settled.
    static let drop     = Animation.spring(response: 0.55, dampingFraction: 0.8)
    /// …and going back up: ease-out-quint, so a flick carries straight on out of the top.
    static let lift     = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.32)
    /// The sword slash: ease-out-expo, decisive.
    static let slash    = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.42)
    /// The search pill absorbing the mic. The two glass shapes touch in the first quarter of the
    /// travel, so a fast-starting spring rushed the melt through in a couple of frames; an
    /// ease-in-out lets them drift together, meet slowly, and flow into one with no overshoot.
    static let merge    = Animation.timingCurve(0.45, 0, 0.2, 1, duration: 0.55)
}

extension View {
    /// Interactive Liquid Glass on the iOS 26 SDK (it flexes and lights under the finger, so it's for
    /// controls only); material glass on older toolchains. `tint` fills it: a control that's switched
    /// on goes pen, the colour of the live thing.
    @ViewBuilder func glassy(_ shape: some InsettableShape = Capsule(), tint: Color? = nil) -> some View {
        let rimmed = glassRim(shape, visible: tint == nil)
        #if compiler(>=6.2)
        if #available(iOS 26, *) { rimmed.glassEffect(.regular.tint(tint).interactive(), in: shape) }
        else { rimmed.background(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.ultraThinMaterial), in: shape) }
        #else
        rimmed.background(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.ultraThinMaterial), in: shape)
        #endif
    }

    /// Chrome pinned under a scrolling page: the system's bar on iOS 26, which softens what scrolls
    /// beneath glass controls; a plain inset before that.
    @ViewBuilder func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) { safeAreaBar(edge: .bottom, spacing: 0) { bar() } }
        else { safeAreaInset(edge: .bottom, spacing: 0) { bar() } }
        #else
        safeAreaInset(edge: .bottom, spacing: 0) { bar() }
        #endif
    }

    /// Clear glass on white paper has no edge, so glass controls carry the same 1pt `rule` hairline as
    /// every other container on the page. It's drawn as the glass's content, so it flexes with it.
    func glassRim(_ shape: some InsettableShape, visible: Bool = true) -> some View {
        overlay { shape.strokeBorder(Color.rule, lineWidth: 1).opacity(visible ? 1 : 0).allowsHitTesting(false) }
    }

    /// Ruled-paper hairline under a row.
    func ruled() -> some View {
        overlay(alignment: .bottom) { Rectangle().fill(Color.rule).frame(height: 1) }
    }

    /// A sheet lying on the paper: white surface, soft lifted shadow, hairline edge (so it still reads in dark mode).
    func sheetSurface(radius: CGFloat = 28, corners: UIRectCorner = .allCorners) -> some View {
        background {
            UnevenRoundedRectangle(cornerRadii: .init(
                topLeading: corners.contains(.topLeft) ? radius : 0, bottomLeading: corners.contains(.bottomLeft) ? radius : 0,
                bottomTrailing: corners.contains(.bottomRight) ? radius : 0, topTrailing: corners.contains(.topRight) ? radius : 0),
                style: .continuous)
            .fill(Color.sheet)
            .overlay {
                UnevenRoundedRectangle(cornerRadii: .init(
                    topLeading: corners.contains(.topLeft) ? radius : 0, bottomLeading: corners.contains(.bottomLeft) ? radius : 0,
                    bottomTrailing: corners.contains(.bottomRight) ? radius : 0, topTrailing: corners.contains(.topRight) ? radius : 0),
                    style: .continuous)
                .strokeBorder(Color.rule, lineWidth: 1)
            }
            .shadow(color: .shadow, radius: 24, y: -2)
        }
    }
}

/// The page every screen sits on: college-ruled paper in the app's tokens.
struct PaperBackground: View {
    var spacing: CGFloat = 28
    var topInset: CGFloat = 0
    var body: some View { Paper(page: .page, rule: .paperRule, margin: .margin, spacing: spacing, topInset: topInset) }
}

extension View {
    /// Writes this line on the paper: the row is `lines` rules tall and the text's baseline sits on the
    /// rule that closes it, so descenders cross the line the way they do in a notebook. Rows tile, so a
    /// column of them stays on the grid — as long as the paper's rules are phased to the column's top.
    func onRule(_ lines: Int = 1, spacing: CGFloat) -> some View {
        alignmentGuide(.bottom) { $0[.lastTextBaseline] }
            // minHeight, not height: a line that wraps (a long hint, a translation) takes the room it
            // needs and pushes the rest of the block down a little rather than being cut off.
            .frame(minHeight: CGFloat(lines) * spacing, alignment: .bottom)
    }
}

/// The one full-width primary action, used by every CTA in onboarding, the account flow and the
/// account prompts. Same shape everywhere so "this is the button that moves me forward" is learned
/// once. `.filled` is the primary; the outlined variant is the alternative beside it.
struct CTAStyle: ButtonStyle {
    enum Weight { case filled, outlined, quiet }
    var weight: Weight = .filled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(weight == .filled ? Color.onPen : (weight == .quiet ? Color.ink2 : Color.ink))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                switch weight {
                case .filled:   Capsule().fill(Color.pen)
                case .outlined: Capsule().fill(configuration.isPressed ? Color.ink.opacity(0.06) : Color.sheet)
                                    .overlay { Capsule().strokeBorder(Color.rule, lineWidth: 1) }
                case .quiet:    Color.clear
                }
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.feedback, value: configuration.isPressed)
    }
}

/// Press feedback: 0.96 scale, 120ms. Used for every chip/pill so the vocabulary is consistent.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Motion.feedback, value: configuration.isPressed)
    }
}

/// A slightly wobbly hand-drawn stroke — the highlighter/underline doodle.
/// `progress` 0…1 draws it left→right (the reveal). Deterministic wobble so it doesn't jitter on redraw.
struct DoodleStroke: Shape {
    var progress: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y = r.midY
        p.move(to: CGPoint(x: r.minX, y: y + 1))
        let steps = 6
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = r.minX + r.width * t
            let wobble = sin(t * .pi * 3) * r.height * 0.12
            p.addQuadCurve(to: CGPoint(x: x, y: y + wobble),
                           control: CGPoint(x: x - r.width / CGFloat(steps) / 2, y: y - wobble))
        }
        return p.trimmedPath(from: 0, to: progress)
    }
}

/// The wordmark: "wordsword" with the pen underline. Used on the splash and onboarding; Home wears the knight.
struct Wordmark: View {
    var font: Font = .logo
    var body: some View {
        Text("wordsword")
            .font(font).foregroundStyle(Color.ink)
    }
}

// MARK: - Grouped-list containers
/// Where a row sits in its section. The section outline is drawn one row at a time — verticals on
/// every row, the rounded cap only on the ends — so a group of rows reads as one sheet with an
/// edge instead of white-on-white. No dividers between rows: whitespace separates them, as on Home.
/// Lists using these rows are `.grouped`, not `.insetGrouped`: the inset style clips every section
/// to its rounded shape, which would cut the shadow off, so the card is drawn here instead.
enum SheetRowEdge {
    case only, first, middle, last
    static func at(_ i: Int, of n: Int) -> SheetRowEdge { n <= 1 ? .only : i == 0 ? .first : i == n - 1 ? .last : .middle }
}

extension SheetRowEdge {
    /// Matches iOS 26's inset-grouped section corner, so these cards sit beside system ones.
    fileprivate static let radius: CGFloat = 26
    /// Gap between the screen edge and the card. Matches the list's own margin, so section
    /// headers and footers line up with the card edge before `.sheetSectionLabel()` nudges them in.
    fileprivate static let cardInset: CGFloat = 16
    /// Text inset inside the card.
    fileprivate static let inner: CGFloat = 20

    fileprivate var closesTop: Bool { self == .only || self == .first }
    fileprivate var closesBottom: Bool { self == .only || self == .last }

    /// Space inside the row but outside the card. List cells clip to their bounds, so the shadow
    /// has to fall inside the first and last rows; this is its room.
    fileprivate var room: EdgeInsets {
        EdgeInsets(top: closesTop ? 10 : 0, leading: Self.cardInset, bottom: closesBottom ? 16 : 0, trailing: Self.cardInset)
    }

    /// Row content inset: the shadow's room plus the padding inside the card. Set explicitly on
    /// every row so tappable rows (which zero their list insets to let the press wash reach the
    /// card edges) stay aligned with plain ones.
    fileprivate var insets: EdgeInsets {
        EdgeInsets(top: room.top + 11, leading: room.leading + Self.inner,
                   bottom: room.bottom + 11, trailing: room.trailing + Self.inner)
    }

    fileprivate var shape: UnevenRoundedRectangle {
        let top = closesTop, bottom = closesBottom
        return UnevenRoundedRectangle(cornerRadii: .init(
            topLeading: top ? Self.radius : 0, bottomLeading: bottom ? Self.radius : 0,
            bottomTrailing: bottom ? Self.radius : 0, topTrailing: top ? Self.radius : 0), style: .continuous)
    }
}

private struct SheetRowSurface: View {
    let edge: SheetRowEdge
    var body: some View {
        ZStack {
            // The shadow and the outline are both cast by the card shape continued past any side
            // that runs into a neighbouring row and clipped back to the row there — so a section
            // reads as one card with one unbroken edge and one shadow.
            edge.shape.fill(Color.sheet)
                .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                .padding(.top, edge.closesTop ? 0 : -40).padding(.bottom, edge.closesBottom ? 0 : -40)
            edge.shape.fill(Color.sheet)
                .overlay {
                    edge.shape.strokeBorder(Color.edge, lineWidth: 1)
                        .padding(.top, edge.closesTop ? 0 : -2)
                        .padding(.bottom, edge.closesBottom ? 0 : -2)
                }
        }
        .padding(edge.room)
        .clipped()
    }
}

/// A tappable grouped-list row. SwiftUI drops the system highlight once a row carries a custom
/// background, so the press wash is drawn here — clipped to the row's own corners so it can't
/// spill outside the section outline.
struct SheetRowButtonStyle: ButtonStyle {
    let edge: SheetRowEdge
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(edge.insets)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                edge.shape.fill(Color.ink.opacity(configuration.isPressed ? 0.05 : 0))
                    .padding(edge.room)
            }
            .animation(Motion.feedback, value: configuration.isPressed)
    }
}

extension View {
    /// A grouped-list row that reads as a sheet lying on the paper: white fill, hairline edge.
    /// Pass where the row sits in its section so the outline closes at the ends.
    func sheetRow(_ edge: SheetRowEdge = .only) -> some View {
        listRowBackground(SheetRowSurface(edge: edge)).listRowInsets(edge.insets)
            .listRowSeparator(.hidden).listSectionSeparator(.hidden)
    }

    /// The same row, tappable: the button label fills the row so its press wash does too.
    func sheetRowButton(_ edge: SheetRowEdge = .only) -> some View {
        buttonStyle(SheetRowButtonStyle(edge: edge))
            .listRowInsets(EdgeInsets())
            .listRowBackground(SheetRowSurface(edge: edge))
            .listRowSeparator(.hidden).listSectionSeparator(.hidden)
    }

    /// A section header or footer over these cards: lined up with the text inside them.
    func sheetSectionLabel() -> some View { padding(.horizontal, SheetRowEdge.inner) }

    /// The same, for rows generated by a `ForEach`.
    func sheetRow(_ i: Int, of n: Int) -> some View { sheetRow(.at(i, of: n)) }
    func sheetRowButton(_ i: Int, of n: Int) -> some View { sheetRowButton(.at(i, of: n)) }
}

/// Press feedback for a tappable surface (a card, not a chip): the same 0.98 nudge as `CTAStyle`
/// plus a light ink wash, so a container that reads as raised also reads as pressable.
struct SurfacePressStyle<S: Shape>: ButtonStyle {
    var shape: S
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // On top, not behind: a card has its own opaque fill, which would hide a wash underneath.
            .overlay { shape.fill(Color.ink.opacity(configuration.isPressed ? 0.06 : 0)).allowsHitTesting(false) }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Motion.feedback, value: configuration.isPressed)
    }
}

// MARK: - Top-bar buttons and the screen header
/// The one top-bar affordance: an icon on glass. Home's library/settings, Define's back, and the back
/// and action on every pushed screen are all this button, so "the round glass thing is a top-bar
/// action" is learned once. 44pt because that's the tap target, whatever the glyph.
struct GlassIcon: View {
    let systemName: String
    let label: String
    let action: () -> Void

    init(_ systemName: String, _ label: String, action: @escaping () -> Void) {
        self.systemName = systemName; self.label = label; self.action = action
    }

    var body: some View {
        let button = Button(action: action) {
            Image(systemName: systemName)
                .font(.title3.weight(.medium)).foregroundStyle(Color.ink)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .glassy(Circle())
        }
        .accessibilityLabel(label)
        button.glassPress()
    }
}

/// Interactive glass does its own press (it flexes and lights under the finger), so a glass button's
/// label passes straight through: `PressStyle` would squash it twice and `.plain` dims the icon on top.
struct GlassPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

extension View {
    /// The press for a button drawn with `glassy` or `SearchFieldShell`: the glass's own on iOS 26,
    /// `PressStyle` before that (no interactive glass to do it).
    @ViewBuilder func glassPress() -> some View {
        if #available(iOS 26, *) { buttonStyle(GlassPressStyle()) } else { buttonStyle(PressStyle()) }
    }
}

/// The search bar, in two shapes. At rest it's a pill a little shorter than the row, with the mic as
/// its own glass button 16pt beside it, the pair centred `restMargin` in from the screen edges. Active
/// (typing, listening, text in it) the pill takes the full row and absorbs the mic: on iOS 26 the two
/// glass shapes share a container and morph into one, and the mic icon slides into the bar's trailing
/// slot. Inside the bar the mic becomes the clear button once there's text, like the system search bar.
/// Older systems get `sheet` capsules whose `rule` edge turns `pen` on focus. Home's sheet and Define's
/// bottom pill are both this, so searching looks and feels the same wherever it starts.
struct SearchFieldShell<Field: View>: View {
    var focused: Bool
    var merged: Bool
    var hasText: Bool
    var listening: Bool
    /// The side margin the caller already gives the bar; at rest the pair is pulled in to `restMargin`.
    var margin: CGFloat
    let field: Field
    let mic: () -> Void
    let clear: () -> Void
    /// The neon rim round the bar while it waits for a tap (at rest: unfocused, empty, not listening).
    var neon = false
    /// Voice, Home only: the bar folds away into the bubble and the bubble is all that's left, wearing
    /// the neon rim at a faster turn — the one live thing on the screen.
    var collapsed = false

    static var restMargin: CGFloat { 40 }
    /// False while the bar and bubble are moving. The bubble keeps its own glass then, so the container
    /// melts it into the bar as they meet (and pinches it off as they part), and the hairlines step
    /// aside so they don't cut across the joining glass. Once still, a merged bubble gives up its glass
    /// — one shape, one highlight, no ring — and the rims ease back in.
    @State private var settled = true
    /// `merged` as the glass is drawing it. It follows `merged` inside its own `Motion.merge`, so the
    /// settle step runs when that motion actually lands rather than on a guessed timer.
    @State private var shown: Bool
    /// Bumped per change, so a merge interrupted by an unmerge doesn't settle mid-flight.
    @State private var flight = 0
    @Namespace private var glassSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 44

    init(focused: Bool, merged: Bool, hasText: Bool, listening: Bool, margin: CGFloat,
         neon: Bool = false, collapsed: Bool = false,
         @ViewBuilder field: () -> Field, mic: @escaping () -> Void, clear: @escaping () -> Void) {
        self.focused = focused; self.merged = merged; self.hasText = hasText; self.listening = listening
        self.margin = margin; self.neon = neon; self.collapsed = collapsed
        self.field = field(); self.mic = mic; self.clear = clear
        _shown = State(initialValue: merged)
    }

    var body: some View {
        GlassGroup {
            // The bubble never leaves: merging, the gap closes past zero so the bar runs under it, the
            // two glass shapes melt together as they meet, and the bubble ends up as the bar's
            // trailing button — the mic, or clear once there's text.
            HStack(spacing: shown ? -height : 16) {
                // Collapsed, the bar leaves the group and its glass morphs into the bubble (matched by id).
                if !collapsed {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.body).foregroundStyle(Color.ink2)
                            .accessibilityHidden(true)
                        field
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, shown ? height : 12)
                    .frame(minHeight: height)
                    .searchSurface(Capsule(), focused: focused, paper: true, rim: settled, glass: true,
                                   flexes: false, id: "bar", in: glassSpace)
                    .anchorPreference(key: BarBounds.self, value: .bounds) { $0 }
                    // Its rim and words go with the glass, into the mic, instead of fading where it was.
                    .transition(.scale(scale: 0.15, anchor: .trailing).combined(with: .opacity))
                }

                Button(action: merged && hasText ? clear : mic) {
                    bubbleIcon
                        .frame(width: height, height: height)
                        .contentShape(Circle())
                        .searchSurface(Circle(), focused: false, paper: !shown,
                                       rim: !shown && settled, glass: !(shown && settled),
                                       flexes: !merged, id: "bubble", in: glassSpace)
                        .anchorPreference(key: BubbleBounds.self, value: .bounds) { $0 }
                }
                .glassPress()
                .accessibilityLabel(merged && hasText ? "Clear" : listening ? "Stop listening" : "Speak a word")
            }
        }
        // Over the group, not in it: grouped glass is drawn over anything laid on its shapes. Lit only
        // at rest, so it goes dark the moment the bar starts to merge.
        .overlayPreferenceValue(BarBounds.self) { bar in
            if neon, let bar {
                GeometryReader { g in
                    let r = g[bar]
                    NeonRim(shape: Capsule(), lit: !merged)
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                }
                // Collapsing, the bar shrinks into the mic; a fading rim left at its old spot reads as a ghost.
                .transition(.identity)
            }
        }
        // Listening, the rim moves to the lone bubble and turns three times as fast.
        .overlayPreferenceValue(BubbleBounds.self) { bubble in
            if neon, collapsed, let bubble {
                GeometryReader { g in
                    let r = g[bubble]
                    NeonRim(shape: Circle(), period: 2)
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, shown ? 0 : max(0, Self.restMargin - margin))
        .onChange(of: merged) { _, now in
            guard !reduceMotion else { shown = now; return }
            flight += 1
            let this = flight
            // Rims step aside quickly, the glass flows, and only once it has landed do the shapes
            // hand over (the bubble's glass morphs into the bar, matched by id) and the rims ease back.
            withAnimation(Motion.feedback) { settled = false }
            withAnimation(Motion.merge) { shown = now } completion: {
                guard this == flight else { return }
                withAnimation(Motion.reveal) { settled = true }
            }
        }
    }

    /// On its own it's ink, like the other glass buttons; inside the bar it steps back to the field's
    /// grey, and goes pen while it's listening — pen marks the live thing, like the focused field.
    private var bubbleIcon: some View {
        let clearing = merged && hasText
        return Image(systemName: clearing ? "xmark.circle.fill" : listening ? "mic.fill" : "mic")
            .font(.body.weight(.medium))
            .foregroundStyle(listening ? Color.pen : shown ? Color.ink2 : Color.ink)
            .contentTransition(.symbolEffect(.replace))
    }
}

extension View {
    /// A downward flick puts the keyboard away, so it never feels stuck behind "tap somewhere else".
    /// Only while `active`. It goes first, so a flick that starts on a button (a game card) doesn't
    /// also press it; a tap never moves far enough to be a drag, so it still reaches the button.
    func flickDownDismissesKeyboard(_ active: Bool, _ dismiss: @escaping () -> Void) -> some View {
        highPriorityGesture(
            DragGesture(minimumDistance: 16).onChanged { v in
                let t = v.translation
                if t.height > 32, t.height > abs(t.width) * 1.5 { dismiss() }
            },
            including: active ? .all : .subviews)
    }
}

private struct BarBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct BubbleBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// The website's "New" tag rim, for the app: a pink → purple → blue → cyan ring going round a
/// shape, with a blurred copy behind it as the glow. Same build as the CSS — one conic gradient
/// turned by a transform, masked to the edge — so the turning is the compositor's work. It marks
/// the one thing on a screen that's waiting for a tap, so it runs slower and fainter than the tag
/// (6s a turn against 3s), and Reduce Motion leaves it lit but still.
struct NeonRim<S: InsettableShape>: View {
    let shape: S
    var lit = true
    /// Seconds a turn: 6 waiting for a tap, 2 while the mic is live.
    var period: Double = 6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    /// The tag's four colours, out and back again. The tag closes its wheel cyan → pink, but on a
    /// long bar a quarter turn is squeezed into the 44pt under the centre and those two mix to
    /// grey there; going back through blue and purple keeps every join a clean one.
    private static var wheel: Gradient {
        let pink = Color(red: 1, green: 0.176, blue: 0.584), purple = Color(red: 0.722, green: 0.302, blue: 1)
        let blue = Color(red: 0.184, green: 0.482, blue: 1), cyan = Color(red: 0.094, green: 0.878, blue: 1)
        return Gradient(colors: [pink, purple, blue, cyan, blue, purple, pink])
    }

    var body: some View {
        GeometryReader { geo in
            // A square wide enough that its turning never uncovers a corner of the shape.
            let side = hypot(geo.size.width, geo.size.height)
            let wheel = Rectangle()
                .fill(AngularGradient(gradient: Self.wheel, center: .center))
                .frame(width: side, height: side)
                .rotationEffect(.degrees(turned ? 360 : 0))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                wheel.mask { shape.strokeBorder(lineWidth: 4) }.blur(radius: 6).opacity(0.3)
                wheel.mask { shape.strokeBorder(lineWidth: 1.25) }.opacity(0.65)
            }
        }
        .opacity(lit ? 1 : 0)
        .animation(reduceMotion ? nil : Motion.reveal, value: lit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: period).repeatForever(autoreverses: false)) { turned = true }
        }
    }
}

/// Glass shapes that can melt into each other (iOS 26); a plain pass-through before that. The spacing
/// is under the bar–mic gap, so at rest they stay two bubbles.
private struct GlassGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) { GlassEffectContainer(spacing: 12) { content } } else { content }
        #else
        content
        #endif
    }
}

private extension View {
    /// Glass on iOS 26 (shapes in one `GlassGroup` melt together); a paper `sheet` before that, which
    /// `paper: false` leaves off — paper can't melt, so the merged bubble just sits inside the bar (and
    /// on glass, drops its rim there, or the bar shows a ring around its own button).
    /// `rim` and `glass` are the glass side only: the hairline, and whether this shape has glass of its
    /// own (`.identity` hands it to whatever it has melted into).
    /// `id` names the shape to its container, so the glass morphs between the two layouts as a pair
    /// instead of being re-blobbed frame by frame.
    /// `flexes` is interactive glass (it swells under the finger and springs back). Only the bubble at
    /// rest gets it, as a button: interactive glass holds its own shape through that press-and-release,
    /// so a bar that flexes on the tap that focuses it sits out the merge and then jumps onto the mic.
    @ViewBuilder func searchSurface(_ shape: some InsettableShape, focused: Bool, paper: Bool,
                                    rim: Bool, glass: Bool, flexes: Bool,
                                    id: String, in space: Namespace.ID) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            glassRim(shape, visible: rim)
                .glassEffect(glass ? .regular.interactive(flexes) : .identity, in: shape)
                .glassEffectID(id, in: space)
        } else { paperSurface(shape, focused: focused, visible: paper) }
        #else
        paperSurface(shape, focused: focused, visible: paper)
        #endif
    }

    func paperSurface(_ shape: some InsettableShape, focused: Bool, visible: Bool) -> some View {
        background {
            shape.fill(Color.sheet)
                .overlay { shape.strokeBorder(focused ? Color.pen : Color.rule, lineWidth: 1) }
                .opacity(visible ? 1 : 0)
        }
    }
}

/// A screen's title, written on the paper. The system nav bar floats its title over the ruled grid
/// and gives no way to put it *on* one, so pushed screens carry this instead: glass icon buttons on
/// their own row, then the title two rules tall with its baseline on the rule that closes it — the
/// same grid the home input writes on.
///
/// The paper is phased to the title rather than the title nudged onto the paper, because the offset
/// between them is the top safe area (different on every device) plus the button row. Both ends are
/// measured in the same global space and the difference is the phase, so this lands the same in a
/// pushed screen (paper starts at the screen top) and in a sheet (paper starts at the sheet top).
struct PaperScreen<Trailing: View>: ViewModifier {
    let title: String
    var back = true
    let trailing: Trailing

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var rule: CGFloat = 28
    @State private var paperTop: CGFloat?
    @State private var titleTop: CGFloat?

    /// Rules land at `titleTop + k·rule`, so the title's baseline (two rules down) sits on one.
    private var phase: CGFloat {
        guard let paperTop, let titleTop else { return 0 }
        return (titleTop - paperTop).truncatingRemainder(dividingBy: rule) - rule
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .top) {
            PaperBackground(spacing: rule, topInset: phase)
            VStack(alignment: .leading, spacing: 0) {
                header
                content
            }
        }
        // The probe has to ignore the safe area the way the paper's canvas does, or it reports the
        // inset frame and the phase comes out one status bar off. In the background, not a layer:
        // a greedy safe-area-ignoring child would stretch the stack under the home indicator.
        .background { probe(PaperTop.self).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .swipeBack()
        .onPreferenceChange(PaperTop.self) { paperTop = $0 }
        .onPreferenceChange(TitleTop.self) { titleTop = $0 }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if back { GlassIcon("chevron.left", "Back") { dismiss() } }
                Spacer(minLength: 0)
                trailing
            }
            .frame(height: 44)
            Text(title)
                .font(.headword).foregroundStyle(Color.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .onRule(2, spacing: rule)
                .background { probe(TitleTop.self) }
                // `onRule` puts the baseline on the row's bottom edge, so descenders — and whatever
                // the screen puts first — land in the same band as the title. One rule of clearance
                // keeps them apart and still starts the content on a rule.
                .padding(.bottom, rule)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func probe<K: PreferenceKey>(_ key: K.Type) -> some View where K.Value == CGFloat? {
        GeometryReader { g in Color.clear.preference(key: key, value: g.frame(in: .global).minY) }
    }
}

// One reading each, and it can be zero (a pushed screen's paper starts at the top of the screen) —
// so the value is optional and the first real one wins. A plain CGFloat lets the sibling layers,
// which set nothing, reduce the measurement back to the default.
private struct PaperTop: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}
private struct TitleTop: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

extension View {
    /// A pushed screen: glass back button, the title on a rule, ruled paper behind.
    func paperScreen(_ title: String) -> some View {
        modifier(PaperScreen(title: title, trailing: EmptyView()))
    }
    /// The same, with one or more `GlassIcon`s trailing the back button.
    func paperScreen<T: View>(_ title: String, back: Bool = true, @ViewBuilder trailing: () -> T) -> some View {
        modifier(PaperScreen(title: title, back: back, trailing: trailing()))
    }
}

/// Hiding the nav bar takes the interactive pop gesture with it, and swipe-back is the one
/// navigation move people make without looking. This hands the same recogniser back, with a
/// delegate that only lets it start when there's something to pop — pulling on the root view
/// controller is what wedges a navigation stack.
private struct SwipeBack: UIViewControllerRepresentable {
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var nav: UINavigationController?
        func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool { (nav?.viewControllers.count ?? 0) > 1 }
    }

    final class Probe: UIViewController {
        var coordinator: Coordinator?
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let nav = navigationController, let coordinator else { return }
            coordinator.nav = nav
            nav.interactivePopGestureRecognizer?.delegate = coordinator
            nav.interactivePopGestureRecognizer?.isEnabled = true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> Probe {
        let vc = Probe(); vc.coordinator = context.coordinator; return vc
    }
    func updateUIViewController(_: Probe, context: Context) {}
}

extension View {
    /// Gives swipe-back to a pushed screen that hides the navigation bar.
    func swipeBack() -> some View { background { SwipeBack().frame(width: 0, height: 0) } }
}
