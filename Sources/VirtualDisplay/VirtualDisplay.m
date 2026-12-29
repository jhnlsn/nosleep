#import "VirtualDisplay.h"

// Private classes are looked up at runtime. Keep these declarations out of the
// Swift interface so unsupported systems can still run the display assertion.
@protocol Descriptor
@property(copy) NSString *name;
@property unsigned int vendorID, productID, serialNum, maxPixelsWide, maxPixelsHigh;
@property CGSize sizeInMillimeters;
@property(strong) dispatch_queue_t dispatchQueue;
@end

@protocol DisplayMode
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height
                 refreshRate:(double)rate;
@end

@protocol Settings
@property unsigned int hiDPI;
@property(copy) NSArray *modes;
@end

@protocol VirtualPanel
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@property(readonly) CGDirectDisplayID displayID;
@end

@implementation StandbyDisplay {
    id<VirtualPanel> _panel;
}

+ (BOOL)isAvailable {
    NSDictionary *required = @{
        @"CGVirtualDisplayDescriptor": @[@"setName:", @"setVendorID:", @"setProductID:",
            @"setSerialNum:", @"setMaxPixelsWide:", @"setMaxPixelsHigh:",
            @"setSizeInMillimeters:", @"setDispatchQueue:"],
        @"CGVirtualDisplay": @[@"initWithDescriptor:", @"applySettings:", @"displayID"],
        @"CGVirtualDisplayMode": @[@"initWithWidth:height:refreshRate:"],
        @"CGVirtualDisplaySettings": @[@"setModes:", @"setHiDPI:"]
    };
    for (NSString *key in required) {
        Class cls = NSClassFromString(key);
        for (NSString *method in required[key]) {
            if (![cls instancesRespondToSelector:NSSelectorFromString(method)]) return NO;
        }
    }
    return YES;
}

- (nullable instancetype)initWithSource:(CGDirectDisplayID)source {
    self = [super init];
    if (!self || ![StandbyDisplay isAvailable] || !CGDisplayIsBuiltin(source)
        || !CGDisplayIsActive(source)) return nil;
    CGDisplayModeRef current = CGDisplayCopyDisplayMode(source);
    if (!current) return nil;
    unsigned int width = (unsigned int)CGDisplayModeGetWidth(current);
    unsigned int height = (unsigned int)CGDisplayModeGetHeight(current);
    unsigned int scale = CGDisplayModeGetPixelWidth(current) >= width * 2 ? 2 : 1;
    CGDisplayModeRelease(current);
    if (!width || !height) return nil;
    @try {
        id<Descriptor> descriptor = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
        descriptor.name = @"NoSleep";
        descriptor.vendorID = 0x4e53;
        descriptor.productID = 1;
        descriptor.serialNum = 1;
        descriptor.maxPixelsWide = width * scale;
        descriptor.maxPixelsHigh = height * scale;
        descriptor.sizeInMillimeters = CGDisplayScreenSize(source);
        descriptor.dispatchQueue = dispatch_get_main_queue();

        id<DisplayMode> mode = [(id<DisplayMode>)[NSClassFromString(@"CGVirtualDisplayMode") alloc]
            initWithWidth:width height:height refreshRate:60.0];
        if (!mode) return nil;
        id<Settings> settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
        settings.hiDPI = scale == 2;
        settings.modes = @[mode];

        _panel = [(id<VirtualPanel>)[NSClassFromString(@"CGVirtualDisplay") alloc]
            initWithDescriptor:descriptor];
        if (![_panel applySettings:settings] || !_panel.displayID) return nil;
        _displayID = _panel.displayID;
        return self;
    } @catch (NSException *exception) {
        NSLog(@"NoSleep could not configure a virtual display (%@)", exception.name);
        return nil;
    }
}
@end
