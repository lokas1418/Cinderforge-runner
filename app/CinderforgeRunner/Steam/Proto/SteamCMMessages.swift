import Foundation

struct CMsgProtoBufHeader: Equatable, Sendable {
    var steamID: UInt64 = 0
    var clientSessionID: Int32 = 0
    var jobIDSource: UInt64 = SteamProtocolConstants.anonymousJobID
    var jobIDTarget: UInt64 = SteamProtocolConstants.anonymousJobID
    var targetJobName: String = ""
    var eresult: Int32 = 2
    var errorMessage: String = ""

    func serialize() -> Data {
        var writer = ProtoWire.Writer()
        writer.fixed64(1, steamID)
        writer.int32(2, clientSessionID)
        if jobIDSource != SteamProtocolConstants.anonymousJobID {
            writer.fixed64(10, jobIDSource)
        }
        if jobIDTarget != SteamProtocolConstants.anonymousJobID {
            writer.fixed64(11, jobIDTarget)
        }
        writer.string(12, targetJobName)
        if eresult != 2 {
            writer.int32(13, eresult)
        }
        writer.string(14, errorMessage)
        return writer.data
    }

    static func deserialize(_ data: Data) -> CMsgProtoBufHeader {
        let reader = ProtoWire.Reader(data)
        var header = CMsgProtoBufHeader()
        header.steamID = reader.uint64(1)
        header.clientSessionID = reader.int32(2)
        let source = reader.uint64(10)
        if source != 0 {
            header.jobIDSource = source
        }
        let target = reader.uint64(11)
        if target != 0 {
            header.jobIDTarget = target
        }
        header.targetJobName = reader.string(12)
        let result = reader.int32(13)
        if result != 0 {
            header.eresult = result
        }
        header.errorMessage = reader.string(14)
        return header
    }
}

enum SteamMessageCodec {
    struct Incoming: Sendable {
        var eMsg: UInt32
        var isProtobuf: Bool
        var header: CMsgProtoBufHeader
        var body: Data
    }

    static func encode(eMsg: SteamEMsg, header: CMsgProtoBufHeader, body: Data) -> Data {
        let headerData = header.serialize()
        var data = Data()
        appendUInt32(&data, eMsg.masked)
        appendUInt32(&data, UInt32(headerData.count))
        data.append(headerData)
        data.append(body)
        return data
    }

    static func decode(_ data: Data) throws -> Incoming {
        guard data.count >= 4 else {
            throw SteamProtocolError.invalidMessage
        }
        let raw = readUInt32(data, 0)
        let isProtobuf = SteamEMsg.isProtobuf(raw)
        let eMsg = SteamEMsg.stripped(raw)
        if isProtobuf {
            guard data.count >= 8 else {
                throw SteamProtocolError.invalidMessage
            }
            let headerLength = Int(readUInt32(data, 4))
            guard headerLength >= 0, data.count >= 8 + headerLength else {
                throw SteamProtocolError.invalidMessage
            }
            let header = CMsgProtoBufHeader.deserialize(data.subdata(in: 8..<(8 + headerLength)))
            let body = data.subdata(in: (8 + headerLength)..<data.count)
            return Incoming(eMsg: eMsg, isProtobuf: true, header: header, body: body)
        }
        var header = CMsgProtoBufHeader()
        let headerSize: Int
        if data.count >= 7, data[4] == 36, readUInt16(data, 5) == 2 {
            headerSize = 36
            if data.count >= 36 {
                header.jobIDTarget = readUInt64(data, 7)
                header.jobIDSource = readUInt64(data, 15)
                header.steamID = readUInt64(data, 24)
                header.clientSessionID = Int32(bitPattern: readUInt32(data, 32))
            }
        } else {
            headerSize = 20
            guard data.count >= headerSize else {
                throw SteamProtocolError.invalidMessage
            }
            header.jobIDTarget = readUInt64(data, 4)
            header.jobIDSource = readUInt64(data, 12)
        }
        let body = data.count > headerSize ? data.subdata(in: headerSize..<data.count) : Data()
        return Incoming(eMsg: eMsg, isProtobuf: false, header: header, body: body)
    }

    static func clientHello() -> Data {
        var writer = ProtoWire.Writer()
        writer.uint32(1, SteamProtocolConstants.currentProtocol)
        var header = CMsgProtoBufHeader()
        return encode(eMsg: .clientHello, header: header, body: writer.data)
    }

    static func clientLogon(refreshToken: String, steamID: UInt64, accountName: String, cellID: UInt32) -> Data {
        var writer = ProtoWire.Writer()
        writer.uint32(1, SteamProtocolConstants.currentProtocol)
        writer.uint32(3, cellID)
        writer.uint32(5, 1)
        writer.string(6, "english")
        writer.uint32(7, SteamProtocolConstants.windows11OSType)
        writer.bool(8, true)
        writer.string(50, accountName)
        writer.string(96, "Cinderforge")
        writer.string(108, refreshToken)
        var header = CMsgProtoBufHeader()
        header.steamID = steamID
        return encode(eMsg: .clientLogon, header: header, body: writer.data)
    }

    static func heartBeat() -> Data {
        var header = CMsgProtoBufHeader()
        return encode(eMsg: .clientHeartBeat, header: header, body: Data())
    }

    static func picsProductInfo(appIDs: [UInt32], accessTokens: [UInt32: UInt64]) -> Data {
        var writer = ProtoWire.Writer()
        for appID in appIDs {
            var app = ProtoWire.Writer()
            app.uint32(1, appID)
            if let token = accessTokens[appID], token != 0 {
                app.uint64(2, token)
            }
            writer.message(1, app.data)
        }
        writer.bool(3, false)
        var header = CMsgProtoBufHeader()
        return encode(eMsg: .clientPICSProductInfoRequest, header: header, body: writer.data)
    }

    static func depotKey(depotID: UInt32, appID: UInt32) -> Data {
        var writer = ProtoWire.Writer()
        writer.uint32(1, depotID)
        writer.uint32(2, appID)
        var header = CMsgProtoBufHeader()
        return encode(eMsg: .clientGetDepotDecryptionKey, header: header, body: writer.data)
    }

    static func serviceMethod(method: SteamServiceMethod, body: Data, steamID: UInt64, sessionID: Int32, jobID: UInt64) -> Data {
        var header = CMsgProtoBufHeader()
        header.steamID = steamID
        header.clientSessionID = sessionID
        header.targetJobName = method.rawValue
        header.jobIDSource = jobID
        return encode(eMsg: .serviceMethodCallFromClient, header: header, body: body)
    }

    static func parseLogonResponse(_ body: Data) -> (result: SteamEResult, heartbeat: Int32, cellID: UInt32) {
        let reader = ProtoWire.Reader(body)
        return (
            SteamEResult.parse(reader.int32(1)),
            reader.int32(3),
            reader.uint32(5)
        )
    }

    static func parseLicensePackageIDs(_ body: Data) -> [UInt32] {
        let reader = ProtoWire.Reader(body)
        return reader.repeatedBlobs(2).map { ProtoWire.Reader($0).uint32(1) }.filter { $0 != 0 }
    }

    static func parseDepotKey(_ body: Data) -> (result: SteamEResult, depotID: UInt32, key: Data) {
        let reader = ProtoWire.Reader(body)
        return (SteamEResult.parse(reader.int32(1)), reader.uint32(2), reader.blob(3))
    }

    static func parsePICSApps(_ body: Data) -> [PICSAppBuffer] {
        let reader = ProtoWire.Reader(body)
        return reader.repeatedBlobs(1).map { blob in
            let app = ProtoWire.Reader(blob)
            return PICSAppBuffer(
                appID: app.uint32(1),
                missingToken: app.bool(3),
                buffer: app.blob(5)
            )
        }
    }

    static func parseMulti(_ body: Data) -> [Data] {
        let reader = ProtoWire.Reader(body)
        let unzippedSize = reader.uint32(1)
        var payload = reader.blob(2)
        if unzippedSize > 0 {
            payload = (try? CompressionUtil.inflateZlib(payload)) ?? payload
        }
        var messages: [Data] = []
        var offset = 0
        while offset + 4 <= payload.count {
            let size = Int(readUInt32(payload, offset))
            offset += 4
            guard size > 0, offset + size <= payload.count else {
                break
            }
            messages.append(payload.subdata(in: offset..<(offset + size)))
            offset += size
        }
        return messages
    }

    static func manifestRequestCodeBody(appID: UInt32, depotID: UInt32, manifestID: UInt64) -> Data {
        var writer = ProtoWire.Writer()
        writer.uint32(1, appID)
        writer.uint32(2, depotID)
        writer.uint64(3, manifestID)
        writer.string(4, "public")
        return writer.data
    }

    static func parseManifestRequestCode(_ body: Data) -> UInt64 {
        ProtoWire.Reader(body).uint64(1)
    }
}

struct PICSAppBuffer: Equatable, Sendable {
    var appID: UInt32
    var missingToken: Bool
    var buffer: Data
}

enum SteamProtocolError: Error, Equatable {
    case invalidMessage
    case disconnected
    case noServers
    case logonFailed(SteamEResult)
    case timeout
}

func appendUInt32(_ data: inout Data, _ value: UInt32) {
    var little = value.littleEndian
    withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
}

func readUInt16(_ data: Data, _ offset: Int) -> UInt16 {
    UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
}

func readUInt32(_ data: Data, _ offset: Int) -> UInt32 {
    UInt32(data[offset])
        | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16)
        | (UInt32(data[offset + 3]) << 24)
}

func readUInt64(_ data: Data, _ offset: Int) -> UInt64 {
    var value: UInt64 = 0
    for index in 0..<8 {
        value |= UInt64(data[offset + index]) << (8 * index)
    }
    return value
}
