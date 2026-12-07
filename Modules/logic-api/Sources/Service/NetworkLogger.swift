//
//  NetworkLogger.swift
//  logic-api
//

import Alamofire
import Foundation
import logic_business

public struct NetworkLogger: Sendable {

  private let logger: Logging?

  public init(logger: Logging?) {
    self.logger = logger
  }

  public func log(
    request: URLRequest,
    responseData: Data? = nil,
    responseHeader: HTTPURLResponse?,
    file: String = #file,
    function: String = #function,
    line: Int = #line
  ) {
    var log = "\n\n==================== Network Request Begin ====================\n"
    log += "🔵 Request: \(redactedURL(request.url))\n"
    log += "🔵 Method: \(request.httpMethod ?? "")\n"
    log += "🔵 Body: \(redactedBody(request.httpBody))\n"
    log += "🔵 Headers: \(redactedHeaders(request.allHTTPHeaderFields ?? [:]))\n"
    if let responseHeader {
      log += "\((200..<300).contains(responseHeader.statusCode) ? "✅" : "⛔️") Status: \(responseHeader.statusCode.string)\n"
      log += "🟡 Response Headers: \(redactedHeaders(responseHeader.headers.dictionary))\n"
    }
    if let responseData {
      log += "🟡 Response Body: \(redactedBody(responseData))\n"
    }
    log += "==================== Network Request End ====================\n"
    logger?.d(log, file: file, function: function, line: line)
  }

  private func redactedHeaders(_ headers: [String: String]) -> String {
    headers
      .map { key, value in
        "\(key): \(LogRedaction.isRedacted(key) ? LogRedaction.redactedValue : redactedURL(in: value))"
      }
      .joined(separator: ", ")
  }

  private func redactedURL(in value: String) -> String {
    guard let url = URL(string: value), url.query != nil else {
      return value
    }
    return redactedURL(url)
  }

  private func redactedURL(_ url: URL?) -> String {
    guard let url else { return "" }
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let queryItems = components.queryItems else {
      return url.absoluteString
    }
    components.queryItems = queryItems.map { item in
      LogRedaction.isRedacted(item.name)
        ? URLQueryItem(name: item.name, value: LogRedaction.redactedValue)
        : item
    }
    return components.string ?? url.absoluteString
  }

  private func redactedBody(_ body: Data?) -> String {
    guard let body, !body.isEmpty else { return "" }

    if let json = try? JSONSerialization.jsonObject(with: body),
       let redacted = try? JSONSerialization.data(
        withJSONObject: redactedJSON(json),
        options: [.prettyPrinted, .sortedKeys]
       ),
       let rendered = String(data: redacted, encoding: .utf8) {
      return rendered
    }
    if let rendered = redactedFormBody(body) {
      return rendered
    }
    return "[body not logged, \(body.count) bytes]"
  }

  private func redactedFormBody(_ body: Data) -> String? {
    guard let encoded = String(data: body, encoding: .utf8), encoded.contains("=") else {
      return nil
    }
    guard let components = URLComponents(string: "?" + encoded.replacingOccurrences(of: "+", with: "%20"), encodingInvalidCharacters: false),
          let queryItems = components.queryItems, !queryItems.isEmpty else {
      return nil
    }
    return queryItems
      .map { "\($0.name)=\(LogRedaction.isRedacted($0.name) ? LogRedaction.redactedValue : ($0.value ?? ""))" }
      .joined(separator: "&")
  }

  private func redactedJSON(_ json: Any, key: String = "") -> Any {
    if let dictionary = json as? [String: Any] {
      return dictionary.reduce(into: [String: Any]()) { result, element in
        result[element.key] = redactedJSON(element.value, key: element.key)
      }
    }
    if let array = json as? [Any] {
      return array.map { redactedJSON($0, key: key) }
    }
    return LogRedaction.isRedacted(key) ? LogRedaction.redactedValue : json
  }
}
