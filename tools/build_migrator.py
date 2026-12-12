"""Build the self-contained B3F RAM migrator; never opens a hardware device."""
import argparse
from binascii import crc_hqx
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess

if __package__:
    from .foundation_build import cells, linked_symbols, s19
else:
    from foundation_build import cells, linked_symbols, s19

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = 0x2000
PAYLOAD = 0x4000
END = 0x5000
F_SHA256 = 'e11bb79d226429a99668c7299144527d2a0dd9e4c5059174ff3d285d20513988'


def long_branches(source):
    inverse = dict(BEQ='BNE', BNE='BEQ', BCC='BCS', BCS='BCC',
                   BMI='BPL', BPL='BMI', BVC='BVS', BVS='BVC')
    rows, count = [], 0
    for row in source.splitlines():
        match = re.fullmatch(r'\s*(BEQ|BNE|BCC|BCS|BMI|BPL|BVC|BVS|BRA)\s+(\w+)\s*(?:;.*)?', row)
        if not match:
            rows.append(row)
        elif match[1] == 'BRA':
            rows.append('        JMP ' + match[2])
        else:
            count += 1
            label = 'MIG_LONG_' + str(count)
            rows.extend(('        ' + inverse[match[1]] + ' ' + label,
                         '        JMP ' + match[2], label + ':'))
    return '\n'.join(rows) + '\n'


def build(out, *, root=ROOT):
    root, out = Path(root), Path(out)
    if out.exists():
        raise ValueError('Use a fresh migrator output directory')
    firmware = (root / 'B3F.bin').read_bytes()
    if len(firmware) != 4096 or hashlib.sha256(firmware).hexdigest() != F_SHA256:
        raise ValueError('B3F.bin does not match frozen g30')
    assembler, linker = shutil.which('wdc02as'), shutil.which('wdcln')
    if not assembler or not linker:
        raise RuntimeError('wdc02as and wdcln must be on PATH')
    source = (root / 'src/migration/b3f-migrate.asm').read_text(encoding='ascii')
    out.mkdir(parents=True)
    (out / 'b3f-migrate.asm').write_text(long_branches(source), encoding='ascii', newline='\n')
    logs = []
    for command in ([assembler, '-G', '-L', '-S', '-W', 'b3f-migrate.asm'],
                    [linker, '-g', '-s', '-t', '-c2000', '-hm19', '-j',
                     '-o', 'b3f-migrate.s19', 'b3f-migrate.obj']):
        result = subprocess.run(command, cwd=out, capture_output=True, text=True)
        logs.append(dict(command=command, returncode=result.returncode,
                         stdout=result.stdout, stderr=result.stderr))
        (out / 'build-log.json').write_text(json.dumps(logs, indent=2) + '\n', encoding='utf-8')
        if result.returncode:
            raise RuntimeError('Migrator assembly failed; inspect build-log.json')
    symbols = linked_symbols(out / 'b3f-migrate.map')
    memory = cells(out / 'b3f-migrate.s19')
    if symbols['ENTRY_65C02'] != 0x2000 or symbols['ENTRY_65C816'] != 0x2010:
        raise ValueError('Unexpected migration entries')
    if symbols['MIG_END'] > 0x3FFE or set(memory) != set(range(ORIGIN, symbols['MIG_END'])):
        raise ValueError('Migrator code overlaps its integrity word or is not contiguous')
    code = bytes(memory[a] for a in range(ORIGIN, symbols['MIG_END']))
    image = bytearray(code.ljust(0x1FFE, b'\xFF') + b'\0\0' + firmware)
    checksum = crc_hqx(image[:0x1FFE] + image[0x2000:], 0xFFFF)
    image[0x1FFE:0x2000] = checksum.to_bytes(2, 'little')
    (out / 'B3F-MIGRATE.bin').write_bytes(image)
    (out / 'B3F-MIGRATE.s19').write_text(s19(image, ORIGIN, 0x2000), encoding='ascii', newline='\n')
    (out / 'B3F-MIGRATE-816.s19').write_text(s19(image, ORIGIN, 0x2010), encoding='ascii', newline='\n')
    manifest = dict(format=1, product='B3F RAM MIGRATOR', bytes=len(image),
        sha256=hashlib.sha256(image).hexdigest(), firmware_sha256=F_SHA256,
        load_start=ORIGIN, load_end=END - 1, entry_65c02=0x2000,
        entry_65c816=0x2010, entry_bank=0, payload_start=PAYLOAD,
        zero_page=[0xE0, 0xE9], stack=[0x100, 0x1FF],
        staging=[0x6000, 0x6FFF], scratch=[0x7000, 0x701F],
        flash_chip='SST39SF010A', flash_id=[0xBF, 0xB5],
        erased_sectors=['B3:F'], optional_backup='B3:8-F to fully erased B0:8-F',
        console='FT245 USB', hardware_qualified=False,
        vendor_code_included=False, runtime_vendor_copies='board flash only',
        source_sha256=hashlib.sha256(source.encode('ascii')).hexdigest())
    (out / 'migrator-manifest.json').write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
    (out / 'symbols.json').write_text(json.dumps(symbols, indent=2) + '\n', encoding='utf-8')
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    print(json.dumps(build(args.out), indent=2))


if __name__ == '__main__':
    main()
