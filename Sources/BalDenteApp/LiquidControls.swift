import SwiftUI

/// Segmented control whose selection travels as a sliding, swelling Liquid Glass lens (click or drag across segments).
struct LiquidSegmentedPicker<Option: Hashable>: View {
    let options: [(value: Option, label: String)]
    @Binding var selection: Option
    var tint: Color? = nil
    var compact = false
    /// What VoiceOver calls the control (the visible title usually sits beside it).
    var label = ""

    @State private var dragging = false
    @State private var hovered: Option?
    /// The last value this drag selected, so one drag sends each change once (the binding may be helper state that lags).
    @State private var dragPick: Option?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    private var selectedIndex: Int {
        options.firstIndex { $0.value == (dragPick ?? selection) } ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let count = max(1, options.count)
            let inset: CGFloat = 3
            let innerW = max(0, geo.size.width - inset * 2)
            let segW = innerW / CGFloat(count)
            let glass: Glass = tint.map { .regular.tint($0.opacity(0.32)).interactive() } ?? .regular.interactive()
            // Too narrow for the labels (small window, many tabs): fall back to a menu so nothing is cut off.
            if segW < (compact ? 58 : 84) {
                Picker(label, selection: Binding(get: { selection }, set: { select($0) })) {
                    ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
                }
                .pickerStyle(.menu).labelsHidden().fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(scheme == .light ? Color.black.opacity(0.06) : Color.white.opacity(0.07))
                    .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.11), lineWidth: 1))

                // Persistent traveling lens: physically slides & swells across options instead of cross-fading.
                Capsule(style: .continuous)
                    .fill(Color.clear)
                    .frame(width: max(0, segW), height: max(0, geo.size.height - inset * 2))
                    .glassEffect(glass, in: .capsule)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.55), (tint ?? Color.white).opacity(0.16)],
                                               startPoint: .top, endPoint: .bottom),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: (tint ?? .black).opacity(dragging ? 0.24 : 0.12), radius: dragging ? 8 : 4, y: 1)
                    .scaleEffect(x: dragging && !reduceMotion ? 1.06 : 1.0, y: dragging && !reduceMotion ? 1.10 : 1.0)
                    .offset(x: inset + CGFloat(selectedIndex) * segW)
                    .animation(reduceMotion ? nil : .spring(duration: 0.40, bounce: 0.30), value: selectedIndex)
                    .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.35), value: dragging)

                HStack(spacing: 0) {
                    ForEach(options, id: \.value) { opt in
                        let selected = opt.value == selection
                        let isHovered = hovered == opt.value
                        Text(opt.label)
                            .font(.system(compact ? .caption : .callout, design: .rounded).weight(selected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(selected ? Color.primary : (isHovered ? Color.primary.opacity(0.90) : Color.secondary))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.horizontal, compact ? 8 : 12)
                            .contentShape(.capsule)
                            .onHover { inside in hovered = isEnabled && inside ? opt.value : (hovered == opt.value ? nil : hovered) }
                    }
                }
                .padding(inset)
            }
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if !dragging {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.35)) { dragging = true }
                        }
                        guard !options.isEmpty else { return }
                        let idx = min(count - 1, max(0, Int((v.location.x - inset) / max(1, segW))))
                        dragPick = options[idx].value   // the lens follows; the choice is sent once, on release
                    }
                    .onEnded { _ in
                        if let pick = dragPick { select(pick) }
                        dragPick = nil
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.3)) { dragging = false }
                    }
            )
            .allowsHitTesting(isEnabled)
            .opacity(isEnabled ? 1 : 0.5)
            // Keyboard: Tab to it, then the arrow keys. VoiceOver sees a standard segmented control.
            .focusable(isEnabled)
            .onKeyPress(.leftArrow) { step(-1) }
            .onKeyPress(.rightArrow) { step(1) }
            .accessibilityRepresentation {
                Picker(label, selection: Binding(get: { selection }, set: { select($0) })) {
                    ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
                }
                .pickerStyle(.segmented)
            }
            }
        }
        .frame(height: compact ? 30 : 36)
    }

    private func step(_ d: Int) -> KeyPress.Result {
        let i = selectedIndex + d
        guard options.indices.contains(i) else { return .ignored }
        select(options[i].value)
        return .handled
    }

    private func select(_ value: Option) {
        guard isEnabled, value != selection else { return }
        if reduceMotion {
            selection = value
        } else {
            withAnimation(.spring(duration: 0.40, bounce: 0.30)) { selection = value }
        }
    }
}

/// Range slider with a frosted pill thumb at rest that blooms into a clear refracting glass lens
/// on hover or press and squashes/stretches with drag velocity.
struct LiquidSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var tint: Color = .accentColor
    var height: CGFloat = 28

    @State private var dragging = false
    @State private var stretch: CGFloat = 0
    @State private var lastDragX: CGFloat?
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var span: Double { max(0.0001, range.upperBound - range.lowerBound) }
    private var fraction: CGFloat { CGFloat(min(1, max(0, (value - range.lowerBound) / span))) }

    var body: some View {
        GeometryReader { geo in
            let trackH: CGFloat = height < 24 ? 6 : 8
            let restW: CGFloat = height < 24 ? 18 : 22
            let restH: CGFloat = height < 24 ? 14 : 16
            let lensW: CGFloat = height < 24 ? 34 : 40
            let lensH: CGFloat = height < 24 ? 22 : 26
            let showLens = (dragging || hovered) && !reduceMotion && isEnabled
            let grow = !reduceMotion && isEnabled
            let thumbW = grow && dragging ? lensW : (grow && hovered ? restW * 1.22 : restW)
            let thumbH = grow && dragging ? lensH : (grow && hovered ? restH * 1.15 : restH)
            let usable = max(1, geo.size.width - restW)
            let cx = restW / 2 + fraction * usable

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(scheme == .light ? Color.black.opacity(0.11) : Color.white.opacity(0.14))
                    .frame(height: trackH)
                Capsule(style: .continuous)
                    .fill(tint.gradient)
                    .frame(width: max(trackH, cx), height: trackH)

                Group {
                    if showLens && dragging {
                        Capsule(style: .continuous)
                            .fill(Color.clear)
                            .frame(width: thumbW, height: thumbH)
                            .glassEffect(.clear.interactive(), in: .capsule)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(colors: [Color.white.opacity(0.85), tint.opacity(0.45)],
                                                       startPoint: .top, endPoint: .bottom),
                                        lineWidth: 1.25
                                    )
                            )
                            .shadow(color: tint.opacity(0.30), radius: 8, y: 2)
                            .scaleEffect(x: 1 + stretch, y: 1 - stretch * 0.35)
                    } else {
                        Capsule(style: .continuous)
                            .fill(.white)
                            .frame(width: thumbW, height: thumbH)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.7), lineWidth: 0.75)
                            )
                            .shadow(color: .black.opacity(hovered ? 0.32 : 0.22), radius: hovered ? 5 : 3, y: 1)
                    }
                }
                .position(x: cx, y: geo.size.height / 2)
                .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.38), value: dragging)
                .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.28), value: hovered)
            }
            .contentShape(.rect)
            .onHover { hovered = $0 && isEnabled }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard isEnabled else { return }
                        if !dragging {
                            dragging = true
                            lastDragX = v.location.x
                        } else if let prev = lastDragX {
                            let dx = abs(v.location.x - prev)
                            lastDragX = v.location.x
                            let targetStretch = min(0.32, dx * 0.016)
                            withAnimation(.interactiveSpring(response: 0.14, dampingFraction: 0.68)) {
                                stretch = targetStretch
                            }
                        }
                        let rawF = Double((v.location.x - restW / 2) / usable)
                        let clampedF = min(1, max(0, rawF))
                        let rawVal = range.lowerBound + clampedF * span
                        let snapped = step > 0 ? (rawVal / step).rounded() * step : rawVal
                        let next = min(range.upperBound, max(range.lowerBound, snapped))
                        if next != value { value = next }
                    }
                    .onEnded { _ in
                        lastDragX = nil
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.42)) {
                            dragging = false
                            stretch = 0
                        }
                    }
            )
        }
        .frame(height: height)
        .opacity(isEnabled ? 1 : 0.45)
        // Keyboard: Tab to it, then the arrow keys. VoiceOver sees a standard slider.
        .focusable(isEnabled)
        .onKeyPress(.leftArrow) { nudge(-1) }
        .onKeyPress(.rightArrow) { nudge(1) }
        .onKeyPress(.downArrow) { nudge(-1) }
        .onKeyPress(.upArrow) { nudge(1) }
        .accessibilityRepresentation {
            if step > 0 { Slider(value: $value, in: range, step: step) } else { Slider(value: $value, in: range) }
        }
    }

    private func nudge(_ dir: Double) -> KeyPress.Result {
        guard isEnabled else { return .ignored }
        let delta = step > 0 ? step : span / 20
        value = min(range.upperBound, max(range.lowerBound, value + dir * delta))
        return .handled
    }
}

/// On/off toggle whose knob swells into a clear refracting glass lens while hovered or crossing the track.
struct LiquidSwitchStyle: ToggleStyle {
    var tint: Color = LiquidStyle.brandBlue
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.labelsVisibility) private var labelsVisibility

    func makeBody(configuration: Configuration) -> some View {
        SwitchRow(configuration: configuration, tint: tint, small: controlSize == .small || controlSize == .mini,
                  showsLabel: labelsVisibility != .hidden, isEnabled: isEnabled, reduceMotion: reduceMotion, scheme: scheme)
    }

    private struct SwitchRow: View {
        let configuration: Configuration
        let tint: Color
        let small: Bool
        let showsLabel: Bool
        let isEnabled: Bool
        let reduceMotion: Bool
        let scheme: ColorScheme

        @State private var crossing = false
        @State private var pressing = false
        @State private var hovered = false
        /// One flip per drag: the binding is often helper state that updates a moment later, so comparing to it would re-send.
        @State private var flippedThisDrag = false
        @State private var resetTask: Task<Void, Never>?

        private var trackW: CGFloat { small ? 34 : 44 }
        private var trackH: CGFloat { small ? 20 : 25 }
        private var knobBaseW: CGFloat { small ? 16 : 21 }
        private var knobBaseH: CGFloat { small ? 15 : 20 }

        var body: some View {
            HStack(spacing: 0) {
                if showsLabel {
                    configuration.label
                    Spacer(minLength: 8)
                }
                let on = configuration.isOn
                let lens = (crossing || pressing) && !reduceMotion
                let knobW = lens ? knobBaseW * 1.52 : (hovered && !reduceMotion ? knobBaseW * 1.12 : knobBaseW)
                let knobH = lens ? knobBaseH * 1.26 : (hovered ? knobBaseH * 1.06 : knobBaseH)
                let travel = (trackW - knobBaseW) / 2 - 2.5

                ZStack {
                    Capsule(style: .continuous)
                        .fill(on ? tint : (scheme == .light ? Color.black.opacity(0.14) : Color.white.opacity(0.16)))
                        .frame(width: trackW, height: trackH)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.primary.opacity(on ? 0.14 : 0.09), lineWidth: 0.75)
                        )

                    Group {
                        if lens {
                            Capsule(style: .continuous)
                                .fill(Color.clear)
                                .frame(width: knobW, height: knobH)
                                .glassEffect(.clear.interactive(), in: .capsule)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(colors: [Color.white.opacity(0.85), Color.white.opacity(0.35)],
                                                           startPoint: .top, endPoint: .bottom),
                                            lineWidth: 1.2
                                        )
                                )
                        } else {
                            Capsule(style: .continuous)
                                .fill(.white)
                                .frame(width: knobW, height: knobH)
                                .shadow(color: .black.opacity(hovered ? 0.28 : 0.20), radius: hovered ? 3.5 : 2.5, y: 1)
                        }
                    }
                    .offset(x: on ? travel : -travel)
                }
                .contentShape(.rect)
                .onHover { hovered = $0 && isEnabled }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard isEnabled else { return }
                            if !pressing {
                                withAnimation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.35)) { pressing = true }
                            }
                            let want = v.location.x >= trackW / 2
                            if abs(v.translation.width) > 6, !flippedThisDrag, want != configuration.isOn { flippedThisDrag = true; flip(to: want) }
                        }
                        .onEnded { v in
                            defer { flippedThisDrag = false }
                            guard isEnabled else { pressing = false; return }
                            if abs(v.translation.width) <= 6, !flippedThisDrag { flip(to: !configuration.isOn) }
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.34)) { pressing = false }
                        }
                )
                .opacity(isEnabled ? 1 : 0.45)
                // Keyboard: Tab to it, Space toggles. VoiceOver sees a standard switch with the setting's label.
                .focusable(isEnabled)
                .onKeyPress(.space) { guard isEnabled else { return .ignored }; flip(to: !configuration.isOn); return .handled }
                .accessibilityRepresentation {
                    Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.34), value: configuration.isOn)
            .animation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.38), value: crossing)
            .animation(reduceMotion ? nil : .spring(duration: 0.20, bounce: 0.25), value: hovered)
        }

        private func flip(to value: Bool) {
            guard value != configuration.isOn else { return }
            if reduceMotion {
                configuration.isOn = value
                return
            }
            crossing = true
            withAnimation(.spring(duration: 0.34, bounce: 0.34)) { configuration.isOn = value }
            resetTask?.cancel()
            resetTask = Task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.26, bounce: 0.3)) { crossing = false }
            }
        }
    }
}


/// The app's glass button. A capsule (or circle for icon-only buttons) of real Liquid Glass that lifts and catches
/// the light under the pointer and squishes with a springy bounce when pressed, like liquidglass.onemorethink.dev's buttons.
/// `prominent` fills it with the current `.tint`. All motion is event-driven (hover/press), never per-frame.
struct LiquidButtonStyle: ButtonStyle {
    enum Shape { case capsule, circle }
    var prominent = false
    var shape: Shape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        LiquidButtonBody(configuration: configuration, prominent: prominent, shape: shape)
    }
}

private struct LiquidButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    let shape: LiquidButtonStyle.Shape
    @State private var hover = false
    private let light = UnitPoint(x: 0.3, y: 0)
    @State private var sz = CGSize(width: 120, height: 30)
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pressed: Bool { configuration.isPressed && enabled }
    private var padH: CGFloat { shape == .circle ? 0 : size == .small || size == .mini ? 8 : size == .large ? 14 : 10 }
    private var padV: CGFloat { shape == .circle ? 0 : size == .small || size == .mini ? 3 : size == .large ? 8 : 5 }
    private var side: CGFloat { size == .small || size == .mini ? 24 : size == .large ? 36 : 30 }
    private var clip: AnyShape { shape == .circle ? AnyShape(Circle()) : AnyShape(Capsule()) }

    var body: some View {
        configuration.label
            .font(shape == .circle ? .system(size: size == .small ? 11 : 13, weight: .semibold) : nil)
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, padH).padding(.vertical, padV)
            .frame(width: shape == .circle ? side : nil, height: shape == .circle ? side : nil)
            .frame(minHeight: shape == .circle ? nil : side - 4)
            .background {
                ZStack {
                    if prominent { clip.fill(.tint.opacity(pressed ? 0.95 : 0.82)) }
                    // Specular sheen that follows the pointer while hovering.
                    clip.fill(RadialGradient(colors: [Color.white.opacity(hover ? (scheme == .dark ? 0.22 : 0.45) : 0), .clear],
                                             center: light, startRadius: 0, endRadius: max(sz.width, sz.height) * 0.7))
                }
            }
            .glassEffect(.regular.interactive(), in: clip)
            .overlay {
                clip.stroke(LinearGradient(colors: [Color.white.opacity(hover ? 0.55 : 0.32), Color.white.opacity(0.04)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
            }
            .contentShape(clip)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { sz = $0 }
            .scaleEffect(x: pressed ? 0.95 : hover && !reduceMotion ? 1.035 : 1, y: pressed ? (reduceMotion ? 0.95 : 0.9) : hover && !reduceMotion ? 1.035 : 1)
            .shadow(color: (prominent ? Color.accentColor : .black).opacity(hover && enabled ? 0.18 : 0), radius: 8, y: 3)
            .opacity(enabled ? 1 : 0.45)
            .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.5), value: pressed)
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.3), value: hover)
            // Enter/exit only, never per pointer move (performance rule: no per-frame SwiftUI state).
            .onHover { hover = $0 && enabled }
            .onChange(of: enabled) { _, on in if !on { hover = false } }
    }
}

extension ButtonStyle where Self == LiquidButtonStyle {
    /// Glass capsule; `.liquid(.circle)` for icon-only buttons.
    static var liquid: LiquidButtonStyle { LiquidButtonStyle() }
    static func liquid(_ shape: LiquidButtonStyle.Shape) -> LiquidButtonStyle { LiquidButtonStyle(shape: shape) }
    /// Tinted glass capsule for the main action; set the colour with `.tint(_:)`.
    static var liquidProminent: LiquidButtonStyle { LiquidButtonStyle(prominent: true) }
}

/// Spring-animated accordion row modeled on Liquid Glass UI's GlassAccordion:
/// unfolds cleanly into a tinted panel with a rotating chevron instead of snapping.
struct LiquidAccordion<Content: View>: View {
    let title: String
    @State private var expanded = false
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if reduceMotion { expanded.toggle() }
                else { withAnimation(.spring(duration: 0.38, bounce: 0.24)) { expanded.toggle() } }
            } label: {
                HStack {
                    Text(title).font(.system(.body, design: .rounded).weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if expanded {
                content()
                    .padding(.horizontal, 12).padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .liquidPanel(tint: expanded ? .accentColor : nil, cornerRadius: 14)
        .clipped()
    }
}
