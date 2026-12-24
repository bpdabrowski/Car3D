import RealityKit
import UIKit

/// A paint the car comes in. Plain values, so a list of these could just as well come from a server.
public struct PaintColor: Decodable, Hashable, Identifiable, Sendable {
    public let name: String
    /// Six hexadecimal digits, red first.
    public let hex: String
    /// 0 is a solid colour, higher is more metallic.
    public let metallic: Float
    /// Lower is glossier.
    public let roughness: Float

    public var id: String { name }

    public init(name: String, hex: String, metallic: Float, roughness: Float) {
        self.name = name
        self.hex = hex
        self.metallic = metallic
        self.roughness = roughness
    }

    public var uiColor: UIColor {
        let value = UInt32(hex, radix: 16) ?? 0x808080
        func channel(_ shift: UInt32) -> CGFloat { CGFloat((value >> shift) & 0xFF) / 255 }
        return UIColor(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }

    /// The same material in this colour and finish.
    @MainActor
    func applied(to material: PhysicallyBasedMaterial) -> PhysicallyBasedMaterial {
        var paint = material
        paint.baseColor = .init(tint: uiColor)
        paint.metallic = .init(floatLiteral: metallic)
        paint.roughness = .init(floatLiteral: roughness)
        return paint
    }

    // Matched to Ford's Mach-E colours by eye. The model comes in the first.
    public static let cyberOrange = PaintColor(name: "Cyber Orange", hex: "FFA200", metallic: 0.1, roughness: 0.04)
    public static let grabberBlue = PaintColor(name: "Grabber Blue", hex: "0A6FC8", metallic: 0.1, roughness: 0.04)
    public static let rapidRed = PaintColor(name: "Rapid Red", hex: "9E0B1A", metallic: 0.35, roughness: 0.12)
    public static let starWhite = PaintColor(name: "Star White", hex: "E4E4E0", metallic: 0.05, roughness: 0.08)
    public static let icedBlueSilver = PaintColor(name: "Iced Blue Silver", hex: "9DB0BD", metallic: 0.5, roughness: 0.2)
    public static let carbonizedGray = PaintColor(name: "Carbonized Gray", hex: "4A4E52", metallic: 0.5, roughness: 0.2)
    public static let shadowBlack = PaintColor(name: "Shadow Black", hex: "0B0B0D", metallic: 0.1, roughness: 0.05)

    /// For a colour picker.
    public static let all = [cyberOrange, grabberBlue, rapidRed, starWhite, icedBlueSilver, carbonizedGray, shadowBlack]
}
