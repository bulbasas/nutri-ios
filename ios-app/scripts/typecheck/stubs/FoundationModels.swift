// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import Foundation
public protocol Generable {}
public final class SystemLanguageModel: Sendable {
    public static let `default` = SystemLanguageModel()
    @frozen public enum Availability: Equatable, Sendable { public enum UnavailableReason: Equatable, Sendable { case deviceNotEligible, appleIntelligenceNotEnabled, modelNotReady }; case available, unavailable(UnavailableReason) }
    public var availability: Availability { .available }
    public func supportsLocale(_ l: Locale = .current) -> Bool { false }
}
public struct GenerationOptions: Sendable { public struct SamplingMode: Sendable { public static var greedy: Self { Self() } }; public init(sampling: SamplingMode?, temperature: Double? = nil, maximumResponseTokens: Int? = nil) {} }
public final class LanguageModelSession: @unchecked Sendable {
    public struct Response<C: Generable> { public let content: C }
    public init(model: SystemLanguageModel = .default, instructions: String? = nil) {}
    public func respond<C: Generable>(to prompt: String, generating type: C.Type = C.self, includeSchemaInPrompt: Bool = true, options: GenerationOptions) async throws -> Response<C> { fatalError() }
}
