/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Link against the isolated bridge. Optional arguments: local fixture path,
 * expected first PCM media time, expected duration (negative skips duration).
 * Fixtures are supplied by the caller; this test never generates media. */
#include "../OrvianAudioDecoder.h"
#include <assert.h>
#include <math.h>
#include <stdlib.h>

_Static_assert(OADStatusOK == 0 && OADStatusEnd == 1, "success ABI");
_Static_assert(OADStatusCancelled == -1 && OADStatusInvalidSource == -2, "error ABI");
_Static_assert(OADStatusNoAudio == -3 && OADStatusMultipleAudio == -4, "track ABI");
_Static_assert(OADStatusUnsupportedAudio == -5 && OADStatusInvalidTiming == -6, "format ABI");
_Static_assert(OADStatusTooLarge == -7 && OADStatusOutOfMemory == -8, "bounds ABI");

int main(int argc, char **argv) {
    OADStatus status = OADStatusOK;
    OADAudioBlock block;
    assert(OADOpen("https://invalid/media", 16000, 1, NULL, &status) == NULL);
    assert(status == OADStatusInvalidSource);
    assert(OADOpen("relative.wav", 16000, 1, NULL, &status) == NULL);
    assert(OADOpen("/invalid", 15999, 1, NULL, &status) == NULL);
    assert(OADOpen("/invalid", 16000, 9, NULL, &status) == NULL);
    assert(OADRead(NULL, &block) == OADStatusInvalidSource);
    assert(block.samples == NULL && block.frameCount == 0);
    assert(OADDuration(NULL) < 0);
    assert(OADVersion() != NULL);
    OADClose(NULL);
    OADCancellation *token = OADCancellationCreate();
    assert(token);
    OADCancellationRetain(token);
    OADCancellationCancel(token);
    OADCancellationRelease(token);
    assert(OADOpen("/not-opened-because-cancelled", 16000, 1, token, &status) == NULL);
    assert(status == OADStatusCancelled);
    OADCancellationRelease(token);
    if (argc < 3) return 0;

    token = OADCancellationCreate();
    assert(token);
    OADDecoder *decoder = OADOpen(argv[1], 16000, 1, token, &status);
    assert(decoder && status == OADStatusOK);
    double firstTime = strtod(argv[2], NULL);
    if (argc >= 4) {
        double expectedDuration = strtod(argv[3], NULL);
        if (expectedDuration >= 0)
            assert(fabs(OADDuration(decoder) - expectedDuration) < 0.01);
    }
    int seen = 0;
    double end = 0;
    while ((status = OADRead(decoder, &block)) == OADStatusOK) {
        assert(block.samples && block.frameCount > 0 && block.frameCount <= 1000000);
        assert(block.sampleRate == 16000 && block.channelCount == 1);
        assert(isfinite(block.startTime) && block.startTime >= 0);
        if (!seen) assert(fabs(block.startTime - firstTime) <= 1.0 / 16000 + 0.001);
        else assert(block.startTime >= end - 1.0 / 16000 - 1e-9);
        for (int i = 0; i < block.frameCount; ++i) assert(isfinite(block.samples[i]));
        end = block.startTime + (double)block.frameCount / block.sampleRate;
        seen = 1;
    }
    assert(seen && status == OADStatusEnd);
    assert(OADRead(decoder, &block) == OADStatusEnd && !block.samples);
    assert(OADSeek(decoder, 0) == OADStatusOK);
    assert(OADRead(decoder, &block) == OADStatusOK);
    assert(fabs(block.startTime - firstTime) <= 1.0 / 16000 + 0.001);
    OADCancellationCancel(token);
    assert(OADRead(decoder, &block) == OADStatusCancelled);
    OADClose(decoder);
    /* The caller's reference remains alive after decoder close. */
    OADCancellationCancel(token);
    OADCancellationRelease(token);
    return 0;
}
