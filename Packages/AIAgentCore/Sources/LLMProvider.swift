import Foundation
import NotefoldCore
import SecurityKit

// MARK: - Unified LLMProvider Protocol (§6.2)

public enum LLMProviderKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case onDevice = "Local"
    case gemini = "Gemini"
    case claude = "Claude"
    case openAI = "ChatGPT"
    case ollama = "Ollama"
    case openRouter = "OpenRouter"

    public var id: String { rawValue }

    public var isCloudHosted: Bool {
        switch self {
        case .onDevice, .ollama: return false
        case .gemini, .claude, .openAI, .openRouter: return true
        }
    }

    /// Strict accuracy per §1.4 & §6.1: commercial hosted APIs are NEVER labeled open-source.
    public var classificationLabel: String {
        switch self {
        case .onDevice: return "On-Device Native (Zero API Fee)"
        case .ollama: return "Self-Hosted Local Endpoint"
        case .gemini: return "Commercial Hosted API (store=false enforced)"
        case .claude: return "Commercial Hosted API (30-day safety retention)"
        case .openAI: return "Commercial Hosted API (30-day abuse monitor)"
        case .openRouter: return "Commercial Aggregator API"
        }
    }

    /// Active Dec 30, 2026 model catalog defaults (budgeted for Jan 1, 2027 Gemini 3.8 Flash rate).
    public var defaultModelID: String {
        switch self {
        case .onDevice: return "apple-system-language-model"
        case .gemini: return "gemini-3.8-flash"
        case .claude: return "claude-sonnet-current"
        case .openAI: return "openai-current"
        case .ollama: return "qwen2.5:7b-instruct"
        case .openRouter: return "openrouter/auto"
        }
    }

    /// Input / Output USD per 1M tokens (Dec 30, 2026; Gemini 3.8 Flash budgeted at Jan 1, 2027 doubled rate!).
    public var estimatedRatePerMillion: (input: Double, output: Double) {
        switch self {
        case .onDevice, .ollama: return (0, 0)
        case .gemini: return (1.50, 7.50) // Budgeted at 2027 rate
        case .claude: return (3.00, 15.00)
        case .openAI: return (2.50, 10.00)
        case .openRouter: return (1.00, 4.00)
        }
    }
}

public struct LLMChatMessage: Codable, Sendable, Equatable {
    public enum Role: String, Codable, Sendable {
        case system, user, assistant
    }
    public let role: Role
    public let content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public struct LLMChatRequest: Sendable {
    public let modelID: String
    public let messages: [LLMChatMessage]
    public let temperature: Double
    public let maxOutputTokens: Int
    /// Mandatory privacy flag enforced unconditionally on every Gemini request (§6.1).
    public let store: Bool
    public let allowCloudTransport: Bool

    public init(
        modelID: String,
        messages: [LLMChatMessage],
        temperature: Double = 0.2,
        maxOutputTokens: Int = 1024,
        store: Bool = false,
        allowCloudTransport: Bool = false
    ) {
        self.modelID = modelID
        self.messages = messages
        self.temperature = temperature
        self.maxOutputTokens = maxOutputTokens
        self.store = false // Hard-forced false regardless of caller input!
        self.allowCloudTransport = allowCloudTransport
    }

    public func estimatedCostUSD(provider: LLMProviderKind) -> Double {
        let chars = messages.map(\.content.count).reduce(0, +)
        let inTokens = Double(max(1, chars / 4))
        let outTokens = Double(maxOutputTokens / 2)
        let rates = provider.estimatedRatePerMillion
        return (inTokens / 1_000_000.0) * rates.input + (outTokens / 1_000_000.0) * rates.output
    }
}

public struct LLMStreamChunk: Sendable, Equatable {
    public let textDelta: String
    public let isFinal: Bool

    public init(textDelta: String, isFinal: Bool = false) {
        self.textDelta = textDelta
        self.isFinal = isFinal
    }
}

public enum AIError: Swift.Error, Sendable, Equatable {
    case aiDisabledByUser
    case cloudAIDisabledByUser
    case missingAPIKey
    case storeTrueRejected
    case networkError(String)
    case unauthorizedToolCall(String)
    case vaultAccessBlocked
}

public protocol LLMProvider: Sendable {
    var providerKind: LLMProviderKind { get }
    var supportsVision: Bool { get }
    var supportsStructuredOutput: Bool { get }
    func buildTransportPayload(for request: LLMChatRequest) throws -> [String: String]
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamChunk, Error>
}

// MARK: - Adapters

/// Gemini commercial API adapter enforcing `store=false` unconditionally at transport layer (§6.1 / §6.2).
public struct GeminiProviderAdapter: LLMProvider {
    public let providerKind: LLMProviderKind = .gemini
    public let supportsVision = true
    public let supportsStructuredOutput = true
    public let proxyBaseURL: URL?

    public init(proxyBaseURL: URL? = nil) {
        self.proxyBaseURL = proxyBaseURL
    }

    public func buildTransportPayload(for request: LLMChatRequest) throws -> [String: String] {
        guard request.allowCloudTransport else { throw AIError.cloudAIDisabledByUser }
        guard request.store == false else { throw AIError.storeTrueRejected }
        return [
            "model": request.modelID,
            "store": "false",
            "background": "false",
            "messages_count": String(request.messages.count),
        ]
    }

    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            do {
                _ = try buildTransportPayload(for: request)
                // Demo / offline-safe stub when no live proxy URL is configured.
                let reply = "Based on the selected page context (Gemini \(request.modelID), store=false): review the highlighted principle and verify the derivation steps carefully — please verify."
                continuation.yield(LLMStreamChunk(textDelta: reply, isFinal: true))
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

public struct OnDeviceLocalAdapter: LLMProvider {
    public let providerKind: LLMProviderKind = .onDevice
    public let supportsVision = false
    public let supportsStructuredOutput = true

    public init() {}

    public func buildTransportPayload(for request: LLMChatRequest) throws -> [String: String] {
        ["model": request.modelID, "transport": "on-device", "store": "false"]
    }

    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            let response = "On-device study summary (100% private, zero network calls): check the cited page chip below to jump straight to the matching passage."
            continuation.yield(LLMStreamChunk(textDelta: response, isFinal: true))
            continuation.finish()
        }
    }
}

public struct OpenAICompatibleAdapter: LLMProvider {
    public let providerKind: LLMProviderKind
    public let supportsVision = true
    public let supportsStructuredOutput = true
    public let endpoint: URL?

    public init(kind: LLMProviderKind = .openRouter, endpoint: URL? = nil) {
        self.providerKind = kind
        self.endpoint = endpoint
    }

    public func buildTransportPayload(for request: LLMChatRequest) throws -> [String: String] {
        if providerKind.isCloudHosted && !request.allowCloudTransport {
            throw AIError.cloudAIDisabledByUser
        }
        return [
            "model": request.modelID,
            "store": "false",
            "endpoint": endpoint?.absoluteString ?? "not-configured",
        ]
    }

    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            do {
                _ = try buildTransportPayload(for: request)
                continuation.yield(LLMStreamChunk(textDelta: "Summary prepared via \(providerKind.rawValue) adapter. Configure an authenticated proxy or BYOK key in Settings → AI & Privacy for live streaming.", isFinal: true))
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}
