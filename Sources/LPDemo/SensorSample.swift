import Foundation

struct SensorSample: Sendable {
    let timestampMs: UInt32
    let value: Int16
}

func parseSamples(_ data: Data) -> [SensorSample] {
    var samples: [SensorSample] = []
    var offset = 0
    while offset + 6 <= data.count {
        // Byte-by-byte build avoids unaligned access crash (UnsafeRawPointer.load requires alignment)
        let ts = UInt32(data[offset])
                | (UInt32(data[offset + 1]) << 8)
                | (UInt32(data[offset + 2]) << 16)
                | (UInt32(data[offset + 3]) << 24)
        let val = Int16(bitPattern: UInt16(data[offset + 4])
                | (UInt16(data[offset + 5]) << 8))
        samples.append(SensorSample(timestampMs: ts, value: val))
        offset += 6
    }
    return samples
}

func exportCSV(_ samples: [SensorSample]) -> String {
    var csv = "timestamp_ms,value\n"
    for s in samples {
        csv += "\(s.timestampMs),\(s.value)\n"
    }
    return csv
}
