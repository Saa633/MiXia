import Foundation

// Suggestions only. A custom gateway and a generic key are both valid.
enum Provider: String, CaseIterable {
    case openAI = "OpenAI"
    case deepSeek = "DeepSeek"
    case anthropic = "Anthropic"
    case gemini = "Google Gemini"
    case openRouter = "OpenRouter"
    case azure = "Azure OpenAI"

    static func named(_ text: String) -> Self? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name == "gemini" { return .gemini }
        if name == "claude" { return .anthropic }
        return allCases.first { $0.rawValue.lowercased() == name }
    }

    var asset: String {
        switch self {
        case .openAI: return "openai"
        case .deepSeek: return "deepseek-color"
        case .anthropic: return "claude-color"
        case .gemini: return "gemini-color"
        case .openRouter: return "openrouter"
        case .azure: return "azure-color"
        }
    }

    enum API: String, CaseIterable {
        case responses = "OpenAI Responses"
        case chat = "OpenAI 兼容"
        case messages = "Anthropic Messages"
        case gemini = "Gemini 原生"
        case custom = "自定义"
    }

    var preferred: API {
        switch self {
        case .openAI, .azure: return .responses
        case .anthropic: return .messages
        case .gemini, .deepSeek, .openRouter: return .chat
        }
    }
    func defaultURL(format: String) -> String? {
        switch (self, API(rawValue: format)) {
        case (.openAI, .responses), (.openAI, .chat): return "https://api.openai.com/v1"
        case (.deepSeek, .chat): return "https://api.deepseek.com"
        case (.deepSeek, .messages): return "https://api.deepseek.com/anthropic"
        case (.anthropic, .messages): return "https://api.anthropic.com"
        case (.gemini, .chat): return "https://generativelanguage.googleapis.com/v1beta/openai/"
        case (.openRouter, .chat): return "https://openrouter.ai/api/v1"
        default: return nil
        }
    }
}

extension Account {
    var suggestedURL: String? { Provider.named(name)?.defaultURL(format: settings.format) }

    // Applied only to the editor draft following a deliberate selection.
    // Return an alternative instead of overwriting a hand-entered address.
    mutating func selectRoute(provider: String, format: String) -> String? {
        let previous = suggestedURL
        name = provider
        settings.format = format
        let suggested = suggestedURL
        if website.isEmpty || website == previous {
            website = suggested ?? ""
        } else if website != suggested {
            return suggested
        }
        return nil
    }
}
