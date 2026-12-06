import Foundation

enum SteamJWT {
    /// Steam refresh/access tokens are JWTs. `sub` is the SteamID64.
    /// The token itself is never logged.
    static func steamID(from token: String) -> UInt64? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else {
            return nil
        }
        guard let payload = base64URLDecode(String(parts[1])),
              let json = try? JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            return nil
        }
        if let sub = json["sub"] as? String, let value = UInt64(sub) {
            return value
        }
        if let sub = json["sub"] as? NSNumber {
            return sub.uint64Value
        }
        return nil
    }

    private static func base64URLDecode(_ value: String) -> Data? {
        var base64 = value.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let pad = 4 - base64.count % 4
        if pad < 4 {
            base64.append(String(repeating: "=", count: pad))
        }
        return Data(base64Encoded: base64)
    }
}
