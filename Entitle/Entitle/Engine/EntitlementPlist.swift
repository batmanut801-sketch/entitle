import Foundation

enum PlistParseError: LocalizedError {
    case profile(String)
    case signature(String)
    case file(String)

    var errorDescription: String? {
        switch self {
        case .profile(let text), .signature(let text), .file(let text):
            return text
        }
    }
}

/// Parses provisioning profiles, code signature entitlements and .entitlements files.
enum EntitlementPlist {
    /// Reads the XML plist inside an embedded.mobileprovision CMS blob.
    /// The CMS wrapper is binary, so the plist is found by its <?xml and </plist> markers.
    static func parseProvisioningProfile(_ data: Data) -> Result<[String: Any], PlistParseError> {
        guard let xmlStart = data.range(of: Data("<?xml".utf8)) else {
            return .failure(.profile("No XML plist was found in embedded.mobileprovision. The profile may be damaged or in an unknown format."))
        }
        guard let xmlEnd = data.range(of: Data("</plist>".utf8), options: [], in: xmlStart.lowerBound..<data.endIndex) else {
            return .failure(.profile("The XML plist in embedded.mobileprovision has no closing </plist> tag. The profile may be cut off."))
        }
        let xml = data.subdata(in: xmlStart.lowerBound..<xmlEnd.upperBound)
        do {
            let plist = try PropertyListSerialization.propertyList(from: xml, options: [], format: nil)
            guard let dictionary = plist as? [String: Any] else {
                return .failure(.profile("The XML plist in embedded.mobileprovision is not a dictionary."))
            }
            return .success(dictionary)
        } catch {
            return .failure(.profile("The XML plist in embedded.mobileprovision could not be parsed: \(error.localizedDescription)"))
        }
    }

    /// Reads an .entitlements or .plist file. Accepts XML and binary plists.
    static func parseEntitlementsFile(_ data: Data) -> Result<[String: Any], PlistParseError> {
        guard !data.isEmpty else {
            return .failure(.file("The file is empty."))
        }
        guard data.count <= 16 * 1024 * 1024 else {
            return .failure(.file("The file is larger than 16 MB, which is too big for an entitlements file."))
        }
        do {
            let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            guard let dictionary = plist as? [String: Any] else {
                return .failure(.file("The file is not a plist dictionary. An .entitlements file must have a dictionary at the top level."))
            }
            return .success(dictionary)
        } catch {
            return .failure(.file("The file is not a valid plist: \(error.localizedDescription)"))
        }
    }

    /// Parses the XML entitlements plist from a code signature entitlements blob.
    static func parseSignatureEntitlements(_ xml: Data) -> Result<[String: Any], PlistParseError> {
        do {
            let plist = try PropertyListSerialization.propertyList(from: xml, options: [], format: nil)
            guard let dictionary = plist as? [String: Any] else {
                return .failure(.signature("The code signature entitlements plist is not a dictionary."))
            }
            return .success(dictionary)
        } catch {
            return .failure(.signature("The code signature entitlements plist could not be parsed: \(error.localizedDescription)"))
        }
    }
}
