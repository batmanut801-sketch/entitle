import Foundation

/// Offline checks for the Entitle engine: IPA reading, provisioning profile parsing,
/// code signature entitlements, merging, diff notes and plist value types.
/// Usage: EngineTests <test-directory>
@main
struct EngineTests {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            print("usage: EngineTests <test-directory>")
            exit(2)
        }
        let directory = URL(fileURLWithPath: args[1])
        var failures: [String] = []

        func check(_ condition: Bool, _ message: String) {
            if condition {
                print("ok - \(message)")
            } else {
                failures.append(message)
                print("FAIL - \(message)")
            }
        }

        // 1. Demo IPA: profile + signed binary with different values.
        let demo = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("demo.ipa"))
        check(demo.appName == "Demo-App", "app name is sanitized to Demo-App (got \(demo.appName))")
        check(demo.bundleID == "com.example.demo", "bundle id is com.example.demo")
        check(demo.version == "2.3.4", "version is 2.3.4")
        check(demo.build == "42", "build is 42")
        check(demo.profileFound, "demo: profile found")
        check(demo.profileEntitlements.count == 4, "demo: profile has 4 keys (got \(demo.profileEntitlements.count))")
        check(demo.profileInfo.applicationIdentifier == "TEAM123456.com.example.demo", "demo: application-identifier")
        check(demo.profileInfo.teamID == "TEAM123456", "demo: team id")
        check(demo.profileInfo.deviceCount == 2, "demo: device count is 2")
        check(demo.profileInfo.getTaskAllow == false, "demo: profile get-task-allow is false")
        let year = demo.profileInfo.expirationDate.map { Calendar(identifier: .gregorian).component(.year, from: $0) }
        check(year == 2030, "demo: expiration year is 2030 (got \(String(describing: year)))")
        check(demo.signatureEntitlements?.count == 3, "demo: signature has 3 keys")
        check(EntitlementValues.bool(demo.signatureEntitlements?["get-task-allow"]) == true, "demo: signature get-task-allow is a true boolean")
        check(EntitlementValues.bool(demo.mergedEntitlements["get-task-allow"]) == true, "demo: merged uses signature get-task-allow true")
        check(demo.mergedEntitlements["aps-environment"] as? String == "production", "demo: merged has signature aps-environment")
        check(EntitlementValues.stringArray(demo.mergedEntitlements["keychain-access-groups"]) == ["TEAM123456.com.example.demo"], "demo: merged keeps profile keychain-access-groups")
        check(demo.mergedEntitlements.count == 5, "demo: merged has 5 keys (got \(demo.mergedEntitlements.count))")
        check(!demo.sourcesMatch, "demo: profile and signature differ")
        let demoDiff = demo.diffNotes.joined(separator: " | ")
        check(demoDiff.contains("get-task-allow"), "demo: diff note mentions get-task-allow")
        check(demoDiff.contains("aps-environment"), "demo: diff note mentions aps-environment")
        check(demoDiff.contains("keychain-access-groups"), "demo: diff note mentions keychain-access-groups")

        // 2. Fat IPA: the arm64 slice must be picked, not the x86_64 slice.
        let fat = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("fat.ipa"))
        check(fat.bundleID == "com.example.fat", "fat: bundle id is com.example.fat")
        check(fat.signatureEntitlements?.count == 2, "fat: signature has 2 keys (got \(String(describing: fat.signatureEntitlements?.count)))")
        check(EntitlementValues.bool(fat.mergedEntitlements["get-task-allow"]) == true, "fat: arm64 slice get-task-allow true wins")
        check(!fat.sourcesMatch, "fat: profile and signature differ")
        check(fat.diffNotes.joined(separator: " ").contains("Only in the app signature: get-task-allow"), "fat: diff note lists get-task-allow as signature only")

        // 3. Profile only: binary has no code signature.
        let profileOnly = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("profileonly.ipa"))
        check(profileOnly.profileFound, "profileonly: profile found")
        check(profileOnly.signatureEntitlements == nil, "profileonly: no signature entitlements")
        check(profileOnly.mergedEntitlements.count == 2, "profileonly: merged has 2 keys")
        check(profileOnly.diffNotes.isEmpty && !profileOnly.sourcesMatch, "profileonly: no diff note with one source")
        check(profileOnly.notes.joined(separator: " ").lowercased().contains("no code signature"), "profileonly: note explains the missing code signature")

        // 4. No profile and no signature.
        let none = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("nosources.ipa"))
        check(none.mergedEntitlements.isEmpty, "nosources: no merged entitlements")
        let noneNotes = none.notes.joined(separator: " ").lowercased()
        check(noneNotes.contains("no embedded.mobileprovision"), "nosources: note says no embedded.mobileprovision")
        check(noneNotes.contains("no code signature"), "nosources: note says no code signature")

        // 5. Signature only.
        let sigOnly = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("signatureonly.ipa"))
        check(!sigOnly.profileFound, "signatureonly: no profile")
        check(sigOnly.signatureEntitlements?.count == 2, "signatureonly: 2 signature keys")
        check(sigOnly.mergedEntitlements.count == 2, "signatureonly: merged has 2 keys")
        check(sigOnly.notes.joined(separator: " ").contains("No embedded.mobileprovision"), "signatureonly: note says no embedded.mobileprovision")

        // 6. Bad profile: parse error is reported.
        let bad = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("badprofile.ipa"))
        check(!bad.profileFound, "badprofile: profile not parsed")
        check(bad.notes.joined(separator: " ").contains("embedded.mobileprovision could not be parsed"), "badprofile: note explains the parse error")

        // 7. Not an IPA.
        let notIPA = EntitlementEngine.analyzeIPA(at: directory.appendingPathComponent("notanipa.ipa"))
        check(notIPA.mergedEntitlements.isEmpty, "notanipa: no entitlements")
        check(notIPA.notes.first?.contains("not a valid IPA archive") == true, "notanipa: note explains it is not a valid IPA archive")

        // 8. Entitlements file parsing and value types.
        let sampleData = (try? Data(contentsOf: directory.appendingPathComponent("sample.entitlements"))) ?? Data()
        switch EntitlementPlist.parseEntitlementsFile(sampleData) {
        case .success(let dictionary):
            check(dictionary.count == 3, "entitlements file: 3 keys")
            check(EntitlementValues.kind(of: dictionary["get-task-allow"] ?? "") == .bool, "entitlements file: get-task-allow is bool")
            check(EntitlementValues.kind(of: dictionary["keychain-access-groups"] ?? "") == .stringArray, "entitlements file: keychain-access-groups is array of strings")
            check(EntitlementValues.kind(of: dictionary["application-identifier"] ?? "") == .string, "entitlements file: application-identifier is string")
        case .failure(let error):
            check(false, "entitlements file should parse: \(error.localizedDescription)")
        }
        let badData = (try? Data(contentsOf: directory.appendingPathComponent("notaplist.entitlements"))) ?? Data()
        if case .success = EntitlementPlist.parseEntitlementsFile(badData) {
            check(false, "notaplist should not parse")
        } else {
            check(true, "notaplist is rejected with an error")
        }
        let binaryPlist = (try? PropertyListSerialization.data(fromPropertyList: ["flag": true, "name": "x"], format: .binary, options: 0)) ?? Data()
        if case .success(let dictionary) = EntitlementPlist.parseEntitlementsFile(binaryPlist) {
            check(EntitlementValues.bool(dictionary["flag"]) == true, "binary plist is accepted")
        } else {
            check(false, "binary plist should parse")
        }

        // 9. Export format and typed editing helpers.
        let mixed: [String: Any] = [
            "application-identifier": "TEAM123456.com.example.demo",
            "get-task-allow": true,
            "keychain-access-groups": ["TEAM123456.com.example.demo", "shared.group"],
            "aps-environment": "production",
            "number": 7,
            "nested": ["flag": true, "items": [1, 2, 3]] as [String: Any],
        ]
        if let data = try? EntitlementValues.xmlData(for: mixed),
           let text = String(data: data, encoding: .utf8),
           let parsed = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] {
            check(text.contains("<?xml") && text.contains("</plist>"), "export: XML plist header and footer")
            check(text.contains("<!DOCTYPE plist"), "export: Apple plist DOCTYPE")
            check(EntitlementValues.bool(parsed["get-task-allow"]) == true, "export roundtrip: bool keeps its type")
            check(EntitlementValues.kind(of: parsed["get-task-allow"] ?? "") == .bool, "export roundtrip: bool kind")
            check(EntitlementValues.stringArray(parsed["keychain-access-groups"] ?? "") == ["TEAM123456.com.example.demo", "shared.group"], "export roundtrip: array of strings")
            check(EntitlementValues.integer(parsed["number"] ?? "") == 7, "export roundtrip: number")
            check(EntitlementValues.kind(of: parsed["nested"] ?? "") == .raw, "export roundtrip: dictionary is raw kind")
            check(EntitlementValues.same(mixed["nested"] ?? "", parsed["nested"] ?? ""), "export roundtrip: nested dictionary is equal")
            check(parsed["aps-environment"] as? String == "production", "export roundtrip: string")
        } else {
            check(false, "export: xml plist should be written and parsed")
        }

        // Raw plist editor keeps dictionaries and their types.
        let nested: [String: Any] = ["flag": true, "count": 3, "list": ["a", "b"] as [String]]
        let raw = EntitlementValues.rawXML(nested)
        switch EntitlementValues.parseRawXML(raw) {
        case .success(let value):
            check(value is [String: Any], "raw editor: dictionary stays a dictionary")
            check(EntitlementValues.same(value, nested), "raw editor: dictionary roundtrip is equal")
        case .failure(let error):
            check(false, "raw editor: dictionary roundtrip failed: \(error.localizedDescription)")
        }
        if case .failure = EntitlementValues.parseRawXML("not a plist") {
            check(true, "raw editor: invalid XML is rejected")
        } else {
            check(false, "raw editor: invalid XML should be rejected")
        }
        let noValueXML = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>other</key><string>x</string></dict></plist>"
        if case .failure = EntitlementValues.parseRawXML(noValueXML) {
            check(true, "raw editor: plist without a value key is rejected")
        } else {
            check(false, "raw editor: plist without a value key should be rejected")
        }

        // 10. File naming helpers.
        check(AppPaths.sanitize("Demo App") == "Demo-App", "sanitize turns spaces into dashes")
        check(AppPaths.sanitize("  ") == "app", "sanitize falls back to app")
        check(AppPaths.sanitize("Bad/Name:Here") == "BadNameHere", "sanitize removes unsafe characters")

        if failures.isEmpty {
            print("All engine tests passed.")
        } else {
            print("\(failures.count) test(s) failed:")
            for failure in failures { print("  - \(failure)") }
            exit(1)
        }
    }
}
