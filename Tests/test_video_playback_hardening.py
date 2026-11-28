"""Regression contracts for video playback, fast swiping, and network overload hardening."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


def source(path):
    return (ROOT / path).read_text(encoding="utf-8")


class VideoPlaybackHardeningTests(unittest.TestCase):
    def test_media_url_cache_cancels_in_flight_request_when_all_waiters_cancel(self):
        cache = source("Orvian/Core/Media/MediaURLCache.swift")
        self.assertIn("struct InFlightRequest", cache)
        self.assertIn("withTaskCancellationHandler", cache)
        self.assertIn("cancelWaiter(", cache)
        self.assertIn("finishRequest(", cache)
        self.assertIn("inFlight.removeValue(forKey: key)?.task.cancel()", cache)
        self.assertNotIn("SharedRequests", cache)

    def test_video_asset_cache_bounds_prefetch_uses_lru_and_preserves_vlc_urls(self):
        cache = source("Orvian/Core/Media/VideoAssetCache.swift")
        self.assertIn("maximumEntries = 16", cache)
        self.assertIn("touchOrder(key)", cache)
        self.assertIn("func cancelPrefetch(driveId: Int, fileId: Int)", cache)
        self.assertIn("func prefetchVideo(driveId: Int, fileId: Int) async", cache)
        prefetch = cache[cache.index("func prefetch("):cache.index("func cancelPrefetch(")]
        self.assertIn("requestedKeys", prefetch)
        self.assertNotIn("PlaybackPreparationError", cache)

    def test_player_layer_reports_first_ready_frame(self):
        support = source("Orvian/Features/Viewer/VideoPlayerSupport.swift")
        self.assertIn("var onReadyForDisplay: (() -> Void)?", support)
        self.assertIn("\\.isReadyForDisplay", support)
        self.assertIn("readyObserver?.invalidate()", support)

    def test_video_player_cancels_poster_detaches_item_and_keeps_poster_until_first_frame(self):
        player = source("Orvian/Features/Viewer/VideoPlayerView.swift")
        self.assertIn("private var posterTask: Task<Void, Never>?", player)
        self.assertIn("private var isFirstFrameReady = false", player)
        self.assertIn("ThumbnailProvider.shared.cachedMemoryThumbnail(", player)
        self.assertIn("VideoAssetCache.shared.cancelPrefetch()", player)
        self.assertIn("await MediaURLCache.shared.cancelPrefetch()", player)
        self.assertIn("async let assetTask = VideoAssetCache.shared.asset(", player)
        self.assertIn("async let subtitlesTask: Void = loadPreparedSubtitles()", player)
        self.assertIn("if let poster, !isFirstFrameReady {", player)
        self.assertIn(".allowsHitTesting(hasFailedSetup)", player)
        self.assertIn("isBuffering = transport.wantsPlayback", player)
        self.assertIn("isFirstFrameReady = true", player)
        self.assertIn("player?.replaceCurrentItem(with: nil)", player)
        self.assertIn("speechProbe.mode != .off || speechProbe.displayedCue != nil", player)
        self.assertIn("lastUIUpdateSeconds", player)
        self.assertIn("value: isScrubbing ? -1 : Int(displayedTime)", player)

    def test_media_pager_equatables_pages_and_cancels_video_prefetch(self):
        pager = source("Orvian/Features/Viewer/MediaPagerView.swift")
        self.assertIn("private struct MediaPagerPage: View, Equatable", pager)
        self.assertIn(".equatable()", pager)
        self.assertIn("paginationTask?.cancel()", pager)
        self.assertIn("indexByFileID[newID]", pager)
        self.assertIn("VideoAssetCache.shared.prefetchVideo(driveId: driveId, fileId: file.id)", pager)


if __name__ == "__main__":
    unittest.main()
