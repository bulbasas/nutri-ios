// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import Foundation
public final class CGImage: @unchecked Sendable { public var width: Int { 0 }; public var height: Int { 0 } }
public final class CGColorSpace {}
public struct CGAffineTransform: Equatable, Sendable { public static let identity = CGAffineTransform() }
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace() }
public enum CGImageAlphaInfo: UInt32 { case none, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly }
public enum CGInterpolationQuality: Int32 { case `default`, none, low, medium, high }
public final class CGContext {
    public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) { nil }
    public var interpolationQuality: CGInterpolationQuality { get { .high } set {} }
    public func draw(_ image: CGImage, in rect: CGRect) {}
    public func makeImage() -> CGImage? { nil }
}
public final class CFString: ExpressibleByStringLiteral, Hashable, @unchecked Sendable {
    public init(stringLiteral: String) {}
    public static func == (a: CFString, b: CFString) -> Bool { a === b }
    public func hash(into h: inout Hasher) {}
}
public final class CFData {}
public final class CFMutableData {}
public final class CFDictionary {}
public typealias CFTypeRef = AnyObject
