//
//  FilledButton.swift
//  DesignSystem
//

import SwiftUI

public extension DesignSystem.Components.Buttons {
  struct FilledPressedButtonStyle: ButtonStyle {

    public enum PressEffect {
      case shrink
      case wash
    }

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let outlineColor: Color
    let pressedBackgroundColor: Color
    let defaultBackgroundColor: Color
    let disabledBackgroundColor: Color
    let height: CGFloat
    let showsBorder: Bool
    let borderWidth: CGFloat
    let pressEffect: PressEffect

    /// The design pairs the 48pt button height with 10pt of vertical padding.
    /// A plain `.padding()` would put 16pt top and bottom, making a single-line
    /// label 54pt tall and overriding `height` entirely.
    private static let verticalPadding: CGFloat = 10
    /// Wash animation constants
    private static let pressedScale: CGFloat = 0.98
    private static let pressDuration: TimeInterval = 0.1
    private static let releaseDuration: TimeInterval = 0.35

    public init(
      outlineColor: Color = .clear,
      pressedBackgroundColor: Color = Color.clear,
      defaultBackgroundColor: Color = DesignSystem.Styles.Colors.primary,
      disabledBackgroundColor: Color = DesignSystem.Styles.Colors.primaryContainer.opacity(0.38),
      height: CGFloat = 48,
      showsBorder: Bool = true,
      borderWidth: CGFloat = 2.0,
      pressEffect: PressEffect = .shrink
    ) {
      self.height = height
      self.outlineColor = outlineColor
      self.pressedBackgroundColor = pressedBackgroundColor
      self.defaultBackgroundColor = defaultBackgroundColor
      self.disabledBackgroundColor = disabledBackgroundColor
      self.showsBorder = showsBorder
      self.borderWidth = borderWidth
      self.pressEffect = pressEffect
    }

    public func makeBody(configuration: Configuration) -> some View {
      let isPressed = configuration.isPressed
      let backgroundColor = if !isEnabled {
        disabledBackgroundColor
      } else if isPressed {
        pressedBackgroundColor
      } else {
        defaultBackgroundColor
      }

      return configuration.label
        .padding(.vertical, Self.verticalPadding)
        .padding(.horizontal, DSStyle.Spacers.SPACING_MEDIUM)
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity, minHeight: height)
        .foregroundColor(outlineColor)
        .background {
          if pressEffect == .wash && isEnabled && !reduceMotion {
            PressWash(isPressed: isPressed, pressedColor: pressedBackgroundColor, defaultColor: defaultBackgroundColor)
          } else {
            RoundedRectangle(cornerRadius: 100)
              .fill(backgroundColor)
          }
        }
        .overlay(
          showsBorder ?
          RoundedRectangle(cornerRadius: 100)
            .stroke(isEnabled ? outlineColor : outlineColor.opacity(0.38), lineWidth: borderWidth)
          : nil
        )
        .contentShape([.interaction, .hoverEffect], RoundedRectangle(cornerRadius: 100))
        .scaleEffect(pressEffect == .shrink && isPressed && !reduceMotion ? Self.pressedScale : 1)
        .animation(
          DSStyle.MotionTiming.standard(duration: isPressed ? Self.pressDuration : Self.releaseDuration),
          value: isPressed
        )
    }
  }
}

private struct PressWash: View {
  let isPressed: Bool
  let pressedColor: Color
  let defaultColor: Color

  private static let duration: TimeInterval = 0.74
  private static let edgeWidth: CGFloat = 0.2

  @State private var presses = 0

  var body: some View {
    let edgeWidth = Self.edgeWidth
    ZStack {
      RoundedRectangle(cornerRadius: 100)
        .fill(pressedColor)
      RoundedRectangle(cornerRadius: 100)
        .fill(defaultColor)
        .keyframeAnimator(initialValue: CGFloat(0), trigger: presses) { layer, edge in
          layer.mask {
            LinearGradient(
              colors: [.clear, .black],
              startPoint: UnitPoint(x: edge - edgeWidth, y: 0.5),
              endPoint: UnitPoint(x: edge, y: 0.5)
            )
          }
        } keyframes: { _ in
          MoveKeyframe(1 + edgeWidth)
          LinearKeyframe(0, duration: Self.duration, timingCurve: DSStyle.MotionTiming.standardCurve)
        }
    }
    .onChange(of: isPressed) { _, pressed in
      if pressed { presses += 1 }
    }
  }
}

#if DEBUG
// MARK: - Previews
struct FilledButtonStyle_Previews: PreviewProvider {
    static var previews: some View {
        self.previewFilledPrimary()
        self.previewFilledSecondary()
    }
    
    static func previewFilledPrimary() -> some View {
        Button {
            
        } label: {
            Text("Filled Button Style Primary")
        }
        .buttonStyle(DSButton.FilledPressedButtonStyle(defaultBackgroundColor: DSColor.primary))
    }
    
    static func previewFilledSecondary() -> some View {
        Button {

        } label: {
            Text("Filled Button Style Secondary")
        }
        .buttonStyle(DSButton.FilledPressedButtonStyle(defaultBackgroundColor: DSColor.secondaryContainer))
    }
}
#endif
