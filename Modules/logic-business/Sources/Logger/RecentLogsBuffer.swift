//
//  RecentLogsBuffer.swift
//  logic-business
//

import Foundation

public struct RecentLogEntry {
  public let date: Date
  public let level: LogLevel
  public let message: String
}

public final class RecentLogsBuffer: @unchecked Sendable {

  private let maxAge: TimeInterval = 5 * 60
  private let maxCount = 1000
  private let lock = NSLock()
  private var entries: [RecentLogEntry] = []

  func append(_ message: String, level: LogLevel, date: Date = Date()) {
    lock.withLock {
      entries.append(RecentLogEntry(date: date, level: level, message: message))
      evict(now: date)
    }
  }

  public func snapshot(now: Date = Date()) -> [RecentLogEntry] {
    lock.withLock {
      evict(now: now)
      return entries
    }
  }

  private func evict(now: Date) {
    entries.removeAll { now.timeIntervalSince($0.date) > maxAge }
    if entries.count > maxCount {
      entries.removeFirst(entries.count - maxCount)
    }
  }
}
