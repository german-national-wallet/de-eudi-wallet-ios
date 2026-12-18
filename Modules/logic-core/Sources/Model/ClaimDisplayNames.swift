//
//  ClaimDisplayNames.swift
//  logic-core
//
import Foundation
import EudiWalletKit

/// Issuer-metadata labels of a document's claims, looked up by the claim's full path.
///
/// The wallet-kit keeps only `[namespace, element]` labels for mdoc (`convertToCborClaimMetadata`), so a nested mdoc
/// claim entry gets no label, or the label of a top-level element with the same name.
/// The stored `DocMetadata` still lists every path, so the app resolves them here until the kit does.
public struct ClaimDisplayNames: Sendable, Equatable {

  public static let empty = ClaimDisplayNames(entries: [])

  private let entries: [Entry]

  private init(entries: [Entry]) {
    self.entries = entries
  }

  public init(metadata: DocMetadata?, uiCulture: String?) {
    self.init(
      entries: (metadata?.claims ?? []).compactMap { claim in
        guard let name = claim.display?.getName(uiCulture), !name.isEmpty else { return nil }
        return Entry(path: claim.claimPath, name: name)
      }
    )
  }

  /// The label for a claim path, preferring an exact match over one through an array wildcard.
  public func name(for path: [String]) -> String? {
    entries.first { $0.path == path }?.name ?? entries.first { $0.matches(path) }?.name
  }

  private struct Entry: Sendable, Equatable {
    /// How the metadata marks "every array element": `null` per OpenID4VCI (decoded as the string "null"),
    /// or `*` as some issuers (e.g. EUDIPLO) write it.
    private static let wildcards: Set<String> = ["null", "*"]

    let path: [String]
    let name: String

    /// The claim tree names an array element `""` for mdoc and by its index for SD-JWT.
    func matches(_ claimPath: [String]) -> Bool {
      path.count == claimPath.count && zip(path, claimPath).allSatisfy { metadataElement, claimElement in
        metadataElement == claimElement
        || (Self.wildcards.contains(metadataElement) && (claimElement.isEmpty || Int(claimElement) != nil))
      }
    }
  }
}
