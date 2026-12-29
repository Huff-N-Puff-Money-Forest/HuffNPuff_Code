"""Prepare Runner Info.plist Bonjour/LocalNetwork keys before Flutter embed."""

import os
import plistlib
from pathlib import Path

_VM_BONJOUR = "_dartVmService._tcp"
_LOCAL_NET_NOTE = (
    "Allow Flutter development tools on your computer to connect to this app "
    "over the local network for debugging."
)


def sync_debug_bonjour(doc: dict) -> None:
    build_mode = os.environ.get(
        "FLUTTER_BUILD_MODE", os.environ.get("CONFIGURATION", "")
    ).lower()
    wants_vm_service = (
        "release" not in build_mode
        and ("debug" in build_mode or "profile" in build_mode)
        and os.environ.get("DISABLE_PORT_PUBLICATION") != "YES"
    )
    existing = list(doc.get("NSBonjourServices", []))
    if wants_vm_service or _VM_BONJOUR in existing:
        filtered = [entry for entry in existing if entry != _VM_BONJOUR]
        if wants_vm_service or filtered:
            doc["NSBonjourServices"] = filtered
        else:
            doc.pop("NSBonjourServices", None)
    if wants_vm_service:
        doc.setdefault("NSLocalNetworkUsageDescription", _LOCAL_NET_NOTE)
    elif doc.get("NSLocalNetworkUsageDescription") == _LOCAL_NET_NOTE:
        doc.pop("NSLocalNetworkUsageDescription", None)


def run() -> None:
    target = Path(os.environ["BUILT_PRODUCTS_DIR"]) / os.environ["INFOPLIST_PATH"]
    if not target.is_file():
        return
    raw = target.read_bytes()
    parsed = plistlib.loads(raw)
    mutated = dict(parsed)
    sync_debug_bonjour(mutated)
    if mutated != parsed:
        fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
        target.write_bytes(plistlib.dumps(mutated, fmt=fmt, sort_keys=False))


if __name__ == "__main__":
    run()
