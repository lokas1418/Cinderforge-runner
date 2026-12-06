import Foundation
import Security

enum SteamRSAError: Error, Equatable {
    case invalidKey
    case encryptFailed
}

enum SteamRSA {
    /// PKCS#1 v1.5 encrypt of the UTF-8 password using Steam's RSA modulus/exponent.
    static func encryptPassword(_ password: String, modulusHex: String, exponentHex: String) throws -> String {
        guard let modulus = Data.cfHex(modulusHex), let exponent = Data.cfHex(exponentHex) else {
            throw SteamRSAError.invalidKey
        }
        let key = try publicKey(modulus: modulus, exponent: exponent)
        guard let plaintext = password.data(using: .utf8) else {
            throw SteamRSAError.encryptFailed
        }
        var error: Unmanaged<CFError>?
        guard let cipher = SecKeyCreateEncryptedData(
            key,
            .rsaEncryptionPKCS1,
            plaintext as CFData,
            &error
        ) as Data? else {
            throw SteamRSAError.encryptFailed
        }
        return cipher.base64EncodedString()
    }

    static func publicKey(modulus: Data, exponent: Data) throws -> SecKey {
        let pkcs1 = derSequence(derInteger(modulus) + derInteger(exponent))
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(pkcs1 as CFData, attributes as CFDictionary, &error) else {
            throw SteamRSAError.invalidKey
        }
        return key
    }

    private static func derInteger(_ value: Data) -> Data {
        var bytes = value
        while bytes.count > 1 && bytes.first == 0 {
            bytes.removeFirst()
        }
        if let first = bytes.first, first & 0x80 != 0 {
            bytes.insert(0, at: 0)
        }
        return der(tag: 0x02, content: bytes)
    }

    private static func derSequence(_ content: Data) -> Data {
        der(tag: 0x30, content: content)
    }

    private static func der(tag: UInt8, content: Data) -> Data {
        var data = Data([tag])
        data.append(derLength(content.count))
        data.append(content)
        return data
    }

    private static func derLength(_ length: Int) -> Data {
        if length < 0x80 {
            return Data([UInt8(length)])
        }
        if length <= 0xFF {
            return Data([0x81, UInt8(length)])
        }
        return Data([0x82, UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF)])
    }
}
