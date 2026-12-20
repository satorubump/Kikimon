import Foundation
import Combine
import os

@MainActor
class AIService: ObservableObject {
    private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "ai-concierge")
    
    private let functionUrl = "https://jcdicamyicqmidajvacc.supabase.co/functions/v1/bright-action"
    private let anonKey = "sb_publishable_agTuTkmwn7Tnq0h9Upwf_w_2T9c7p2M"

    @Published var isThinking = false
    @Published var lastResponse = ""

    func askOmusubee(question: String, shrineId: String?) async -> String {
        self.isThinking = true
        defer { self.isThinking = false }

        logger.notice("🚀 [AIService] Sending question: '\(question)'")

        guard let url = URL(string: functionUrl) else { 
            return "URL設定エラーです。" 
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "question": question,
            "current_shrine_id": shrineId ?? ""
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                return "サーバー応答異常です。"
            }

            let rawBody = String(data: data, encoding: .utf8) ?? "Empty body"
            logger.notice("📡 [AIService] Status: \(httpResponse.statusCode), Body: \(rawBody)")

            if httpResponse.statusCode != 200 {
                if let errorObj = try? JSONDecoder().decode([String: String].self, from: data),
                   let errMsg = errorObj["error"] {
                    logger.error("❌ [AIService] Server Error Message: \(errMsg)")
                    return "【サーバーエラー】\(errMsg)"
                }
                return "通信エラーが発生しました (Status: \(httpResponse.statusCode))"
            }
            
            if let result = try? JSONDecoder().decode(AIResponse.self, from: data) {
                logger.notice("✅ [AIService] Success! Answer received.")
                self.lastResponse = result.answer
                return result.answer
            } else {
                logger.error("❌ [AIService] Decoding failed. Body was: \(rawBody)")
                return "応答の解析に失敗しました。内容: \(rawBody)"
            }
        } catch {
            logger.error("❌ [AIService] Network Error: \(error.localizedDescription)")
            return "ネットワークエラー: \(error.localizedDescription)"
        }
    }
}

struct AIResponse: Codable {
    let answer: String
}