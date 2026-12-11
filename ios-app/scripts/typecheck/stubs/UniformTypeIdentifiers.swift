// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
public struct UTType: Sendable { public static var jpeg: UTType { UTType() }; public var identifier: String { "" } }
