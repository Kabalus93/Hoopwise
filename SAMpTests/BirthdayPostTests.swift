import XCTest
import SwiftUI
@testable import Hoopwise

/// The birthday posters (4 Dec 2026): each draws at both sizes, with and
/// without an age. TEST_RUNNER_HOOPWISE_RENDER_POSTS=1 writes the pictures
/// and prints the folder.
@MainActor
final class BirthdayPostTests: XCTestCase {

    private func facts(age: Int?, name: (String, String) = ("Leo", "Martin"), academy: String = "Riverside Academy") -> AthletePostFacts {
        var f = AthletePostFacts(firstName: name.0, lastName: name.1, signature: "\(name.0) \(name.1)", jersey: nil,
                                 colorHex: "#2A78D6", academy: academy, source: .lastGame,
                                 eyebrow: "", subtitle: "", stats: [], games: 0)
        f.age = age
        return f
    }

    /// A drawn stand-in: a gym wall, a floor and a figure. No real photo.
    private func standIn(cutOut: Bool = false) -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = !cutOut
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            if !cutOut {
                UIColor(red: 0.55, green: 0.62, blue: 0.68, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
                UIColor(red: 0.78, green: 0.6, blue: 0.4, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 820, width: 900, height: 380))
            }
            UIColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1).setFill()
            c.fill(CGRect(x: 310, y: 420, width: 280, height: 420))                       // jersey
            UIColor(red: 0.15, green: 0.15, blue: 0.2, alpha: 1).setFill()
            c.fill(CGRect(x: 330, y: 840, width: 100, height: 300)); c.fill(CGRect(x: 470, y: 840, width: 100, height: 300))
            UIColor(red: 0.86, green: 0.68, blue: 0.55, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: 350, y: 200, width: 200, height: 230))            // head
            UIColor.orange.setFill(); c.fillEllipse(in: CGRect(x: 600, y: 560, width: 150, height: 150))
        }
    }

    func testTheBirthdayTemplatesAreApartFromTheStatOnes() {
        XCTAssertEqual(AthletePostTemplate.birthdayTemplates, [.birthdayConfetti, .birthdayBalloons, .birthdayCard])
        XCTAssertFalse(AthletePostTemplate.statTemplates.contains { $0.isBirthday })
        XCTAssertEqual(AthletePostTemplate.statTemplates.count + 3, AthletePostTemplate.allCases.count)
        XCTAssertTrue(AthletePostTemplate.birthdayBalloons.liftsSubject)
    }

    func testAWishUsesTheGivenName() {
        XCTAssertEqual(facts(age: nil).givenName, "Leo")
        XCTAssertEqual(facts(age: nil, name: ("", "刘晨林")).givenName, "刘晨林")
    }

    func testEveryBirthdayPosterDraws() throws {
        let write = ProcessInfo.processInfo.environment["HOOPWISE_RENDER_POSTS"] == "1"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("birthday-posts", isDirectory: true)
        if write { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let photo = standIn(), lifted = standIn(cutOut: true)
        for template in AthletePostTemplate.birthdayTemplates {
            for aspect in AthletePostAspect.allCases {
                for (tag, f, cut) in [("age", facts(age: 9), true), ("noage", facts(age: nil), false),
                                      ("zh", facts(age: 12, name: ("", "刘晨林"), academy: "河畔篮球"), true)] {
                    let renderer = ImageRenderer(content: AthletePostCanvas(template: template, facts: f, photo: photo,
                                                                            cutout: cut ? lifted : nil, aspect: aspect))
                    renderer.scale = 1
                    let image = try XCTUnwrap(renderer.uiImage, "\(template.rawValue) \(aspect.rawValue) \(tag)")
                    XCTAssertEqual(image.size, aspect.size)
                    if write {
                        try image.jpegData(compressionQuality: 0.85)?
                            .write(to: folder.appendingPathComponent("\(template.rawValue)-\(aspect.rawValue)-\(tag).jpg"))
                    }
                }
            }
        }
        if write { print("BIRTHDAY POSTS:", folder.path) }
    }
}
