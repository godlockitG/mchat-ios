import CryptoKit

/// SHA-256 hex для проверки скачанного артефакта (сверяется с манифестом).
func sha256Hex(_ data: Data) throws -> String {
    let digest = try SHA256Digest(data: data)
    return digest.map { String(format: "%02x", $0) }.joined()
}
