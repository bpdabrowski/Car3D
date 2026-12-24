import CoreGraphics
import RealityKit
import simd

/// A fast charger ahead of the car on the driver's side. Its plug hangs in a holder on its side, or
/// is in the car, with a cord that follows it from one to the other.
///
/// `Charger.usdz` is "EV Charger - Generic low poly" by LagzDesign, licensed CC BY 4.0 (credit the
/// author). https://sketchfab.com/3d-models/ev-charger-generic-low-poly-dd82fa534ef44037b840943a9c4f1fa7
/// Its two cords hang coiled at its sides. The one nearest the car is cut away as the app loads:
/// its plug is kept, and `ChargingCord` takes the place of the cord.
@MainActor
struct ChargingStation {
    let entity = Entity()
    private let plug = Entity()
    private let cord: ChargingCord
    private let halo: Halo
    /// Where the plug's tip goes, and the way it turns, in the holder and in the car. The way from
    /// the tip to the cord is +Z.
    private let holder: Transform, socket: Transform

    /// Colour of the electricity: neon, between yellow and green.
    nonisolated static let neon = SIMD3<Double>(0.76, 1, 0.04)

    private static let height: Float = 2
    /// Metres per unit of the original file, in which the charger is 300 tall. The positions of
    /// its parts below are in those units.
    private static let unit = height / 300
    /// Real plugs are a little larger next to the charger than the model's.
    private static let plugScale: Float = 1.3
    /// How far from the car the plug stops before it is pushed in.
    private static let reach: Float = 0.3

    static func load(on car: Car) async throws -> ChargingStation {
        let charger = Entity.standing(try await Entity(named: "Charger", in: .module), extent: height, along: 1)
        return try ChargingStation(charger: charger, car: car)
    }

    private init(charger: Entity, car: Car) throws {
        entity.name = "Charging station"
        car.entity.addChild(entity)
        socket = Transform(matrix: car.chargePort.socket.transformMatrix(relativeTo: entity))
        // Its screen faces out from the driver's side, and one of its cords faces the car.
        charger.position = [1.95, 0, 3.3]
        charger.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        entity.addChild(charger)
        let shadow = try Studio.groundShadow(under: charger.visualBounds(relativeTo: charger).extents)
        charger.addChild(shadow)

        // Middle of the plug's tip, and the way from there to its cord.
        let tip = SIMD3<Float>(58.5, 211.3, -3.86) * Self.unit
        let axis = normalize(SIMD3<Float>(18, -6.5, 0))
        let parts = try Self.cutCord(from: charger)
        // Turn the plug so that it points along -Z, with its tip on the origin.
        let up = SIMD3<Float>(-axis.y, axis.x, 0)
        let turn = simd_quatf(simd_float3x3(rows: [cross(up, axis), up, axis]))
        let model = Entity()
        model.orientation = turn
        model.position = -turn.act(tip) * Self.plugScale
        model.scale = .init(repeating: Self.plugScale)
        parts.forEach { model.addChild($0) }
        plug.name = "Plug"
        plug.addChild(model)
        entity.addChild(plug)
        holder = charger.convert(transform: Transform(rotation: turn.inverse, translation: tip), to: entity)

        // The loop is like that of the cord on the other side of the charger.
        let path: [SIMD3<Float>] = [[61.5, 250.5, -3.4], [74, 150, -4], [68, -40, 100], [70, -40, -120]]
        let points = path.map { [entity] in charger.convert(position: $0 * Self.unit, to: entity) }
        cord = try ChargingCord(outlet: points[0], loop: Array(points[1...]))
        entity.addChild(cord.entity)

        let glare = CGGradient.glow(Self.neon) { 0.35 * exp(-pow($0 / 0.12, 2)) + 0.65 * exp(-$0 / 0.2) }
        let image = try Studio.draw(width: 512, height: 512) { context in
            let centre = CGPoint(x: 256, y: 256)
            context.drawRadialGradient(glare, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 256, options: [])
        }
        halo = Halo(
            try UnlitMaterial.glow(image, strength: 0.9, overEverything: true), size: 1.1, on: car.chargePort.socket,
            at: [0, 0, 0.03], facing: [0, 0, 1])
        update(presence: 0, carried: 0, plugged: 0, flow: 0, elapsed: 0, camera: [0, 1, 9])
    }

    /// Takes the cord off the charger, on the side toward its +X, and returns the parts of the plug.
    private static func cutCord(from charger: Entity) throws -> [Entity] {
        var plug: [Entity] = []
        func hasMesh(_ entity: Entity) -> Bool { entity.components.has(ModelComponent.self) }
        for (name, isPlug) in [("Object_0", 56.7 as Float), ("Object_1", 71.3)].map({ name, start in
            (name, { (p: SIMD3<Float>) in p.x > start && (202...217).contains(p.y) && abs(p.z + 3.4) < 6 })
        }) {
            guard let body = charger.firstDescendant(where: { $0.hasAncestor(named: name) && hasMesh($0) })
            else { throw Car.MissingPart(name: name) }
            guard let part = try body.splitOff(named: "Plug part", in: charger, where: { isPlug($0.centre / unit) })
            else { throw Car.MissingPart(name: "\(name) plug") }
            plug.append(part)
            if name == "Object_1" {
                try body.splitOff(named: "Cord", in: charger) { $0.centre.x / unit > 62 }?.removeFromParent()
            }
        }
        return plug
    }

    /// Everything runs from 0 to 1: `presence` fades the charger in, `carried` takes the plug from its
    /// holder to the car, `plugged` pushes it in, and `flow` turns the electricity up. `camera` is the
    /// camera's position in the world.
    func update(presence: Float, carried: Float, plugged: Float, flow: Float, elapsed: Float, camera: SIMD3<Float>) {
        entity.isEnabled = presence > 0.01
        guard entity.isEnabled else {
            halo.update(brightness: 0, camera: camera)
            return
        }
        if presence < 0.99 {
            entity.components.set(OpacityComponent(opacity: presence))
        } else {
            entity.components.remove(OpacityComponent.self)
        }
        // Straight out of the holder, round in a curve, and straight at the car.
        let back = SIMD3<Float>(0, 0, 1)
        let outOfHolder = holder.rotation.act(back), outOfCar = socket.rotation.act(back)
        let end = socket.translation + outOfCar * (0.009 + (1 - plugged) * Self.reach)
        plug.position = bezier([holder.translation, holder.translation + outOfHolder * 0.5, end + outOfCar * 0.6, end], at: carried)
        plug.orientation = simd_slerp(holder.rotation, socket.rotation, simd_smoothstep(0.05, 0.95, carried))
        let direction = plug.orientation.act(back)
        let arrival = cord.update(
            tail: plug.position + direction * 0.125 * Self.plugScale, direction: direction, carried: carried,
            flow: flow, elapsed: elapsed, camera: entity.convert(position: camera, from: nil))
        halo.update(brightness: flow * (0.45 + 0.55 * arrival), camera: camera)
    }
}
