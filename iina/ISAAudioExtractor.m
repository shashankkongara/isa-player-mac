//
//  ISAAudioExtractor.m
//  ISA Player
//

#import "ISAAudioExtractor.h"

#import <libavcodec/avcodec.h>
#import <libavformat/avformat.h>
#import <libavutil/channel_layout.h>
#import <libswresample/swresample.h>

static const int kOutRate = 16000;

@implementation ISAAudioExtractor {
  AVFormatContext *_fmt;
  AVCodecContext *_dec;
  SwrContext *_swr;
  AVPacket *_pkt;
  AVFrame *_frame;
  int _stream;
  BOOL _eof;
}

- (nullable instancetype)initWithPath:(NSString *)path streamIndex:(int)streamIndex {
  if (!(self = [super init])) return nil;
  if (avformat_open_input(&_fmt, path.fileSystemRepresentation, NULL, NULL) < 0) return nil;
  if (avformat_find_stream_info(_fmt, NULL) < 0) return nil;
  if (streamIndex >= 0 && streamIndex < (int)_fmt->nb_streams &&
      _fmt->streams[streamIndex]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO) {
    _stream = streamIndex;
  } else {
    _stream = av_find_best_stream(_fmt, AVMEDIA_TYPE_AUDIO, -1, -1, NULL, 0);
  }
  if (_stream < 0) return nil;
  // Don't demux what we don't need (the bytes are still read, but not parsed or queued).
  for (unsigned i = 0; i < _fmt->nb_streams; i++) {
    if ((int)i != _stream) _fmt->streams[i]->discard = AVDISCARD_ALL;
  }
  AVStream *st = _fmt->streams[_stream];
  const AVCodec *codec = avcodec_find_decoder(st->codecpar->codec_id);
  if (!codec) return nil;
  _dec = avcodec_alloc_context3(codec);
  if (!_dec || avcodec_parameters_to_context(_dec, st->codecpar) < 0) return nil;
  if (avcodec_open2(_dec, codec, NULL) < 0) return nil;

  AVChannelLayout mono = AV_CHANNEL_LAYOUT_MONO;
  if (swr_alloc_set_opts2(&_swr, &mono, AV_SAMPLE_FMT_FLT, kOutRate,
                          &_dec->ch_layout, _dec->sample_fmt, _dec->sample_rate, 0, NULL) < 0) return nil;
  if (swr_init(_swr) < 0) return nil;
  _pkt = av_packet_alloc();
  _frame = av_frame_alloc();
  if (!_pkt || !_frame) return nil;
  return self;
}

- (double)duration {
  return _fmt && _fmt->duration > 0 ? _fmt->duration / (double)AV_TIME_BASE : 0;
}

- (BOOL)seekTo:(double)seconds {
  AVStream *st = _fmt->streams[_stream];
  int64_t ts = av_rescale_q((int64_t)(MAX(seconds, 0) * AV_TIME_BASE), AV_TIME_BASE_Q, st->time_base);
  if (st->start_time != AV_NOPTS_VALUE) ts += st->start_time;
  if (av_seek_frame(_fmt, _stream, ts, AVSEEK_FLAG_BACKWARD) < 0) return NO;
  avcodec_flush_buffers(_dec);
  swr_init(_swr);   // drop resampler history
  _eof = NO;
  return YES;
}

- (nullable NSData *)readSeconds:(double)seconds startTime:(double *)startTime {
  if (_eof) return nil;
  NSMutableData *out = [NSMutableData data];
  int64_t wanted = (int64_t)(seconds * kOutRate);
  int64_t have = 0;
  double first = -1;
  AVStream *st = _fmt->streams[_stream];
  double stStart = st->start_time != AV_NOPTS_VALUE ? st->start_time * av_q2d(st->time_base) : 0;

  while (have < wanted) {
    int r = avcodec_receive_frame(_dec, _frame);
    if (r == AVERROR(EAGAIN)) {
      int rr = av_read_frame(_fmt, _pkt);
      if (rr < 0) { avcodec_send_packet(_dec, NULL); _eof = YES; if (have == 0) return nil; break; }
      if (_pkt->stream_index == _stream) avcodec_send_packet(_dec, _pkt);
      av_packet_unref(_pkt);
      continue;
    }
    if (r < 0) { _eof = YES; break; }
    if (first < 0) {
      int64_t pts = _frame->best_effort_timestamp;
      first = pts == AV_NOPTS_VALUE ? 0 : pts * av_q2d(st->time_base) - stStart;
    }
    int maxOut = swr_get_out_samples(_swr, _frame->nb_samples);
    NSUInteger offset = out.length;
    [out increaseLengthBy:(NSUInteger)maxOut * sizeof(float)];
    uint8_t *dst = (uint8_t *)out.mutableBytes + offset;
    int got = swr_convert(_swr, &dst, maxOut, (const uint8_t **)_frame->extended_data, _frame->nb_samples);
    out.length = offset + (NSUInteger)MAX(got, 0) * sizeof(float);
    have += MAX(got, 0);
    av_frame_unref(_frame);
  }
  if (startTime) *startTime = MAX(first, 0);
  return out.length ? out : nil;
}

- (void)dealloc {
  swr_free(&_swr);
  av_frame_free(&_frame);
  av_packet_free(&_pkt);
  avcodec_free_context(&_dec);
  avformat_close_input(&_fmt);
}

@end
