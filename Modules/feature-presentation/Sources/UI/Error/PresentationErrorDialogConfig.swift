//
//  PresentationErrorDialogConfig.swift
//  feature-presentation
//

import logic_ui
import logic_resources

struct PresentationErrorDialogConfig: Equatable {

  enum Action: Equatable {
    case popTo(AppRoute)
    case addDigitalIDAgain
    case dismiss
    case openExternal(URL)
    case retry(RetryAction)
  }
  
  struct RetryAction: Identifiable, Equatable {
    let id: UUID
    let action: () -> Void

    init(action: @escaping () -> Void) {
      self.id = UUID()
      self.action = action
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
      lhs.id == rhs.id
    }
  }

  struct Button: Equatable {
    let title: LocalizableStringKey
    let action: Action
    let trailingIcon: Image?

    init(title: LocalizableStringKey, action: Action, trailingIcon: Image? = nil) {
      self.title = title
      self.action = action
      self.trailingIcon = trailingIcon
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
      lhs.title == rhs.title && lhs.action == rhs.action
    }
  }

  let title: LocalizableStringKey
  let titleIcon: Image?
  let message: LocalizableStringKey?
  let errorCode: String?
  let traceId: String
  let primary: Button
  let secondary: Button?
  let primaryAvailableAt: Date?

  init(
    title: LocalizableStringKey,
    titleIcon: Image? = nil,
    message: LocalizableStringKey?,
    errorCode: String?,
    traceId: String,
    primary: Button,
    secondary: Button?,
    primaryAvailableAt: Date? = nil
  ) {
    self.title = title
    self.titleIcon = titleIcon
    self.message = message
    self.errorCode = errorCode
    self.traceId = traceId
    self.primary = primary
    self.secondary = secondary
    self.primaryAvailableAt = primaryAvailableAt
  }
}

extension PresentationErrorDialogConfig.Action {
  var opensExternalLink: Bool {
    if case .openExternal = self { return true }
    return false
  }
}
