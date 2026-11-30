import Foundation
import SwiftData
import Testing
@testable import Hoopwise

/// The library is arranged by what a play does (29 Nov 2026). Plays filed
/// before that keep their stored value and are read through their name.
@MainActor
@Suite("Journal plays by purpose", .serialized)
struct JournalPlayPurposeTests {
    private func kind(_ name: String, _ situation: String = "", old: String = "halfCourt") -> JournalPlayCategory {
        JournalPlayPurpose.resolve(raw: old, starterKey: nil, name: name, situation: situation)
    }

    @Test func aPlayFiledUnderHalfCourtIsReadByItsName() {
        // Sets: a play called from one alignment.
        for name in ["Horns", "Floppy", "Stack", "Delay", "Elbow (Corner offense)", "Horns Flare", "Box"] {
            #expect(kind(name) == .setSeries, "\(name)")
        }
        // Triggers: the entry that starts the offense.
        for name in ["Zipper", "Iverson", "UCLA cut"] {
            #expect(kind(name) == .trigger, "\(name)")
        }
        // Actions: two- and three-player building blocks.
        for name in ["Spain pick-and-roll", "Hammer", "Chicago", "Ram", "3x3 Pass and Cut (传切)", "Zoom", "Stagger"] {
            #expect(kind(name) == .action, "\(name)")
        }
        // Offenses that keep flowing.
        for name in ["Flex", "Shuffle", "Swing (Bo Ryan)", "5-Out Motion", "3 vs 3 flex", "Princeton"] {
            #expect(kind(name) == .motion, "\(name)")
        }
        #expect(kind("Smash (Wichita State vs 2-3)") == .zoneOffense)
        #expect(kind("Overload", "Half court against a 2-3 zone") == .zoneOffense)
        #expect(kind("2-3 zone defense") == .zoneDefense)
        #expect(kind("Run and jump press") == .pressDefense)
        #expect(kind("Pack line defense") == .manDefense)
        #expect(kind("Press break") == .pressBreak)
        #expect(kind("Sideline ATO") == .special)
        #expect(kind("BLOB Box") == .baselineInbound)
    }

    @Test func theNameIsReadAsWholeWords() {
        // "Program" does not hold "ram", "Boxer" is not "box".
        #expect(kind("Program one") == .setSeries)
        #expect(JournalPlayPurpose.fromName("Program one") == nil)
        #expect(JournalPlayPurpose.fromName("Boxer") == nil)
        #expect(JournalPlayPurpose.fromName("Pick-and-Roll") == .action)
        #expect(JournalPlayPurpose.fromName("牛角") == .setSeries)
        // A concept wins over the "entry" it reacts to; "read and react" stays motion.
        #expect(JournalPlayPurpose.fromName("Reaction to the post entry") == .concept)
        #expect(JournalPlayPurpose.fromName("Read and react") == .motion)
        #expect(JournalPlayCategory.concept.group.side == .offense)
    }

    @Test func whenItIsRunDecidesOnlyWhenTheNameSaysNothing() {
        // Chicago is run "out of 5-out": still an action, not a motion offense.
        #expect(kind("Chicago", "Half court out of 5-out, with the big holding the ball at the top") == .action)
        #expect(kind("Ram", "Half court against teams that hedge, blitz or trap ball screens") == .action)
        #expect(kind("Thumb down", "Half court entry to free a scorer on the wing") == .trigger)
        #expect(kind("Blue", "Half court continuity against man-to-man") == .motion)
        #expect(kind("Blue") == .setSeries)
    }

    @Test func oldTransitionPlaysSplitIntoBreakEarlyOffenseAndPressBreak() {
        #expect(kind("Numbered break", "After a defensive rebound or a made basket", old: "transition") == .fastBreak)
        #expect(kind("Pistol (21)", "Early offense off a rebound or a make", old: "transition") == .earlyOffense)
        #expect(kind("Line", "Against a full-court press", old: "transition") == .pressBreak)
    }

    @Test func aStoredKindAlwaysWins() {
        #expect(JournalPlayPurpose.resolve(raw: "trigger", starterKey: "horns", name: "Horns", situation: "") == .trigger)
        #expect(JournalPlayPurpose.resolve(raw: "halfCourt", starterKey: "zone-23", name: "", situation: "") == .zoneOffense)
        #expect(JournalPlayPurpose.resolve(raw: "versusMan", starterKey: "triangle", name: "三角进攻", situation: "") == .motion)
        #expect(JournalPlayPurpose.resolve(raw: "baselineInbound", starterKey: nil, name: "Horns", situation: "") == .baselineInbound)
        #expect(JournalPlayPurpose.resolve(raw: "other", starterKey: nil, name: "Horns", situation: "") == .other)
    }

    @Test func thePlayKeepsItsOldValueUntilItIsFiled() throws {
        let context = try JournalPlayTestStore.freshContext()
        let play = JournalPlay.create(name: "Spain pick-and-roll", category: .setSeries, court: .half, in: context)
        play.categoryRaw = "halfCourt"
        try context.save()
        #expect(play.category == .action && play.isPlacedByName)
        #expect(play.categoryRaw == "halfCourt", "reading a play never rewrites it")
        play.category = .action
        #expect(play.categoryRaw == "action" && !play.isPlacedByName)
    }

    @Test func theStarterPlaysLandOnTheirShelves() throws {
        let context = try JournalPlayTestStore.freshContext()
        let file = try #require(JournalPlayLibrary.load())
        #expect(JournalPlayLibrary.addMissing(file, to: context, language: .zh) == file.plays.count)
        let plays = try context.fetch(FetchDescriptor<JournalPlay>())
        for play in plays {
            let key = try #require(play.starterKey)
            #expect(play.category == JournalPlayPurpose.starters[key], "\(key)")
            #expect(!JournalPlayPurpose.isOld(play.categoryRaw), "\(key) is stored as a kind")
        }
    }

    @Test func shelvesComeInLibraryOrderWithoutEmptyGroups() {
        let items: [(String, JournalPlayCategory)] = [
            ("Box-1", .sidelineInbound), ("Horns", .setSeries), ("Break", .fastBreak), ("23 Stack", .baselineInbound),
            ("Pistol", .earlyOffense), ("Floppy", .setSeries),
        ]
        let shelves = JournalPlayShelf.shelves(items) { $0.1 }
        #expect(shelves.map(\.group) == [.transition, .sets, .deadBall])
        #expect(shelves[0].kinds.map(\.kind) == [.fastBreak, .earlyOffense])
        #expect(shelves[1].items.map(\.0) == ["Horns", "Floppy"], "a group keeps the library's order")
        #expect(shelves[2].kinds.map(\.kind) == [.baselineInbound, .sidelineInbound])
        #expect(shelves[2].count == 2)
    }

    @Test func theLibraryHasTwoHalvesOffenseAndDefense() {
        #expect(JournalPlaySide.offense.groups == [.transition, .sets, .triggers, .actions, .concepts, .motion, .zone, .deadBall])
        #expect(JournalPlaySide.defense.groups == [.manDefense, .zoneDefense, .pressDefense])
        #expect(JournalPlayCategory.zoneDefense.group.side == .defense)
        #expect(JournalPlayCategory.baselineInbound.group.side == .offense, "an inbound play is offense")
        #expect(JournalPlayGroup.other.side == nil)
        #expect(PlaysFilter.side(.defense).suggestedKind == .manDefense)
        #expect(PlaysFilter.group(.deadBall).suggestedKind == .baselineInbound)
        #expect(PlaysFilter.all.suggestedKind == nil)
    }

    @Test func everyKindBelongsToOneGroupAndHasItsWords() {
        #expect(Set(JournalPlayGroup.allCases.flatMap(\.kinds)).count == JournalPlayCategory.allCases.count)
        func words(_ string: JPString) -> JournalPlayStrings.Entry? {
            JournalPlayStrings.table[string.key] ?? JournalPlayStringsAdded.table[string.key]
        }
        for group in JournalPlayGroup.allCases {
            #expect(!group.kinds.isEmpty, "\(group)")
            for string in [group.title, group.blurb] {
                #expect(words(string)?.zh != nil, "\(group) \(string.key)")
                #expect(words(string)?.en != string.key || !string.key.hasPrefix("plays."), "\(string.key) has no English")
            }
        }
        for kind in JournalPlayCategory.allCases {
            #expect(words(kind.label)?.zh != nil, "\(kind)")
        }
        for side in JournalPlaySide.allCases {
            #expect(words(side.title)?.zh != nil, "\(side)")
        }
    }

    @Test func theConnectorReadsKindsAndTheOldNames() {
        for kind in JournalPlayCategory.allCases {
            #expect(JournalPlayPurpose.named(kind.connectorName, name: "", situation: "") == kind)
            #expect(JournalPlayPurpose.named(kind.rawValue, name: "", situation: "") == kind)
        }
        #expect(JournalPlayPurpose.named("BLOB", name: "", situation: "") == .baselineInbound)
        #expect(JournalPlayPurpose.named("half_court", name: "Zipper", situation: "") == .trigger)
        #expect(JournalPlayPurpose.named("versus_man", name: "Flex", situation: "") == .motion)
        #expect(JournalPlayPurpose.named("nonsense", name: "Flex", situation: "") == nil)
    }
}
