import Foundation
import UIKit

enum PhotoUploadServiceError: LocalizedError {
    case invalidBaseURL
    case encodeFailed
    case requestFailed(String)
    case invalidResponse
    case missingDigitalURL

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            return "Digital base URL is invalid."
        case .encodeFailed:
            return "Failed to encode strip for digital upload."
        case let .requestFailed(message):
            return "Digital copy request failed: \(message)"
        case .invalidResponse:
            return "Digital copy API returned an invalid response."
        case .missingDigitalURL:
            return "Digital copy API succeeded but no receipt URL was returned."
        }
    }
}

enum PhotoUploadService {
    static func createDigitalSlip(
        _ image: UIImage,
        baseURL: String,
        apiKey: String?
    ) async throws -> URL {
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        guard let base = URL(string: trimmedBase), !trimmedBase.isEmpty else {
            throw PhotoUploadServiceError.invalidBaseURL
        }
        guard let prepared = prepareImageForUpload(image),
              let imageData = prepared.jpegData(compressionQuality: 0.55) else {
            throw PhotoUploadServiceError.encodeFailed
        }

        let dataURL = "data:image/jpeg;base64,\(imageData.base64EncodedString())"
        let payload = ["layoutDataUrl": dataURL]
        let body = try JSONSerialization.data(withJSONObject: payload)

        guard let endpoint = URL(string: "/api/digital-slip", relativeTo: base)?.absoluteURL else {
            throw PhotoUploadServiceError.invalidBaseURL
        }

        var lastError: Error?
        for attempt in 1...3 {
            do {
                let responseData = try await sendDigitalSlipRequest(
                    endpoint: endpoint,
                    body: body,
                    apiKey: apiKey
                )
                if let resolved = try parseDigitalURL(data: responseData, base: base) {
                    return resolved
                }
                throw PhotoUploadServiceError.missingDigitalURL
            } catch {
                lastError = error
                if attempt < 3 {
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 800_000_000)
                }
            }
        }
        throw lastError ?? PhotoUploadServiceError.invalidResponse
    }

    private static func prepareImageForUpload(_ image: UIImage) -> UIImage? {
        let targetWidth: CGFloat = 600
        let ratio = targetWidth / max(image.size.width, 1)
        let size = CGSize(width: targetWidth, height: max(1, image.size.height * ratio))
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func sendDigitalSlipRequest(endpoint: URL, body: Data, apiKey: String?) async throws -> Data {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let trimmed = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            request.setValue(trimmed, forHTTPHeaderField: "x-booth-api-key")
        }
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw PhotoUploadServiceError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let apiError = parseAPIErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            if http.statusCode == 401 {
                throw PhotoUploadServiceError.requestFailed(
                    "Unauthorized (401). Set Admin > Booth API Key to the same value as BOOTH_API_KEY on Vercel. Server said: \(apiError)"
                )
            }
            throw PhotoUploadServiceError.requestFailed("HTTP \(http.statusCode): \(apiError)")
        }
        return data
    }

    private static func parseAPIErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(data: data, encoding: .utf8)
        }
        if let error = json["error"] as? String, !error.isEmpty {
            return error
        }
        if let message = json["message"] as? String, !message.isEmpty {
            return message
        }
        return String(data: data, encoding: .utf8)
    }

    private static func parseDigitalURL(data: Data, base: URL) throws -> URL? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PhotoUploadServiceError.invalidResponse
        }
        guard json["token"] as? String != nil else {
            let message = json["error"] as? String ?? "Missing token from API."
            throw PhotoUploadServiceError.requestFailed(message)
        }
        if let absolute = json["receiptUrlAbsolute"] as? String, let url = URL(string: absolute) {
            return url
        }
        if let relative = json["receiptUrl"] as? String {
            if let direct = URL(string: relative), relative.lowercased().hasPrefix("http") {
                return direct
            }
            if let combined = URL(string: relative, relativeTo: base)?.absoluteURL {
                return combined
            }
        }
        return nil
    }
}
