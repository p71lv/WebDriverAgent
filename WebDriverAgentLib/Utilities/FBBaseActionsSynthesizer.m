/**
 * Copyright (c) 2015-present, Facebook, Inc.
 * All rights reserved.
 *
 * This source code is licensed under the BSD-style license found in the
 * LICENSE file in the root directory of this source tree. An additional grant
 * of patent rights can be found in the PATENTS file in the same directory.
 */

#import "FBBaseActionsSynthesizer.h"

#import "FBErrorBuilder.h"
#import "FBLogger.h"
#import "FBMacros.h"
#import "FBMathUtils.h"
#import "FBXCElementSnapshotWrapper+Helpers.h"
#import "FBW3CActionsSynthesizer.h"
#import "XCUIApplication+FBHelpers.h"
#import "XCUIElement.h"
#import "XCUIElement+FBIsVisible.h"
#import "XCUIElement+FBCaching.h"
#import "XCPointerEventPath.h"
#import "XCSynthesizedEventRecord.h"
#import "XCUIElement+FBUtilities.h"

#if !TARGET_OS_TV
@implementation FBBaseActionItem

+ (NSString *)actionName
{
  @throw [[FBErrorBuilder.builder withDescription:@"Override this method in subclasses"] build];
  return nil;
}

- (NSArray<XCPointerEventPath *> *)addToEventPath:(XCPointerEventPath *)eventPath
                                         allItems:(NSArray *)allItems
                                 currentItemIndex:(NSUInteger)currentItemIndex
                                            error:(NSError **)error
{
  @throw [[FBErrorBuilder.builder withDescription:@"Override this method in subclasses"] build];
  return nil;
}

@end

@implementation FBBaseGestureItem

- (nullable FBCoordinate *)hitpointWithElement:(nullable XCUIElement *)element
                                  positionOffset:(nullable NSValue *)positionOffset
                                           error:(NSError **)error
{
  if (nil == element) {
    CGVector offset = CGVectorMake(positionOffset.CGPointValue.x, positionOffset.CGPointValue.y);
    // Only absolute offset is defined
    XCUICoordinate* coordinate = [[self.application coordinateWithNormalizedOffset:CGVectorMake(0, 0)] coordinateWithOffset:offset];
    return [[FBCoordinate alloc] init:coordinate forElement:nil atOffset:offset screenSize:self.screenSize orientation:self.orientation];
    //return [[self.application coordinateWithNormalizedOffset:CGVectorMake(0, 0)] coordinateWithOffset:offset];
  }

  // The offset relative to the element is defined
  if (nil == positionOffset) {
    if (element.hittable) {
      // short circuit element hitpoint
      XCUICoordinate* coordinate = element.hitPointCoordinate;
      CGVector offset = CGVectorMake(-1, -1);
      return [[FBCoordinate alloc] init:coordinate forElement:element atOffset:offset screenSize:self.screenSize orientation:self.orientation];
      //return element.hitPointCoordinate;
    }
    [FBLogger logFmt:@"Will use the frame of '%@' for hit point calculation instead", element.debugDescription];
  }
  if (CGRectIsEmpty(element.frame)) {
    [FBLogger log:self.application.fb_descriptionRepresentation];
    NSString *description = [NSString stringWithFormat:@"The element '%@' is not visible on the screen and thus is not interactable",
                             element.description];
    if (error) {
      *error = [[FBErrorBuilder.builder withDescription:description] build];
    }
    return nil;
  }
  if (nil == positionOffset) {
    CGVector offset = CGVectorMake(0.5, 0.5);
    XCUICoordinate* coordinate = [element coordinateWithNormalizedOffset:offset];
    return [[FBCoordinate alloc] init:coordinate forElement:element atOffset:offset screenSize:self.screenSize orientation:self.orientation];
    //return [element coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)];
  }

  CGVector offset = CGVectorMake(positionOffset.CGPointValue.x, positionOffset.CGPointValue.y);
  XCUICoordinate* coordinate = [[element coordinateWithNormalizedOffset:CGVectorMake(0, 0)] coordinateWithOffset:offset];
  // TODO: Shall we throw an exception if hitPoint is out of the element frame?
  return [[FBCoordinate alloc] init:coordinate forElement:element atOffset:offset screenSize:self.screenSize orientation:self.orientation];
  //return [[element coordinateWithNormalizedOffset:CGVectorMake(0, 0)] coordinateWithOffset:offset];
}

@end


@implementation FBBaseActionItemsChain

- (instancetype)init
{
  self = [super init];
  if (self) {
    _items = [NSMutableArray array];
    _durationOffset = 0.0;
  }
  return self;
}

- (void)addItem:(FBBaseActionItem *)item __attribute__((noreturn))
{
  @throw [[FBErrorBuilder.builder withDescription:@"Override this method in subclasses"] build];
}

- (nullable NSArray<XCPointerEventPath *> *)asEventPathsWithError:(NSError **)error
{
  if (0 == self.items.count) {
    if (error) {
      *error = [[FBErrorBuilder.builder withDescription:@"Action items list cannot be empty"] build];
    }
    return nil;
  }
  
  NSMutableArray<XCPointerEventPath *> *result = [NSMutableArray array];
  XCPointerEventPath *previousEventPath = nil;
  XCPointerEventPath *currentEventPath = nil;
  NSUInteger index = 0;
  bool firstPointerDown = false;
  for (FBBaseActionItem *item in self.items.copy) {
    
    if ([item isKindOfClass:FBPointerDownItem.class]) {
      firstPointerDown = true;
    }
    if (firstPointerDown) {
      NSArray<XCPointerEventPath *> *currentEventPaths = [item addToEventPath:currentEventPath
                                                                     allItems:self.items.copy
                                                             currentItemIndex:index++
                                                                        error:error];
      if (currentEventPaths == nil) {
        return nil;
      }
      
      currentEventPath = currentEventPaths.lastObject;
      if (nil == currentEventPath) {
        currentEventPath = previousEventPath;
      } else if (currentEventPath != previousEventPath) {
        [result addObjectsFromArray:currentEventPaths];
        previousEventPath = currentEventPath;
      }
    }
  }
  return result.copy;
}

@end


@implementation FBBaseActionsSynthesizer

- (instancetype)initWithActions:(NSArray *)actions
                 forApplication:(XCUIApplication *)application
                   elementCache:(nullable FBElementCache *)elementCache
                          error:(NSError **)error
{
  self = [super init];
  if (self) {
    if ((nil == actions || 0 == actions.count) && error) {
      *error = [[FBErrorBuilder.builder withDescription:@"Actions list cannot be empty"] build];
      return nil;
    }
    _actions = actions;
    _application = application;
    _elementCache = elementCache;
  }
  return self;
}

- (nullable XCSynthesizedEventRecord *)synthesizeWithError:(NSError **)error
{
  @throw [[FBErrorBuilder.builder withDescription:@"Override synthesizeWithError method in subclasses"] build];
  return nil;
}

@end

@implementation FBCoordinate

- (instancetype)init:(XCUICoordinate *) coordinate
          forElement:(XCUIElement *) element
            atOffset:(CGVector) offset
          screenSize:(CGSize) screenSize
         orientation:(UIInterfaceOrientation) orientation
{
  self = [super init];
  if (self) {
    _coordinate = coordinate;
    _element = element;
    _offset = offset;
    _screenSize = screenSize;
    _orientation = orientation;
  }
  return self;
}

- (CGPoint) screenPoint
{
  //CGSize screenSize = [UIScreen mainScreen].bounds.size;
  
  //UIDeviceOrientation orientation = [XCUIDevice sharedDevice].orientation;
  //XCUIApplication *application = XCUIApplication.fb_activeApplication;
  //UIInterfaceOrientation orientation = application.interfaceOrientation;
  //CGSize screenSize = application.frame.size;
  CGPoint point;
  if (self.orientation == UIInterfaceOrientationPortrait) {
    point = CGPointMake(_offset.dx, _offset.dy);
  } else {
    point = CGPointMake(self.screenSize.height - _offset.dy, _offset.dx);
  }
  //CGPoint point = CGPointMake(screenSize.height - _offset.dy, _offset.dx);
  return point;
  //return _coordinate.screenPoint;
}

@end

#endif
