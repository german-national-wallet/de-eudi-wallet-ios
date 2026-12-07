//
//  DebugLogger.swift
//  logic-core
//

import Foundation
import Logging

let logger = Logger(label: "WalletApp")

/// d() and e() lines are kept in memory for 5 minutes and sent with the diagnostic report in every
/// build configuration, including release. Callers MUST pass only non-sensitive text — never
/// interpolate a raw error or PII. Use Error.logDescriptor (type + domain/code) for error details.
public final class DebugLogger: Logging, Sendable {

  private static let emitsDebugLogs = AppBuildVariant.current.emitsDebugLogs
  private let recentLogs: RecentLogsBuffer

  public init(recentLogs: RecentLogsBuffer) {
    self.recentLogs = recentLogs
  }

  public func d(_ message: String, file: String, function: String, line: Int) {
    log(message, level: .debug, file: file, function: function, line: line)
  }

  public func e(_ message: String, file: String, function: String, line: Int) {
    // Error-level logs are emitted in every build configuration (including release builds such as
    // SandboxRelease produced by Xcode Cloud) so issues can be diagnosed from the exported wallet log.
    log(message, level: .error, file: file, function: function, line: line)
  }

  private func log(_ message: String, level: LogLevel, file: String, function: String, line: Int) {
    let filename = URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
    let formatted = "[\(level.rawValue)] [\(filename):\(line) \(function)] \(message)"
    recentLogs.append(formatted, level: level)
    let wrappedMessage = Logger.Message(stringLiteral: formatted)
    // OSLogBridge added to support debugging during automation testing
    switch level {
    case .debug:
      guard DebugLogger.emitsDebugLogs else { return }
      logger.info(wrappedMessage)
      OSLogBridge.debug(formatted)
    case .error:
      logger.error(wrappedMessage)
      if DebugLogger.emitsDebugLogs {
        OSLogBridge.error(formatted)
      }
    }
  }
}
