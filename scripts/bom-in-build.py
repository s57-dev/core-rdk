#!/usr/bin/env python3
"""Compare core-v-components.json against packagegroup-core-rdk.

Prints (and optionally writes) a simple markdown table showing which BOM
components are installed by the Core image packagegroup and which are not.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# JSON display name → BitBake PN(s) that mean "included".
# Multiple PNs: any match in the packagegroup counts as included.
# None: OSS / ignored — expected from poky/OE, not from the Core packagegroup.
COMPONENT_PNS: dict[str, list[str] | None] = {
    "AppGateway": ["entservices-appgateway"],
    "AvOutput": ["entservices-avoutput"],
    "Bluetooth Manager": ["bluetooth-mgr"],
    "bluetooth-core": ["bluetooth-core"],
    "BlueZ": None,
    "BreakPad": None,
    "Casting": ["entservices-casting"],
    "cimplog": ["cimplog"],
    "Common Utilities": ["commonutilities"],
    "Connectivity": ["entservices-connectivity"],
    "Control Manager (video)": ["ctrlm"],
    "DBUS": None,
    "Device Settings": ["devicesettings"],
    "DeviceAndDisplay": ["entservices-deviceanddisplay", "entservices-deviceinfo", "entservices-displaysettings"],
    "Dobby": ["dobby"],
    "Dobby Thunder Plugin": ["dobby-thunderplugin"],
    "Entservices APIs": ["entservices-apis"],
    "FirmwareDownload": ["entservices-firmwaredownload"],
    "FirmwareUpdate": ["entservices-firmwareupdate"],
    "Gstreamer Rialto Plugin": ["rialto-gstreamer"],
    "HDMI CEC Header": ["hdmicecheader"],
    "HDMICec": ["hdmicec"],
    "iarmbus": ["iarmbus"],
    "Infrastructure Services": ["entservices-infra"],
    "InputOutput": None,  # ignored by policy
    "libSysCallWrapper": ["libsyswrapper"],
    "libunpriv": ["libunpriv"],
    "MediaAndDrm": ["entservices-mediaanddrm"],
    "memcr": ["memcr"],
    "new RDK AppManagers components": ["entservices-appmanagers"],
    "OpenSSL": None,
    "PackageManager": ["packagemanager"],
    "Peripherals": ["entservices-peripherals"],
    "Protobuf": None,
    "RBUS": ["rbus"],
    "RDK Logger": ["rdk-logger"],
    "RDK V Firmware Upgrader": ["rdkfwupdater", "rdkfwupgrader"],
    "RDK Window Manager": ["rdk-window-manager", "rdkwindowmanager"],
    "rdkcertconfig": ["rdk-cert-config", "rdkcertconfig"],
    "Remote Feature control": ["rfc"],
    "Rialto": ["rialto", "rialto-client", "rialto-server"],
    "Rialto OCDM": ["rialto-ocdm"],
    "Rialto Server": ["rialto", "rialto-server"],
    "RunTime": ["entservices-runtime"],
    "SoftwareUpdate": ["entservices-maintenancemanager"],
    "sysint": ["sysint"],
    "System Time Manager": ["systimemgr"],
    "Systemd": None,
    "telemetry": ["telemetry"],
    "ThunderJS": ["thunderjs"],
    "trower-base64": None,
    "Wayland": None,
    "wdmp-c (WebPA Data model parser)": ["wdmp-c"],
    "Westeros": ["westeros"],
    "WPE Client Libraries": ["libwpe"],
    "WPE WebKit": ["wpewebkit"],
    "WPEFramework": ["wpeframework"],
    "WPEFramework UI": ["wpeframework-ui"],
}

IGNORED = {"InputOutput", "entservices-inputoutput"}


def parse_packagegroup_rdepends(path: Path) -> set[str]:
    text = path.read_text(encoding="utf-8")
    match = re.search(r'^RDEPENDS:\$\{PN\}\s*=\s*"([^"]*)"', text, re.M | re.S)
    if not match:
        raise SystemExit(f"error: no RDEPENDS:${{PN}} found in {path}")
    pkgs: set[str] = set()
    for tok in match.group(1).split():
        if tok.endswith("\\"):
            tok = tok[:-1]
        tok = tok.strip()
        if tok:
            pkgs.add(tok)
    return pkgs


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--json",
        type=Path,
        default=ROOT / "docs" / "core-components" / "core-v-components.json",
        help="Path to core-v-components.json",
    )
    parser.add_argument(
        "--packagegroup",
        type=Path,
        default=ROOT
        / "meta-core-rdk"
        / "recipes-core"
        / "packagegroups"
        / "packagegroup-core-rdk.bb",
        help="Path to packagegroup-core-rdk.bb",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=None,
        help="Write markdown here (default: stdout)",
    )
    args = parser.parse_args()

    if not args.json.is_file():
        print(f"error: BOM JSON not found: {args.json}", file=sys.stderr)
        return 2
    if not args.packagegroup.is_file():
        print(f"error: packagegroup not found: {args.packagegroup}", file=sys.stderr)
        return 2

    components = json.loads(args.json.read_text(encoding="utf-8"))["components"]
    installed = parse_packagegroup_rdepends(args.packagegroup)

    lines = [
        "# Core-V components in build",
        "",
        f"BOM: `{args.json}`  ",
        f"Packagegroup: `{args.packagegroup}`",
        "",
        "| Component | PN | In build | Notes |",
        "|-----------|----|----------|-------|",
    ]

    in_count = 0
    out_count = 0
    oss_count = 0

    for comp in components:
        name = comp["name"]
        layer = comp.get("layer", "")
        pns = COMPONENT_PNS.get(name, [])

        if name in IGNORED or pns is None:
            note = "ignored" if name in IGNORED else "OSS / distro (not in Core packagegroup)"
            pn_cell = "—"
            in_build = "—"
            oss_count += 1
        elif not pns:
            note = "unmapped"
            pn_cell = "UNMAPPED"
            in_build = "no"
            out_count += 1
        else:
            hits = [p for p in pns if p in installed]
            pn_cell = ", ".join(f"`{p}`" for p in pns)
            if hits:
                in_build = "yes"
                note = ""
                in_count += 1
            else:
                in_build = "no"
                note = "recipe missing or not in packagegroup"
                out_count += 1

        lines.append(
            f"| {name} | {pn_cell} | {in_build} | {note} |"
        )

    lines.extend(
        [
            "",
            f"**Summary:** in build={in_count}, not in build={out_count}, "
            f"OSS/ignored={oss_count}, total={len(components)}",
            "",
        ]
    )

    md = "\n".join(lines)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(md, encoding="utf-8")
        print(f"wrote {args.output}", file=sys.stderr)
    else:
        print(md)
    return 0


if __name__ == "__main__":
    sys.exit(main())
