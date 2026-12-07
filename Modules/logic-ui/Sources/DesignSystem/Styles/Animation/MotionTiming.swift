//
//  Motion.swift
//  logic-ui
//

import SwiftUI

public extension DesignSystem.Styles {
  struct MotionTiming {

    // MARK: - Common

    public static let standardCurve = UnitCurve.bezier(
      startControlPoint: UnitPoint(x: 0.4, y: 0),
      endControlPoint: UnitPoint(x: 0.2, y: 1)
    )

    public static func standard(duration: TimeInterval) -> Animation {
      .timingCurve(standardCurve, duration: duration)
    }

    // MARK: - Sheets

    public static let sheetIn = Animation.timingCurve(0.42, 0, 0.58, 1, duration: 0.48)
    public static let sheetOut = Animation.timingCurve(0.42, 0, 0.58, 1, duration: 0.288)
    public static let sheetOverlayOpacity: Double = 0.4
  }
}
