//
//  DSSheetModifier.swift
//  logic-ui
//

import SwiftUI
import logic_resources

public enum DSSheetHeight {
  case fitContent
  case large
}

public extension View {
  func dsSheet(_ height: DSSheetHeight = .fitContent) -> some View {
    modifier(DSSheetModifier(height: height))
  }
}

private struct DSSheetModifier: ViewModifier {
  let height: DSSheetHeight

  @State private var contentHeight: CGFloat = 0

  func body(content: Content) -> some View {
    sized(content)
      .presentationBackground(DSColor.background)
      .presentationDragIndicator(.visible)
      .presentationCornerRadius(DSStyle.Sizes.CornerRadius.xxLarge)
  }

  @ViewBuilder
  private func sized(_ content: Content) -> some View {
    switch height {
    case .fitContent:
      ScrollView {
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
      }
      .scrollBounceBehavior(.basedOnSize)
      .presentationDetents([contentHeight > 0 ? .height(contentHeight) : .medium])
    case .large:
      content.presentationDetents([.large])
    }
  }
}
