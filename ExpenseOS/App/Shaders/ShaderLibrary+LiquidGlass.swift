import SwiftUI

enum LiquidGlassShaders {
    static func liquidGlass(size: CGSize, time: Float = 0, intensity: Float = 1.0) -> Shader {
        ShaderLibrary.liquidGlass(
            .float2(Float(size.width), Float(size.height)),
            .float(time),
            .float(intensity)
        )
    }

    static func frostGrain(size: CGSize, seed: Float = 0) -> Shader {
        ShaderLibrary.frostGrain(
            .float2(Float(size.width), Float(size.height)),
            .float(seed)
        )
    }
}
