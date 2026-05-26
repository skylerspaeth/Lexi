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
final class CardAsset {
    var id: UUID = UUID()
    var deckID: UUID = UUID()
    var cardID: UUID = UUID()
    var kindRawValue: String = CardAssetKind.image.rawValue
    var localFileName: String = ""
    var originalFileName: String?
    var mimeType: String?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        deckID: UUID,
        cardID: UUID,
        kind: CardAssetKind,
        localFileName: String,
        originalFileName: String? = nil,
        mimeType: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.cardID = cardID
        self.kindRawValue = kind.rawValue
        self.localFileName = localFileName
        self.originalFileName = originalFileName
        self.mimeType = mimeType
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
