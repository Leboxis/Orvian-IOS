import SwiftUI

/// Glass surface with high-contrast opaque fallback when Reduce Transparency is enabled.
struct TabGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let opaque: Bool
    var isVisible = true

    func body(content: Content) -> some View {
        if !isVisible {
            content
        } else if opaque {
            content
                .background(Color(uiColor: .systemBackground), in: shape)
                .overlay {
                    shape.stroke(.primary.opacity(0.15), lineWidth: 0.5)
                }
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
    }
}

/// Clips to a capsule only when expanded so the collapsed profile presence badge is never sliced.
private struct ConditionalCapsuleClip: ViewModifier {
    let isClipped: Bool

    func body(content: Content) -> some View {
        if isClipped {
            content.clipShape(Capsule())
        } else {
            content
        }
    }
}

/// Tabler vector icon + optional French title button inside the left navigation pill.
struct ExpandableTabButton: View {
    let tab: AppTab
    let isSelected: Bool
    let height: CGFloat
    let showsTitle: Bool
    let palette: ExpandablePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: ExpandableBarTokens.tabIconLabelGap) {
                Image(tab.tablerAssetName(selected: isSelected))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(
                        width: showsTitle ? ExpandableBarTokens.tabIconSize : ExpandableBarTokens.activeIconSize,
                        height: showsTitle ? ExpandableBarTokens.tabIconSize : ExpandableBarTokens.activeIconSize
                    )
                if showsTitle {
                    Text(tab.title)
                        .font(.system(size: ExpandableBarTokens.tabLabelSize, weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(isSelected ? palette.accent : palette.text)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Left segment: expands to show the 5-tab strip or collapses into the active tab icon.
struct NavigationSegment<StripContent: View>: View, Animatable {
    var expansion: CGFloat
    let layout: ExpandableBarLayout
    let mode: ExpandableTabBarMode
    let activeTab: AppTab
    let palette: ExpandablePalette
    let reduceTransparency: Bool
    let onCollapse: () -> Void
    @ViewBuilder let stripContent: (CGFloat) -> StripContent

    var animatableData: CGFloat {
        get { expansion }
        set { expansion = newValue }
    }

    var body: some View {
        let clamped = min(max(expansion, 0), 1)
        let isCollapsed = mode == .collapsed
        let stripWidth = max(layout.tabStripWidth - ExpandableBarTokens.tabStripInset * 2, 1)
        let width = ExpandableTabBarMath.interpolate(
            clamped,
            in: 0...1,
            out: layout.tabStripWidth...ExpandableBarTokens.barHeight,
            clamp: true
        )

        ZStack {
            stripContent(stripWidth)
                .frame(width: stripWidth, height: ExpandableBarTokens.tabStripHeight)
                .morphBlur(
                    visibility: 1 - clamped,
                    isFading: true,
                    minScale: ExpandableBarTokens.stripMinScale,
                    maxRadius: ExpandableBarTokens.morphBlurRadius
                )
                .allowsHitTesting(isCollapsed)
                .accessibilityHidden(!isCollapsed)

            Button(action: onCollapse) {
                Image(activeTab.tablerAssetName(selected: true))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: ExpandableBarTokens.activeIconSize, height: ExpandableBarTokens.activeIconSize)
                    .foregroundStyle(palette.text)
                    .frame(width: ExpandableBarTokens.barHeight, height: ExpandableBarTokens.barHeight)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .morphBlur(
                visibility: clamped,
                isFading: true,
                minScale: ExpandableBarTokens.iconMinScale,
                maxRadius: ExpandableBarTokens.morphBlurRadius
            )
            .allowsHitTesting(!isCollapsed)
            .accessibilityLabel("Afficher les onglets")
            .accessibilityHidden(isCollapsed)
        }
        .frame(width: width, height: ExpandableBarTokens.barHeight)
        .clipShape(Capsule())
        .modifier(TabGlassSurface(shape: Capsule(), opaque: reduceTransparency))
    }
}

/// Shared right-hand glass capsule visible only while the bar is collapsed.
struct AccessoryGlass: View, Animatable {
    var expansion: CGFloat
    let layout: ExpandableBarLayout
    let mode: ExpandableTabBarMode
    let reduceTransparency: Bool
    let onPress: () -> Void

    var animatableData: CGFloat {
        get { expansion }
        set { expansion = newValue }
    }

    var body: some View {
        let clamped = min(max(expansion, 0), 1)
        let isCollapsed = mode == .collapsed
        let left = ExpandableTabBarMath.interpolate(
            clamped,
            in: 0...1,
            out: (layout.tabStripWidth + ExpandableBarTokens.barGap)...(ExpandableBarTokens.barHeight + ExpandableBarTokens.barGap),
            clamp: true
        )
        let width = ExpandableTabBarMath.interpolate(
            clamped,
            in: 0...1,
            out: layout.accessoryWidth...(layout.rowWidth - ExpandableBarTokens.barHeight - ExpandableBarTokens.barGap),
            clamp: true
        )

        Button(action: onPress) {
            Color.clear
                .frame(width: width, height: ExpandableBarTokens.barHeight)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(TabGlassSurface(shape: Capsule(), opaque: reduceTransparency, isVisible: isCollapsed))
        .opacity(isCollapsed ? 1 : 0)
        .allowsHitTesting(isCollapsed)
        .accessibilityLabel("Ouvrir l’espace de travail")
        .accessibilityHidden(true)
        .offset(x: left)
    }
}

/// Center-right segment: expands into the Workspace card ("Expo" / "1.2k Members").
struct WorkspaceSegment: View, Animatable {
    var expansion: CGFloat
    var focus: CGFloat
    let layout: ExpandableBarLayout
    let mode: ExpandableTabBarMode
    let palette: ExpandablePalette
    let reduceTransparency: Bool
    let onPress: () -> Void

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(expansion, focus) }
        set {
            expansion = newValue.first
            focus = newValue.second
        }
    }

    var body: some View {
        let exp = min(max(expansion, 0), 1)
        let foc = min(max(focus, 0), 1)
        let isCollapsed = mode == .collapsed
        let expandedWidth = ExpandableTabBarMath.interpolate(
            foc,
            in: 0...1,
            out: layout.pillWidth...ExpandableBarTokens.barHeight,
            clamp: true
        )
        let left = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: layout.workspaceCollapsedX...(ExpandableBarTokens.barHeight + ExpandableBarTokens.barGap),
            clamp: true
        )
        let width = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: layout.avatarSize...expandedWidth,
            clamp: true
        )
        let detailVisibility = exp * (1 - foc)
        let avatarOffsetX = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: 0...ExpandableBarLayout.segmentInset,
            clamp: true
        )
        let pulse = max(
            ExpandableTabBarMath.resolveBlurPulse(exp),
            ExpandableTabBarMath.resolveBlurPulse(foc)
        )
        let pulseScale = 1 - (1 - ExpandableBarTokens.pulseMinScale) * pulse
        let pulseBlur = ExpandableBarTokens.pulseBlurRadius * pulse

        Button(action: onPress) {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    VerifiedTitle(title: ExpandableBarTokens.workspaceName, palette: palette)
                    Text(ExpandableBarTokens.workspaceCaption)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                }
                .frame(width: layout.detailWidth, height: ExpandableBarTokens.barHeight, alignment: .leading)
                .morphBlur(
                    visibility: detailVisibility,
                    isFading: true,
                    minScale: 0.9,
                    maxRadius: ExpandableBarTokens.morphBlurRadius
                )
                .offset(x: ExpandableBarLayout.segmentInset + layout.avatarSize + ExpandableBarLayout.detailGap)

                ExpoMarkView(size: layout.avatarSize, palette: palette)
                    .scaleEffect(pulseScale)
                    .blur(radius: pulseBlur)
                    .offset(x: avatarOffsetX, y: isCollapsed ? 0 : ExpandableBarLayout.segmentInset)
            }
            .frame(width: width, height: isCollapsed ? layout.avatarSize : ExpandableBarTokens.barHeight, alignment: .topLeading)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(TabGlassSurface(shape: Capsule(), opaque: reduceTransparency, isVisible: !isCollapsed))
        .accessibilityLabel(ExpandableBarTokens.workspaceName)
        .accessibilityValue(mode == .workspace ? ExpandableBarTokens.workspaceCaption : "")
        .offset(x: left, y: isCollapsed ? ExpandableBarLayout.segmentInset : 0)
    }
}

/// Trailing segment: expands into the Profile card with animated presence dot and status menu trigger.
struct ProfileSegment: View, Animatable {
    var expansion: CGFloat
    var focus: CGFloat
    let layout: ExpandableBarLayout
    let mode: ExpandableTabBarMode
    let presence: PresenceStatus
    let isMenuOpen: Bool
    let palette: ExpandablePalette
    let reduceTransparency: Bool
    let onPress: () -> Void
    let onToggleMenu: () -> Void

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(expansion, focus) }
        set {
            expansion = newValue.first
            focus = newValue.second
        }
    }

    var body: some View {
        let exp = min(max(expansion, 0), 1)
        let foc = min(max(focus, 0), 1)
        let isCollapsed = mode == .collapsed
        let isFocused = mode == .profile
        let expandedLeft = ExpandableTabBarMath.interpolate(
            foc,
            in: 0...1,
            out: (layout.rowWidth - ExpandableBarTokens.barHeight)...(ExpandableBarTokens.barHeight * 2 + ExpandableBarTokens.barGap * 2),
            clamp: true
        )
        let expandedWidth = ExpandableTabBarMath.interpolate(
            foc,
            in: 0...1,
            out: ExpandableBarTokens.barHeight...layout.pillWidth,
            clamp: true
        )
        let left = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: layout.profileCollapsedX...expandedLeft,
            clamp: true
        )
        let width = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: layout.avatarSize...expandedWidth,
            clamp: true
        )
        let detailVisibility = exp * foc
        let avatarOffsetX = ExpandableTabBarMath.interpolate(
            exp,
            in: 0...1,
            out: 0...ExpandableBarLayout.segmentInset,
            clamp: true
        )
        let pulse = max(
            ExpandableTabBarMath.resolveBlurPulse(exp),
            ExpandableTabBarMath.resolveBlurPulse(foc)
        )
        let pulseScale = 1 - (1 - ExpandableBarTokens.pulseMinScale) * pulse
        let pulseBlur = ExpandableBarTokens.pulseBlurRadius * pulse
        let buttonInset = (ExpandableBarTokens.barHeight - ExpandableBarLayout.statusButtonSize) / 2

        ZStack(alignment: .topLeading) {
            Button(action: onPress) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ExpandableBarTokens.profileName)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(palette.text)
                            .lineLimit(1)
                        PresenceCaption(presence: presence, color: palette.secondaryText)
                    }
                    .frame(width: layout.profileDetailWidth, height: ExpandableBarTokens.barHeight, alignment: .leading)
                    .morphBlur(
                        visibility: detailVisibility,
                        isFading: true,
                        minScale: 0.9,
                        maxRadius: ExpandableBarTokens.morphBlurRadius
                    )
                    .offset(x: ExpandableBarLayout.segmentInset + layout.avatarSize + ExpandableBarLayout.detailGap)

                    ZStack(alignment: .bottomTrailing) {
                        ProfileAvatarView(
                            size: layout.avatarSize,
                            initials: String(ExpandableBarTokens.profileName.prefix(1)).uppercased(),
                            palette: palette
                        )
                        PresenceDot(
                            isVisible: detailVisibility < 0.5,
                            presence: presence,
                            palette: palette
                        )
                        .offset(x: 2, y: 2)
                    }
                    .scaleEffect(pulseScale)
                    .blur(radius: pulseBlur)
                    .offset(x: avatarOffsetX, y: isCollapsed ? 0 : ExpandableBarLayout.segmentInset)
                }
                .frame(width: width, height: isCollapsed ? layout.avatarSize : ExpandableBarTokens.barHeight, alignment: .topLeading)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ExpandableBarTokens.profileName)
            .accessibilityValue(presence.title)

            StatusButton(
                presence: presence,
                isActive: isMenuOpen,
                palette: palette,
                action: onToggleMenu
            )
            .morphBlur(
                visibility: detailVisibility,
                isFading: true,
                minScale: ExpandableBarTokens.iconMinScale,
                maxRadius: ExpandableBarTokens.morphBlurRadius
            )
            .allowsHitTesting(isFocused)
            .accessibilityHidden(!isFocused)
            .offset(
                x: max(width - buttonInset - ExpandableBarLayout.statusButtonSize, 0),
                y: buttonInset
            )
        }
        .frame(width: width, height: isCollapsed ? layout.avatarSize : ExpandableBarTokens.barHeight, alignment: .topLeading)
        .modifier(ConditionalCapsuleClip(isClipped: !isCollapsed))
        .modifier(TabGlassSurface(shape: Capsule(), opaque: reduceTransparency, isVisible: !isCollapsed))
        .offset(x: left, y: isCollapsed ? ExpandableBarLayout.segmentInset : 0)
    }
}
