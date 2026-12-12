"""Create or verify an allowlisted B3F-only public export, without Git history."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import zipfile

if __package__:
    from . import foundation_build
else:
    import foundation_build


ROOT = Path(__file__).resolve().parents[1]
PROJECT_FILES = ("README.md", "LICENSE", "B3F.bin", "B3F_RELEASE.json",
                 "tools/foundation_build.py", "tools/build_migrator.py",
                 "tools/release_b3f.py", "src/migration/b3f-migrate.asm")
MIGRATOR_FILES = ("B3F-MIGRATE.bin", "B3F-MIGRATE.s19", "B3F-MIGRATE-816.s19")
PUBLIC_IGNORE = """/build/
/private/
/backups/
/readbacks/
__pycache__/
*.pyc
*.lst
*.map
*.sym
*.obj
*.dump
*.rom
*.bin
!/B3F.bin
!/B3F-MIGRATE.bin
"""
PUBLIC_ATTRIBUTES = "* text=auto eol=lf\n*.bin binary\n"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def safe_name(name):
    path = Path(name)
    if path.is_absolute() or ".." in path.parts or "\\" in name or ":" in name:
        raise ValueError(f"Unsafe public path: {name}")
    return path


def verify_export(directory):
    directory = Path(directory).resolve()
    release = json.loads((directory / "RELEASE.json").read_text(encoding="utf-8"))
    paths = list(directory.rglob("*"))
    if any(path.name.lower() == ".git" for path in paths):
        raise ValueError("Public export must not contain Git history or metadata")
    actual = {path.relative_to(directory).as_posix() for path in paths if path.is_file()}
    if actual != set(release["files"]) | {"RELEASE.json"}:
        raise ValueError("Export contains missing or additional files outside RELEASE.json")
    for name, expected in release["files"].items():
        path = directory / safe_name(name)
        if path.is_symlink() or path.resolve().relative_to(directory).as_posix() != name:
            raise ValueError(f"Export contains a link or noncanonical path: {name}")
        data = path.read_bytes()
        if len(data) != expected["bytes"] or digest(data) != expected["sha256"]:
            raise ValueError(f"Export file differs from its manifest: {name}")
    manifest = json.loads((directory / "B3F_RELEASE.json").read_text(encoding="utf-8"))
    rom = (directory / "B3F.bin").read_bytes()
    foundation_build.verify_hash("B3F.bin", rom, manifest["sha256"])
    if len(rom) != 4096 or release["foundation"]["physical_chip_address"] != "0x1F000":
        raise ValueError("Incorrect Foundation size or physical address")
    if foundation_build.source_files(directory) != sorted(manifest["sources"]):
        raise ValueError("Export's source include closure differs from its manifest")
    for name, expected in manifest["sources"].items():
        foundation_build.verify_hash(name, (directory / name).read_bytes().replace(b"\r\n", b"\n"), expected)
    migrator = (directory / MIGRATOR_FILES[0]).read_bytes()
    if migrator.count(rom) != 1:
        raise ValueError("Migrator must embed exactly one complete pinned B3F sector")
    origin = int(release["migrator"]["load_address"], 16)
    for name in MIGRATOR_FILES[1:]:
        memory = foundation_build.cells(directory / name)
        if set(memory) != set(range(origin, origin + len(migrator))):
            raise ValueError(f"Unexpected address range in {name}")
        if bytes(memory[address] for address in sorted(memory)) != migrator:
            raise ValueError(f"S-record payload differs from migrator BIN: {name}")
        entry = 0x2010 if name == "B3F-MIGRATE-816.s19" else 0x2000
        if (directory / name).read_text(encoding="ascii") != foundation_build.s19(migrator, origin, entry):
            raise ValueError(f"S-record format or entry address differs: {name}")
    expected_files = set(PROJECT_FILES) | set(manifest["sources"]) | set(MIGRATOR_FILES)
    expected_files |= {".gitignore", ".gitattributes", "RELEASE.json"}
    if actual != expected_files:
        raise ValueError("Export does not match the B3F-only publication allowlist")
    return {"files_verified": len(actual), "foundation_sha256": digest(rom),
            "migrator_sha256": digest(migrator), "allowlist_verified": True}


def read_qualification(path, root, migrator):
    if path is None:
        return {"status": "not supplied for this package build", "hardware_qualified": False}
    receipt = json.loads(Path(path).read_text(encoding="utf-8"))
    if not receipt.get("passed") or receipt.get("artifact_sha256") != digest(migrator):
        raise ValueError("Model qualification must pass for this exact migrator binary")
    sources = receipt.get("source_sha256", {})
    required = {"tools/build_migrator.py", "tools/foundation_build.py", "src/migration/b3f-migrate.asm"}
    if not required.issubset(sources):
        raise ValueError("Qualification receipt does not bind all migrator build sources")
    for name, expected in sources.items():
        foundation_build.verify_hash(name, (root / safe_name(name)).read_bytes().replace(b"\r\n", b"\n"), expected)
    return {"status": "passed", "tests_run": receipt["tests_run"],
            "cpu_models": receipt["cpu_models"], "artifact_sha256": receipt["artifact_sha256"],
            "hardware_qualified": False}


def build(out, *, root=ROOT, qualification=None):
    root, out = Path(root).resolve(), Path(out).resolve()
    archive = out.with_name(out.name + ".zip")
    if out.exists() or archive.exists():
        raise ValueError("Use a fresh export directory and ZIP path")
    if __package__:
        from . import build_migrator
    else:
        import build_migrator
    manifest = json.loads((root / "B3F_RELEASE.json").read_text(encoding="utf-8"))
    if foundation_build.source_files(root) != sorted(manifest["sources"]):
        raise ValueError("Foundation source manifest does not match its include closure")
    names = sorted(set(PROJECT_FILES) | set(manifest["sources"]))
    with tempfile.TemporaryDirectory(prefix="b3f-publication-") as temporary:
        temporary = Path(temporary)
        candidate = temporary / "public"
        for name in names:
            source = root / safe_name(name)
            if source.is_symlink():
                raise ValueError(f"Public inputs must be ordinary files: {name}")
            target = candidate / name
            target.parent.mkdir(parents=True, exist_ok=True)
            data = source.read_bytes()
            if not name.endswith(".bin"):
                data = data.replace(b"\r\n", b"\n")
            target.write_bytes(data)
        (candidate / ".gitignore").write_text(PUBLIC_IGNORE, encoding="ascii", newline="\n")
        (candidate / ".gitattributes").write_text(PUBLIC_ATTRIBUTES, encoding="ascii", newline="\n")
        foundation = foundation_build.build(temporary / "foundation", root=candidate)
        build_migrator.build(temporary / "migrator", root=candidate)
        for name in MIGRATOR_FILES:
            shutil.copyfile(temporary / "migrator" / name, candidate / name)
        migrator = (candidate / MIGRATOR_FILES[0]).read_bytes()
        model_results = read_qualification(qualification, root, migrator)
        files = {path.relative_to(candidate).as_posix(): {"bytes": path.stat().st_size,
                 "sha256": digest(path.read_bytes())}
                 for path in sorted(candidate.rglob("*")) if path.is_file()}
        release = {"format": 1, "project": "B3F", "version": manifest["version"],
                   "generation": manifest["generation"],
                   "scope": "B3:F Foundation and RAM migration installer only",
                   "foundation": {"bytes": 4096, "physical_chip_address": "0x1F000",
                                  "cpu_window": "B3:$F000-$FFFF", "sha256": manifest["sha256"]},
                   "migrator": {"load_address": "0x2000", "65c02_entry": "0x2000",
                                "65c816_entry": "0x2010", "sha256": digest(migrator)},
                   "verification": {"foundation": foundation, "migrator_models": model_results,
                                    "vendor_files_distributed": False, "private_git_history_included": False},
                   "files": files}
        (candidate / "RELEASE.json").write_text(json.dumps(release, indent=2) + "\n",
                                                encoding="utf-8", newline="\n")
        result = verify_export(candidate)
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copytree(candidate, out)
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as package:
        for path in sorted(out.rglob("*")):
            if path.is_file():
                info = zipfile.ZipInfo(path.relative_to(out).as_posix(), (2026, 11, 19, 1, 7, 40))
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = 0o100644 << 16
                package.writestr(info, path.read_bytes())
    return {"directory": str(out), "archive": str(archive), "verification": result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--out", type=Path, help="create a fresh public directory and ZIP")
    mode.add_argument("--verify", type=Path, help="verify every file in a public directory")
    parser.add_argument("--qualification", type=Path, help="private exact-build model qualification receipt")
    args = parser.parse_args()
    if args.verify and args.qualification:
        parser.error("--qualification applies only to --out")
    result = verify_export(args.verify) if args.verify else build(args.out, qualification=args.qualification)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
