import Foundation

extension WallpaperArtwork {
    var motionRegions: [ArtworkMotionRegion] { Self.regions[self] ?? [] }

    // Centers and extents are normalized to each bundled widescreen image.
    private static let regions: [Self: [ArtworkMotionRegion]] = [
        .cloudRibbons: [
            .cloud(at: .init(0.47, 0.10), reach: .init(0.60, 0.19), drift: 0.035, stagger: 0.2),
            .cloud(at: .init(0.33, 0.36), reach: .init(0.43, 0.23), drift: 0.032, stagger: 1.4),
            .cloud(at: .init(0.67, 0.64), reach: .init(0.55, 0.22), drift: 0.039, stagger: 0.7),
            .cloud(at: .init(0.63, 0.87), reach: .init(0.58, 0.24), drift: 0.031, stagger: 2.4)
        ],
        .sunlitMeadow: [
            .cloud(at: .init(0.51, 0.14), reach: .init(0.28, 0.205), drift: 0.029, stagger: 0.3, mask: .sky),
            .cloud(at: .init(0.23, 0.49), reach: .init(0.19, 0.22), drift: 0.032, stagger: 0.7, mask: .sky),
            .cloud(at: .init(0.71, 0.52), reach: .init(0.15, 0.24), drift: 0.023, stagger: 1.4),
            .cloud(at: .init(0.87, 0.31), reach: .init(0.17, 0.12), drift: 0.028, stagger: 1.9, mask: .sky),
            .cloud(at: .init(0.91, 0.60), reach: .init(0.14, 0.155), drift: 0.026, stagger: 0.6, mask: .sky)
        ],
        .forestCitadel: [
            .cloud(at: .init(0.094, 0.38), reach: .init(0.119, 0.143), drift: 0.024, stagger: 0.8, mask: .sky),
            .cloud(at: .init(0.369, 0.447), reach: .init(0.060, 0.084), drift: 0.018, stagger: 1.6, mask: .sky),
            .cloud(at: .init(0.617, 0.446), reach: .init(0.065, 0.102), drift: 0.019, stagger: 0.9, mask: .sky),
            .cloud(at: .init(0.931, 0.406), reach: .init(0.10, 0.139), drift: 0.023, stagger: 0.4, mask: .sky)
        ],
        .starlitCauseway: [
            .cloud(at: .init(0.183, 0.580), reach: .init(0.237, 0.11), drift: 0.019, stagger: 0.3, mask: .inkCloud),
            .cloud(at: .init(0.805, 0.591), reach: .init(0.237, 0.11), drift: 0.019, stagger: 0.8, mask: .inkCloud),
            .cloud(at: .init(0.298, 0.704), reach: .init(0.160, 0.131), drift: 0.023, stagger: 1.5, mask: .inkCloud),
            .cloud(at: .init(0.721, 0.715), reach: .init(0.167, 0.137), drift: 0.023, stagger: 0.9, mask: .inkCloud),
            .cloud(at: .init(0.154, 0.895), reach: .init(0.255, 0.187), drift: 0.024, stagger: 0.5, mask: .inkCloud),
            .cloud(at: .init(0.845, 0.902), reach: .init(0.259, 0.189), drift: 0.023, stagger: 2.3, mask: .inkCloud)
        ],
        .liquidChrome: [
            // Animate the open cloudbanks below the chrome silhouettes.
            .cloud(at: .init(0.165, 0.858), reach: .init(0.235, 0.135), drift: 0.034, stagger: 0.55),
            .cloud(at: .init(0.822, 0.874), reach: .init(0.240, 0.128), drift: 0.033, stagger: 0.2)
        ],
        .glassMeadow: [
            .cloud(at: .init(0.26, 0.313), reach: .init(0.139, 0.103), drift: 0.026, stagger: 1.3, mask: .sky),
            .cloud(at: .init(0.671, 0.342), reach: .init(0.332, 0.122), drift: 0.032, stagger: 0.4, mask: .sky),
            // Include the reflected image directly below each bubble on the water.
            .bubble(at: .init(0.506, 0.658), reach: .init(0.105, 0.221), drift: .init(0.009, 0.025), stagger: 0.4),
            .bubble(at: .init(0.332, 0.612), reach: .init(0.055, 0.128), drift: .init(0.010, 0.021), stagger: 1.4),
            .bubble(at: .init(0.408, 0.850), reach: .init(0.060, 0.122), drift: .init(0.012, 0.027), stagger: 2.3),
            .bubble(at: .init(0.613, 0.560), reach: .init(0.032, 0.073), drift: .init(0.005, 0.016), stagger: 2.7)
        ],
        .glassStars: [
            .bubble(at: .init(0.073, 0.301), reach: .init(0.072, 0.132), drift: .init(0.014, 0.027), stagger: 0.3),
            .bubble(at: .init(0.667, 0.323), reach: .init(0.085, 0.141), drift: .init(0.010, 0.028), stagger: 1.2),
            .bubble(at: .init(0.922, 0.261), reach: .init(0.069, 0.124), drift: .init(0.012, 0.030), stagger: 2.3),
            .bubble(at: .init(0.399, 0.663), reach: .init(0.062, 0.108), drift: .init(0.013, 0.026), stagger: 1.6),
            .bubble(at: .init(0.075, 0.878), reach: .init(0.053, 0.096), drift: .init(0.010, 0.024), stagger: 2.1),
            .bubble(at: .init(0.923, 0.745), reach: .init(0.080, 0.139), drift: .init(0.009, 0.026), stagger: 0.8)
        ]
    ]
}

struct ArtworkMotionRegion {
    enum Mask: UInt32 {
        case none
        case sky
        case inkCloud
    }

    let center: SIMD2<Float>
    let reach: SIMD2<Float>
    let travel: SIMD2<Float>
    let cycles: Float
    let stagger: Float
    let core: Float
    let mask: Mask

    static func cloud(at center: SIMD2<Float>, reach: SIMD2<Float>, drift: Float,
                      stagger: Float, mask: Mask = .none) -> Self {
        Self(center: center, reach: reach, travel: SIMD2(drift, drift * 0.15),
             cycles: 2, stagger: stagger, core: 0.29, mask: mask)
    }

    static func bubble(at center: SIMD2<Float>, reach: SIMD2<Float>, drift: SIMD2<Float>, stagger: Float) -> Self {
        Self(center: center, reach: reach, travel: drift, cycles: 3, stagger: stagger,
             core: 0.67, mask: .none)
    }

    func warp(phase: Float, strength: Float) -> ArtworkWarp {
        let angle = phase * cycles + stagger
        let sway = sin(angle) - sin(stagger)
        let lift = cos(stagger) - cos(angle)
        // Start each loop at the original framing.
        let shift = SIMD2(sway, lift) * travel * (0.60 * strength)
        return ArtworkWarp(center: center, inverseReach: SIMD2(1 / reach.x, 1 / reach.y),
                           shift: shift, coreSquared: core * core, mask: mask.rawValue)
    }
}

// Match ArtworkWarp in ArtworkMotion.metal.
struct ArtworkWarp: Equatable {
    let center: SIMD2<Float>
    let inverseReach: SIMD2<Float>
    let shift: SIMD2<Float>
    let coreSquared: Float
    let mask: UInt32

    static let empty = Self(center: .zero, inverseReach: .zero, shift: .zero, coreSquared: 0, mask: 0)
}
