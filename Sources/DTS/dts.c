// The way into FFmpeg's DTS decoder. It calls the decoder directly, so that the rest of
// libavcodec isn't needed.

#include "dts.h"

#include <string.h>

#include "libavcodec/avcodec.h"
#include "libavcodec/codec_internal.h"
#include "libavcodec/internal.h"
#include "libavutil/channel_layout.h"
#include "libavutil/frame.h"
#include "libavutil/log.h"
#include "libavutil/mem.h"

extern const FFCodec ff_dca_decoder;

struct DTSStream {
    AVCodecContext context;
    AVFrame *frame;
    uint8_t *packet;
    unsigned int packetSize;
};

/// The decoder asks for memory here once it knows how much it needs. Replaces libavcodec's own.
int ff_get_buffer(AVCodecContext *context, AVFrame *frame, int flags)
{
    (void)flags;
    frame->format = context->sample_fmt;
    frame->sample_rate = context->sample_rate;
    int result = av_channel_layout_copy(&frame->ch_layout, &context->ch_layout);
    return result < 0 ? result : av_frame_get_buffer(frame, 0);
}

DTSStream *dts_open(void)
{
    // Damaged files are reported by the app, not in a log.
    av_log_set_level(AV_LOG_QUIET);
    DTSStream *stream = av_mallocz(sizeof(*stream));
    if (!stream) return NULL;
    stream->context.codec = &ff_dca_decoder.p;
    stream->context.codec_id = AV_CODEC_ID_DTS;
    stream->context.codec_type = AVMEDIA_TYPE_AUDIO;
    stream->context.sample_fmt = AV_SAMPLE_FMT_NONE;
    stream->context.request_sample_fmt = AV_SAMPLE_FMT_NONE;
    stream->context.profile = AV_PROFILE_UNKNOWN;
    stream->context.priv_data = av_mallocz(ff_dca_decoder.priv_data_size);
    stream->frame = av_frame_alloc();
    if (!stream->context.priv_data || !stream->frame || ff_dca_decoder.init(&stream->context) < 0) {
        dts_close(stream);
        return NULL;
    }
    return stream;
}

void dts_close(DTSStream *stream)
{
    if (stream->context.priv_data) ff_dca_decoder.close(&stream->context);
    av_freep(&stream->context.priv_data);
    av_channel_layout_uninit(&stream->context.ch_layout);
    av_frame_free(&stream->frame);
    av_freep(&stream->packet);
    av_free(stream);
}

void dts_flush(DTSStream *stream) { ff_dca_decoder.flush(&stream->context); }

int dts_decode(DTSStream *stream, const uint8_t *data, int size, DTSBlock *block)
{
    av_frame_unref(stream->frame);
    // The decoder may read a little past the end.
    av_fast_padded_malloc(&stream->packet, &stream->packetSize, size);
    if (!stream->packet) return 0;
    memcpy(stream->packet, data, size);

    AVPacket packet = { .data = stream->packet, .size = size };
    int isDone = 0;
    if (ff_dca_decoder.cb.decode(&stream->context, stream->frame, &isDone, &packet) < 0 || !isDone) {
        av_frame_unref(stream->frame);
        return 0;
    }
    const AVFrame *frame = stream->frame;
    if (frame->format != AV_SAMPLE_FMT_FLTP && frame->format != AV_SAMPLE_FMT_S16P && frame->format != AV_SAMPLE_FMT_S32P) return 0;
    *block = (DTSBlock) { frame->nb_samples, stream->context.sample_rate, frame->ch_layout.nb_channels, stream->context.profile };
    return 1;
}

int dts_speaker(DTSStream *stream, int channel) { return av_channel_layout_channel_from_index(&stream->frame->ch_layout, channel); }

void dts_copy(DTSStream *stream, int channel, float *samples)
{
    const AVFrame *frame = stream->frame;
    const void *data = frame->extended_data[channel];
    switch (frame->format) {
    case AV_SAMPLE_FMT_FLTP: memcpy(samples, data, frame->nb_samples * sizeof(float)); break;
    case AV_SAMPLE_FMT_S16P:
        for (int i = 0; i < frame->nb_samples; i++) samples[i] = ((const int16_t *)data)[i] / 32768.0f;
        break;
    case AV_SAMPLE_FMT_S32P:
        for (int i = 0; i < frame->nb_samples; i++) samples[i] = ((const int32_t *)data)[i] / 2147483648.0f;
        break;
    }
}
