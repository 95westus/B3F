"""Rebuild only the frozen 4096-byte B3F Foundation, using external WDC tools."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
RAM_ORIGIN, F_ORIGIN, WORKER_ORIGIN = 0x0200, 0xF000, 0x7800
FLASH_VECTORS, ADDRESS_LIMIT = 0xFFE4, 0x10000
MODULES = ("str8n-v2-worker", "str8n-v2-vectors", "str8n-v2-boot", "flash-vectors")


def source_files(root=ROOT):
    """Return the exact transitive include closure, including labelled INCLUDEs."""
    root = Path(root).resolve()
    seen = set()

    def visit(path):
        path = path.resolve()
        name = path.relative_to(root).as_posix()
        if name in seen:
            return
        seen.add(name)
        for include in re.findall(r'(?im)\bINCLUDE\s+"([^\"]+)"',
                                  path.read_text(encoding="ascii")):
            target = path.parent / include
            if not target.is_file():
                target = root / "src/include" / include
            visit(target)

    for module in MODULES:
        visit(root / "src/core" / f"{module}.asm")
    return sorted(seen)


def verify_hash(name, data, expected):
    digest = hashlib.sha256(data).hexdigest()
    if digest != expected:
        raise ValueError(f"{name} differs from its pinned SHA-256: {digest}")


def cells(path):
    memory = {}
    for line in path.read_text(encoding="ascii").splitlines():
        if not line:
            continue
        if not re.fullmatch(r"S[019][0-9a-fA-F]+", line):
            raise ValueError(f"Unsupported S-record in {path.name}")
        record = bytes.fromhex(line[2:])
        if len(record) < 4 or len(record) != record[0] + 1 or sum(record) & 0xFF != 0xFF:
            raise ValueError(f"Invalid S-record in {path.name}")
        if line[1] == "1":
            start = int.from_bytes(record[1:3], "big")
            for address, value in enumerate(record[3:-1], start):
                if address in memory:
                    raise ValueError(f"Duplicate address ${address:04X} in {path.name}")
                memory[address] = value
    return memory


def linked_symbols(path):
    return {name: int(value, 16) for value, name in re.findall(
        r"^\s*([0-9a-fA-F]{8})\s+(\w+)\s*$", path.read_text(encoding="ascii"), re.MULTILINE)}


def assemble(core, assembler, linker, module, start, end_symbol):
    for command in (
        [assembler, "-G", "-L", "-S", "-W", "-I", "../include", f"{module}.asm"],
        [linker, "-g", "-s", "-t", f"-c{start:04X}", "-hm19", "-j",
         "-o", f"{module}.s19", f"{module}.obj"],
    ):
        result = subprocess.run(command, cwd=core, capture_output=True, text=True)
        if result.returncode:
            raise RuntimeError(f"{module}: {Path(command[0]).name} exited {result.returncode}\n"
                               f"{result.stdout}{result.stderr}")
    symbols = linked_symbols(core / f"{module}.map")
    end = symbols[end_symbol]
    memory = cells(core / f"{module}.s19")
    if not memory or set(memory) != set(range(start, end)):
        raise ValueError(f"{module}: linked bytes exceed the expected contiguous range")
    return bytes(memory[address] for address in range(start, end))


def byte_directives(data):
    return "".join(" DB " + ",".join(f"${value:02X}" for value in data[start:start + 16]) + "\n"
                   for start in range(0, len(data), 16))


def pack_worker(data):
    end = WORKER_ORIGIN + len(data)
    if not data or end + 7 >= 0x7C00 or end & 0xFF > 0xF8:
        raise ValueError("The reset worker and its token guard must fit below $7C00")
    costs = [0] * (len(data) + 1)
    tokens = [None] * len(data)
    for position in reversed(range(len(data))):
        value = data[position]
        literal = bytes((0x70, value)) if 0x70 <= value <= 0x76 else bytes((value,))
        best = len(literal) + costs[position + 1]
        tokens[position] = literal, 1
        limit = min(8, len(data) - position)
        for distance in range(1, min(256, position) + 1):
            length = 0
            while length < limit and data[position + length] == data[position + length - distance]:
                length += 1
            for count in range(3, length + 1):
                cost = 2 + costs[position + count]
                if cost < best:
                    best = cost
                    tokens[position] = bytes((0x70 + count - 2, (-distance) & 0xFF)), count
        costs[position] = best
    packed = bytearray()
    position = 0
    while position < len(data):
        token, count = tokens[position]
        packed.extend(token)
        position += count
    return bytes(packed)


def s19(data, address, entry):
    def row(kind, start, payload):
        record = bytes([len(payload) + 3]) + start.to_bytes(2, "big") + payload
        return f"S{kind}{record.hex().upper()}{0xFF - (sum(record) & 0xFF):02X}"
    rows = [row(0, 0, b"B3F component")]
    rows.extend(row(1, address + offset, data[offset:offset + 32])
                for offset in range(0, len(data), 32))
    rows.append(row(9, entry, b""))
    return "\n".join(rows) + "\n"


def build(out, *, root=ROOT):
    root, out = Path(root).resolve(), Path(out).resolve()
    if out.exists():
        raise ValueError(f"Use a fresh output directory: {out}")
    assembler, linker = shutil.which("wdc02as"), shutil.which("wdcln")
    if not assembler or not linker:
        raise RuntimeError("User-installed WDC02AS and WDCLN must be on PATH")
    manifest = json.loads((root / "B3F_RELEASE.json").read_text(encoding="utf-8"))
    names = source_files(root)
    if names != sorted(manifest["sources"]):
        raise ValueError("Foundation include closure differs from the public source manifest")
    for name in names:
        verify_hash(name, (root / name).read_bytes().replace(b"\r\n", b"\n"), manifest["sources"][name])
    verify_hash("B3F.bin", (root / "B3F.bin").read_bytes(), manifest["sha256"])
    with tempfile.TemporaryDirectory(prefix="b3f-foundation-") as staging:
        stage = Path(staging)
        for name in names:
            target = stage / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((root / name).read_bytes().replace(b"\r\n", b"\n"))
        core = stage / "src/core"
        worker = assemble(core, assembler, linker, MODULES[0], WORKER_ORIGIN, "V2W_END")
        vectors = assemble(core, assembler, linker, MODULES[1], 0x7E20, "V2V_END")
        for name, image in (("worker-image.inc", pack_worker(worker)), ("vectors-image.inc", vectors)):
            verify_hash(name, byte_directives(image).encode("ascii"),
                        manifest["sources"][f"src/core/{name}"])
        boot = assemble(core, assembler, linker, MODULES[2], F_ORIGIN, "BOOT_WITH_NMI_END")
        flash_vectors = assemble(core, assembler, linker, MODULES[3], FLASH_VECTORS, "FLASH_VECTORS_END")
        image = boot + flash_vectors
        if len(image) != 4096:
            raise ValueError("B3F must occupy exactly one 4096-byte sector")
        verify_hash("Rebuilt B3F.bin", image, manifest["sha256"])
        if image[0xFA0:0xFE0] != b"\xFF" * 64:
            raise ValueError("The release B3F SC reservation must remain erased")
        if b"\r\nThis is B3F.\r\n261119.010739Z\r\n\0" not in image:
            raise ValueError("The frozen startup banner changed")
    out.mkdir(parents=True)
    (out / "B3F.bin").write_bytes(image)
    (out / "B3F.s19").write_text(s19(image, F_ORIGIN, 0xF004), encoding="ascii", newline="\n")
    return {"bytes": len(image), "sha256": hashlib.sha256(image).hexdigest(),
            "source_files_verified": len(names), "exact_frozen_rebuild": True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(build(args.out), indent=2))


if __name__ == "__main__":
    main()
