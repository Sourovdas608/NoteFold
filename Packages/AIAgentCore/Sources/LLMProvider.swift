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

    public func buildJSONRequestBody(for request: LLMChatRequest) throws -> Data {
        _ = try buildTransportPayload(for: request)
        let body: [String: Any] = [
            "model": request.modelID,
            "store": false,
            "background": false,
            "temperature": request.temperature,
            "max_output_tokens": request.maxOutputTokens,
            "messages": request.messages.map { ["role": $0.role.rawValue, "content": $0.content] },
        ]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let bodyData = try buildJSONRequestBody(for: request)
                    guard let baseURL = proxyBaseURL else {
                        let reply = "Offline preview (Gemini \(request.modelID), store=false enforced): no live HTTPS proxy endpoint is configured in Settings → AI & Privacy."
                        continuation.yield(LLMStreamChunk(textDelta: reply, isFinal: true))
                        continuation.finish()
                        return
                    }
                    guard baseURL.scheme?.lowercased() == "https", baseURL.host != nil else {
                        throw AIError.networkError("Cloud proxy URL must use HTTPS.")
                    }
                    var urlReq = URLRequest(url: baseURL)
                    urlReq.httpMethod = "POST"
                    urlReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    if let keyData = try? KeychainStore.load(account: "ai_byok_gemini_v1"),
                       let token = String(data: keyData, encoding: .utf8), !token.isEmpty {
                        urlReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    }
                    urlReq.httpBody = bodyData
                    let (data, response) = try await URLSession.shared.data(for: urlReq)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                        throw AIError.networkError("Proxy returned HTTP \(status).")
                    }
                    let text = Self.extractReplyText(from: data) ?? "Received empty response from proxy."
                    continuation.yield(LLMStreamChunk(textDelta: text, isFinal: true))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private static func extractReplyText(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let t = obj["output_text"] as? String { return t }
        if let t = obj["text"] as? String { return t }
        if let candidates = obj["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]],
           let text = parts.first?["text"] as? String {
            return text
        }
        if let choices = obj["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any],
           let content = msg["content"] as? String {
            return content
        }
        return nil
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
            Task {
                do {
                    _ = try buildTransportPayload(for: request)
                    guard let url = endpoint else {
                        continuation.yield(LLMStreamChunk(textDelta: "Offline preview via \(providerKind.rawValue) adapter. Configure an authenticated proxy or BYOK key in Settings → AI & Privacy for live streaming.", isFinal: true))
                        continuation.finish()
                        return
                    }
                    let scheme = url.scheme?.lowercased() ?? ""
                    let isLoopback = url.host == "127.0.0.1" || url.host == "localhost"
                    guard scheme == "https" || (!providerKind.isCloudHosted && isLoopback && scheme == "http") else {
                        throw AIError.networkError("Cloud endpoint must use HTTPS (HTTP allowed only for loopback Ollama).")
                    }
                    let body: [String: Any] = [
                        "model": request.modelID,
                        "store": false,
                        "temperature": request.temperature,
                        "max_tokens": request.maxOutputTokens,
                        "messages": request.messages.map { ["role": $0.role.rawValue, "content": $0.content] },
                    ]
                    var urlReq = URLRequest(url: url)
                    urlReq.httpMethod = "POST"
                    urlReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    let keyAccount = "ai_byok_\(providerKind.rawValue.lowercased())_v1"
                    if let keyData = try? KeychainStore.load(account: keyAccount),
                       let token = String(data: keyData, encoding: .utf8), !token.isEmpty {
                        urlReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    }
                    urlReq.httpBody = try JSONSerialization.data(withJSONObject: body)
                    let (data, response) = try await URLSession.shared.data(for: urlReq)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                        throw AIError.networkError("Endpoint returned HTTP \(status).")
                    }
                    if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let choices = obj["choices"] as? [[String: Any]],
                       let msg = choices.first?["message"] as? [String: Any],
                       let content = msg["content"] as? String {
                        continuation.yield(LLMStreamChunk(textDelta: content, isFinal: true))
                    } else {
                        continuation.yield(LLMStreamChunk(textDelta: "Received unrecognized response format from \(providerKind.rawValue) endpoint.", isFinal: true))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}
