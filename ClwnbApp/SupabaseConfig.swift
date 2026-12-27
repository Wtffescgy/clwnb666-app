import Foundation

enum SupabaseConfig {
    static let url = "https://awkjfkjkdigjqfztvwzk.supabase.co"
    static let anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF3a2pma2prZGlnanFmenR2d3prIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc3NzI3MzksImV4cCI6MjExMzM0ODczOX0.qD19ujrZ2GM-YlUq7JXZTkzYZNSvQhmFUxjzN-GOevE"

    static func request(
        _ path: String,
        token: String? = nil,
        method: String = "GET",
        body: Data? = nil,
        contentType: String? = nil,
        prefer: String? = nil
    ) -> URLRequest {
        var request = URLRequest(url: URL(string: url + path)!)
        request.httpMethod = method
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        if let token = token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let contentType = contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let prefer = prefer {
            request.setValue(prefer, forHTTPHeaderField: "Prefer")
        }
        if let body = body {
            request.httpBody = body
        }
        return request
    }
}
