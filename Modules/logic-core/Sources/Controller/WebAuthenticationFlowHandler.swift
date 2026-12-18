/*
 * Copyright (c) 2023 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */

import AuthenticationServices
import EudiWalletKit
import Foundation
import UIKit

@MainActor
final class WebAuthenticationFlowHandler: AuthorizationFlowHandler {

  nonisolated init() {}

  func authorize(authorizationURL: URL, redirectURI: URL) async throws -> URL {
    if let scene = UIApplication.shared.connectedScenes.first, scene.activationState != .foregroundActive {
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
    guard let anchor = Self.activeWindow() else {
      throw WalletError(description: "No window to present web authentication from", code: .authorizationFailed)
    }
    let flow = Flow(anchor: anchor)
    return try await withCheckedThrowingContinuation { continuation in
      flow.continuation = continuation
      do {
        let session = try Self.makeSession(
          authorizationURL: authorizationURL,
          redirectURI: redirectURI
        ) { callbackURL, error in
          let result = Self.result(callbackURL: callbackURL, error: error)
          Task { @MainActor in flow.finish(with: result) }
        }
        session.presentationContextProvider = flow
        flow.session = session
        guard session.start() else {
          flow.finish(
            with: .failure(
              WalletError(description: "Web authentication session could not start", code: .authorizationFailed)
            )
          )
          return
        }
      } catch {
        flow.finish(with: .failure(error))
      }
    }
  }

  static func makeSession(
    authorizationURL: URL,
    redirectURI: URL,
    completionHandler: @escaping ASWebAuthenticationSession.CompletionHandler
  ) throws -> ASWebAuthenticationSession {
    guard #available(iOS 17.4, *) else {
      throw WalletError(description: "Web authentication requires iOS 17.4 or later", code: .authorizationFailed)
    }
    let callback: ASWebAuthenticationSession.Callback
    if redirectURI.scheme?.lowercased() == "https" {
      guard let host = redirectURI.host(), !host.isEmpty else {
        throw WalletError(description: "HTTPS redirect URI does not include a host", code: .authorizationFailed)
      }
      callback = .https(host: host, path: redirectURI.path())
    } else {
      guard let scheme = redirectURI.scheme, !scheme.isEmpty else {
        throw WalletError(description: "Redirect URI does not include a scheme", code: .authorizationFailed)
      }
      callback = .customScheme(scheme)
    }
    let session = ASWebAuthenticationSession(
      url: authorizationURL,
      callback: callback,
      completionHandler: completionHandler
    )
    session.prefersEphemeralWebBrowserSession = false
    return session
  }

  nonisolated static func result(callbackURL: URL?, error: Error?) -> Result<URL, Error> {
    if let error {
      return .failure(WalletError.authRequestFailed(error: error))
    }
    guard let callbackURL else {
      return .failure(
        WalletError(description: "Authorization response does not include a url", code: .authorizationFailed)
      )
    }
    return .success(callbackURL)
  }

  private static func activeWindow() -> ASPresentationAnchor? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let activeScene = scenes.first { $0.activationState == .foregroundActive }
    if let keyWindow = activeScene?.keyWindow ?? scenes.lazy.compactMap(\.keyWindow).first {
      return keyWindow
    }
    return (activeScene ?? scenes.first).map { ASPresentationAnchor(windowScene: $0) }
  }
}

@MainActor
private final class Flow: NSObject, ASWebAuthenticationPresentationContextProviding {

  private let anchor: ASPresentationAnchor
  var continuation: CheckedContinuation<URL, Error>?
  var session: ASWebAuthenticationSession?

  init(anchor: ASPresentationAnchor) {
    self.anchor = anchor
  }

  func finish(with result: Result<URL, Error>) {
    continuation?.resume(with: result)
    continuation = nil
    session = nil
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    anchor
  }
}
