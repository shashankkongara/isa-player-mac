//
//  ISASubtitleExtractor.m
//  ISA Player
//

#import "ISASubtitleExtractor.h"

#import <libavcodec/avcodec.h>
#import <libavformat/avformat.h>
#import <QuartzCore/QuartzCore.h>

@implementation ISASubtitleLine
@end

typedef struct { double deadline; } ISASubDeadline;

static int isaSubInterrupt(void *opaque) {
  ISASubDeadline *d = opaque;
  return CACurrentMediaTime() > d->deadline ? 1 : 0;
}

/// "Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,Text" or the bare event text FFmpeg gives
/// for ASS ("ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text") → plain text.
static NSString *isaPlainText(const char *ass, BOOL fromASS) {
  NSString *s = [NSString stringWithUTF8String:ass];
  if (!s) return @"";
  if (fromASS) {
    // The text is after the 8th comma (FFmpeg's ASS event format without timings).
    NSUInteger commas = 0, i = 0;
    for (; i < s.length && commas < 8; i++) if ([s characterAtIndex:i] == ',') commas++;
    if (commas == 8) s = [s substringFromIndex:i];
  }
  // Override blocks {\i1}, line breaks \N \n, hard spaces \h.
  NSRegularExpression *tags = [NSRegularExpression regularExpressionWithPattern:@"\\{[^}]*\\}" options:0 error:nil];
  s = [tags stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
  s = [s stringByReplacingOccurrencesOfString:@"\\N" withString:@" "];
  s = [s stringByReplacingOccurrencesOfString:@"\\n" withString:@" "];
  s = [s stringByReplacingOccurrencesOfString:@"\\h" withString:@" "];
  NSRegularExpression *html = [NSRegularExpression regularExpressionWithPattern:@"<[^>]*>" options:0 error:nil];
  s = [html stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
  NSRegularExpression *spaces = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
  s = [spaces stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
  return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

@implementation ISASubtitleExtractor

+ (nullable NSArray<ISASubtitleLine *> *)linesInFile:(NSString *)path
                                         streamIndex:(int)streamIndex
                                                from:(double)from
                                                  to:(double)to
                                             timeout:(double)timeout {
  ISASubDeadline deadline = { CACurrentMediaTime() + timeout };
  AVFormatContext *fmt = avformat_alloc_context();
  if (!fmt) return nil;
  fmt->interrupt_callback.callback = isaSubInterrupt;
  fmt->interrupt_callback.opaque = &deadline;
  if (avformat_open_input(&fmt, path.fileSystemRepresentation, NULL, NULL) < 0) return nil;
  NSMutableArray<ISASubtitleLine *> *lines = nil;
  AVCodecContext *dec = NULL;
  AVPacket *pkt = NULL;
  do {
    // Probing every stream of a big film is slow and not needed for the subtitle stream.
    fmt->probesize = 2 * 1024 * 1024;
    if (avformat_find_stream_info(fmt, NULL) < 0) break;
    int idx = streamIndex;
    if (idx < 0 || idx >= (int)fmt->nb_streams || fmt->streams[idx]->codecpar->codec_type != AVMEDIA_TYPE_SUBTITLE) {
      idx = av_find_best_stream(fmt, AVMEDIA_TYPE_SUBTITLE, -1, -1, NULL, 0);
    }
    if (idx < 0) break;
    AVStream *st = fmt->streams[idx];
    const AVCodecDescriptor *desc = avcodec_descriptor_get(st->codecpar->codec_id);
    if (!desc || !(desc->props & AV_CODEC_PROP_TEXT_SUB)) break;   // picture subtitles
    const AVCodec *codec = avcodec_find_decoder(st->codecpar->codec_id);
    if (!codec || !(dec = avcodec_alloc_context3(codec))) break;
    if (avcodec_parameters_to_context(dec, st->codecpar) < 0) break;
    dec->pkt_timebase = st->time_base;
    if (avcodec_open2(dec, codec, NULL) < 0) break;
    for (unsigned i = 0; i < fmt->nb_streams; i++) {
      if ((int)i != idx) fmt->streams[i]->discard = AVDISCARD_ALL;
    }
    // A line that started a little earlier may still be on screen at `from`.
    // Times are given from the start of the file, as the player shows them (mpv rebases to 0);
    // some containers start at a non-zero time.
    double offset = fmt->start_time != AV_NOPTS_VALUE ? fmt->start_time / (double)AV_TIME_BASE : 0;
    double seekTo = MAX(0, from - 10);
    av_seek_frame(fmt, -1, (int64_t)((seekTo + offset) * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD);
    lines = [NSMutableArray array];
    pkt = av_packet_alloc();
    double tb = av_q2d(st->time_base);
    while (pkt && av_read_frame(fmt, pkt) >= 0) {
      if (pkt->stream_index != idx) { av_packet_unref(pkt); continue; }
      int64_t pts = pkt->pts != AV_NOPTS_VALUE ? pkt->pts : pkt->dts;
      double start = pts == AV_NOPTS_VALUE ? -1 : pts * tb - offset;
      double end = pkt->duration > 0 ? start + pkt->duration * tb : start + 3;
      if (start > to) { av_packet_unref(pkt); break; }
      AVSubtitle sub;
      int got = 0;
      if (start > -5 && end >= from && avcodec_decode_subtitle2(dec, &sub, &got, pkt) >= 0 && got) {
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        for (unsigned r = 0; r < sub.num_rects; r++) {
          AVSubtitleRect *rect = sub.rects[r];
          NSString *text = nil;
          if (rect->type == SUBTITLE_ASS && rect->ass) text = isaPlainText(rect->ass, YES);
          else if (rect->type == SUBTITLE_TEXT && rect->text) text = isaPlainText(rect->text, NO);
          if (text.length) [parts addObject:text];
        }
        if (sub.end_display_time > sub.start_display_time && sub.end_display_time != UINT32_MAX) {
          end = start + sub.end_display_time / 1000.0;
        }
        if (parts.count) {
          ISASubtitleLine *line = [ISASubtitleLine new];
          line.start = start;
          line.end = end;
          line.text = [parts componentsJoinedByString:@" "];
          if (!lines.lastObject || ![lines.lastObject.text isEqualToString:line.text]) [lines addObject:line];
        }
        avsubtitle_free(&sub);
      }
      av_packet_unref(pkt);
      if (CACurrentMediaTime() > deadline.deadline) break;
    }
    [lines sortUsingComparator:^NSComparisonResult(ISASubtitleLine *a, ISASubtitleLine *b) {
      return a.start < b.start ? NSOrderedAscending : a.start > b.start ? NSOrderedDescending : NSOrderedSame;
    }];
  } while (0);
  if (pkt) av_packet_free(&pkt);
  if (dec) avcodec_free_context(&dec);
  avformat_close_input(&fmt);
  return lines;
}

@end
