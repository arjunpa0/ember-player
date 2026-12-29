# DTS

macOS can't decode DTS, so Ember uses the DTS decoder of [FFmpeg](https://ffmpeg.org) 9.1.

- `ffmpeg/` has the files that this decoder needs, copied without changes from
  [ffmpeg-9.1.tar.xz](https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz)
  (SHA-256 `1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433`).
  They are under the GNU Lesser General Public License, version 2.1 or later
  ([COPYING.LGPLv2.1](COPYING.LGPLv2.1)); `avsscanf.c` is under the MIT licence.
- `ffmpeg/config.h` and `ffmpeg/libavutil/avconfig.h` were made by FFmpeg's `configure`, for the DTS decoder
  only, without assembly and without any GPL parts:

  ```
  ./configure --disable-everything --disable-autodetect --disable-asm --disable-programs --disable-doc \
    --disable-avformat --disable-avdevice --disable-avfilter --disable-swscale --disable-swresample \
    --disable-network --enable-pthreads --enable-decoder=dca
  ```
- `dts.c` and `include/dts.h` are Ember's own way into it, under Ember's licence.

You may replace the decoder with your own version: change the files and build Ember with `./build.sh`. All of Ember's
source is at [github.com/arjunpa0/ember-player](https://github.com/arjunpa0/ember-player).
