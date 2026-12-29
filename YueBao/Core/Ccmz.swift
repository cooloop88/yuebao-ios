import Foundation

/// .ccmz 容器：首字节版本号（1=明文 ZIP，2=其后全部 XOR 0x01）+ 标准 ZIP。
/// ZIP 解包只依赖系统 libz（通过 YBZlib 桥接），不引入第三方依赖。
enum CcmzError: LocalizedError {
    case empty
    case unsupportedVersion(UInt8)
    case notZip
    case badArchive
    case inflateFailed

    var errorDescription: String? {
        switch self {
        case .empty: return "曲谱文件为空"
        case .unsupportedVersion(let v): return "不支持的曲谱版本（\(v)）"
        case .notZip: return "不是有效的曲谱压缩包"
        case .badArchive: return "曲谱压缩包损坏"
        case .inflateFailed: return "曲谱解压失败"
        }
    }
}

struct ZipEntry {
    let name: String
    let method: UInt16
    let compSize: Int
    let uncompSize: Int
    let localOffset: Int
    let crc: UInt32
}

final class CcmzArchive {
    let zipData: Data
    let entries: [ZipEntry]
    private var entryMap: [String: ZipEntry] = [:]

    /// 解密 .ccmz 得到 ZIP 数据
    static func decrypt(_ raw: Data) throws -> Data {
        guard let ver = raw.first else { throw CcmzError.empty }
        var body = [UInt8](raw.dropFirst())
        switch ver {
        case 1: break
        case 2:
            for i in body.indices { body[i] ^= 0x01 }
        default: throw CcmzError.unsupportedVersion(ver)
        }
        guard body.count > 4, body[0] == 0x50, body[1] == 0x4B, body[2] == 0x03, body[3] == 0x04 else { throw CcmzError.notZip }
        return Data(body)
    }

    convenience init(rawCcmz: Data) throws {
        let zip = try CcmzArchive.decrypt(rawCcmz)
        try self.init(zipData: zip)
    }

    init(zipData: Data) throws {
        self.zipData = zipData
        let bytes = [UInt8](zipData)
        let n = bytes.count
        guard n > 22 else { throw CcmzError.badArchive }

        // 找 EOCD
        var eocd = -1
        let minPos = max(0, n - 22 - 65535)
        var p = n - 22
        while p >= minPos {
            if bytes[p] == 0x50 && bytes[p + 1] == 0x4B && bytes[p + 2] == 0x05 && bytes[p + 3] == 0x06 { eocd = p; break }
            p -= 1
        }
        guard eocd >= 0 else { throw CcmzError.badArchive }

        let total = Int(CcmzArchive.u16(bytes, eocd + 10))
        let cdOffset = Int(CcmzArchive.u32(bytes, eocd + 16))
        var cursor = cdOffset
        var list: [ZipEntry] = []
        for _ in 0..<total {
            guard cursor + 46 <= n, bytes[cursor] == 0x50, bytes[cursor + 1] == 0x4B, bytes[cursor + 2] == 0x01, bytes[cursor + 3] == 0x02 else { throw CcmzError.badArchive }
            let method = CcmzArchive.u16(bytes, cursor + 10)
            let crc = CcmzArchive.u32(bytes, cursor + 16)
            var compSize = Int(CcmzArchive.u32(bytes, cursor + 20))
            var uncompSize = Int(CcmzArchive.u32(bytes, cursor + 24))
            let nameLen = Int(CcmzArchive.u16(bytes, cursor + 28))
            let extraLen = Int(CcmzArchive.u16(bytes, cursor + 30))
            let commentLen = Int(CcmzArchive.u16(bytes, cursor + 32))
            var localOffset = Int(CcmzArchive.u32(bytes, cursor + 42))
            guard cursor + 46 + nameLen + extraLen + commentLen <= n else { throw CcmzError.badArchive }
            let nameData = zipData.subdata(in: (cursor + 46)..<(cursor + 46 + nameLen))
            let name = String(data: nameData, encoding: .utf8) ?? String(data: nameData, encoding: .isoLatin1) ?? ""
            // Zip64 扩展字段
            if compSize == 0xFFFFFFFF || uncompSize == 0xFFFFFFFF || localOffset == 0xFFFFFFFF {
                let exStart = cursor + 46 + nameLen
                var e = exStart
                let exEnd = exStart + extraLen
                while e + 4 <= exEnd {
                    let tag = CcmzArchive.u16(bytes, e)
                    let sz = Int(CcmzArchive.u16(bytes, e + 2))
                    var q = e + 4
                    if tag == 0x0001 {
                        if uncompSize == 0xFFFFFFFF && q + 8 <= e + 4 + sz { uncompSize = Int(CcmzArchive.u64(bytes, q)); q += 8 }
                        if compSize == 0xFFFFFFFF && q + 8 <= e + 4 + sz { compSize = Int(CcmzArchive.u64(bytes, q)); q += 8 }
                        if localOffset == 0xFFFFFFFF && q + 8 <= e + 4 + sz { localOffset = Int(CcmzArchive.u64(bytes, q)); q += 8 }
                    }
                    e += 4 + sz
                }
            }
            list.append(ZipEntry(name: name, method: method, compSize: compSize, uncompSize: uncompSize, localOffset: localOffset, crc: crc))
            cursor += 46 + nameLen + extraLen + commentLen
        }
        self.entries = list
        for e in list { entryMap[e.name] = e }
    }

    private static func u16(_ b: [UInt8], _ o: Int) -> UInt16 {
        return UInt16(b[o]) | (UInt16(b[o + 1]) << 8)
    }
    private static func u32(_ b: [UInt8], _ o: Int) -> UInt32 {
        return UInt32(b[o]) | (UInt32(b[o + 1]) << 8) | (UInt32(b[o + 2]) << 16) | (UInt32(b[o + 3]) << 24)
    }
    private static func u64(_ b: [UInt8], _ o: Int) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<8 { v |= UInt64(b[o + i]) << (8 * UInt64(i)) }
        return v
    }

    func member(named name: String) -> Data? {
        guard let e = entryMap[name] else { return nil }
        return read(e)
    }

    func has(_ name: String) -> Bool { return entryMap[name] != nil }

    func read(_ e: ZipEntry) -> Data? {
        let bytes = [UInt8](zipData)
        let n = bytes.count
        guard e.localOffset >= 0, e.localOffset + 30 <= n else { return nil }
        guard bytes[e.localOffset] == 0x50, bytes[e.localOffset + 1] == 0x4B, bytes[e.localOffset + 2] == 0x03, bytes[e.localOffset + 3] == 0x04 else { return nil }
        let nameLen = Int(CcmzArchive.u16(bytes, e.localOffset + 26))
        let extraLen = Int(CcmzArchive.u16(bytes, e.localOffset + 28))
        let start = e.localOffset + 30 + nameLen + extraLen
        guard start >= 0, start + e.compSize <= n else { return nil }
        let comp = zipData.subdata(in: start..<(start + e.compSize))
        if e.method == 0 {
            return comp
        } else if e.method == 8 {
            if e.uncompSize == 0 { return Data() }
            var dst = Data(count: e.uncompSize)
            var dstLen = e.uncompSize
            let srcCount = comp.count
            let rc: Int32 = comp.withUnsafeBytes { sp in
                dst.withUnsafeMutableBytes { dp in
                    let s = sp.bindMemory(to: UInt8.self).baseAddress
                    let d = dp.bindMemory(to: UInt8.self).baseAddress
                    return yb_inflate(s, srcCount, d, &dstLen)
                }
            }
            guard rc == 0 else { return nil }
            if dstLen != e.uncompSize { dst = dst.prefix(dstLen) }
            return dst
        }
        return nil
    }

    /// 解压全部成员到目录
    func extractAll(to dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        for e in entries {
            if e.name.hasSuffix("/") { continue }
            // 只取安全的文件名，防止路径穿越
            let safeName = (e.name as NSString).lastPathComponent
            if safeName.isEmpty || safeName == "." || safeName == ".." { continue }
            guard let d = read(e) else { continue }
            try d.write(to: dir.appendingPathComponent(safeName), options: .atomic)
        }
    }

    /// 只解压指定成员（例如伴奏包只取需要的文件）
    func extract(names: [String], to dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        for name in names {
            guard let e = entryMap[name], let d = read(e) else { continue }
            let safeName = (name as NSString).lastPathComponent
            try d.write(to: dir.appendingPathComponent(safeName), options: .atomic)
        }
    }
}
