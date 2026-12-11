// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import SwiftUI
public protocol Transferable {}
extension Data: Transferable {}
public struct PhotosPickerItem: Sendable { public func loadTransferable<T: Transferable>(type: T.Type) async throws -> T? { nil } }
