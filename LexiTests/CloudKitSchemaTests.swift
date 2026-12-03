//
//  CloudKitSchemaTests.swift
//  LexiTests
//
//  The SwiftData schema is mirrored to CloudKit, whose production schema can
//  only ever grow. These tests keep the models inside CloudKit's rules and make
//  every change to the stored fields a deliberate one.
//

import Testing
import SwiftData
@testable import Lexi_Languages

struct CloudKitSchemaTests {
    private var entities: [Schema.Entity] { LexiModelContainer.schema.entities }

    @Test func modelsFollowCloudKitsRules() {
        #expect(!entities.isEmpty)

        for entity in entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a uniqueness constraint; CloudKit cannot enforce one")

            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(
                    attribute.isOptional || attribute.defaultValue != nil,
                    "\(entity.name).\(attribute.name) must be optional or have a default value"
                )
            }

            for relationship in entity.relationships {
                #expect(relationship.isOptional, "\(entity.name).\(relationship.name) must be optional")
                #expect(relationship.inverseName != nil, "\(entity.name).\(relationship.name) needs an inverse")
                #expect(relationship.deleteRule != .deny, "\(entity.name).\(relationship.name) uses the unsupported deny rule")
            }
        }
    }

    /// Fields that exist (or may already exist) in the CloudKit production
    /// schema. Production only accepts additions, so a field listed here must
    /// never be removed, renamed or given another type.
    ///
    /// Adding a field to a model fails `everyStoredFieldIsListed` until it is
    /// added below. That is the reminder to run a Debug build against the
    /// development environment, check the field shows up in the CloudKit
    /// Console, and deploy the schema (see README, "CloudKit schema").
    static let frozenFields: [String: [String: String]] = [
        "Deck": [
            "id": "UUID", "name": "String", "emoji": "String", "labelSlotsData": "Data",
            "cards": "relationship to Card", "createdAt": "Date", "updatedAt": "Date",
            "deletedAt": "Optional<Date>", "lastActiveAt": "Optional<Date>",
            "voiceLanguageCode": "Optional<String>", "voiceID": "Optional<String>", "voiceSpeed": "Optional<Double>",
            "newCardsPerDay": "Int", "extraNewCards": "Int", "extraNewCardsGrantedAt": "Optional<Date>"
        ],
        "Card": [
            "id": "UUID", "deck": "relationship to Deck", "deckID": "UUID", "frontText": "String",
            "backText": "Optional<String>", "slotValuesData": "Data", "note": "String",
            "createdAt": "Date", "updatedAt": "Date", "deletedAt": "Optional<Date>"
        ],
        "CardAsset": [
            "id": "UUID", "deckID": "UUID", "cardID": "UUID", "kindRawValue": "String",
            "data": "Optional<Data>", "originalFileName": "Optional<String>", "mimeType": "Optional<String>",
            "durationSeconds": "Optional<Double>", "isGenerated": "Bool",
            "createdAt": "Date", "updatedAt": "Date", "deletedAt": "Optional<Date>"
        ],
        "ReviewEvent": [
            "id": "UUID", "deckID": "UUID", "cardID": "UUID", "ratingRawValue": "String",
            "schedulerKindRawValue": "String", "schedulerVersion": "Optional<String>", "reviewedAt": "Date",
            "elapsedDays": "Int", "previousStateData": "Optional<Data>", "resultingStateData": "Optional<Data>",
            "createdAt": "Date", "durationSeconds": "Double"
        ],
        "ReviewState": [
            "id": "UUID", "deckID": "UUID", "cardID": "UUID", "phaseRawValue": "String",
            "dueAt": "Optional<Date>", "learningStepIndex": "Int", "isBuried": "Bool",
            "buriedUntil": "Optional<Date>", "isSuspended": "Bool", "suspendedAt": "Optional<Date>",
            "dailyOrder": "Int", "stability": "Optional<Double>", "difficulty": "Optional<Double>",
            "elapsedDays": "Int", "scheduledDays": "Int", "reps": "Int", "lapses": "Int",
            "lastReviewedAt": "Optional<Date>", "createdAt": "Date", "updatedAt": "Date", "deletedAt": "Optional<Date>"
        ],
        "AppSettings": [
            "id": "UUID", "activeDeckID": "Optional<UUID>", "isDebugModeEnabled": "Bool",
            "showsFrontTextOnCardBack": "Bool", "autoPlaysAudio": "Bool", "dayStartHour": "Int",
            "primaryCardFontSize": "Double", "secondaryCardFontSize": "Double",
            "homeStatOrder": "Array<String>", "hasCustomizedHomeStats": "Bool", "homeTileStyle": "String",
            "createdAt": "Date", "updatedAt": "Date"
        ]
    ]

    @Test func noListedFieldIsRemovedOrRetyped() {
        let current = Self.currentFields(of: entities)

        for (entity, fields) in Self.frozenFields {
            for (field, type) in fields {
                #expect(current[entity]?[field] == type, "\(entity).\(field) was removed or changed from \(type); CloudKit production cannot do that")
            }
        }
    }

    @Test func everyStoredFieldIsListed() {
        let current = Self.currentFields(of: entities)

        for (entity, fields) in current {
            for (field, type) in fields {
                #expect(Self.frozenFields[entity]?[field] == type, "\(entity).\(field) (\(type)) is new: list it in frozenFields and deploy the CloudKit schema")
            }
        }
    }

    private static func currentFields(of entities: [Schema.Entity]) -> [String: [String: String]] {
        Dictionary(uniqueKeysWithValues: entities.map { entity in
            var fields = Dictionary(uniqueKeysWithValues: entity.attributes.map {
                ($0.name, String(describing: $0.valueType))
            })
            for relationship in entity.relationships {
                fields[relationship.name] = "relationship to \(relationship.destination)"
            }
            return (entity.name, fields)
        })
    }
}
