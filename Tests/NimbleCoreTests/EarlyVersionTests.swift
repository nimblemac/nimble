import Foundation
import Testing
@testable import NimbleCore

@Test func theNewestUpdateIsOffered() {
    #expect(Offer.best(regular: "1.7", early: "1.8", current: "1.7") == Offer(version: "1.8", isEarly: true))
    #expect(Offer.best(regular: "1.9", early: "1.8", current: "1.7") == Offer(version: "1.9", isEarly: false))
    #expect(Offer.best(regular: "1.8", early: "1.8", current: "1.7") == Offer(version: "1.8", isEarly: false))
    #expect(Offer.best(regular: "1.7", early: nil, current: "1.8") == nil)
    #expect(Offer.best(regular: nil, early: "1.8; rm", current: "1.7") == nil)
}

@Test func earlyVersionsOnlyComeFromNimblesServer() {
    let server = URL(string: "https://nimble.test")
    func file(_ url: String?) -> URL? { EarlyVersion(isTester: true, isOn: true, version: "1.8", url: url).file(on: server) }
    #expect(file("https://nimble.test/storage/1.8.dmg?token=a") != nil)
    for wrong in ["http://nimble.test/a", "https://nimble.test.evil.test/a", "https://a@nimble.test/a", "https://nimble.test:444/a", nil] { #expect(file(wrong) == nil) }
    #expect(EarlyVersion(isTester: true, isOn: true, url: "https://nimble.test/a").file(on: nil) == nil)
}
