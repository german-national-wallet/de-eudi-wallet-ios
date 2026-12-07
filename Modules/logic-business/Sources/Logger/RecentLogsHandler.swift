//
//  RecentLogsHandler.swift
//  logic-business
//

import Logging

public struct RecentLogsHandler: LogHandler {

  public var metadata: Logger.Metadata = [:]
  public var logLevel: Logger.Level
  private let label: String
  private let recentLogs: RecentLogsBuffer
  private let variant: AppBuildVariant

  public init(label: String, recentLogs: RecentLogsBuffer, variant: AppBuildVariant = .current) {
    self.label = label
    self.recentLogs = recentLogs
    self.variant = variant
    self.logLevel = LogRedaction.minimumLibraryLogLevel(variant: variant)
  }

  public subscript(metadataKey key: String) -> Logger.Metadata.Value? {
    get { metadata[key] }
    set { metadata[key] = newValue }
  }

  public func log(event: LogEvent) {
    guard label != logger.label, event.level >= logLevel else { return }
    recentLogs.append(
      "[\(event.level.rawValue.uppercased())] [\(label)] \(LogRedaction.redactedFreeText("\(event.message)", variant: variant))",
      level: event.level >= .error ? .error : .debug
    )
  }
}
