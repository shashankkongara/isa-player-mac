//
//  ISABlackBarDetector.h
//  ISA Player
//
//  Detects black bars (letterbox / pillarbox) that are baked into a video file by decoding a
//  handful of frames spread across the file and scanning their luma plane.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The visible picture area of a video, in decoded pixel coordinates.
@interface ISABlackBarResult : NSObject

@property(nonatomic) int x;
@property(nonatomic) int y;
@property(nonatomic) int width;
@property(nonatomic) int height;
/// Size of the full decoded frame.
@property(nonatomic) int frameWidth;
@property(nonatomic) int frameHeight;
/// Number of frames that were usable for detection.
@property(nonatomic) int samplesUsed;

/// `YES` when the picture area is smaller than the frame, i.e. there are bars to remove.
@property(nonatomic, readonly) BOOL hasBars;

@end

@interface ISABlackBarDetector : NSObject

/// Decode `samples` frames spread across the file and find the area that holds picture in all of them.
///
/// This is slow-ish (it decodes frames in software) and must be called off the main thread.
/// - Returns: The detected picture area, or `nil` when the file can't be read or too few frames were usable.
+ (nullable ISABlackBarResult *)detectInFile:(NSString *)path samples:(int)samples;

/// The same, with at most `threads` decoding threads (0 = FFmpeg picks). Background checks use few
/// threads so playback never waits for the CPU.
+ (nullable ISABlackBarResult *)detectInFile:(NSString *)path samples:(int)samples threads:(int)threads;

@end

NS_ASSUME_NONNULL_END
