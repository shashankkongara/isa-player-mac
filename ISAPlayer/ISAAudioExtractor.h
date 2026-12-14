//
//  ISAAudioExtractor.h
//  ISA Player
//
//  Decodes one audio track of a media file to 16 kHz mono Float32, independently of playback,
//  for the auto-subtitle engine. Not thread safe: use from one thread/task at a time.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface ISAAudioExtractor : NSObject

/// - Parameter streamIndex: the FFmpeg stream index (mpv's `ff-index`) or -1 for the default audio stream.
- (nullable instancetype)initWithPath:(NSString *)path streamIndex:(int)streamIndex;

/// Total duration in seconds (0 if unknown).
@property(nonatomic, readonly) double duration;

/// Seek so the next read starts at (or slightly before) `seconds`.
- (BOOL)seekTo:(double)seconds;

/// Decode about `seconds` of audio. Returns 16 kHz mono Float32 samples and sets `startTime` to the
/// movie time of the first sample. Returns nil at the end of the file or on error.
- (nullable NSData *)readSeconds:(double)seconds startTime:(double *)startTime;

@end

NS_ASSUME_NONNULL_END
