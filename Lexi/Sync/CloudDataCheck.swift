//
//  CloudDataCheck.swift
//  Lexi
//
//  Asks CloudKit whether the user's iCloud already holds Lexi data, so a
//  returning user is recognized before it has downloaded (CLAUDE.md §5). The
//  mirroring's own events can't say that: an import finishing doesn't mean
//  nothing more is coming. The zone and record type names are the ones Core
//  Data mirrors to.
//

import CloudKit

nonisolated enum CloudDataCheck {
    /// The record types that mean someone has used Lexi. Settings alone don't.
    static let userRecordTypes: Set<CKRecord.RecordType> = [
        "CD_Deck", "CD_Card", "CD_CardAsset", "CD_ReviewEvent", "CD_ReviewState"
    ]

    /// Stops at the first record that counts, usually in the first page. No
    /// record's contents are downloaded. Throws if CloudKit can't say, which
    /// includes an account that has never synced and so has no zone yet.
    static func hasUserData(containerID: String = LexiModelContainer.cloudKitContainerID) async throws -> Bool {
        let zoneID = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone")
        let configuration = CKOperation.Configuration()
        configuration.qualityOfService = .userInitiated

        return try await CKContainer(identifier: containerID).privateCloudDatabase
            .configuredWith(configuration: configuration) { database in
                var token: CKServerChangeToken?
                while true {
                    let page = try await database.recordZoneChanges(inZoneWith: zoneID, since: token, desiredKeys: [])
                    let found = page.modificationResultsByID.values.contains { result in
                        (try? result.get()).map { userRecordTypes.contains($0.record.recordType) } ?? false
                    }
                    if found || !page.moreComing { return found }
                    token = page.changeToken
                }
            }
    }
}
