//
//  ModelCoding.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated enum ModelCoding {
    static func encode<T: Encodable>(_ value: T) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data, default fallback: T) -> T {
        guard !data.isEmpty, let decoded = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }

        return decoded
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        guard !data.isEmpty else {
            return nil
        }

        return try? JSONDecoder().decode(type, from: data)
    }
}
