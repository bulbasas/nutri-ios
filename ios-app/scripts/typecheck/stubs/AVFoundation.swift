// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import CoreGraphics
public struct AVMediaType: Sendable { public static let video = AVMediaType() }
public enum AVAuthorizationStatus: Int, Sendable { case notDetermined, restricted, denied, authorized }
open class AVCaptureDevice: NSObject, @unchecked Sendable {
    public enum TorchMode: Int, Sendable { case off, on, auto }
    open class func `default`(for t: AVMediaType) -> AVCaptureDevice? { nil }
    open class func authorizationStatus(for t: AVMediaType) -> AVAuthorizationStatus { .denied }
    open class func requestAccess(for t: AVMediaType) async -> Bool { false }
    public var hasTorch: Bool { false }
    public var isTorchAvailable: Bool { false }
    public var torchMode: TorchMode = .off
    public func lockForConfiguration() throws {}
    public func unlockForConfiguration() {}
}
