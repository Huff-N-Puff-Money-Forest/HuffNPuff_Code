"""Audit built Runner.app to guarantee EVC archives and source files are absent."""

import sys
from pathlib import Path

_FORBIDDEN_DIRS = {"evc_stub", "evc_remote", "platform_app", "platform_hot"}
_FORBIDDEN_EXTS = {".evc", ".qjs"}


def audit_bundle(app_bundle: Path) -> None:
    if not app_bundle.is_dir():
        sys.exit(f"error: App bundle directory not found: {app_bundle}")

    repo_root = Path(__file__).resolve().parents[2]
    source_index: dict[str, list[Path]] = {}
    for folder in _FORBIDDEN_DIRS:
        folder_path = repo_root / folder
        if not folder_path.is_dir():
            continue
        for dart_file in folder_path.rglob("*.dart"):
            source_index.setdefault(dart_file.name, []).append(dart_file)

    for item in app_bundle.rglob("*"):
        if item.suffix in _FORBIDDEN_EXTS:
            sys.exit(f"error: Prohibited bytecode asset bundled: {item}")
        if (
            item.name in _FORBIDDEN_DIRS
            and item.parent.name in {app_bundle.name, "flutter_assets"}
        ):
            sys.exit(f"error: Prohibited module directory bundled: {item}")
        if item.is_file() and item.name in source_index:
            blob = item.read_bytes()
            if any(src.read_bytes() == blob for src in source_index[item.name]):
                sys.exit(f"error: Prohibited EVC source bundled: {item}")


if __name__ == "__main__":
    audit_bundle(Path(sys.argv[1]))
