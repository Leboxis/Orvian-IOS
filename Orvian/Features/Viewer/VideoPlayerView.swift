import AVFoundation
import SwiftUI
import Translation

struct VideoPlayerView: View {
    let driveId: Int
    let file: DriveFile
    var isActivePage: Bool = true
    var showChrome: Bool = true
    var onToggleChrome: () -> Void = {}

    @AppStorage("videoMuted") private var isMuted = false
    @AppStorage(SubtitleSettings.modeKey) private var preferredSubtitleMode = SubtitleMode.french
    @AppStorage(SubtitleSettings.sourceKey) private var subtitleSource = SubtitleSourceLanguage.english
    @AppStorage(SubtitleSettings.displayDurationKey) private var subtitleDisplayDuration = SubtitleSettings.defaultDisplayDuration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var player: AVPlayer?
    @State private var vlcController: VLCPlaybackController?
    @State private var transport = VideoPlaybackTransport()
    @State private var liveSeekThrottle = LiveSeekThrottle()
    @State private var timeObserverToken: Any?
    @State private var statusObservation: NSKeyValueObservation?
    @State private var endObserver: NSObjectProtocol?

    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var isPlaying = false
    @State private var isLoading = true
    @State private var isReadyForDisplay = false
    @State private var errorMessage: String?
    @State private var speed: SpeedOption = .normal
    @State private var skipBadge: SkipDirection?
    @State private var skipBadgeCounter = 0

    @State private var preparedPlayback = PreparedSubtitlePlayback()
    @State private var speechProbe = VideoSpeechProbe()
    @State private var showPreparedSheet = false
    @State private var activeSubtitleMode: SubtitleMode = .off

    private var activeSubtitleText: String? {
        guard activeSubtitleMode != .off else { return nil }
        if preparedPlayback.isAvailable {
            return preparedPlayback.cue?.text
        }
        return speechProbe.displayedCue?.text
    }

    private var activeSubtitleStatus: String? {
        guard activeSubtitleMode != .off, !preparedPlayback.isAvailable else { return nil }
        if let err = speechProbe.translationError { return err }
        if speechProbe.isPreparingTranslation { return "Préparation de la traduction…" }
        if speechProbe.needsDownload { return "Téléchargement du modèle vocal requis…" }
        return nil
    }

    var body: some View {
        ZStack {
            Color.black

            if let vlcController {
                VLCVideoSurface(playback: vlcController)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let player {
                PlayerLayerView(player: player) {
                    isReadyForDisplay = true
                    isLoading = false
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            gestureSurface

            if isLoading && !isReadyForDisplay && errorMessage == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
            }

            if let errorMessage {
                ContentUnavailableView {
                    Label("Lecture impossible", systemImage: "play.slash")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Réessayer") {
                        Task { await loadVideo(forceFreshURL: true) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .foregroundStyle(.white)
            }

            if let skipBadge {
                HStack {
                    if skipBadge == .backward {
                        skipFeedbackPill(direction: .backward)
                        Spacer()
                    } else {
                        Spacer()
                        skipFeedbackPill(direction: .forward)
                    }
                }
                .padding(.horizontal, OrvianSpacing.xl)
                .transition(reduceMotion ? .identity : .scale(scale: 0.92).combined(with: .opacity))
            }

            VStack(spacing: OrvianSpacing.sm) {
                Spacer()
                SubtitleOverlay(text: activeSubtitleText, statusText: activeSubtitleStatus)
                    .padding(.bottom, showChrome ? 8 : 34)

                if showChrome && errorMessage == nil {
                    transportDock
                        .padding(.horizontal, OrvianSpacing.md)
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .identity : .opacity)
                }
            }
        }
        .task(id: "\(driveId)-\(file.id)") {
            AudioSessionKeeper.shared.retain()
            await loadPreparedSubtitles()
            await loadVideo(forceFreshURL: false)
        }
        .onChange(of: isActivePage) { _, active in
            if !active {
                pausePlayback()
                speechProbe.stop(reason: "Page inactive", resetsAttempts: false)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                pausePlayback()
            }
        }
        .onChange(of: isMuted) { _, muted in
            player?.isMuted = muted
            vlcController?.isMuted = muted
        }
        .onChange(of: speed) { _, option in
            if isPlaying {
                player?.rate = option.rate
            }
            vlcController?.rate = option.rate
        }
        .onChange(of: subtitleDisplayDuration) { _, next in
            speechProbe.setDisplayDuration(next)
        }
        .onDisappear {
            teardown()
            AudioSessionKeeper.shared.release()
        }
        .translationTask(speechProbe.translationConfiguration) { session in
            await speechProbe.prepareTranslation(using: session)
        }
        .sheet(isPresented: $showPreparedSheet) {
            PreparedSubtitleSheet(file: file, driveID: driveId) {
                Task { await loadPreparedSubtitles() }
            }
        }
    }

    // MARK: - Gesture Surface (Tap for chrome, Double-tap left/right for +-10s)

    private var gestureSurface: some View {
        GeometryReader { proxy in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { location in
                    let isLeft = location.x < proxy.size.width * 0.45
                    skip(by: isLeft ? -10 : 10, direction: isLeft ? .backward : .forward)
                }
                .onTapGesture(count: 1) {
                    onToggleChrome()
                }
        }
    }

    private func skipFeedbackPill(direction: SkipDirection) -> some View {
        HStack(spacing: 6) {
            Image(systemName: direction == .backward ? "gobackward.10" : "goforward.10")
            Text(direction == .backward ? "-10 s" : "+10 s")
                .monospacedDigit()
        }
        .font(.headline)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .orvianGlass(in: Capsule(), clearOverMedia: true, interactive: false)
    }

    // MARK: - Clear Liquid Glass Transport Dock

    private var transportDock: some View {
        VStack(spacing: 8) {
            ScrubberBar(
                currentTime: currentTime,
                duration: duration,
                onScrubChanged: { target, _ in
                    transport.beginScrub()
                    currentTime = target
                    if liveSeekThrottle.shouldSeek(now: Date()) {
                        liveSeekThrottle.accept(Date())
                        performSeek(to: target, live: true)
                    }
                },
                onScrubEnded: { target in
                    _ = transport.endScrub()
                    currentTime = target
                    performSeek(to: target, live: false)
                }
            )

            HStack(spacing: 8) {
                MediaChromePill {
                    MediaChromeButton(
                        systemImage: "gobackward.10",
                        label: "Reculer de 10 secondes"
                    ) {
                        skip(by: -10, direction: .backward)
                    }

                    Button {
                        togglePlayback()
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace.downUp))
                            .frame(width: 44, height: 44)
                            .orvianGlass(in: Circle(), clearOverMedia: true, tint: OrvianTheme.accent)
                            .contentShape(Circle())
                    }
                    .buttonStyle(OrvianPressButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isPlaying ? "Mettre en pause" : "Lire")

                    MediaChromeButton(
                        systemImage: "goforward.10",
                        label: "Avancer de 10 secondes"
                    ) {
                        skip(by: 10, direction: .forward)
                    }
                }

                Spacer()

                MediaChromePill {
                    MediaChromeButton(
                        systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        label: isMuted ? "Activer le son" : "Couper le son"
                    ) {
                        isMuted.toggle()
                    }

                    Menu {
                        ForEach(SpeedOption.allCases) { option in
                            Button {
                                speed = option
                            } label: {
                                if speed == option {
                                    Label(option.title, systemImage: "checkmark")
                                } else {
                                    Text(option.title)
                                }
                            }
                        }
                    } label: {
                        Text(speed.title)
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Vitesse de lecture \(speed.title)")

                    subtitleMenu

                    AirPlayButton()
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("AirPlay")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .orvianGlass(in: RoundedRectangle(cornerRadius: OrvianRadius.panel, style: .continuous), clearOverMedia: true)
    }

    private var subtitleMenu: some View {
        Menu {
            Section("Mode des sous-titres") {
                ForEach(SubtitleMode.allCases) { mode in
                    Button {
                        selectSubtitleMode(mode)
                    } label: {
                        if activeSubtitleMode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            }

            if !preparedPlayback.isAvailable {
                Section("Langue parlée") {
                    ForEach(SubtitleSourceLanguage.allCases) { lang in
                        Button {
                            subtitleSource = lang
                            speechProbe.setSourceLanguage(lang)
                        } label: {
                            if subtitleSource == lang {
                                Label(lang.title, systemImage: "checkmark")
                            } else {
                                Text(lang.title)
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    showPreparedSheet = true
                } label: {
                    Label(
                        preparedPlayback.isAvailable ? "Sous-titres préparés (prêts)" : "Préparer les sous-titres français…",
                        systemImage: "waveform"
                    )
                }
            }
        } label: {
            Image(systemName: activeSubtitleMode == .off ? "captions.bubble" : "captions.bubble.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(activeSubtitleMode == .off ? Color.white : OrvianTheme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Sous-titres")
    }

    // MARK: - Playback & Fallback Lifecycle

    private func loadPreparedSubtitles() async {
        guard let credential = TokenStore.credentialFingerprint() else { return }
        let key = PreparedSubtitleKey(credential: credential, driveID: driveId, file: file, source: subtitleSource)
        if let doc = await PreparedSubtitleStore.shared.load(key) {
            preparedPlayback.install(doc)
            activeSubtitleMode = preferredSubtitleMode
            preparedPlayback.setMode(activeSubtitleMode, at: currentTime)
        }
    }

    private func loadVideo(forceFreshURL: Bool) async {
        teardown()
        isLoading = true
        isReadyForDisplay = false
        errorMessage = nil

        if !forceFreshURL, let asset = await VideoAssetCache.shared.asset(driveId: driveId, fileId: file.id) {
            attachAVPlayer(item: AVPlayerItem(asset: asset))
            return
        }

        let url = forceFreshURL
            ? await MediaURLCache.shared.freshURL(driveId: driveId, fileId: file.id)
            : await MediaURLCache.shared.url(driveId: driveId, fileId: file.id)

        guard let url else {
            isLoading = false
            errorMessage = "Impossible d'obtenir l'adresse de streaming."
            return
        }
        attachAVPlayer(item: AVPlayerItem(url: url))
    }

    private func attachAVPlayer(item: AVPlayerItem) {
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.isMuted = isMuted
        self.player = avPlayer

        statusObservation = item.observe(\.status, options: [.new]) { [self] observedItem, _ in
            Task { @MainActor in
                switch observedItem.status {
                case .readyToPlay:
                    let seconds = observedItem.duration.seconds
                    if seconds.isFinite, seconds > 0 {
                        duration = seconds
                    }
                    isLoading = false
                    if isActivePage {
                        startPlayback()
                    }
                case .failed:
                    if VideoPlaybackCompatibility.requiresVLC(for: observedItem.error) {
                        await switchToVLC(resumeAt: currentTime)
                    } else {
                        isLoading = false
                        errorMessage = observedItem.error?.localizedDescription ?? "Erreur de lecture vidéo."
                    }
                default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [self] _ in
            Task { @MainActor in
                isPlaying = false
                transport.pause()
            }
        }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [self] cmTime in
            Task { @MainActor in
                let sec = cmTime.seconds
                guard sec.isFinite else { return }
                if !transport.isScrubbing && !transport.isSeeking {
                    currentTime = sec
                }
                if let total = avPlayer.currentItem?.duration.seconds, total.isFinite, total > 0 {
                    duration = total
                }
                if preparedPlayback.isAvailable {
                    preparedPlayback.refresh(at: sec)
                } else if activeSubtitleMode != .off {
                    speechProbe.refresh(player: avPlayer)
                    speechProbe.refreshCues(at: sec)
                }
            }
        }
    }

    private func switchToVLC(resumeAt position: Double) async {
        teardownAVPlayer()
        guard let url = await MediaURLCache.shared.url(driveId: driveId, fileId: file.id) else {
            isLoading = false
            errorMessage = "Format vidéo non pris en charge."
            return
        }
        let controller = VLCPlaybackController(url: url, resumePosition: position > 1 ? position : nil)
        controller.isMuted = isMuted
        controller.rate = speed.rate
        controller.onTime = { time, length in
            if !transport.isScrubbing {
                currentTime = time
            }
            if length > 0 {
                duration = length
            }
            if preparedPlayback.isAvailable {
                preparedPlayback.refresh(at: time)
            }
        }
        controller.onEvent = { event in
            switch event {
            case .playing:
                isLoading = false
                isReadyForDisplay = true
                isPlaying = true
            case .buffering:
                isLoading = true
            case .ended:
                isPlaying = false
            case .failed:
                isLoading = false
                errorMessage = "Impossible de lire ce format vidéo."
            }
        }
        vlcController = controller
        if isActivePage {
            controller.play()
        }
    }

    private func togglePlayback() {
        if isPlaying {
            pausePlayback()
        } else {
            startPlayback()
        }
    }

    private func startPlayback() {
        transport.play()
        isPlaying = true
        if let vlcController {
            vlcController.rate = speed.rate
            vlcController.play()
        } else if let player {
            player.playImmediately(atRate: speed.rate)
            if activeSubtitleMode != .off && !preparedPlayback.isAvailable && !speechProbe.isRunning {
                startSpeechProbe(on: player)
            }
        }
    }

    private func pausePlayback() {
        transport.pause()
        isPlaying = false
        player?.pause()
        vlcController?.pause()
    }

    private func skip(by delta: Double, direction: SkipDirection) {
        let target = min(max(0, currentTime + delta), max(duration, currentTime + delta))
        currentTime = target
        performSeek(to: target, live: false)
        skipBadge = direction
        skipBadgeCounter += 1
        let expected = skipBadgeCounter
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if skipBadgeCounter == expected {
                skipBadge = nil
            }
        }
    }

    private func performSeek(to seconds: Double, live: Bool) {
        if let vlcController {
            _ = vlcController.seek(to: seconds)
            return
        }
        guard let player else { return }
        let seekId = transport.beginSeek()
        let cmTime = CMTime(seconds: seconds, preferredTimescale: 600)
        let tolerance = live ? CMTime(seconds: 0.4, preferredTimescale: 600) : .zero
        player.seek(to: cmTime, toleranceBefore: tolerance, toleranceAfter: tolerance) { finished in
            Task { @MainActor in
                if transport.finishSeek(seekId, finished: finished) {
                    player.playImmediately(atRate: speed.rate)
                }
            }
        }
    }

    private func selectSubtitleMode(_ mode: SubtitleMode) {
        activeSubtitleMode = mode
        preferredSubtitleMode = mode
        if preparedPlayback.isAvailable {
            preparedPlayback.setMode(mode, at: currentTime)
        } else {
            speechProbe.setMode(
                mode,
                player: player,
                start: {
                    if let player {
                        startSpeechProbe(on: player)
                    }
                },
                stopTest: {
                    speechProbe.stop()
                }
            )
        }
    }

    private func startSpeechProbe(on avPlayer: AVPlayer) {
        speechProbe.setSourceLanguage(subtitleSource)
        speechProbe.setDisplayDuration(subtitleDisplayDuration)
        speechProbe.start(
            player: avPlayer,
            allowDownload: true,
            restorePlayback: { [weak avPlayer] in
                if transport.wantsPlayback {
                    avPlayer?.playImmediately(atRate: speed.rate)
                }
            },
            wantsPlayback: { transport.wantsPlayback }
        )
    }

    private func teardownAVPlayer() {
        if let token = timeObserverToken {
            player?.removeTimeObserver(token)
            timeObserverToken = nil
        }
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
            endObserver = nil
        }
        statusObservation?.invalidate()
        statusObservation = nil
        player?.pause()
        player = nil
    }

    private func teardown() {
        speechProbe.stop(resetsAttempts: true)
        teardownAVPlayer()
        vlcController?.stop()
        vlcController = nil
        transport.reset()
    }
}
