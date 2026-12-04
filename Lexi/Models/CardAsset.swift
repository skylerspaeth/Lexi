//
//  CardAsset.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

enum CardAssetKind: String, Codable, CaseIterable, Sendable {
    case image
    case audio
}

@Model
nonisolated final class CardAsset {
    var id: UUID = UUID()
    var deckID: UUID = UUID()
    var cardID: UUID = UUID()
    var kindRawValue: String = CardAssetKind.image.rawValue
    /// The asset's bytes. Stored out-of-line (mirrors to CloudKit as a
    /// `CKAsset` rather than being inlined into the record) — required for
    /// this to sync at all (§5, §12). `nil` means the asset has either been
    /// tombstoned (see `deletedAt`) or, on a device that hasn't finished
    /// downloading it yet, simply isn't here locally yet.
    @Attribute(.externalStorage) var data: Data?
    var originalFileName: String?
    var mimeType: String?
    /// Audio only, for now.
    var durationSeconds: Double?
    /// Whether the app synthesized this clip rather than a person recording
    /// or supplying it. It is the only difference between the two kinds, so
    /// cards can be told apart by which they have.
    var isGenerated: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        deckID: UUID,
        cardID: UUID,
        kind: CardAssetKind,
        data: Data?,
        originalFileName: String? = nil,
        mimeType: String? = nil,
        durationSeconds: Double? = nil,
        isGenerated: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.cardID = cardID
        self.kindRawValue = kind.rawValue
        self.data = data
        self.originalFileName = originalFileName
        self.mimeType = mimeType
        self.durationSeconds = durationSeconds
        self.isGenerated = isGenerated
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var kind: CardAssetKind {
        get {
            CardAssetKind(rawValue: kindRawValue) ?? .image
        }
        set {
            kindRawValue = newValue.rawValue
            updatedAt = Date()
        }
    }
}
