// Runs ISABlackBarDetector on files and prints what pressing B would crop.
// Build + run: zsh isa-build/tools/bbtest.sh <movie> [more movies]
#import <Foundation/Foundation.h>
#import "ISABlackBarDetector.h"
int main(int argc, const char **argv) {
  @autoreleasepool {
    for (int i = 1; i < argc; i++) {
      NSDate *t = [NSDate date];
      ISABlackBarResult *r = [ISABlackBarDetector detectInFile:@(argv[i]) samples:9];
      printf("%s -> %s hasBars=%d (%.2fs)\n", [[@(argv[i]) lastPathComponent] UTF8String],
             r ? r.description.UTF8String : "nil", r.hasBars, -[t timeIntervalSinceNow]);
      if (r.hasBars) printf("   video-crop: %dx%d+%d+%d\n", r.width, r.height, r.x, r.y);
    }
  }
  return 0;
}
