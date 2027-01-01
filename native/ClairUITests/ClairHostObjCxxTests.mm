// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

// Compiles ClairHost.h in an Objective-C++ unit, as Chromium does, and checks
// ClairUI.framework the way Chromium's loader will: by its principal class.

#import <XCTest/XCTest.h>

#include <string>

#import <objc/runtime.h>

#import "ClairHost.h"

@interface ObjCxxHost : NSObject <ClairHost>
@end

@implementation ObjCxxHost
- (NSString*)chromiumVersion {
  return @(std::string("156.0.8078.73").c_str());
}
- (NSString*)ungoogledChromiumVersion {
  return @"156.0.8078.73-1";
}
- (ClairRelaunchBlockers)silentRelaunchBlockers {
  return ClairRelaunchBlockersIncognitoWindow | ClairRelaunchBlockersUnloadPrompt;
}
- (void)relaunch {
}
- (NSData*)sidebarRecords {
  return [NSData data];
}
- (nullable NSData*)pageIconOfSidebarItem:(NSString*)itemID {
  return nil;
}
- (NSData*)applySidebarChanges:(NSData*)changes {
  return [NSData data];
}
- (void)bringBackTabsWithCompletion:(void (^)(BOOL))completion {
}
- (BOOL)setRecordID:(NSString*)recordID forProfile:(ClairProfileID)profileID {
  return NO;
}
- (BOOL)keepsSidebarRemovals {
  return NO;
}
- (void)setKeepsSidebarRemovals:(BOOL)keeps {
}
- (NSArray<NSString*>*)sidebarRemovals {
  return @[];
}
- (void)forgetSidebarRemovals:(NSArray<NSString*>*)itemIDs {
}
- (NSDate*)closesSyncedTabsUntil {
  return nil;
}
- (void)setClosesSyncedTabsUntil:(NSDate*)until {
}
- (void)updateWillInstallOnQuit {
}
- (void)openURL:(NSURL*)url {
}
- (void)openBlankWindow {
}
- (NSArray<id<ClairSpace>>*)spaces {
  return @[];
}
- (NSArray<id<ClairTab>>*)tabsInSpace:(ClairSpaceID)spaceID {
  return @[];
}
- (void)addObserver:(id<ClairSpacesObserver>)observer {
}
- (ClairSpaceID)createSpaceNamed:(NSString*)name icon:(NSString*)icon profile:(ClairProfileID)profileID {
  return name.length && profileID.length ? [NSUUID UUID].UUIDString : nil;
}
- (void)renameSpace:(ClairSpaceID)spaceID to:(NSString*)name {
}
- (void)setIcon:(NSString*)icon forSpace:(ClairSpaceID)spaceID {
}
- (void)moveSpace:(ClairSpaceID)spaceID toIndex:(NSInteger)index {
}
- (void)deleteSpace:(ClairSpaceID)spaceID {
}
- (void)moveTab:(ClairTabID)tabID toSpace:(ClairSpaceID)spaceID {
}
- (void)playMediaInTab:(ClairTabID)tabID {
}
- (void)pauseMediaInTab:(ClairTabID)tabID {
}
- (void)previousMediaTrackInTab:(ClairTabID)tabID {
}
- (void)nextMediaTrackInTab:(ClairTabID)tabID {
}
- (NSArray<id<ClairProfile>>*)profiles {
  return @[];
}
- (void)createProfileNamed:(NSString*)name completion:(void (^)(ClairProfileID))completion {
  completion(name.length ? @"Profile 1" : nil);
}
- (void)renameProfile:(ClairProfileID)profileID to:(NSString*)name {
}
- (void)deleteProfile:(ClairProfileID)profileID {
}
- (void)setProfile:(ClairProfileID)profileID forSpace:(ClairSpaceID)spaceID {
}
- (void)downloadSettingsForProfile:(ClairProfileID)profileID
                        completion:(void (^)(NSURL*, BOOL))completion {
  completion([NSURL fileURLWithPath:@(std::string("/Users/test/Downloads").c_str())], NO);
}
- (void)setDownloadDirectory:(NSURL*)directory forProfile:(ClairProfileID)profileID {
}
- (void)setAsksWhereToSave:(BOOL)asks forProfile:(ClairProfileID)profileID {
}
- (void)openURL:(NSURL*)url inProfile:(ClairProfileID)profileID {
}
- (NSArray<id<ClairPinnedItem>>*)pinnedItemsInSpace:(ClairSpaceID)spaceID {
  return @[];
}
- (NSArray<id<ClairPinnedItem>>*)favoritesOfProfile:(ClairProfileID)profileID {
  return @[];
}
- (void)separatePinnedSplit:(ClairPinnedSplitID)splitID {
}
- (void)pinTab:(ClairTabID)tabID inFolder:(ClairFolderID)folderID atIndex:(NSInteger)index {
}
- (void)favoriteTab:(ClairTabID)tabID atIndex:(NSInteger)index {
}
- (void)movePin:(ClairPinID)pinID
        toSpace:(ClairSpaceID)spaceID
         folder:(ClairFolderID)folderID
        atIndex:(NSInteger)index {
}
- (void)movePin:(ClairPinID)pinID toFavoritesAtIndex:(NSInteger)index {
}
- (void)removePin:(ClairPinID)pinID {
}
- (void)returnToPinnedURL:(ClairPinID)pinID {
}
- (void)replacePinnedURLWithCurrent:(ClairPinID)pinID {
}
- (void)setPinnedURL:(NSURL*)url forPin:(ClairPinID)pinID {
}
- (void)setName:(NSString*)name forTab:(ClairTabID)tabID {
}
- (void)setName:(NSString*)name forPin:(ClairPinID)pinID {
}
- (void)setIcon:(NSString*)icon forTab:(ClairTabID)tabID {
}
- (void)setIcon:(NSString*)icon forPin:(ClairPinID)pinID {
}
- (void)setSplitName:(NSString*)name forTab:(ClairTabID)tabID {
}
- (void)setName:(NSString*)name forPinnedSplit:(ClairPinnedSplitID)splitID {
}
- (ClairFolderID)createFolderNamed:(NSString*)name
                           inSpace:(ClairSpaceID)spaceID
                            folder:(ClairFolderID)folderID
                           atIndex:(NSInteger)index {
  return name.length ? [NSUUID UUID].UUIDString.lowercaseString : nil;
}
- (void)renameFolder:(ClairFolderID)folderID to:(NSString*)name {
}
- (void)setFolder:(ClairFolderID)folderID open:(BOOL)open {
}
- (void)moveFolder:(ClairFolderID)folderID
           toSpace:(ClairSpaceID)spaceID
            folder:(ClairFolderID)outerFolderID
           atIndex:(NSInteger)index {
}
- (void)duplicateFolder:(ClairFolderID)folderID {
}
- (void)deleteFolder:(ClairFolderID)folderID {
}
- (void)closeTabsInFolder:(ClairFolderID)folderID {
}
- (ClairSpaceID)turnFolderIntoSpace:(ClairFolderID)folderID {
  return nil;
}
- (NSArray<id<ClairLinkRule>>*)linkRules {
  return @[];
}
- (void)replaceLinkRules:(NSArray<id<ClairLinkRule>>*)rules {
  for (id<ClairLinkRule> rule in rules) {
    (void)std::string(rule.text.UTF8String);
  }
}
- (BOOL)isValidLinkRuleText:(NSString*)text forMatch:(ClairLinkRuleMatch)match {
  return text.length > 0;
}
- (NSString*)linkRuleText:(NSString*)text forMatch:(ClairLinkRuleMatch)match {
  return text;
}
- (NSString*)siteForURL:(NSURL*)url {
  return url.host;
}
- (BOOL)isLocalURL:(NSURL*)url {
  return NO;
}
- (NSArray<id<ClairBlockList>>*)blockLists {
  return @[];
}
- (NSArray<NSString*>*)enabledBlockListIDs {
  return @[];
}
- (void)setEnabledBlockListIDs:(NSArray<NSString*>*)listIDs asDefaults:(BOOL)asDefaults {
}
- (BOOL)blockListsWereChosen {
  return NO;
}
- (void)startContentBlocking {
}
- (NSArray<NSString*>*)contentBlockingExcludedSites {
  return @[];
}
- (void)setContentBlockingExcluded:(BOOL)excluded forSite:(NSString*)site {
}
@synthesize warnsBeforeQuitting = _warnsBeforeQuitting;
- (void)quitWithoutWarning {
}
- (void)deleteAllDataAndQuit {
}
- (void)makeExportSnapshotOfProfiles:(NSArray<NSString*>*)profileIDs
                    includingHistory:(BOOL)includesHistory
                          intoFolder:(NSURL*)folder
                            progress:(void (^)(double, NSString*))progress
                          completion:(void (^)(NSData*, NSString*, ClairProfileID))completion {
  completion(nil, nil, nil);
}
- (void)applyImportPlan:(NSData*)plan
               progress:(void (^)(double, NSString*))progress
             completion:(void (^)(NSData*))completion {
  completion([NSData data]);
}
- (void)finishOnboarding {
}
@end

// A rule as ClairUI hands it over.
@interface ObjCxxLinkRule : NSObject <ClairLinkRule>
@end

@implementation ObjCxxLinkRule
- (ClairLinkRuleMatch)match {
  return ClairLinkRuleMatchPrefix;
}
- (NSString*)text {
  return @"github.com/acme";
}
- (ClairSpaceID)spaceID {
  return @"6f1c0d1e-0000-4000-8000-000000000001";
}
@end

@interface ClairHostObjCxxTests : XCTestCase
@end

@implementation ClairHostObjCxxTests

- (void)testHostCompilesInObjectiveCxx {
  id<ClairHost> host = [[ObjCxxHost alloc] init];
  XCTAssertTrue([host conformsToProtocol:@protocol(ClairHost)]);
  XCTAssertEqualObjects(host.chromiumVersion, @"156.0.8078.73");
  XCTAssertEqual(host.silentRelaunchBlockers & ClairRelaunchBlockersIncognitoWindow,
                 ClairRelaunchBlockersIncognitoWindow);
  // The Space calls, as the overlay calls them.
  ClairSpaceID space = [host createSpaceNamed:@(std::string("Work").c_str())
                                         icon:nil
                                      profile:@"Default"];
  XCTAssertNotNil(space);
  XCTAssertNil([host createSpaceNamed:@"" icon:@"💼" profile:@"Default"]);
  // The profile calls.
  __block ClairProfileID created = nil;
  [host createProfileNamed:@"Work"
                completion:^(ClairProfileID profileID) {
                  created = profileID;
                }];
  XCTAssertEqualObjects(created, @"Profile 1");
  __block std::string folder;
  [host downloadSettingsForProfile:@"Default"
                        completion:^(NSURL* directory, BOOL asks) {
                          folder = directory.fileSystemRepresentation;
                          XCTAssertFalse(asks);
                        }];
  XCTAssertEqual(folder, "/Users/test/Downloads");
  host.warnsBeforeQuitting = YES;
  XCTAssertTrue(host.warnsBeforeQuitting);
  [host quitWithoutWarning];
  [host deleteAllDataAndQuit];
  XCTAssertEqual([host tabsInSpace:space].count, 0u);
  // The pin calls.
  XCTAssertEqual([host pinnedItemsInSpace:space].count, 0u);
  XCTAssertEqual([host favoritesOfProfile:@"Default"].count, 0u);
  [host pinTab:3 inFolder:nil atIndex:0];
  [host setName:nil forTab:3];
  ClairPinID pin = @(std::string("6f1c0d1e-0000-4000-8000-000000000000").c_str());
  [host movePin:pin toSpace:space folder:nil atIndex:NSIntegerMax];
  // The folder calls.
  ClairFolderID folder_id = [host createFolderNamed:@(std::string("Trip").c_str())
                                            inSpace:space
                                             folder:nil
                                            atIndex:NSIntegerMax];
  XCTAssertNotNil(folder_id);
  XCTAssertNil([host createFolderNamed:@"" inSpace:space folder:folder_id atIndex:0]);
  // Folders in folders.
  [host moveFolder:folder_id toSpace:space folder:nil atIndex:0];
  int max_depth = ClairMaxFolderDepth;
  XCTAssertEqual(max_depth, 7);
  [host movePin:pin toSpace:space folder:folder_id atIndex:0];
  [host setFolder:folder_id open:NO];
  XCTAssertNil([host turnFolderIntoSpace:folder_id]);
  [host setPinnedURL:[NSURL URLWithString:@"https://example.com/"] forPin:pin];
  // The pinned split calls.
  [host separatePinnedSplit:@(std::string("0e4b2a10-0000-4000-8000-000000000000").c_str())];
  // The link rule calls.
  XCTAssertEqual(host.linkRules.count, 0u);
  [host replaceLinkRules:@[ [[ObjCxxLinkRule alloc] init] ]];
  XCTAssertTrue([host isValidLinkRuleText:@"example.com" forMatch:ClairLinkRuleMatchDomain]);
  XCTAssertEqual(std::string([host linkRuleText:@"example.com" forMatch:ClairLinkRuleMatchPrefix].UTF8String),
                 "example.com");
  std::string matches[] = {"contains", "prefix", "domain"};
  XCTAssertEqual(matches[ClairLinkRuleMatchDomain], "domain");
  ClairBrowserID browser = 7;
  XCTAssertEqual(browser, 7);
}

// The window contract's value types and protocols, used from C++ as the
// overlay uses them.
- (void)testWindowContractCompilesInObjectiveCxx {
  ClairDevToolsLayout layout = {ClairDevToolsDockSideRight, NSMakeRect(0, 0, 640, 480), false};
  XCTAssertEqual(layout.dockSide, ClairDevToolsDockSideRight);
  ClairAnchor anchor = {NSMakeRect(12, 700, 24, 24), ClairAnchorEdgeTrailing};
  XCTAssertEqual(anchor.edge, ClairAnchorEdgeTrailing);
  ClairFindResult find = {1, 3, true};
  XCTAssertEqual(find.matchCount, 3);
  ClairTabIndicators indicators = ClairTabIndicatorsCamera | ClairTabIndicatorsBlockedPermission;
  XCTAssertTrue(indicators & ClairTabIndicatorsCamera);
  ClairTabID none = ClairTabIDNone;
  XCTAssertEqual(none, -1);
  ClairBookmarkFolderID no_folder = ClairBookmarkFolderIDNone;
  XCTAssertEqual(no_folder, -1);
  XCTAssertEqual(ClairSuggestionKindBookmark, 4);
  std::string kinds[] = {"regular", "incognito", "guest"};
  XCTAssertEqual(kinds[ClairProfileKindGuest], "guest");
  // The side a split's new tab takes.
  std::string sides[] = {"leading", "trailing"};
  XCTAssertEqual(sides[ClairSplitSideTrailing], "trailing");
  for (Protocol* protocol in @[
         @protocol(ClairBrowser), @protocol(ClairWindow), @protocol(ClairTab),
         @protocol(ClairAutocomplete), @protocol(ClairAutocompleteDelegate),
         @protocol(ClairSuggestion), @protocol(ClairDownload),
         @protocol(ClairExtensionAction), @protocol(ClairExtensionPrompt), @protocol(ClairInfobar),
         @protocol(ClairHistoryMenu), @protocol(ClairHistoryMenuDelegate), @protocol(ClairHistoryItem),
         @protocol(ClairSpace), @protocol(ClairSpacesObserver), @protocol(ClairProfile),
         @protocol(ClairPin), @protocol(ClairPinnedSplit), @protocol(ClairPinnedItem),
         @protocol(ClairFolder), @protocol(ClairLinkRule), @protocol(ClairBookmark),
         @protocol(ClairBookmarkFolder)
       ]) {
    XCTAssertTrue(protocol_conformsToProtocol(protocol, @protocol(NSObject)));
  }
  // The overlay sends it to the window a download came from.
  struct objc_method_description started = protocol_getMethodDescription(
      @protocol(ClairWindow), @selector(downloadDidStart:fromPage:), YES, YES);
  XCTAssertTrue(started.name == @selector(downloadDidStart:fromPage:));
  // Returns nothing and takes the download's ID and whether a page started it.
  XCTAssertEqual(std::string(started.types), "v28@0:8@16B24");
}

- (void)testFrameworkPrincipalClassConformsToEntryPoint {
  NSBundle* bundle = [NSBundle bundleWithIdentifier:@"com.clairbrowser.clair.ClairUI"];
  XCTAssertNotNil(bundle);
  XCTAssertTrue([bundle load]);
  Class principal = bundle.principalClass;
  XCTAssertNotNil(principal);
  XCTAssertTrue([principal conformsToProtocol:@protocol(ClairUIEntryPoint)]);
  XCTAssertTrue([principal respondsToSelector:@selector(startWithHost:)]);
  XCTAssertTrue([principal respondsToSelector:@selector(windowForBrowser:)]);
}

@end
