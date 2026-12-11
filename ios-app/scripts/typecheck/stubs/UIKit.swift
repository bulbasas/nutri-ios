// UIKit for scripts/typecheck/check.sh: declarations without behaviour, only what nutri uses. See SwiftUI.swift for how to add to it.
@_exported import CoreGraphics
@_exported import FoundationExtras
@MainActor open class UIResponder: NSObject { public nonisolated override init() { super.init() } }
@MainActor open class UIView: UIResponder {
    open var window: UIWindow? { nil }
    open var isUserInteractionEnabled: Bool { get { true } set {} }
    open var overrideUserInterfaceStyle: UIUserInterfaceStyle { get { .unspecified } set {} }
    open func didMoveToWindow() {}
}
public enum UIUserInterfaceStyle: Int, Sendable { case unspecified, light, dark }
@MainActor open class UIWindow: UIView { public nonisolated override init() { super.init() }; public init(windowScene: UIWindowScene) { super.init() } }
@MainActor open class UIScene: UIResponder { public enum ActivationState: Int, Sendable { case unattached = -1, foregroundActive, foregroundInactive, background }; public var activationState: ActivationState { .background } }
@MainActor open class UIWindowScene: UIScene { public var keyWindow: UIWindow? { nil }; public var windows: [UIWindow] { [] } }
@MainActor open class UIApplication: UIResponder {
    public static let shared = UIApplication()
    public var connectedScenes: Set<UIScene> { [] }
    public nonisolated static let openSettingsURLString = "app-settings:"
    public nonisolated static let openNotificationSettingsURLString = "app-settings:n"
    public var isIdleTimerDisabled: Bool { get { false } set {} }
}
@MainActor open class UIViewController: UIResponder { public nonisolated override init() { super.init() } }
open class UIActivity: NSObject { public struct ActivityType: Hashable, Sendable {} }
@MainActor open class UIActivityViewController: UIViewController {
    public typealias CompletionWithItemsHandler = (UIActivity.ActivityType?, Bool, [Any]?, (any Error)?) -> Void
    public init(activityItems: [Any], applicationActivities: [UIActivity]?) { super.init() }
    public var completionWithItemsHandler: CompletionWithItemsHandler? { get { nil } set {} }
}
open class UIImage: NSObject, @unchecked Sendable {
    public init?(data: Data) { nil }
    public init?(named: String) { nil }
    public var size: CGSize { .zero }
    public func jpegData(compressionQuality: CGFloat) -> Data? { nil }
    public func byPreparingForDisplay() async -> UIImage? { self }
    public func byPreparingThumbnail(ofSize: CGSize) async -> UIImage? { self }
}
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
public enum UIKeyboardType: Int, Sendable { case `default`, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad, emailAddress, decimalPad, twitter, webSearch, asciiCapableNumberPad }
public struct UITextContentType: Hashable, Sendable { public static let emailAddress = UITextContentType(), username = UITextContentType(), password = UITextContentType(), newPassword = UITextContentType(), name = UITextContentType(), oneTimeCode = UITextContentType() }
@MainActor open class UIPasteboard: NSObject { public static let general = UIPasteboard(); public nonisolated override init() { super.init() }; public var string: String? { get { nil } set {} }; public var hasStrings: Bool { false } }
// The text of a field, for selecting it when the field gets the focus.
@MainActor open class UITextPosition: NSObject { public nonisolated override init() { super.init() } }
@MainActor open class UITextRange: NSObject { public nonisolated override init() { super.init() } }
@MainActor open class UIControl: UIView {}
@MainActor open class UITextField: UIControl {
    public nonisolated class var textDidBeginEditingNotification: NSNotification.Name { NSNotification.Name("UITextFieldTextDidBeginEditingNotification") }
    public var beginningOfDocument: UITextPosition { UITextPosition() }
    public var endOfDocument: UITextPosition { UITextPosition() }
    public var selectedTextRange: UITextRange? { get { nil } set {} }
    public func textRange(from: UITextPosition, to: UITextPosition) -> UITextRange? { nil }
}
