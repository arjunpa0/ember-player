#ifndef EMBER_DTS_H
#define EMBER_DTS_H

#include <stdint.h>

/// Decodes DTS with FFmpeg's decoder. One thread at a time may use each.
typedef struct DTSStream DTSStream;

/// What one packet turned into.
typedef struct DTSBlock {
    int frames;
    int sampleRate;
    int channels;
    /// FFmpeg's number for the kind of DTS, one of the DTS_ values below.
    int profile;
} DTSBlock;

enum { DTS_PLAIN = 20, DTS_ES = 30, DTS_96_24 = 40, DTS_HD_HIGH_RESOLUTION = 50, DTS_HD_MASTER = 60, DTS_EXPRESS = 70 };

DTSStream *_Nullable dts_open(void);
void dts_close(DTSStream *_Nonnull stream);

/// Forgets what came before, for a jump to another place.
void dts_flush(DTSStream *_Nonnull stream);

/// Decodes one packet: a frame, with its extension if it has one. Returns whether it worked.
int dts_decode(DTSStream *_Nonnull stream, const uint8_t *_Nonnull packet, int size, DTSBlock *_Nonnull block);

/// The speaker of a channel in the last block, as its bit number in a WAV file's channel mask; negative if there is none.
int dts_speaker(DTSStream *_Nonnull stream, int channel);

/// Copies a channel of the last block.
void dts_copy(DTSStream *_Nonnull stream, int channel, float *_Nonnull samples);

#endif
