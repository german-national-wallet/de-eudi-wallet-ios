//
//  ClaimValueFormatter.swift
//  feature-common
//
//  Created by Pankaj Sachdeva on 07.12.26.
//

import Foundation
import logic_core
import logic_business
import logic_resources

public struct ClaimValueFormatter: Sendable {

  private let claimLabels: ClaimDisplayNames
  private let dateFormat: String
  private let fallbackLabel: @Sendable (String) -> String?

  public init(
    claimLabels: ClaimDisplayNames = .empty,
    dateFormat: String = "dd. MMM yyyy",
    fallbackLabel: @escaping @Sendable (String) -> String? = { _ in nil }
  ) {
    self.claimLabels = claimLabels
    self.dateFormat = dateFormat
    self.fallbackLabel = fallbackLabel
  }

  // The metadata label for the claim's own path goes first: for a nested mdoc claim the kit's `displayName`
  // is missing, or borrowed from a top-level element of the same name (e.g. a privilege's `issue_date`).
  public func label(for claim: DocClaim) -> String {
    claimLabels.name(for: claim.path) ?? claim.displayName ?? registeredClaimLabel(for: claim) ?? fallbackLabel(claim.name) ?? claim.name
  }

  // A dictionary lists its `key: value` pairs, an array its elements. Array elements carry no usable
  // name (mdoc: "", SD-JWT: the index), so only dictionary children are labelled.
  public func formattedValue(of claim: DocClaim) -> String {
    guard let children = claim.children?.sorted(by: { $0.order < $1.order }), !children.isEmpty else {
      return formattedScalar(claim.displayValue)
    }
    if case .dictionary = claim.dataValue {
      return children
        .compactMap { child -> String? in
          let value = formattedValue(of: child)
          guard !value.isEmpty else { return nil }
          let title = label(for: child)
          return value.contains("\n") ? "\(title):\n\(value)" : "\(title): \(value)"
        }
        .joined(separator: "\n")
    }
    if claim.name == RestrictionCode.arrayName {
      return children.map(formattedRestrictionCode).filter { !$0.isEmpty }.joined(separator: "\n")
    }
    // A blank line between structured elements, so e.g. the codes of one driving privilege don't read as the next one's.
    let separator = children.contains(where: \.hasChildren) ? "\n\n" : "\n"
    return children.map { formattedValue(of: $0) }.filter { !$0.isEmpty }.joined(separator: separator)
  }

  // SD-JWT issuer metadata labels
  private func registeredClaimLabel(for claim: DocClaim) -> String? {
    guard claim.path.count == 1 else { return nil }
    return switch claim.name {
    case "iat": LocalizableStringKey.createdOn.toString
    case "exp": LocalizableStringKey.validInUntil.toString
    default: nil
    }
  }

  // An ISO 18013-5 restriction code `{code, sign, value}` on one line, e.g. "code: B96 <= 4250".
  // Any other shape keeps the generic layout, so no field is dropped or relabelled.
  private func formattedRestrictionCode(_ element: DocClaim) -> String {
    guard
      let fields = element.children,
      fields.allSatisfy({ !$0.hasChildren && RestrictionCode.fieldNames.contains($0.name) }),
      let code = fields.first(where: { $0.name == RestrictionCode.code })
    else {
      return formattedValue(of: element)
    }
    let codeLine = "\(label(for: code)): \(formattedValue(of: code))"
    let qualifiers = [RestrictionCode.sign, RestrictionCode.value].compactMap { name in
      fields.first { $0.name == name }.map { formattedValue(of: $0) }
    }
    return ([codeLine] + qualifiers).filter { !$0.isEmpty }.joined(separator: " ")
  }

  // `isValidISODate` accepts a `+02:00` offset that the `...ssZ` pattern can't parse: keep the raw value, never "".
  private func formattedScalar(_ rawValue: String) -> String {
    guard rawValue.isValidISODate() else { return rawValue }
    return rawValue.toFormattedDateString(
      from: DateFormatType.iso8601DateTime.rawValue,
      to: dateFormat,
      locale: Locale.current
    ) ?? rawValue
  }
}

// Element names of an mDL `driving_privileges[].codes[]` entry (ISO/IEC 18013-5, 7.2.4).
private enum RestrictionCode {
  static let arrayName = "codes"
  static let code = "code"
  static let sign = "sign"
  static let value = "value"
  static let fieldNames: Set<String> = [code, sign, value]
}

private extension DocClaim {
  var hasChildren: Bool {
    !(children ?? []).isEmpty
  }
}
