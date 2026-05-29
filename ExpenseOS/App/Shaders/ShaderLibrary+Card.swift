import SwiftUI

/// Typed wrappers for the CardMaterial.metal stitchable shaders.
///
/// Each function maps to a `[[ stitchable ]]` Metal function of the same name.
/// Use with SwiftUI's `.visualEffect { content, proxy in content.colorEffect(...) }`.
enum CardShaders {
    static func holographic(size: CGSize, time: Float) -> Shader {
        ShaderLibrary.cardHolographic(
            .float2(Float(size.width), Float(size.height)),
            .float(time)
        )
    }

    static func metallic(size: CGSize, time: Float) -> Shader {
        ShaderLibrary.cardMetallic(
            .float2(Float(size.width), Float(size.height)),
            .float(time)
        )
    }

    static func brushed(size: CGSize, time: Float) -> Shader {
        ShaderLibrary.cardBrushed(
            .float2(Float(size.width), Float(size.height)),
            .float(time)
        )
    }
}
