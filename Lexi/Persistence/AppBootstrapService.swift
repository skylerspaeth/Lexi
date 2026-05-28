//
//  AppBootstrapService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

enum AppBootstrapService {
    static func ensureDefaultData(in context: ModelContext) throws {
        try LexiDataService.ensureDefaultData(in: context)
    }
}
