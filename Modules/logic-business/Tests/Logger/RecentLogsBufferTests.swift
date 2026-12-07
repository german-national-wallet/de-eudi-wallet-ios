//
//  RecentLogsBufferTests.swift
//  logic-business
//

import Foundation
import Testing

@testable import logic_business

struct RecentLogsBufferTests {

  @Test
  func snapshot_returnsLastFiveMinutesInOrderAndKeepsThem() {
    let sut = RecentLogsBuffer()
    let now = Date()
    sut.append("old", level: .debug, date: now.addingTimeInterval(-301))
    sut.append("first", level: .debug, date: now.addingTimeInterval(-60))
    sut.append("second", level: .error, date: now.addingTimeInterval(-1))

    #expect(sut.snapshot(now: now).map(\.message) == ["first", "second"])
    #expect(sut.snapshot(now: now).map(\.message) == ["first", "second"])
  }

  @Test
  func append_keepsAtMostThousandEntries() {
    let sut = RecentLogsBuffer()
    for index in 0...1000 {
      sut.append("\(index)", level: .debug)
    }

    let entries = sut.snapshot()
    #expect(entries.count == 1000)
    #expect(entries.first?.message == "1")
  }
}
