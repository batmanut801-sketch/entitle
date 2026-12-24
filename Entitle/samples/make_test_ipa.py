#!/usr/bin/env python3
"""Builds small fake IPAs for the Entitle engine tests. No third-party libraries."""
import datetime
import plistlib
import struct
import sys
import zipfile
from pathlib import Path


def xml_plist(obj) -> bytes:
    return plistlib.dumps(obj, fmt=plistlib.FMT_XML)


def entitlements_blob(entitlements: dict) -> bytes:
    xml = xml_plist(entitlements)
    return struct.pack(">II", 0xFADE7171, 8 + len(xml)) + xml


def super_blob(entitlements: dict) -> bytes:
    blob = entitlements_blob(entitlements)
    header_size = 12 + 8
    index = struct.pack(">II", 5, header_size)  # CSSLOT_ENTITLEMENTS
    total = header_size + len(blob)
    return struct.pack(">III", 0xFADE0CC0, total, 1) + index + blob


def thin_macho(entitlements: dict, cputype: int = 0x0100000C) -> bytes:
    sig = super_blob(entitlements)
    header_size = 32
    cmdsize = 16
    sig_offset = header_size + cmdsize
    header = struct.pack("<IIIIIIII", 0xFEEDFACF, cputype, 0, 2, 1, cmdsize, 0, 0)
    command = struct.pack("<IIII", 0x1D, cmdsize, sig_offset, len(sig))
    return header + command + sig


def fat_macho(slices) -> bytes:
    n = len(slices)
    header = struct.pack(">II", 0xCAFEBABE, n)
    entries = b""
    body = b""
    offset = 8 + 20 * n
    for cpu, data in slices:
        entries += struct.pack(">IIIII", cpu, 0, offset, len(data), 12)
        pad = (16 - len(data) % 16) % 16
        body += data + b"\x00" * pad
        offset += len(data) + pad
    return header + entries + body


def cms_wrap(plist_bytes: bytes) -> bytes:
    # A fake CMS wrapper: binary prefix, the XML plist, and a binary suffix.
    return b"\x30\x82\x01\x00FAKE-CMS-SIGNATURE" + plist_bytes + b"\x00\x01\x02FAKE-CMS-TRAILER"


def make_profile(entitlements: dict, devices=None) -> bytes:
    profile = {
        "Name": "Entitle Test Profile",
        "TeamIdentifier": ["TEAM123456"],
        "TeamName": "Frank Test Team",
        "ApplicationIdentifierPrefix": ["TEAM123456"],
        "ExpirationDate": datetime.datetime(2030, 6, 15, 12, 0, 0),
        "Entitlements": entitlements,
    }
    if devices is not None:
        profile["ProvisionedDevices"] = devices
    return cms_wrap(xml_plist(profile))


def write_ipa(path: Path, app_name: str, info: dict, profile: bytes, binary: bytes, include_profile=True, include_binary=True):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as zf:
        zf.writestr(f"Payload/{app_name}.app/Info.plist", xml_plist(info))
        if include_profile:
            zf.writestr(f"Payload/{app_name}.app/embedded.mobileprovision", profile)
        if include_binary:
            zf.writestr(f"Payload/{app_name}.app/{info['CFBundleExecutable']}", binary)
        zf.writestr(f"Payload/{app_name}.app/AppIcon60x60@2x.png", b"fake")


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/entitle-test")
    out.mkdir(parents=True, exist_ok=True)

    plain = {
        "application-identifier": "TEAM123456.com.example.demo",
        "com.apple.developer.team-identifier": "TEAM123456",
        "keychain-access-groups": ["TEAM123456.com.example.demo"],
        "get-task-allow": False,
    }
    signed = {
        "application-identifier": "TEAM123456.com.example.demo",
        "get-task-allow": True,
        "aps-environment": "production",
    }
    info = {
        "CFBundleIdentifier": "com.example.demo",
        "CFBundleDisplayName": "Demo App",
        "CFBundleExecutable": "Demo",
        "CFBundleShortVersionString": "2.3.4",
        "CFBundleVersion": "42",
    }
    write_ipa(
        out / "demo.ipa",
        "Demo",
        info,
        make_profile(plain, devices=["00008110-0000000000000001", "00008110-0000000000000002"]),
        thin_macho(signed),
    )

    # Fat binary: x86_64 slice first, arm64 slice second. Only the arm64 slice has get-task-allow true.
    other = {"application-identifier": "TEAM123456.com.example.fat", "get-task-allow": False}
    arm = {"application-identifier": "TEAM123456.com.example.fat", "get-task-allow": True}
    info_fat = dict(info, CFBundleIdentifier="com.example.fat", CFBundleDisplayName="Fat App", CFBundleExecutable="Fat")
    fat = fat_macho([(0x01000007, thin_macho(other, cputype=0x01000007)), (0x0100000C, thin_macho(arm, cputype=0x0100000C))])
    write_ipa(out / "fat.ipa", "Fat", info_fat, make_profile({"application-identifier": "TEAM123456.com.example.fat"}), fat)

    # Profile only: the binary has no code signature command.
    unsigned_binary = struct.pack("<IIIIIIII", 0xFEEDFACF, 0x0100000C, 0, 2, 0, 0, 0, 0)
    info_prof = dict(info, CFBundleIdentifier="com.example.profonly", CFBundleDisplayName="Profile Only", CFBundleExecutable="ProfOnly")
    write_ipa(
        out / "profileonly.ipa",
        "ProfOnly",
        info_prof,
        make_profile({"application-identifier": "TEAM123456.com.example.profonly", "aps-environment": "development"}),
        unsigned_binary,
    )

    # No profile and no signature.
    info_none = dict(info, CFBundleIdentifier="com.example.none", CFBundleDisplayName="No Entitlements", CFBundleExecutable="None")
    write_ipa(out / "nosources.ipa", "None", info_none, b"", unsigned_binary, include_profile=False)

    # Signature only: no profile.
    info_sig = dict(info, CFBundleIdentifier="com.example.sigonly", CFBundleDisplayName="Signature Only", CFBundleExecutable="SigOnly")
    write_ipa(
        out / "signatureonly.ipa",
        "SigOnly",
        info_sig,
        b"",
        thin_macho({"application-identifier": "TEAM123456.com.example.sigonly", "get-task-allow": True}),
        include_profile=False,
    )

    # Bad profile: no XML plist inside embedded.mobileprovision.
    info_bad = dict(info, CFBundleIdentifier="com.example.badprofile", CFBundleDisplayName="Bad Profile", CFBundleExecutable="BadProfile")
    write_ipa(out / "badprofile.ipa", "BadProfile", info_bad, b"garbage without a plist", unsigned_binary)

    (out / "notanipa.ipa").write_bytes(b"this is not a zip archive")
    (out / "sample.entitlements").write_bytes(xml_plist({
        "application-identifier": "TEAM123456.com.example.imported",
        "get-task-allow": True,
        "keychain-access-groups": ["TEAM123456.com.example.imported"],
    }))
    (out / "notaplist.entitlements").write_bytes(b"this is not a plist")
    print("wrote test files to", out)


if __name__ == "__main__":
    main()
