import Foundation
import SwiftUI

public struct DataFreshness: Codable, Equatable, Sendable {
    public let status: FreshnessStatus
    public let oldestInstitutionSync: Date?
    public let newestInstitutionSync: Date?
    public let institutionsNeedingAttention: Int

    public init(
        status: FreshnessStatus,
        oldestInstitutionSync: Date?,
        newestInstitutionSync: Date?,
        institutionsNeedingAttention: Int
    ) {
        self.status = status
        self.oldestInstitutionSync = oldestInstitutionSync
        self.newestInstitutionSync = newestInstitutionSync
        self.institutionsNeedingAttention = institutionsNeedingAttention
    }
}
