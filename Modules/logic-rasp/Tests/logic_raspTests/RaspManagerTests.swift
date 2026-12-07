import Foundation
import Testing
@testable import logic_rasp

@Suite("RaspManagerImpl")
struct RaspManagerTests {

  @Test(arguments: ["not-base64!", "%%%", "YWI", "a-_b"])
  func challenge_WhenBase64IsInvalid_ReturnsNil(challenge: String) {
    let sut = RaspManagerImpl()
    #expect(sut.challenge(challenge) == nil)
  }
  @Test
  func challenge_WhenAppIsNotShielded_ReturnsTheChallengeUnchanged() {
    // Unit tests never run shielded: both the unshielded SDK and the stub hand the token back
    let sut = RaspManagerImpl()
    let challenge = Data.raspChallengeFixture().base64EncodedString()
    #expect(sut.challenge(challenge) == challenge)
  }
}

private extension Data {

  /// 32 bytes, the size of the challenge token the backend sends
  static func raspChallengeFixture() -> Data {
    Data((0..<32).map { UInt8($0) })
  }
}
