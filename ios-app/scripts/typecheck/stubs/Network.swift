// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import Foundation
import Dispatch
public struct NWPath: Sendable { public enum Status: Sendable { case satisfied, unsatisfied, requiresConnection }; public let status: Status }
public final class NWPathMonitor: @unchecked Sendable { public init() {}; public var pathUpdateHandler: (@Sendable (NWPath) -> Void)?; public func start(queue: DispatchQueue) {}; public func cancel() {} }
