//
//  ISASubtitleExtractor.h
//  ISA Player
//
//  Reads the text of a subtitle track between two times, straight from the file with FFmpeg,
//  independently of playback (subtitles don't have to be on screen). Used by the assistant to know
//  what was just said. Text subtitle formats only (SRT, ASS/SSA, WebVTT, mov_text…).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface ISASubtitleLine : NSObject
@property(nonatomic) double start;
@property(nonatomic) double end;
@property(nonatomic, copy) NSString *text;
@end

@interface ISASubtitleExtractor : NSObject

/// Lines of the subtitle stream `streamIndex` (FFmpeg index, mpv's `ff-index`; -1 = first
/// subtitle stream, e.g. for an .srt file) that overlap [from, to], in time order. Stops after
/// `timeout` seconds (slow network drive) and returns what it has. nil if the file or stream can't
/// be read or the track is a picture format (PGS, VobSub).
+ (nullable NSArray<ISASubtitleLine *> *)linesInFile:(NSString *)path
                                         streamIndex:(int)streamIndex
                                                from:(double)from
                                                  to:(double)to
                                             timeout:(double)timeout;

@end

NS_ASSUME_NONNULL_END
