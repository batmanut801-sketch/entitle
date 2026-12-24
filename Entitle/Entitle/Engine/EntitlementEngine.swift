import Foundation

/// Reads an IPA file: Info.plist, embedded.mobileprovision and the app binary's code signature.
enum EntitlementEngine {
    static func analyzeIPA(at ipaURL: URL) -> IPAAnalysis {
        let fileName = ipaURL.lastPathComponent
        let baseName = ipaURL.deletingPathExtension().lastPathComponent
        var analysis = IPAAnalysis(ipaURL: ipaURL, appName: AppPaths.sanitize(baseName))
        EntitleLog.log("--- Analyze IPA: \(fileName) ---")

        let zip: ZipArchive
        do {
            zip = try ZipArchive(url: ipaURL)
        } catch {
            let message = "The file is not a valid IPA archive: \(error.localizedDescription)"
            analysis.notes.append(message)
            EntitleLog.log("ERROR: \(message)")
            return analysis
        }

        // 1. Find Payload/<Name>.app/Info.plist
        let infoEntries = zip.entries.filter { entry in
            let parts = normalized(entry.name).split(separator: "/").map(String.init)
            return parts.count == 3 && parts[0] == "Payload" && parts[1].hasSuffix(".app") && parts[2] == "Info.plist"
        }
        guard let infoEntry = infoEntries.sorted(by: { $0.name < $1.name }).first else {
            let message = "No app bundle was found in the IPA. Entitle expected Payload/<App>.app/Info.plist."
            analysis.notes.append(message)
            EntitleLog.log("ERROR: \(message)")
            return analysis
        }
        let appPrefix = prefixForInfoEntry(infoEntry.name)
        let appFolderName = appPrefix.split(separator: "/").last.map(String.init) ?? ""
        EntitleLog.log("App bundle: \(appPrefix)")

        var bundleID: String?
        var executableName = (appFolderName as NSString).deletingPathExtension
        do {
            let infoData = try zip.data(for: infoEntry)
            if let info = try PropertyListSerialization.propertyList(from: infoData, options: [], format: nil) as? [String: Any] {
                bundleID = info["CFBundleIdentifier"] as? String
                if let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty {
                    executableName = executable
                }
                let display = (info["CFBundleDisplayName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let name = (info["CFBundleName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let chosen = !display.isEmpty ? display : (!name.isEmpty ? name : (appFolderName as NSString).deletingPathExtension)
                analysis.appName = AppPaths.sanitize(chosen)
                analysis.version = info["CFBundleShortVersionString"] as? String
                analysis.build = info["CFBundleVersion"] as? String
                EntitleLog.log("Info.plist: name \(chosen), bundle id \(bundleID ?? "unknown"), version \(analysis.version ?? "?") (\(analysis.build ?? "?"))")
            } else {
                analysis.notes.append("Info.plist could not be read as a dictionary.")
                EntitleLog.log("ERROR: Info.plist is not a dictionary")
            }
        } catch {
            let message = "Info.plist could not be read: \(error.localizedDescription)"
            analysis.notes.append(message)
            EntitleLog.log("ERROR: \(message)")
        }
        analysis.bundleID = bundleID
        analysis.executableName = executableName

        // 2. Provisioning profile
        if let profileEntry = entry(named: appPrefix + "/embedded.mobileprovision", in: zip, caseInsensitive: false) {
            do {
                let data = try zip.data(for: profileEntry)
                EntitleLog.log("embedded.mobileprovision: \(data.count) bytes")
                switch EntitlementPlist.parseProvisioningProfile(data) {
                case .success(let profile):
                    analysis.profileFound = true
                    let entitlements = profile["Entitlements"] as? [String: Any] ?? [:]
                    analysis.profileEntitlements = entitlements
                    analysis.profileInfo = profileInfo(from: profile, entitlements: entitlements, bundleID: bundleID)
                    let devices = analysis.profileInfo.deviceCount.map { String($0) } ?? "not listed"
                    EntitleLog.log("Profile parsed: \(entitlements.count) keys; app id \(analysis.profileInfo.applicationIdentifier ?? "none"); team \(analysis.profileInfo.teamID ?? "none"); devices \(devices)")
                    if entitlements.isEmpty {
                        analysis.notes.append("embedded.mobileprovision was found, but it has no Entitlements dictionary.")
                        EntitleLog.log("WARN: profile has no Entitlements dictionary")
                    }
                case .failure(let error):
                    analysis.profileReadFailed = true
                    let message = "embedded.mobileprovision could not be parsed. \(error.localizedDescription)"
                    analysis.notes.append(message)
                    EntitleLog.log("ERROR: \(message)")
                }
            } catch {
                analysis.profileReadFailed = true
                let message = "embedded.mobileprovision could not be read: \(error.localizedDescription)"
                analysis.notes.append(message)
                EntitleLog.log("ERROR: \(message)")
            }
        } else {
            let message = "No embedded.mobileprovision was found in the IPA."
            analysis.notes.append(message)
            EntitleLog.log("WARN: \(message)")
        }

        // 3. App binary code signature
        var binaryEntry = entry(named: appPrefix + "/" + executableName, in: zip, caseInsensitive: false)
        if binaryEntry == nil {
            binaryEntry = entry(named: appPrefix + "/" + executableName, in: zip, caseInsensitive: true)
        }
        if let binaryEntry {
            EntitleLog.log("App binary: \(binaryEntry.name) (\(binaryEntry.uncompressedSize) bytes)")
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("entitle-binary-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: tempURL) }
            do {
                try zip.extract(binaryEntry, to: tempURL)
                let signature = try CodeSignatureReader.readEntitlements(fromBinaryAt: tempURL)
                analysis.signatureEntitlements = signature
                EntitleLog.log("App signature entitlements: \(signature.count) keys")
                if signature.isEmpty {
                    analysis.notes.append("The app signature has an empty entitlements dictionary.")
                }
            } catch let signatureError as CodeSignatureError {
                switch signatureError {
                case .noEntitlements:
                    let message = "The app binary is signed, but its code signature has no entitlements."
                    analysis.notes.append(message)
                    EntitleLog.log("WARN: \(message)")
                case .noSignature:
                    let message = "The app binary has no code signature, so there are no app signature entitlements."
                    analysis.notes.append(message)
                    EntitleLog.log("WARN: \(message)")
                default:
                    let message = "The app signature could not be read: \(signatureError.localizedDescription)"
                    analysis.notes.append(message)
                    EntitleLog.log("ERROR: \(message)")
                }
            } catch {
                let message = "The app signature could not be read: \(error.localizedDescription)"
                analysis.notes.append(message)
                EntitleLog.log("ERROR: \(message)")
            }
        } else {
            let message = "The app binary \"\(executableName)\" was not found in the IPA, so the app signature could not be read."
            analysis.notes.append(message)
            EntitleLog.log("WARN: \(message)")
        }

        // 4. Merge. The app signature wins when a key is in both.
        var merged = analysis.profileEntitlements
        if let signature = analysis.signatureEntitlements {
            for (key, value) in signature { merged[key] = value }
        }
        analysis.mergedEntitlements = merged

        if analysis.profileFound, let signature = analysis.signatureEntitlements,
           !(analysis.profileEntitlements.isEmpty && signature.isEmpty) {
            let result = diff(profile: analysis.profileEntitlements, signature: signature)
            analysis.sourcesMatch = result.match
            analysis.diffNotes = result.notes
        }

        if merged.isEmpty {
            if analysis.notes.isEmpty {
                analysis.notes.append("No entitlements were found in the provisioning profile or the app signature.")
            }
            EntitleLog.log("Result: no entitlements found")
        } else {
            EntitleLog.log("Result: \(merged.count) merged keys (profile \(analysis.profileEntitlements.count), signature \(analysis.signatureEntitlements?.count ?? 0))")
        }
        return analysis
    }

    // MARK: - Helpers

    static func profileInfo(from profile: [String: Any], entitlements: [String: Any], bundleID: String?) -> ProfileInfo {
        var info = ProfileInfo()
        info.profileName = profile["Name"] as? String
        info.teamName = profile["TeamName"] as? String
        let prefixes = EntitlementValues.stringArray(profile["ApplicationIdentifierPrefix"])
        let teamIDs = EntitlementValues.stringArray(profile["TeamIdentifier"])
        info.teamID = teamIDs.first ?? (entitlements["com.apple.developer.team-identifier"] as? String) ?? prefixes.first
        if let appID = entitlements["application-identifier"] as? String, !appID.isEmpty {
            info.applicationIdentifier = appID
        } else if let prefix = prefixes.first, let bundleID, !bundleID.isEmpty {
            info.applicationIdentifier = "\(prefix).\(bundleID)"
        }
        if let date = profile["ExpirationDate"] as? Date {
            info.expirationDate = date
        }
        if let devices = profile["ProvisionedDevices"] as? [Any] {
            info.deviceCount = devices.count
        }
        if let value = entitlements["get-task-allow"] {
            info.getTaskAllow = EntitlementValues.bool(value)
        }
        return info
    }

    static func diff(profile: [String: Any], signature: [String: Any]) -> (match: Bool, notes: [String]) {
        let profileKeys = Set(profile.keys)
        let signatureKeys = Set(signature.keys)
        let onlyProfile = profileKeys.subtracting(signatureKeys).sorted()
        let onlySignature = signatureKeys.subtracting(profileKeys).sorted()
        var different: [String] = []
        for key in profileKeys.intersection(signatureKeys).sorted() {
            guard let left = profile[key], let right = signature[key] else { continue }
            if !EntitlementValues.same(left, right) { different.append(key) }
        }
        if onlyProfile.isEmpty && onlySignature.isEmpty && different.isEmpty {
            return (true, [])
        }
        var notes: [String] = []
        notes.append("The provisioning profile and the app signature differ. The merged list below uses the app signature value when a key is in both.")
        if !onlyProfile.isEmpty {
            notes.append("Only in the profile: " + onlyProfile.joined(separator: ", "))
        }
        if !onlySignature.isEmpty {
            notes.append("Only in the app signature: " + onlySignature.joined(separator: ", "))
        }
        if !different.isEmpty {
            let parts = different.map { key -> String in
                let left = EntitlementValues.summary(profile[key] ?? "")
                let right = EntitlementValues.summary(signature[key] ?? "")
                return "\(key) (profile: \(left) → signature: \(right))"
            }
            notes.append("Different values: " + parts.joined(separator: "; "))
        }
        return (false, notes)
    }

    private static func normalized(_ name: String) -> String {
        var value = name
        while value.hasPrefix("./") { value.removeFirst(2) }
        while value.hasPrefix("/") { value.removeFirst() }
        return value
    }

    private static func prefixForInfoEntry(_ name: String) -> String {
        let parts = normalized(name).split(separator: "/").map(String.init)
        if parts.count >= 3 { return parts[0] + "/" + parts[1] }
        return ""
    }

    private static func entry(named path: String, in zip: ZipArchive, caseInsensitive: Bool) -> ZipEntry? {
        let target = normalized(path)
        let lowered = target.lowercased()
        return zip.entries.first { entry in
            let name = normalized(entry.name)
            return caseInsensitive ? name.lowercased() == lowered : name == target
        }
    }
}
