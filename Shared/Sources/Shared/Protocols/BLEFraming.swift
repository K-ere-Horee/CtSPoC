//
//  BLEFraming.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import Foundation

/// Chunks start with a 4-byte big-endian length.
public enum BLEFraming {
    public static let headerSize = 4

    public static func chunks(for payload: Data, maxChunkSize: Int) -> [Data] {
        precondition(maxChunkSize > headerSize, "maxChunkSize must exceed the framing header size")

        let length = UInt32(payload.count)
        var framed = Data([
            UInt8((length >> 24) & 0xFF),
            UInt8((length >> 16) & 0xFF),
            UInt8((length >> 8) & 0xFF),
            UInt8(length & 0xFF)
        ])
        framed.append(payload)

        var result: [Data] = []
        var offset = framed.startIndex
        while offset < framed.endIndex {
            let end = framed.index(offset, offsetBy: maxChunkSize, limitedBy: framed.endIndex) ?? framed.endIndex
            result.append(Data(framed[offset..<end]))
            offset = end
        }
        return result
    }
}

public final class BLEMessageReassembler {
    private var buffer = Data()

    public init() {}

    @discardableResult
    public func feed(_ chunk: Data) -> [Data] {
        buffer.append(chunk)

        var messages: [Data] = []
        while buffer.count >= BLEFraming.headerSize {
            let header = [UInt8](buffer.prefix(BLEFraming.headerSize))
            let length = Int(header[0]) << 24 | Int(header[1]) << 16 | Int(header[2]) << 8 | Int(header[3])
            let totalNeeded = BLEFraming.headerSize + length
            guard buffer.count >= totalNeeded else { break }

            let message = Data(buffer.dropFirst(BLEFraming.headerSize).prefix(length))
            messages.append(message)
            buffer = Data(buffer.dropFirst(totalNeeded))
        }
        return messages
    }

    /// Call on disconnect.
    public func reset() {
        buffer.removeAll()
    }
}
