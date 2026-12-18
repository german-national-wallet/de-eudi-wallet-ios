//
//  ContentErrorPopupView.swift
//  feature-common
//

import SwiftUI
import logic_ui
import logic_api
import logic_core
import logic_analytics
import logic_resources

public struct ContentErrorPopupView: View {

  @StateObject private var viewModel: ConfirmationPopupViewModel

  public init(config: ContentErrorView.Config, analyticsController: AnalyticsController) {
    _viewModel = StateObject(wrappedValue: {
      let backendError = config.error.flatMap(BackendError.find(in:))
      let errorCode = backendError?.errorCode ?? ""
      let serverTraceId = backendError?.traceId ?? ""
      let appTraceId = Self.traceId(
        for: config.error,
        errorCode: errorCode,
        serverTraceId: serverTraceId,
        analyticsController: analyticsController
      )
      let viewModel = ConfirmationPopupViewModel()
      viewModel.configure(
        title: LocalizableStringKey.globalErrorTitle.toString,
        detail: LocalizableStringKey.globalErrorParagraph.toString,
        errorCode: errorCode,
        traceId: serverTraceId.isEmpty ? appTraceId : serverTraceId,
        onLogConsent: analyticsController.sendRecentLogs(traceID:),
        titleIcon: Theme.shared.image.errorIndicator,
        primaryButtontitle: LocalizableStringKey.globalGotItButton.toString,
        primaryAction: config.cancelAction,
        secondaryAction: nil
      )
      return viewModel
    }())
  }

  public var body: some View {
    if viewModel.isVisible {
      ConfirmationPopupView(viewModel: viewModel)
    }
  }
}

private extension ContentErrorPopupView {

  static func traceId(
    for error: Error?,
    errorCode: String,
    serverTraceId: String,
    analyticsController: AnalyticsController
  ) -> String {
    if let runningTraceId = analyticsController.currentTraceID {
      return runningTraceId
    }
    analyticsController.startTrace(name: AnalyticsConstants.TraceName.error, initialAttributes: [:])
    var attributes = [AnalyticsConstants.TraceAttribute.status: AnalyticsConstants.TraceStatus.failure]
    if !errorCode.isEmpty {
      attributes[AnalyticsConstants.TraceAttribute.errorCode] = errorCode
    }
    if !serverTraceId.isEmpty {
      attributes[AnalyticsConstants.TraceAttribute.serverTraceID] = serverTraceId
    }
    return analyticsController.endTrace(
      finalAttributes: attributes,
      errorDescription: error.map { String(describing: type(of: $0)) }
    ) ?? ""
  }
}
