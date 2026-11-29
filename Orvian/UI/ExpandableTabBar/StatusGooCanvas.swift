import SwiftUI

/// Native SwiftUI Canvas metaball gooey background connecting the status trigger and menu panel.
struct StatusGooCanvas: View, Animatable {
    var progress: CGFloat
    let geometry: GooGeometry
    let surfaceColor: Color
    let shadowColor: Color
    let reduceTransparency: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        let revealOpacity = ExpandableTabBarMath.interpolate(
            clamped,
            in: 0...ExpandableBarTokens.gooRevealEnd,
            out: 0...1,
            clamp: true
        )

        Group {
            if reduceTransparency {
                let blob = ExpandableTabBarMath.resolveGooRect(geometry: geometry, progress: clamped)
                RoundedRectangle(cornerRadius: blob.r, style: .continuous)
                    .fill(surfaceColor)
                    .overlay {
                        RoundedRectangle(cornerRadius: blob.r, style: .continuous)
                            .stroke(.primary.opacity(0.15), lineWidth: 0.5)
                    }
                    .frame(width: blob.w, height: blob.h)
                    .position(x: blob.x + blob.w / 2, y: blob.y + blob.h / 2)
            } else {
                Canvas { context, _ in
                    let trigger = ExpandableTabBarMath.resolveGooSwell(trigger: geometry.trigger, progress: clamped)
                    let blob = ExpandableTabBarMath.resolveGooRect(geometry: geometry, progress: clamped)
                    let neck = ExpandableTabBarMath.resolveGooNeck(geometry: geometry, blob: blob, progress: clamped)

                    context.drawLayer { shadowLayer in
                        shadowLayer.addFilter(.shadow(
                            color: shadowColor,
                            radius: ExpandableBarTokens.gooShadowBlur,
                            x: 0,
                            y: ExpandableBarTokens.gooShadowOffset
                        ))
                        shadowLayer.drawLayer { gooLayer in
                            gooLayer.addFilter(.alphaThreshold(min: 0.5, color: surfaceColor))
                            gooLayer.addFilter(.blur(radius: ExpandableBarTokens.gooBlur))

                            for shape in [trigger, neck, blob] where shape.w > 0 && shape.h > 0 {
                                let radius = min(shape.r, min(shape.w, shape.h) / 2)
                                let path = Path(
                                    roundedRect: shape.cgRect,
                                    cornerSize: CGSize(width: radius, height: radius)
                                )
                                gooLayer.fill(path, with: .color(.white))
                            }
                        }
                    }
                }
            }
        }
        .frame(width: geometry.width, height: geometry.height)
        .opacity(revealOpacity)
        .allowsHitTesting(false)
    }
}

/// Shared geometry helper for the 4-option status menu.
enum StatusMenuMetrics {
    static var panelHeight: CGFloat {
        GooGeometry.menuPadding * 2 + CGFloat(PresenceStatus.allCases.count) * GooGeometry.menuRowHeight
    }

    static var geometry: GooGeometry {
        GooGeometry.resolve(panelHeight: panelHeight)
    }
}

/// Renders the gooey Canvas layer *behind* `ProfileSegment` so `StatusButton` stays visible on top.
struct StatusGooLayer: View {
    let progress: CGFloat
    let palette: ExpandablePalette

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let geometry = StatusMenuMetrics.geometry
        StatusGooCanvas(
            progress: progress,
            geometry: geometry,
            surfaceColor: palette.surface,
            shadowColor: palette.shadow,
            reduceTransparency: reduceTransparency
        )
        .accessibilityHidden(true)
    }
}

/// Interactive status menu panel overlaid above the bar with tap and drag-across-rows selection.
struct StatusMenuPanel: View {
    let progress: CGFloat
    let isOpen: Bool
    let presence: PresenceStatus
    let palette: ExpandablePalette
    let onSelect: (PresenceStatus) -> Void

    @State private var hoveredIndex: Int? = nil
    @State private var isDragging = false
    @State private var lastDragAt = Date.distantPast

    private var options: [PresenceStatus] { PresenceStatus.allCases }
    private var panelHeight: CGFloat { StatusMenuMetrics.panelHeight }
    private var geometry: GooGeometry { StatusMenuMetrics.geometry }
    private var activeHighlightIndex: Int {
        hoveredIndex ?? options.firstIndex(of: presence) ?? 0
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            menuPanel
                .modifier(GooMenuPanelClip(
                    progress: progress,
                    geometry: geometry,
                    panelHeight: panelHeight
                ))
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
        }
        .frame(width: geometry.width, height: geometry.height, alignment: .topLeading)
        .onChange(of: isOpen) { _, open in
            if !open {
                hoveredIndex = nil
                isDragging = false
            }
        }
    }

    private var menuPanel: some View {
        let isEdgeRow = activeHighlightIndex == 0 || activeHighlightIndex == options.count - 1
        let highlightRadius = isEdgeRow
            ? ExpandableBarTokens.menuHighlightEdgeRadius
            : ExpandableBarTokens.menuHighlightRadius
        let highlightOffset = GooGeometry.menuPadding + CGFloat(activeHighlightIndex) * GooGeometry.menuRowHeight

        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: highlightRadius, style: .continuous)
                .fill(palette.fill)
                .frame(height: GooGeometry.menuRowHeight)
                .padding(.horizontal, GooGeometry.menuPadding)
                .offset(y: highlightOffset)
                .scaleEffect(hoveredIndex == nil ? 1 : 0.98)
                .animation(Motion.animation(ExpandableBarTokens.menuHighlightSpring), value: activeHighlightIndex)

            VStack(spacing: 0) {
                ForEach(PresenceStatus.allCases) { option in
                    StatusMenuRow(
                        option: option,
                        isSelected: option == presence,
                        palette: palette
                    ) {
                        guard !isDragging,
                              Date.now.timeIntervalSince(lastDragAt) > 0.25 else { return }
                        onSelect(option)
                    }
                }
            }
            .padding(GooGeometry.menuPadding)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    isDragging = true
                    lastDragAt = .now
                    if let index = ExpandableTabBarMath.resolveMenuIndex(
                        y: value.location.y,
                        rowHeight: GooGeometry.menuRowHeight,
                        padding: GooGeometry.menuPadding,
                        count: options.count
                    ) {
                        hoveredIndex = index
                    }
                }
                .onEnded { value in
                    lastDragAt = .now
                    if let index = ExpandableTabBarMath.resolveMenuIndex(
                        y: value.location.y,
                        rowHeight: GooGeometry.menuRowHeight,
                        padding: GooGeometry.menuPadding,
                        count: options.count
                    ) {
                        onSelect(options[index])
                    }
                    hoveredIndex = nil
                    isDragging = false
                }
        )
    }
}

/// Animates the menu panel's clip rect and content blur frame-by-frame in lockstep with `StatusGooCanvas`.
private struct GooMenuPanelClip: ViewModifier, Animatable {
    var progress: CGFloat
    let geometry: GooGeometry
    let panelHeight: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(progress, 0), 1)
        let clipShape = ExpandableTabBarMath.resolveGooRect(geometry: geometry, progress: clamped)
        let contentVisibility = ExpandableTabBarMath.interpolate(
            clamped,
            in: ExpandableBarTokens.gooContentStart...1,
            out: 0...1,
            clamp: true
        )

        content
            .morphBlur(visibility: contentVisibility, isFading: true, minScale: 0.94, maxRadius: 10)
            .frame(width: GooGeometry.menuWidth, height: panelHeight)
            .offset(
                x: geometry.panel.x - clipShape.x,
                y: geometry.panel.y - clipShape.y
            )
            .frame(width: max(clipShape.w, 1), height: max(clipShape.h, 1), alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: max(clipShape.r, 0), style: .continuous))
            .offset(x: clipShape.x, y: clipShape.y)
    }
}

private struct StatusMenuRow: View {
    let option: PresenceStatus
    let isSelected: Bool
    let palette: ExpandablePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(option.tint(in: palette))
                    PresenceGlyph(
                        presence: option,
                        size: ExpandableBarTokens.menuOptionGlyphSize,
                        color: option.ink(in: palette)
                    )
                }
                .frame(width: ExpandableBarTokens.menuOptionIconSize, height: ExpandableBarTokens.menuOptionIconSize)

                Text(option.title)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Image(systemName: "checkmark")
                    .font(.system(size: ExpandableBarTokens.menuCheckSize, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .opacity(isSelected ? 1 : 0)
                    .frame(width: ExpandableBarTokens.menuCheckWidth)
            }
            .padding(.horizontal, 8)
            .frame(height: GooGeometry.menuRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
