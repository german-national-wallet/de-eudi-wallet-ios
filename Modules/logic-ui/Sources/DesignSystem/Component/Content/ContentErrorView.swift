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
import SwiftUI
import logic_business
import logic_resources

public struct ContentErrorView: View {

  private let config: Config

  public init(config: Config) {
    self.config = config
  }

  public var body: some View {

    ContentScreenView {

      ContentHeaderView(dismissIcon: Theme.shared.image.xmark) {
        config.cancelAction()
      }

      ContentTitleView(title: .genericErrorTitle, caption: .genericErrorDesc)

      Spacer()

      if let action = config.action {
        WrapButtonView(
          style: .primary,
          title: .tryAgain,
          onAction: action()
        )
      }
    }
  }
}

public extension ContentErrorView {
  struct Config: Identifiable {

    public let id = UUID()
    public let error: Error?
    public let cancelAction: () -> Void
    let action: (() -> Void)?

    public init(
      error: Error? = nil,
      cancelAction: @escaping @autoclosure () -> Void,
      action: (() -> Void)? = nil
    ) {
      self.error = error
      self.action = action
      self.cancelAction = cancelAction
    }
  }
}

private struct ContentErrorPresenterKey: EnvironmentKey {
  static let defaultValue: ((ContentErrorView.Config) -> AnyView)? = nil
}

public extension EnvironmentValues {
  var contentErrorPresenter: ((ContentErrorView.Config) -> AnyView)? {
    get { self[ContentErrorPresenterKey.self] }
    set { self[ContentErrorPresenterKey.self] = newValue }
  }
}

#Preview {
  Group {
    ContentErrorView(
      config: ContentErrorView.Config(
        cancelAction: {}()
      )
    )
    .lightModePreview()

    ContentErrorView(
      config: ContentErrorView.Config(
        cancelAction: {}()
      )
    )
    .darkModePreview()
  }
}
