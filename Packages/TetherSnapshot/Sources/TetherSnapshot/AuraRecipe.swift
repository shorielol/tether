import Foundation

/// Aura: the day as generative art, built only from your own numbers. Heart rate becomes the ribbons,
/// stress the grain, Charge the colour. The same day always draws the same picture: every random choice
/// comes from a generator seeded by the day's key.
public struct AuraRecipe: Equatable, Sendable {
    public struct Ribbon: Equatable, Sendable {
        /// Points across the face, 0…1 both ways, y down.
        public let points: [Point]
        /// Line width as a share of the face's height.
        public let width: Double
        public let opacity: Double
        /// Which of the palette's colours, 0…4.
        public let colour: Int
    }

    public struct Point: Equatable, Sendable {
        public let x: Double
        public let y: Double
    }

    public struct Grain: Equatable, Sendable {
        public let x: Double
        public let y: Double
        public let size: Double
    }

    public let ribbons: [Ribbon]
    public let grain: [Grain]
    /// Charge zone name for the backdrop ("Green", "Yellow", "Red"), nil before Charge.
    public let zoneName: String?

    public static let ribbonCount = 5
    /// Grain specks per stressed hour.
    static let grainPerHour = 6

    public static func make(day: String, heart: [Int?], stress: [Double?], zoneName: String?) -> AuraRecipe {
        var random = SeededRandom(seed: day)
        let hourly = hourlyHeart(heart)
        guard hourly.contains(where: { $0 != nil }) else {
            return AuraRecipe(ribbons: [], grain: [], zoneName: zoneName)
        }
        let known = hourly.compactMap { $0 }
        let low = Double(known.min() ?? 0), high = Double(max(known.max() ?? 1, (known.min() ?? 0) + 20))
        let last = hourly.lastIndex { $0 != nil } ?? 0
        var filled: [Double] = []
        var previous = Double(known.first ?? 0)
        for hour in 0...last {
            previous = hourly[hour].map(Double.init) ?? previous
            filled.append(previous)
        }
        let ribbons = (0..<ribbonCount).map { band -> Ribbon in
            let phase = random.next() * .pi * 2, sway = 0.03 + random.next() * 0.04
            let lift = Double(band) * 0.07
            let points = filled.enumerated().map { hour, bpm in
                let height = (bpm - low) / (high - low)
                let y = 0.78 - height * 0.5 - lift + sin(Double(hour) * 0.9 + phase) * sway
                return Point(x: 0.05 + Double(hour) / 23 * 0.9, y: min(max(y, 0.04), 0.96))
            }
            return Ribbon(points: points, width: 0.07 - Double(band) * 0.011, opacity: 0.8 - Double(band) * 0.1,
                          colour: band)
        }
        var grain: [Grain] = []
        for level in stress.compactMap({ $0 }) where level >= DialLayout.stressFloor {
            for _ in 0..<grainPerHour {
                grain.append(Grain(x: random.next(), y: random.next(), size: 0.004 + random.next() * 0.008))
            }
        }
        return AuraRecipe(ribbons: ribbons, grain: grain, zoneName: zoneName)
    }

    /// The 96 quarter hours folded into 24 hourly averages.
    static func hourlyHeart(_ heart: [Int?]) -> [Int?] {
        (0..<24).map { hour in
            let slice = heart.dropFirst(hour * 4).prefix(4).compactMap { $0 }
            return slice.isEmpty ? nil : slice.reduce(0, +) / slice.count
        }
    }
}

/// SplitMix64 seeded from a string (FNV-1a), so a day's Aura is the same on every reload and device.
struct SeededRandom {
    private var state: UInt64

    init(seed: String) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        state = hash
    }

    /// A value in 0..<1.
    mutating func next() -> Double {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
