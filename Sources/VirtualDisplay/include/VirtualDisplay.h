#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN
// The process owns the display for the lifetime of this object.
@interface StandbyDisplay : NSObject
@property(nonatomic, readonly) CGDirectDisplayID displayID;
+ (BOOL)isAvailable;
- (nullable instancetype)initWithSource:(CGDirectDisplayID)source;
- (instancetype)init NS_UNAVAILABLE;
@end
NS_ASSUME_NONNULL_END
