import AVFoundation
import SwiftUI
import UIKit

enum CameraAccess: Sendable, Hashable {
    case notAsked
    case allowed
    /// The person said no: only Settings can change it.
    case denied
    /// Screen Time or a company profile forbids the camera.
    case restricted
    /// The simulator, or a broken camera.
    case noCamera
}

protocol CameraAccessing: Sendable {
    var access: CameraAccess { get }
    /// Shows the system question if it was not answered yet. Call it when the person opens the scanner or the camera, not at launch.
    func request() async -> CameraAccess
}

struct Camera: CameraAccessing {
    var access: CameraAccess {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return AVCaptureDevice.default(for: .video) == nil ? .noCamera : .notAsked
        case .authorized: return AVCaptureDevice.default(for: .video) == nil ? .noCamera : .allowed
        @unknown default: return .denied
        }
    }
    func request() async -> CameraAccess {
        if access == .notAsked { _ = await AVCaptureDevice.requestAccess(for: .video) }
        return access
    }
}

/// For previews and tests.
struct CameraStandIn: CameraAccessing {
    var access: CameraAccess = .allowed
    func request() async -> CameraAccess { access }
}

/// The lamp of the back camera. DataScannerViewController has no switch of its own; setting the device while its session runs works,
/// but Apple does not promise it: after `set` show what came back, not what was asked for.
enum Torch {
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video).map { $0.hasTorch && $0.isTorchAvailable } ?? false }
    /// Returns whether the lamp is on now.
    @discardableResult static func set(_ on: Bool) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch, (try? device.lockForConfiguration()) != nil else { return false }
        defer { device.unlockForConfiguration() }
        device.torchMode = on && device.isTorchAvailable ? .on : .off
        return device.torchMode == .on
    }
}

/// Instead of the scanner or the camera when it cannot be used. `fallback` is the way around: typing the digits, choosing a photo.
struct CameraUnavailableView<Fallback: View>: View {
    let access: CameraAccess
    /// A drawing of the asset catalog in place of the symbol.
    var picture: String?
    @ViewBuilder var fallback: Fallback
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("The camera is unavailable")
            } icon: {
                if let picture {
                    Image(decorative: picture).resizable().scaledToFit().frame(width: 96, height: 96)
                } else {
                    Image(systemName: "camera")
                }
            }
        } description: {
            switch access {
            case .denied: Text("nutri has no access to the camera. You can allow it in Settings.")
            case .restricted: Text("The camera is turned off by Screen Time or by a profile on this iPhone.")
            case .notAsked, .allowed, .noCamera: Text("The camera cannot be used right now.")
            }
        } actions: {
            if access == .denied { Button("Open Settings") { openURL(SystemLinks.appSettings) } }
            fallback
        }
    }
}

/// Places outside the app the person is sent to.
enum SystemLinks {
    /// The page of nutri in Settings: camera, notifications, language.
    static let appSettings = URL(string: UIApplication.openSettingsURLString)!
    static let notificationSettings = URL(string: UIApplication.openNotificationSettingsURLString)!
    /// The Health app. The scheme is not documented by Apple: if it stops working, show the way in words (Health > profile picture > Apps > nutri).
    static let healthApp = URL(string: "x-apple-health://")!
}
