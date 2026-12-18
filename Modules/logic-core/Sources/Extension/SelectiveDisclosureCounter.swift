//
//  SelectiveDisclosureCounter.swift
//  logic-core
//

import Foundation
import JOSESwift
import MdocDataModel18013

enum SelectiveDisclosureCounter {

  static func count(
    for document: DocClaimsDecodable,
    loadSerializedSdJwt: () async -> String?
  ) async -> Int? {
    switch document.docDataFormat {
    case .cbor:
      return document.docClaims.count
    case .sdjwt:
      guard let serialized = await loadSerializedSdJwt() else { return nil }
      return sdJwtCount(serialized: serialized)
    }
  }

  static func sdJwtCount(serialized: String) -> Int? {
    let components = serialized.split(separator: "~", omittingEmptySubsequences: false)
    guard components.count > 1 else { return nil }
    let disclosures = components.dropFirst().filter { !$0.isEmpty && !$0.contains(".") }
    var count = 0
    for disclosure in disclosures {
      guard
        let data = Data(base64URLEncoded: String(disclosure)),
        let array = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [Any],
        array.count == 2 || array.count == 3,
        let value = array.last
      else {
        return nil
      }
      if !containsNestedDisclosures(value) {
        count += 1
      }
    }
    return count
  }

  private static func containsNestedDisclosures(_ value: Any) -> Bool {
    if let dictionary = value as? [String: Any] {
      return dictionary["_sd"] != nil || dictionary.values.contains(where: containsNestedDisclosures)
    }
    if let array = value as? [Any] {
      return array.contains { element in
        if let dictionary = element as? [String: Any], dictionary["..."] != nil { return true }
        return containsNestedDisclosures(element)
      }
    }
    return false
  }
}
