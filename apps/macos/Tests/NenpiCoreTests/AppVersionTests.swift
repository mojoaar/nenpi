import Testing
@testable import NenpiCore

struct AppVersionTests {
  @Test func displayUsesShortVersionAndFallsBack() {
    #expect(AppVersion.display(shortVersion: "0.1.0") == "0.1.0")
    #expect(AppVersion.display(shortVersion: "  0.1.0 \n") == "0.1.0")
    #expect(AppVersion.display(shortVersion: nil) == "dev")
    #expect(AppVersion.display(shortVersion: "   ") == "dev")
  }
}
