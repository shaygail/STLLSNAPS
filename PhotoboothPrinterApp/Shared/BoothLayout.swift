import Foundation

enum BoothLayout: String, CaseIterable, Codable, Identifiable {
    case classic1 = "CLASSIC 1"
    case quietTwo = "QUIET TWO"
    case quietThree = "QUIET THREE"
    case quietGrid = "QUIET GRID"

    var id: String { rawValue }

    var requiredShotCount: Int {
        switch self {
        case .classic1: return 1
        case .quietTwo: return 2
        case .quietThree: return 3
        case .quietGrid: return 4
        }
    }
}
