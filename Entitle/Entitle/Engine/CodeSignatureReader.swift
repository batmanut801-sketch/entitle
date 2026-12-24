import Foundation

enum CodeSignatureError: LocalizedError {
    case notMachO(String)
    case noSignature
    case tooLarge(String)
    case badSignature(String)
    case noEntitlements

    var errorDescription: String? {
        switch self {
        case .notMachO(let text), .tooLarge(let text), .badSignature(let text):
            return text
        case .noSignature:
            return "The app binary has no code signature (LC_CODE_SIGNATURE was not found)."
        case .noEntitlements:
            return "The app binary is signed, but its code signature has no entitlements blob."
        }
    }
}

/// Reads the entitlements XML plist from a Mach-O code signature.
/// Supports thin and fat binaries, 32-bit and 64-bit. For fat binaries it picks the arm64 slice.
enum CodeSignatureReader {
    private static let maxLoadCommands = 16 * 1024 * 1024
    private static let maxSignatureSize = 64 * 1024 * 1024
    private static let lcCodeSignature: UInt32 = 0x1D
    private static let superBlobMagic: UInt32 = 0xFADE0CC0
    private static let entitlementsBlobMagic: UInt32 = 0xFADE7171
    private static let csslotEntitlements: UInt32 = 5
    private static let cpuTypeArm64: UInt32 = 0x0100_000C

    /// Returns the entitlements dictionary, or throws when the binary has no readable entitlements.
    static func readEntitlements(fromBinaryAt url: URL) throws -> [String: Any] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let fileSize = try handle.seekToEnd()
        guard fileSize >= 28 else {
            throw CodeSignatureError.notMachO("The app binary is too small to be a Mach-O file.")
        }

        let head = try read(handle, at: 0, count: 32)
        let hr = ByteReader(head)
        guard let magicBE = hr.u32BE(0) else {
            throw CodeSignatureError.notMachO("The app binary could not be read.")
        }

        let sliceOffset: UInt64
        let sliceSize: UInt64
        if magicBE == 0xCAFEBABE || magicBE == 0xBEBAFECA || magicBE == 0xCAFEBABF || magicBE == 0xBFBAFECA {
            let is64 = magicBE == 0xCAFEBABF || magicBE == 0xBFBAFECA
            let little = magicBE == 0xBEBAFECA || magicBE == 0xBFBAFECA
            let nfat = (little ? hr.u32LE(4) : hr.u32BE(4)) ?? 0
            guard nfat > 0, nfat <= 64 else {
                throw CodeSignatureError.notMachO("The fat binary header is not valid.")
            }
            let entrySize = is64 ? 32 : 20
            let tableSize = 8 + Int(nfat) * entrySize
            let tableData = try read(handle, at: 0, count: tableSize)
            guard tableData.count == tableSize else {
                throw CodeSignatureError.notMachO("The fat binary header is cut off.")
            }
            let tr = ByteReader(tableData)
            var chosen: (offset: UInt64, size: UInt64)?
            for index in 0..<Int(nfat) {
                let base = 8 + index * entrySize
                let cpu = (little ? tr.u32LE(base) : tr.u32BE(base)) ?? 0
                let offset: UInt64
                let size: UInt64
                if is64 {
                    offset = (little ? tr.u64LE(base + 8) : tr.u64BE(base + 8)) ?? 0
                    size = (little ? tr.u64LE(base + 16) : tr.u64BE(base + 16)) ?? 0
                } else {
                    offset = UInt64((little ? tr.u32LE(base + 8) : tr.u32BE(base + 8)) ?? 0)
                    size = UInt64((little ? tr.u32LE(base + 12) : tr.u32BE(base + 12)) ?? 0)
                }
                guard size > 0, offset <= fileSize, size <= fileSize - offset else { continue }
                if chosen == nil || cpu == cpuTypeArm64 {
                    chosen = (offset, size)
                    if cpu == cpuTypeArm64 { break }
                }
            }
            guard let pick = chosen else {
                throw CodeSignatureError.notMachO("No readable architecture slice was found in the fat binary.")
            }
            sliceOffset = pick.offset
            sliceSize = pick.size
        } else {
            sliceOffset = 0
            sliceSize = fileSize
        }

        let sliceHead = try read(handle, at: sliceOffset, count: min(Int(sliceSize), 32))
        let shr = ByteReader(sliceHead)
        guard let magicLE = shr.u32LE(0) else {
            throw CodeSignatureError.notMachO("The app binary is not a Mach-O file.")
        }
        let is64: Bool
        let little: Bool
        switch magicLE {
        case 0xFEEDFACF:
            is64 = true
            little = true
        case 0xCFFAEDFE:
            is64 = true
            little = false
        case 0xFEEDFACE:
            is64 = false
            little = true
        case 0xCEFAEDFE:
            is64 = false
            little = false
        default:
            throw CodeSignatureError.notMachO("The app binary is not a Mach-O file.")
        }

        let headerSize = is64 ? 32 : 28
        guard sliceSize >= UInt64(headerSize), sliceHead.count >= headerSize else {
            throw CodeSignatureError.notMachO("The Mach-O header is cut off.")
        }
        func u32(_ data: ByteReader, _ offset: Int) -> UInt32? {
            little ? data.u32LE(offset) : data.u32BE(offset)
        }
        let ncmds = u32(shr, 16) ?? 0
        let sizeofcmds = u32(shr, 20) ?? 0
        if ncmds == 0 && sizeofcmds == 0 {
            throw CodeSignatureError.noSignature
        }
        guard ncmds <= 20_000 else {
            throw CodeSignatureError.badSignature("The Mach-O load command count is not valid.")
        }
        guard Int(sizeofcmds) <= maxLoadCommands, UInt64(headerSize) + UInt64(sizeofcmds) <= sliceSize else {
            throw CodeSignatureError.badSignature("The Mach-O load commands are larger than the binary.")
        }

        let commandsData = try read(handle, at: sliceOffset + UInt64(headerSize), count: Int(sizeofcmds))
        guard commandsData.count == Int(sizeofcmds) else {
            throw CodeSignatureError.badSignature("The Mach-O load commands are cut off.")
        }
        let cr = ByteReader(commandsData)
        var cursor = 0
        var signatureOffset: UInt64?
        var signatureSize: UInt64 = 0
        for _ in 0..<Int(ncmds) {
            guard cursor + 8 <= commandsData.count else { break }
            guard let cmd = u32(cr, cursor), let cmdsize = u32(cr, cursor + 4) else { break }
            let size = Int(cmdsize)
            guard size >= 8, cursor + size <= commandsData.count else { break }
            if cmd == lcCodeSignature, size >= 16,
               let dataoff = u32(cr, cursor + 8), let datasize = u32(cr, cursor + 12) {
                signatureOffset = sliceOffset + UInt64(dataoff)
                signatureSize = UInt64(datasize)
                break
            }
            cursor += size
        }

        guard let sigOffset = signatureOffset else { throw CodeSignatureError.noSignature }
        guard signatureSize >= 12, signatureSize <= UInt64(maxSignatureSize) else {
            throw CodeSignatureError.badSignature("The code signature size is not valid (\(signatureSize) bytes).")
        }
        guard sigOffset <= fileSize, signatureSize <= fileSize - sigOffset else {
            throw CodeSignatureError.badSignature("The code signature points past the end of the binary.")
        }

        let signature = try read(handle, at: sigOffset, count: Int(signatureSize))
        let sr = ByteReader(signature)
        guard sr.u32BE(0) == superBlobMagic else {
            throw CodeSignatureError.badSignature("The code signature does not start with a SuperBlob.")
        }
        let count = sr.u32BE(8) ?? 0
        guard count <= 64 else {
            throw CodeSignatureError.badSignature("The code signature index is too large.")
        }
        for index in 0..<Int(count) {
            let entry = 12 + index * 8
            guard entry + 8 <= signature.count else { break }
            guard let slotType = sr.u32BE(entry), let blobOffset = sr.u32BE(entry + 4) else { break }
            guard slotType == csslotEntitlements else { continue }
            let start = Int(blobOffset)
            guard start >= 0, start + 8 <= signature.count else {
                throw CodeSignatureError.badSignature("The entitlements blob points past the end of the code signature.")
            }
            guard sr.u32BE(start) == entitlementsBlobMagic else {
                throw CodeSignatureError.badSignature("The entitlements blob has an unknown format.")
            }
            let length = Int(sr.u32BE(start + 4) ?? 0)
            guard length >= 8, start + length <= signature.count else {
                throw CodeSignatureError.badSignature("The entitlements blob length is not valid.")
            }
            let xml = signature.subdata(in: (signature.startIndex + start + 8)..<(signature.startIndex + start + length))
            switch EntitlementPlist.parseSignatureEntitlements(xml) {
            case .success(let dictionary):
                return dictionary
            case .failure(let error):
                throw CodeSignatureError.badSignature(error.localizedDescription)
            }
        }
        throw CodeSignatureError.noEntitlements
    }

    private static func read(_ handle: FileHandle, at offset: UInt64, count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        try handle.seek(toOffset: offset)
        var data = Data()
        data.reserveCapacity(count)
        while data.count < count {
            guard let chunk = try handle.read(upToCount: count - data.count), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        return data
    }
}
