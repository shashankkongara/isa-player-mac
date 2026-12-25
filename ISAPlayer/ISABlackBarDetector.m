//
//  ISABlackBarDetector.m
//  ISA Player
//

#import "ISABlackBarDetector.h"

#import <libavcodec/avcodec.h>
#import <libavformat/avformat.h>
#import <libavutil/imgutils.h>
#import <libavutil/pixdesc.h>
#import <libswscale/swscale.h>

@implementation ISABlackBarResult

- (BOOL)hasBars {
  return self.width < self.frameWidth || self.height < self.frameHeight;
}

- (NSString *)description {
  return [NSString stringWithFormat:@"ISABlackBarResult(%dx%d+%d+%d of %dx%d, %d samples)",
          self.width, self.height, self.x, self.y, self.frameWidth, self.frameHeight, self.samplesUsed];
}

@end

/// An 8-bit view of a frame's luma plane.
typedef struct {
  const uint8_t *data;
  int linesize;
  int width;
  int height;
  // How to read one luma sample from `data`.
  int step;      // bytes between horizontally adjacent samples
  int offset;    // byte offset of the first sample in a row
  int depth;     // bits per sample
  int shift;     // bits to shift right after reading
  int black;     // 8-bit luma value of black
} LumaPlane;

static inline int lumaAt(const LumaPlane *p, int x, int y) {
  const uint8_t *ptr = p->data + (size_t)y * p->linesize + (size_t)x * p->step + p->offset;
  if (p->depth <= 8) {
    return ptr[0] >> p->shift;
  }
  uint16_t v = (uint16_t)(ptr[0] | (ptr[1] << 8));
  v = (v >> p->shift) & ((1 << p->depth) - 1);
  return v >> (p->depth - 8);
}

/// A line is black when its average is close to black and almost no pixel in it is bright.
/// The bright-pixel check stops a mostly dark line with a little picture in it from counting as black.
static BOOL isLineBlack(const LumaPlane *p, BOOL horizontal, int index, int from, int to) {
  const int avgLimit = p->black + 14;
  const int brightLimit = p->black + 40;
  long sum = 0;
  int count = 0, bright = 0;
  for (int i = from; i < to; i += 2) {
    int v = horizontal ? lumaAt(p, i, index) : lumaAt(p, index, i);
    sum += v;
    if (v > brightLimit) bright++;
    count++;
  }
  if (count == 0) return YES;
  return (sum / count) <= avgLimit && bright * 200 <= count;  // at most 0.5% bright pixels
}

/// Find the picture area in one frame. Returns NO for frames too dark to judge (fades, night scenes).
static BOOL findPictureArea(const LumaPlane *p, int *outTop, int *outBottom, int *outLeft, int *outRight) {
  int top = 0, bottom = p->height - 1;
  while (top < p->height && isLineBlack(p, YES, top, 0, p->width)) top++;
  while (bottom > top && isLineBlack(p, YES, bottom, 0, p->width)) bottom--;
  if (bottom - top + 1 < p->height / 4) return NO;

  int left = 0, right = p->width - 1;
  while (left < p->width && isLineBlack(p, NO, left, top, bottom + 1)) left++;
  while (right > left && isLineBlack(p, NO, right, top, bottom + 1)) right--;
  if (right - left + 1 < p->width / 4) return NO;

  *outTop = top;
  *outBottom = bottom;
  *outLeft = left;
  *outRight = right;
  return YES;
}

static int barSize(int size, int dimension, int margin) {
  if (size * 100 < dimension) return 0;
  return size + margin;
}

/// The bars of one sampled frame, in pixels: top, bottom, left, right.
typedef struct { int side[4]; } Bars;

static int compareInts(const void *a, const void *b) {
  return *(const int *)a - *(const int *)b;
}

/// Which samples (in film order) to judge the bars by: `*from` up to, not including, `*to`.
/// A title or "subscribe" card that fills the frame at the start or end of a video has smaller bars
/// than the film itself, and one such sample would hide the film's bars. Up to a quarter of the
/// samples are left out for that, only in an unbroken run from the first or last sample. If a frame
/// in between has smaller bars too (IMAX scenes), nothing is left out: the picture is never cut there.
static void filmSamples(const Bars *bars, int count, int width, int height, int *from, int *to) {
  *from = 0;
  *to = count;
  if (count < 5) return;
  int usual[4];
  for (int k = 0; k < 4; k++) {
    int v[count];
    for (int i = 0; i < count; i++) v[i] = bars[i].side[k];
    qsort(v, count, sizeof(int), compareInts);
    usual[k] = v[count / 2];
  }
  BOOL card[count];
  for (int i = 0; i < count; i++) {
    card[i] = NO;
    for (int k = 0; k < 4; k++) {
      if ((usual[k] - bars[i].side[k]) * 100 > (k < 2 ? height : width)) card[i] = YES;
    }
  }
  int a = 0, b = count;
  while (a < count && card[a]) a++;
  while (b > a && card[b - 1]) b--;
  if (a + (count - b) > count / 4) return;
  for (int i = a; i < b; i++) if (card[i]) return;
  *from = a;
  *to = b;
}

@implementation ISABlackBarDetector

+ (nullable ISABlackBarResult *)detectInFile:(NSString *)path samples:(int)samples {
  return [self detectInFile:path samples:samples threads:0];
}

+ (nullable ISABlackBarResult *)detectInFile:(NSString *)path samples:(int)samples threads:(int)threads {
  AVFormatContext *fmt = NULL;
  AVCodecContext *dec = NULL;
  AVPacket *pkt = NULL;
  AVFrame *frame = NULL;
  AVFrame *gray = NULL;
  struct SwsContext *sws = NULL;
  ISABlackBarResult *result = nil;

  if (avformat_open_input(&fmt, path.fileSystemRepresentation, NULL, NULL) < 0) goto end;
  if (avformat_find_stream_info(fmt, NULL) < 0) goto end;

  int streamIndex = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
  if (streamIndex < 0) goto end;
  AVStream *stream = fmt->streams[streamIndex];
  if (stream->disposition & AV_DISPOSITION_ATTACHED_PIC) goto end;

  const AVCodec *codec = avcodec_find_decoder(stream->codecpar->codec_id);
  if (!codec) goto end;
  dec = avcodec_alloc_context3(codec);
  if (!dec) goto end;
  if (avcodec_parameters_to_context(dec, stream->codecpar) < 0) goto end;
  dec->thread_count = threads;  // 0: let FFmpeg pick
  dec->thread_type = FF_THREAD_SLICE;  // slice threads give a frame per packet, no pipeline delay
  if (avcodec_open2(dec, codec, NULL) < 0) goto end;

  pkt = av_packet_alloc();
  frame = av_frame_alloc();
  gray = av_frame_alloc();
  if (!pkt || !frame || !gray) goto end;

  int64_t duration = fmt->duration;  // AV_TIME_BASE units
  if (duration <= 0 && stream->duration > 0) {
    duration = av_rescale_q(stream->duration, stream->time_base, AV_TIME_BASE_Q);
  }
  if (samples < 1) samples = 1;

  Bars *found = calloc(samples, sizeof(Bars));
  int frameW = 0, frameH = 0, used = 0;

  for (int s = 0; s < samples; s++) {
    // Spread samples over 10%..90% of the file to skip intros and credits.
    if (duration > 0) {
      double fraction = samples == 1 ? 0.5 : 0.1 + 0.8 * s / (samples - 1);
      int64_t target = av_rescale_q((int64_t)(duration * fraction), AV_TIME_BASE_Q, stream->time_base);
      if (stream->start_time != AV_NOPTS_VALUE) target += stream->start_time;
      if (av_seek_frame(fmt, streamIndex, target, AVSEEK_FLAG_BACKWARD) < 0) continue;
      avcodec_flush_buffers(dec);
    } else if (s > 0) {
      break;  // can't seek in a file without a duration; one sample only
    }

    BOOL gotFrame = NO;
    for (int packets = 0; packets < 400 && !gotFrame; packets++) {
      if (av_read_frame(fmt, pkt) < 0) break;
      if (pkt->stream_index == streamIndex && avcodec_send_packet(dec, pkt) >= 0) {
        if (avcodec_receive_frame(dec, frame) >= 0) gotFrame = YES;
      }
      av_packet_unref(pkt);
    }
    if (!gotFrame) continue;

    const AVPixFmtDescriptor *desc = av_pix_fmt_desc_get(frame->format);
    if (!desc) { av_frame_unref(frame); continue; }

    LumaPlane plane = {0};
    plane.width = frame->width;
    plane.height = frame->height;
    plane.black = frame->color_range == AVCOL_RANGE_JPEG ? 0 : 16;

    BOOL direct = !(desc->flags & (AV_PIX_FMT_FLAG_RGB | AV_PIX_FMT_FLAG_HWACCEL |
                                   AV_PIX_FMT_FLAG_BITSTREAM | AV_PIX_FMT_FLAG_PAL | AV_PIX_FMT_FLAG_BE))
                  && desc->nb_components >= 1 && desc->comp[0].plane == 0 && desc->comp[0].depth <= 16;
    if (direct) {
      plane.data = frame->data[0];
      plane.linesize = frame->linesize[0];
      plane.step = desc->comp[0].step;
      plane.offset = desc->comp[0].offset;
      plane.depth = desc->comp[0].depth;
      plane.shift = desc->comp[0].shift;
    } else {
      // Anything unusual (RGB, big-endian, ...): convert to 8-bit gray first.
      sws = sws_getCachedContext(sws, frame->width, frame->height, frame->format,
                                 frame->width, frame->height, AV_PIX_FMT_GRAY8,
                                 SWS_POINT, NULL, NULL, NULL);
      if (!sws) { av_frame_unref(frame); continue; }
      av_frame_unref(gray);
      gray->format = AV_PIX_FMT_GRAY8;
      gray->width = frame->width;
      gray->height = frame->height;
      if (av_frame_get_buffer(gray, 0) < 0) { av_frame_unref(frame); continue; }
      sws_scale(sws, (const uint8_t * const *)frame->data, frame->linesize, 0, frame->height,
                gray->data, gray->linesize);
      plane.data = gray->data[0];
      plane.linesize = gray->linesize[0];
      plane.step = 1;
      plane.depth = 8;
      plane.black = 0;
    }

    int top, bottom, left, right;
    if (findPictureArea(&plane, &top, &bottom, &left, &right)) {
      frameW = plane.width;
      frameH = plane.height;
      found[used++] = (Bars){{top, plane.height - 1 - bottom, left, plane.width - 1 - right}};
    }
    av_frame_unref(frame);
  }

  int needed = samples >= 3 ? 3 : 1;
  if (used < needed) { free(found); goto end; }

  // Keep the smallest bars seen in the film: a dark scene can make bars look bigger, never
  // smaller, so this never cuts into the picture.
  int from, to;
  filmSamples(found, used, frameW, frameH, &from, &to);
  Bars least = found[from];
  for (int i = from + 1; i < to; i++) {
    for (int k = 0; k < 4; k++) least.side[k] = MIN(least.side[k], found[i].side[k]);
  }
  free(found);

  // Ignore slivers under 1% (encoder padding, overscan) and trim a little extra off real bars,
  // since the edge line next to a bar is usually blended and shows as a thin grey line.
  int margin = MAX(2, frameH / 540);
  int top = barSize(least.side[0], frameH, margin), bottom = barSize(least.side[1], frameH, margin);
  int left = barSize(least.side[2], frameW, margin), right = barSize(least.side[3], frameW, margin);

  // mpv wants even crop values for subsampled formats.
  top &= ~1; left &= ~1;
  int width = (frameW - left - right) & ~1;
  int height = (frameH - top - bottom) & ~1;
  if (width <= 0 || height <= 0) goto end;

  result = [[ISABlackBarResult alloc] init];
  result.x = left;
  result.y = top;
  result.width = width;
  result.height = height;
  result.frameWidth = frameW;
  result.frameHeight = frameH;
  result.samplesUsed = used;

end:
  if (sws) sws_freeContext(sws);
  av_frame_free(&gray);
  av_frame_free(&frame);
  av_packet_free(&pkt);
  avcodec_free_context(&dec);
  avformat_close_input(&fmt);
  return result;
}

@end
