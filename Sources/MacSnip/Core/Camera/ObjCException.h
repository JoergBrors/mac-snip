#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs the block and returns the Objective-C exception it raised, as "name: reason", or nil.
/// AVFoundation reports invalid capture settings by raising, which Swift cannot catch.
NSString * _Nullable MacSnipCatchException(NS_NOESCAPE void (^block)(void));

NS_ASSUME_NONNULL_END
