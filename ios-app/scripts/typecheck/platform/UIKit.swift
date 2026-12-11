// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import CoreGraphics
@MainActor open class UIResponder: NSObject { public nonisolated override init() { super.init() } }
@MainActor open class UIView: UIResponder {}
@MainActor open class UIWindow: UIView { public nonisolated override init() { super.init() }; public init(windowScene: UIWindowScene) { super.init() } }
@MainActor open class UIScene: UIResponder { public enum ActivationState: Int, Sendable { case unattached = -1, foregroundActive, foregroundInactive, background }; public var activationState: ActivationState { .background } }
@MainActor open class UIWindowScene: UIScene { public var keyWindow: UIWindow? { nil }; public var windows: [UIWindow] { [] } }
@MainActor open class UIApplication: UIResponder {
    public static let shared = UIApplication()
    public var connectedScenes: Set<UIScene> { [] }
    public nonisolated static let openSettingsURLString = "app-settings:"
    public nonisolated static let openNotificationSettingsURLString = "app-settings:n"
}
@MainActor open class UIViewController: UIResponder { public nonisolated override init() { super.init() } }
open class UIImage: NSObject, @unchecked Sendable { public func jpegData(compressionQuality: CGFloat) -> Data? { nil } }
@MainActor public protocol UINavigationControllerDelegate: NSObjectProtocol {}
@MainActor open class UINavigationController: UIViewController {}
@MainActor public protocol UIImagePickerControllerDelegate: NSObjectProtocol {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any])
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController)
}
@MainActor open class UIImagePickerController: UINavigationController {
    public enum SourceType: Int, Sendable { case photoLibrary, camera, savedPhotosAlbum }
    public enum CameraCaptureMode: Int, Sendable { case photo, video }
    public struct InfoKey: Hashable, Sendable { public static let originalImage = InfoKey() }
    open class func isSourceTypeAvailable(_ t: SourceType) -> Bool { false }
    public var sourceType: SourceType = .camera
    public var cameraCaptureMode: CameraCaptureMode = .photo
    public weak var delegate: (any UIImagePickerControllerDelegate & UINavigationControllerDelegate)?
}
