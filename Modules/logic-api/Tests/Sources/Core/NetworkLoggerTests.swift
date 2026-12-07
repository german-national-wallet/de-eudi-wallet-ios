//
//  NetworkLoggerTests.swift
//  logic-api
//

import Foundation
import Testing
import logic_business

@testable import logic_api

struct NetworkLoggerTests {

  private let url = URL(string: "https://example.com/logo.png")!

  @Test
  func log_DoesNotCrash_WhenResponseBodyIsNonFormTextContainingEquals() {
    let logger = LoggingSpy()
    let body = Data(#"<?xml version="1.0" encoding="UTF-8"?><Error><Code>NoSuchBucket</Code></Error>"#.utf8)

    NetworkLogger(logger: logger).log(
      request: URLRequest(url: url),
      responseData: body,
      responseHeader: HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)
    )

    #expect(logger.messages.count == 1)
    #expect(logger.messages.first?.contains("Response Body: [body not logged, \(body.count) bytes]") == true)
  }

  @Test
  func log_ParsesFormBody() {
    let logger = LoggingSpy()
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.httpBody = Data("error=urn:ietf:params:oauth:grant-type:pre-authorized_code&client_id=wallet+client".utf8)

    NetworkLogger(logger: logger).log(request: request, responseHeader: nil)

    #expect(logger.messages.first?.contains("Body: error=urn:ietf:params:oauth:grant-type:pre-authorized_code&client_id=wallet client") == true)
  }

  @Test
  func log_RedactsBasicKeysInEveryVariant() {
    let logger = LoggingSpy()
    var request = URLRequest(url: URL(string: "https://example.com/features?apiKey=secret-key")!)
    request.setValue("secret-token", forHTTPHeaderField: "X-Auth-Token")

    NetworkLogger(logger: logger).log(request: request, responseHeader: nil)

    #expect(logger.messages.first?.contains("apiKey=REDACTED") == true)
    #expect(logger.messages.first?.contains("X-Auth-Token: REDACTED") == true)
    #expect(logger.messages.first?.contains("secret") == false)
  }
}

private final class LoggingSpy: Logging, @unchecked Sendable {
  private(set) var messages: [String] = []

  func d(_ message: String, file: String, function: String, line: Int) {
    messages.append(message)
  }

  func e(_ message: String, file: String, function: String, line: Int) {
    messages.append(message)
  }
}
