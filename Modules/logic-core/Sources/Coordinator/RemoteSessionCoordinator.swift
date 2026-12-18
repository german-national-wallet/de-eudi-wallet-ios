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
import Foundation
import Combine
import logic_resources
import logic_business
import UIKit

public protocol RemoteSessionCoordinator: Sendable {

  var sendableCurrentValueSubject: SendableCurrentValueSubject<PresentationState> { get }

  init(session: PresentationSession)

  func initialize() async
  func requestReceived() async throws -> PresentationRequest
  func sendResponse(response: RequestItemConvertible) async throws
  func declineResponse() async throws -> URL?

  func getState() async -> PresentationState
  func getStream() -> AsyncStream<PresentationState>
  func setState(presentationState: PresentationState)
  func stopPresentation()
}

final class RemoteSessionCoordinatorImpl: RemoteSessionCoordinator {

  let sendableCurrentValueSubject: SendableCurrentValueSubject<PresentationState> = .init(.loading)

  private let sendableAnyCancellable: SendableAnyCancellable = .init()

  private let requestFetched: SendableCurrentValueSubject<Bool> = .init(false)

  private let claimlessCredentialIdentifiers: SendableCurrentValueSubject<Set<String>> = .init([])

  private let session: PresentationSession

  init(session: PresentationSession) {
    self.session = session
    self.session.$status
      .sink { [weak self] status in
        guard let self else { return }
        switch status {
        case .error:
          if let uiError = session.uiError {
            self.sendableCurrentValueSubject.setValue(.error(uiError))
          } else {
            self.sendableCurrentValueSubject.setValue(.error(WalletCoreError.unableToPresentAndShare))
          }
        case .requestReceived:
          self.sendableCurrentValueSubject.setValue(.requestReceived(self.createRequest()))
        default:
          ()
        }
      }
      .store(in: &sendableAnyCancellable.cancellables)
  }

  deinit {
    stopPresentation()
  }

  public func initialize() async {
    guard requestFetched.getValue() == false else { return }
    let request = await session.receiveRequest()
    if request != nil {
      claimlessCredentialIdentifiers.setValue(session.disclosedDocumentSets.map(\.docElements).claimlessCredentialIdentifiers)
      await correctClaimlessLog()
    }
    if request != nil || session.uiError?.code == .noDocumentsAvailable {
      requestFetched.setValue(true)
    }
  }

  // Rewrites the entry wallet-kit has just stored. After the request its later updates keep the corrected
  // requested claims; after the response the presented claims are corrected the same way.
  private func correctClaimlessLog() async {
    let identifiers = claimlessCredentialIdentifiers.getValue()
    guard let corrected = session.presentationService.transactionLog.withNoClaims(for: identifiers) else {
      return
    }
    session.presentationService.transactionLog = corrected
    try? await session.presentationService.transactionLogger?.log(transaction: corrected)
  }

  public func requestReceived() async throws -> PresentationRequest {
    guard session.disclosedDocumentSets.isEmpty == false else {
      throw session.uiError ?? .init(description: "Failed to Find known documents to send", code: .noDocumentsAvailable)
    }
    return createRequest()
  }

  public func sendResponse(response: RequestItemConvertible) async throws {
    do {
      try await session.sendResponse(userAccepted: true, itemsToSend: response.asRequestItems(), onCancel: nil) { url in
        self.sendableCurrentValueSubject.setValue(.responseSent(url))
      }
    } catch {
      await correctClaimlessLog()
      throw error
    }
    await correctClaimlessLog()
  }
    
  public func declineResponse() async throws -> URL? {
    let redirectURL = SendableCurrentValueSubject<URL?>(nil)
    try await session.sendResponse(userAccepted: false, itemsToSend: [:], onCancel: nil) { url in
      redirectURL.setValue(url)
    }
    return redirectURL.getValue()
  }

  public func getState() async -> PresentationState {
    self.sendableCurrentValueSubject.getValue()
  }

  public func setState(presentationState: PresentationState) {
    self.sendableCurrentValueSubject.setValue(presentationState)
  }

  public func getStream() -> AsyncStream<PresentationState> {
    self.sendableCurrentValueSubject.getSubject().toAsyncStream()
  }

  public func stopPresentation() {
    self.sendableCurrentValueSubject.getSubject().send(completion: .finished)
    sendableAnyCancellable.cancel()
  }

  private func createRequest() -> PresentationRequest {
    session.makePresentationRequest()
  }
}
