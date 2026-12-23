import Foundation
import simd

/// A named part of the model. Its children move with it.
struct Part: Sendable {
    var name: String
    var position: SIMD3<Float> = .zero
    /// Rotation about the vertical axis, in degrees.
    var turn: Float = 0
    var mesh: SurfaceMesh?
    var material: Material?
    var children: [Part] = []
}

/// A UsdPreviewSurface material. Colours are given in sRGB.
struct Material: Sendable {
    var name: String
    var color: SIMD3<Float>
    var roughness: Float
    var metallic: Float = 0
    var clearcoat: Float = 0
    var opacity: Float = 1
    var glow: SIMD3<Float> = .zero
}

/// Writes a part tree as USD text.
struct USDWriter {
    private var text = ""
    private var materials: [String: Material] = [:]

    static func write(_ root: Part, to url: URL) throws {
        var writer = USDWriter()
        writer.text = """
            #usda 1.0
            (
                defaultPrim = "\(root.name)"
                metersPerUnit = 1
                upAxis = "Y"
            )


            """
        writer.add(root, rootName: root.name, depth: 0)
        try writer.text.write(to: url, atomically: true, encoding: .utf8)
    }

    private mutating func add(_ part: Part, rootName: String, depth: Int) {
        let pad = String(repeating: "    ", count: depth), inner = pad + "    "
        let type = part.mesh == nil ? "Xform" : "Mesh"
        var metadata: [String] = []
        if depth == 0 { metadata.append("kind = \"component\"") }
        if part.material != nil { metadata.append("prepend apiSchemas = [\"MaterialBindingAPI\"]") }
        text += "\(pad)def \(type) \"\(part.name)\""
        text += metadata.isEmpty ? "\n" : " (\n" + metadata.map { "\(inner)\($0)\n" }.joined() + "\(pad))\n"
        text += "\(pad){\n"

        var operations: [String] = []
        if part.position != .zero {
            text += "\(inner)double3 xformOp:translate = \(tuple(part.position))\n"
            operations.append("\"xformOp:translate\"")
        }
        if part.turn != 0 {
            text += "\(inner)float xformOp:rotateY = \(part.turn)\n"
            operations.append("\"xformOp:rotateY\"")
        }
        if !operations.isEmpty {
            text += "\(inner)uniform token[] xformOpOrder = [\(operations.joined(separator: ", "))]\n"
        }

        if let mesh = part.mesh {
            let low = mesh.positions.reduce(mesh.positions[0]) { simd_min($0, $1) }
            let high = mesh.positions.reduce(mesh.positions[0]) { simd_max($0, $1) }
            text += "\(inner)uniform token subdivisionScheme = \"none\"\n"
            text += "\(inner)uniform token orientation = \"rightHanded\"\n"
            text += "\(inner)float3[] extent = [\(tuple(low)), \(tuple(high))]\n"
            text += "\(inner)point3f[] points = [\(mesh.positions.map(tuple).joined(separator: ", "))]\n"
            text += "\(inner)normal3f[] normals = [\(mesh.normals.map(tuple).joined(separator: ", "))] (\n"
            text += "\(inner)    interpolation = \"vertex\"\n\(inner))\n"
            let counts = [String](repeating: "3", count: mesh.indices.count / 3)
            text += "\(inner)int[] faceVertexCounts = [\(counts.joined(separator: ", "))]\n"
            text += "\(inner)int[] faceVertexIndices = [\(mesh.indices.map(String.init).joined(separator: ", "))]\n"
        }
        if let material = part.material {
            materials[material.name] = material
            text += "\(inner)rel material:binding = </\(rootName)/Materials/\(material.name)>\n"
        }
        for child in part.children { add(child, rootName: rootName, depth: depth + 1) }
        if depth == 0 { addMaterials(rootName: rootName) }
        text += "\(pad)}\n"
    }

    private mutating func addMaterials(rootName: String) {
        text += "    def Scope \"Materials\"\n    {\n"
        for (name, m) in materials.sorted(by: { $0.key < $1.key }) {
            text += """
                        def Material "\(name)"
                        {
                            token outputs:surface.connect = </\(rootName)/Materials/\(name)/Surface.outputs:surface>
                            def Shader "Surface"
                            {
                                uniform token info:id = "UsdPreviewSurface"
                                color3f inputs:diffuseColor = \(tuple(linear(m.color)))
                                color3f inputs:emissiveColor = \(tuple(linear(m.glow)))
                                float inputs:roughness = \(m.roughness)
                                float inputs:metallic = \(m.metallic)
                                float inputs:clearcoat = \(m.clearcoat)
                                float inputs:clearcoatRoughness = 0.05
                                float inputs:opacity = \(m.opacity)
                                token outputs:surface
                            }
                        }

                """
        }
        text += "    }\n"
    }

    private func linear(_ c: SIMD3<Float>) -> SIMD3<Float> {
        [pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2)]
    }

    private func tuple(_ v: SIMD3<Float>) -> String {
        func short(_ value: Float) -> String { String((value * 100_000).rounded() / 100_000) }
        return "(\(short(v.x)), \(short(v.y)), \(short(v.z)))"
    }
}
