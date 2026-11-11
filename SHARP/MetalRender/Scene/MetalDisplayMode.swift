import Foundation

public enum MetalDisplayMode: Int, CaseIterable, Identifiable {
    case sbs = 0
    case lrrl = 1
    case duboisAnaglyph = 2
    case colorAnaglyph = 3
    case grayAnaglyph = 4
    case interlaced = 5
    case twoD = 6
    case depth = 7

    public var id: Int { rawValue }

    public var isAnaglyph: Bool {
        switch self {
        case .grayAnaglyph, .colorAnaglyph, .duboisAnaglyph:
            return true
        default:
            return false
        }
    }

    /// Matches AnaglyphMode in AnaglyphComposite.metal
    public var anaglyphModeIndex: UInt32 {
        switch self {
        case .grayAnaglyph: return 0
        case .colorAnaglyph: return 1
        case .duboisAnaglyph: return 2
        default: return 0
        }
    }
}
