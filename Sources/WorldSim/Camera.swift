import Foundation
import simd
import CoreGraphics
import QuartzCore

struct CameraFrame {
    var viewProj: simd_float4x4
    var camPos: SIMD4<Float>
    var camRight: SIMD4<Float>
    var camUp: SIMD4<Float>
    var camForward: SIMD4<Float>
    var tanHalfFov: Float
    var aspect: Float
    var planetRadiusNDC: Float
    var cameraDistance: Float
}

/// Orbit camera with smooth damping, drag inertia, zoom and spherical picking.
struct OrbitCamera {
    static let fovYDegrees: Float = 36.0
    static let minDistance: Float = 1.38
    static let maxDistance: Float = 8.50
    static let pitchLimit: Float = 1.42

    // Current (smoothed) state, used for rendering and picking.
    var yaw: Float = 0.0
    var pitch: Float = 0.17
    var distance: Float = 4.05

    // Target state, driven by input.
    var targetYaw: Float = 0.0
    var targetPitch: Float = 0.17
    var targetDistance: Float = 4.05

    private(set) var dragging = false
    private var velYaw: Float = 0
    private var velPitch: Float = 0
    private var dragVelYaw: Float = 0
    private var dragVelPitch: Float = 0
    private var lastDragTime: CFTimeInterval = 0
    private var dragDeltaYaw: Float = 0
    private var dragDeltaPitch: Float = 0

    var tanHalfFov: Float { tanf(OrbitCamera.fovYDegrees * .pi / 360.0) }

    mutating func beginDrag() {
        dragging = true
        velYaw = 0
        velPitch = 0
        dragVelYaw = 0
        dragVelPitch = 0
        dragDeltaYaw = 0
        dragDeltaPitch = 0
        lastDragTime = CACurrentMediaTime()
    }

    mutating func orbit(dx: Float, dy: Float, timestamp: CFTimeInterval) {
        // Drag speed follows the zoom level so the surface keeps up with the
        // pointer: zoomed in (close to the globe) a pixel of drag rotates the
        // globe much less than when it is seen whole; at the default distance
        // (4.05) the sensitivity is the original 0.0052 rad/px.
        let zoomScale = clampf((distance - 0.95) / (4.05 - 0.95), 0.10, 2.2)
        let sensitivity: Float = 0.0052 * zoomScale
        let dYaw = -dx * sensitivity
        // "Grab the globe": pointer motion drags the surface with it.
        let dPitch = -dy * sensitivity
        targetYaw += dYaw
        targetPitch = clampf(targetPitch + dPitch, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
        let dt = Float(max(timestamp - lastDragTime, 1.0 / 240.0))
        if dt < 0.06 {
            let instYaw = dYaw / dt
            let instPitch = dPitch / dt
            dragVelYaw = dragVelYaw * 0.55 + instYaw * 0.45
            dragVelPitch = dragVelPitch * 0.55 + instPitch * 0.45
        } else {
            dragVelYaw = 0
            dragVelPitch = 0
        }
        dragDeltaYaw += dYaw
        dragDeltaPitch += dPitch
        lastDragTime = timestamp
    }

    mutating func endDrag(timestamp: CFTimeInterval) {
        dragging = false
        if timestamp - lastDragTime < 0.07 {
            velYaw = clampf(dragVelYaw * 0.55, -4.2, 4.2)
            velPitch = clampf(dragVelPitch * 0.55, -3.0, 3.0)
        } else {
            velYaw = 0
            velPitch = 0
        }
        dragVelYaw = 0
        dragVelPitch = 0
    }

    mutating func zoom(by factor: Float) {
        targetDistance = clampf(targetDistance * factor, OrbitCamera.minDistance, OrbitCamera.maxDistance)
    }

    mutating func nudge(dt: Float, yawInput: Float, pitchInput: Float, zoomInput: Float) {
        let rate: Float = 1.85
        targetYaw += yawInput * rate * dt
        targetPitch = clampf(targetPitch + pitchInput * rate * 0.82 * dt, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
        if zoomInput != 0 {
            targetDistance = clampf(targetDistance * expf(-zoomInput * 1.6 * dt), OrbitCamera.minDistance, OrbitCamera.maxDistance)
        }
    }

    mutating func reset() {
        targetYaw = 0.0
        targetPitch = 0.17
        targetDistance = 4.05
        velYaw = 0
        velPitch = 0
    }

    /// Smoothly centres the given geographic point without changing zoom.
    mutating func lookAt(latDeg: Double, lonDeg: Double) {
        let lonRad = Float(lonDeg) * .pi / 180.0
        let latRad = clampf(Float(latDeg) * .pi / 180.0, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
        var target = lonRad
        while target - yaw > .pi { target -= 2 * .pi }
        while target - yaw < -.pi { target += 2 * .pi }
        targetYaw = target
        targetPitch = latRad
        velYaw = 0
        velPitch = 0
        dragVelYaw = 0
        dragVelPitch = 0
    }

    func snapshot() -> CameraSnapshot {
        CameraSnapshot(yaw: yaw, pitch: pitch, distance: distance, targetYaw: targetYaw, targetPitch: targetPitch, targetDistance: targetDistance)
    }

    mutating func restore(_ s: CameraSnapshot) {
        yaw = s.yaw
        pitch = clampf(s.pitch, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
        distance = clampf(s.distance, OrbitCamera.minDistance, OrbitCamera.maxDistance)
        targetYaw = s.targetYaw
        targetPitch = clampf(s.targetPitch, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
        targetDistance = clampf(s.targetDistance, OrbitCamera.minDistance, OrbitCamera.maxDistance)
        velYaw = 0
        velPitch = 0
        dragVelYaw = 0
        dragVelPitch = 0
        dragging = false
    }

    mutating func update(dt: Float) {
        let step = min(max(dt, 0), 1.0 / 20.0)
        if !dragging {
            targetYaw += velYaw * step
            targetPitch = clampf(targetPitch + velPitch * step, -OrbitCamera.pitchLimit, OrbitCamera.pitchLimit)
            let decay = expf(-step * 4.4)
            velYaw *= decay
            velPitch *= decay
        }
        let k = 1.0 - expf(-step * 24.0)
        yaw += (targetYaw - yaw) * k
        pitch += (targetPitch - pitch) * k
        distance += (targetDistance - distance) * (1.0 - expf(-step * 14.0))
        if abs(targetYaw - yaw) < 0.00002 { yaw = targetYaw }
        if abs(targetPitch - pitch) < 0.00002 { pitch = targetPitch }
        if abs(targetDistance - distance) < 0.00002 { distance = targetDistance }
    }

    private var cameraPosition: SIMD3<Float> {
        let cp = cosf(pitch)
        return SIMD3<Float>(distance * cp * sinf(yaw), distance * sinf(pitch), distance * cp * cosf(yaw))
    }

    func frame(aspect: Float) -> CameraFrame {
        let eye = cameraPosition
        let forward = normalize(-eye)
        let right = normalize(cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = cross(right, forward)
        let view = OrbitCamera.lookAt(eye: eye, target: SIMD3<Float>(0, 0, 0), up: SIMD3<Float>(0, 1, 0))
        let proj = OrbitCamera.perspective(
            fovY: OrbitCamera.fovYDegrees * .pi / 180.0,
            aspect: max(aspect, 0.01),
            near: 0.05,
            far: 120.0
        )
        let radiusN = (1.0 / sqrtf(max(distance * distance - 1.0, 0.0001))) / tanHalfFov
        return CameraFrame(
            viewProj: proj * view,
            camPos: SIMD4<Float>(eye.x, eye.y, eye.z, 1),
            camRight: SIMD4<Float>(right.x, right.y, right.z, 0),
            camUp: SIMD4<Float>(up.x, up.y, up.z, 0),
            camForward: SIMD4<Float>(forward.x, forward.y, forward.z, 0),
            tanHalfFov: tanHalfFov,
            aspect: aspect,
            planetRadiusNDC: radiusN,
            cameraDistance: distance
        )
    }

    /// Returns the geographic point under a mouse click, or nil if the click missed the globe.
    func pick(point: CGPoint, viewSize: CGSize) -> (lat: Double, lon: Double)? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        let aspect = Float(viewSize.width / viewSize.height)
        let eye = cameraPosition
        let forward = normalize(-eye)
        let right = normalize(cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = cross(right, forward)
        let nx = Float(point.x / viewSize.width) * 2.0 - 1.0
        let ny = Float(point.y / viewSize.height) * 2.0 - 1.0
        let dir = normalize(forward + right * (nx * aspect * tanHalfFov) + up * (ny * tanHalfFov))
        let b = dot(eye, dir)
        let c = dot(eye, eye) - 1.0
        let disc = b * b - c
        guard disc >= 0 else { return nil }
        let t = -b - sqrtf(disc)
        guard t > 0 else { return nil }
        let hit = eye + dir * t
        let lat = asinf(clampf(hit.y, -1, 1)) * 180.0 / .pi
        let lon = atan2f(hit.x, hit.z) * 180.0 / .pi
        return (Double(lat), Double(lon))
    }

    static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let f = normalize(target - eye)
        let s = normalize(cross(f, up))
        let u = cross(s, f)
        return simd_float4x4(columns: (
            SIMD4<Float>(s.x, u.x, -f.x, 0),
            SIMD4<Float>(s.y, u.y, -f.y, 0),
            SIMD4<Float>(s.z, u.z, -f.z, 0),
            SIMD4<Float>(-dot(s, eye), -dot(u, eye), dot(f, eye), 1)
        ))
    }

    static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let ys = 1.0 / tanf(fovY * 0.5)
        let xs = ys / aspect
        let zs = far / (near - far)
        return simd_float4x4(columns: (
            SIMD4<Float>(xs, 0, 0, 0),
            SIMD4<Float>(0, ys, 0, 0),
            SIMD4<Float>(0, 0, zs, -1),
            SIMD4<Float>(0, 0, zs * near, 0)
        ))
    }
}
