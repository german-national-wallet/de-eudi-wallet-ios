//
//  KeyboardOverlapPadding.swift
//  logic-ui
//

import SwiftUI
import UIKit

// SwiftUI's own keyboard avoidance misses keyboard changes while a screen sits in the
// navigation stack or is mid-transition, so a screen popped back to under a visible keyboard
// keeps its buttons behind it. One app-wide observer always knows the current overlap.
@MainActor
final class KeyboardOverlapObserver: ObservableObject {

  static let shared = KeyboardOverlapObserver()

  @Published private(set) var overlap: CGFloat = 0

  private var observers: [NSObjectProtocol] = []

  private init() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(
        forName: UIResponder.keyboardWillChangeFrameNotification,
        object: nil,
        queue: .main
      ) { notification in
        guard
          let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else {
          return
        }
        MainActor.assumeIsolated {
          KeyboardOverlapObserver.shared.update(endFrame: endFrame)
        }
      }
    )
    observers.append(
      center.addObserver(
        forName: UIResponder.keyboardWillHideNotification,
        object: nil,
        queue: .main
      ) { _ in
        MainActor.assumeIsolated {
          KeyboardOverlapObserver.shared.overlap = 0
        }
      }
    )
  }

  private func update(endFrame: CGRect) {
    let screen = UIScreen.main.bounds
    let bottomInset = UIApplication.shared.currentUIWindow?.safeAreaInsets.bottom ?? 0
    overlap = max(0, screen.maxY - endFrame.minY - bottomInset)
  }
}

private struct KeyboardOverlapPadding: ViewModifier {

  @ObservedObject private var observer = KeyboardOverlapObserver.shared

  func body(content: Content) -> some View {
    content
      .padding(.bottom, observer.overlap)
      .ignoresSafeArea(.keyboard, edges: .bottom)
      .animation(.easeOut(duration: 0.25), value: observer.overlap)
  }
}

public extension View {
  func keyboardOverlapPadding() -> some View {
    modifier(KeyboardOverlapPadding())
  }
}
