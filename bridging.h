#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString * const SyphonServerAnnounceNotification;
extern NSString * const SyphonServerUpdateNotification;
extern NSString * const SyphonServerRetireNotification;

extern NSString * const SyphonServerDescriptionUUIDKey;
extern NSString * const SyphonServerDescriptionNameKey;
extern NSString * const SyphonServerDescriptionAppNameKey;

@interface SyphonServerDirectory : NSObject
+ (SyphonServerDirectory *)sharedDirectory NS_SWIFT_NAME(shared());
@property (readonly) NSArray<NSDictionary<NSString *, id> *> *servers;
@end

@interface SyphonMetalClient : NSObject
- (nullable instancetype)initWithServerDescription:(NSDictionary<NSString *, id> *)description
                                            device:(id<MTLDevice>)device
                                           options:(nullable NSDictionary<NSString *, id> *)options
                                   newFrameHandler:(nullable void (^)(SyphonMetalClient *client))handler;
@property (readonly) BOOL isValid;
- (nullable id<MTLTexture>)newFrameImage;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
