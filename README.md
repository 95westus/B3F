# B3F

**Connect a terminal. Start using your W65C02SXB or W65C816SXB immediately.**

B3F gives your SXB an onboard starting point for booting, recovery, and
experimenting with your own programs.

## Overview

**4 KiB at B3:F** (`$F000-$FFFF`) for W65C02SXB (65C02) and W65C816SXB
(65C816) boards in the 6502 family, with optional matching EDU support.
The 65C816 runs B3F in emulation mode.

B3F was designed by a human for general use on SXB boards. Its code was
written with AI under human direction.

## A starting point on the board

Many board workflows I have encountered depend heavily on a host
computer. A host was used to develop B3F too, but its boot and recovery
foundation lives on the SXB itself.

B3F lets you choose among up to three installed WDCMONv2 images\*, or
retain one monitor bank and use the others as a canvas for your own
programs. Some of the paint is already supplied: a recovery console, RAM
loader, console I/O, and callable ROM services.

I hope this gives other SXB/EDU owners a useful place to start experimenting.

\* Compatible images in B0-B2 run one at a time and share RAM and
peripherals; separate session state is not preserved. The migrator can
preserve one monitor copy in B0; additional images need separate
installation. WDCMONv2 code is not included.

A terminal is needed for interaction and transfers. The current release
has no resident editor or assembler.

## Frozen and tested

**g30 / BASE1, version 0.3.1**, frozen since **2026-11-19**. The Foundation
has been tested in both CPU models and on physical 65C02 and 65C816 boards.
Later readbacks, including 2026-12-07, match the frozen image.

**ACIA hardware qualification is partial.** On 2026-12-18, board 2205
passed initial C3 console input/output checks and standalone RAM streaming
tests. A separate RAM serial utility also passed simultaneous input/output
at 4800, 7200, 9600, 19200 and 115200 baud, restoring the Foundation console
to 9600 baud on exit. These utility tests use their own register driver;
they do not qualify all direct Foundation ABI calls. Other boards, broader
C2/C3 coverage and dedicated direct ACIA ABI qualification remain pending.
The earlier physical-board testing above did not qualify ACIA.

**RAM migrator:** CPU-model tested. Physical factory migration and launch
of a preserved WDCMONv2 copy still await hardware qualification.

Startup begins with a blank line, then:

```text
This is B3F.
261119.010739Z
```

The timestamp identifies the build, not the current time.
`RELEASE.json` records hashes, addresses and verification results.

`B3F.bin` SHA-256:

```text
e11bb79d226429a99668c7299144527d2a0dd9e4c5059174ff3d285d20513988
```

## Files and installation

| File | Use |
| --- | --- |
| `B3F.bin` | Exact 4,096-byte Foundation image |
| `B3F-MIGRATE.bin` | RAM installer with embedded Foundation |
| `B3F-MIGRATE.s19` / `B3F-MIGRATE-816.s19` | CPU-specific installer entries |
| `RELEASE.json` | Package hashes and qualification |

**T48:** SST39SF010A, 128 KiB, linear B0-B3 layout. Program `B3F.bin` at
physical **`0x1F000`**, ending at `0x1FFFF`. File byte zero maps to `0x1F000`.

**RAM installation:** for supported WDCMONv2 machines occupying B3:8-F.
Load at **`$2000`**; the installer uses its own USB/FT245 console.

| CPU | Entry | S-record |
| --- | --- | --- |
| 65C02 | `$2000` | `B3F-MIGRATE.s19` |
| 65C816 | `$2010` | `B3F-MIGRATE-816.s19` |

Choose **`P`** to copy the original 32 KiB B3 bank into **fully erased B0**
and verify it byte for byte before erasing B3:F. **`I`** installs without
that copy.
Confirm with **`Y` + Enter**; **`Q`** or **Ctrl+C** cancels before programming.
Follow each choice with Enter. The installer checks the monitor and flash,
erases only B3:F, and leaves B3:8-E unchanged. Reset after `DONE`.

Preserved monitor bytes come from the board itself. Keep backups private;
no WDC code, documentation or toolchain files are distributed.

## Recovery console

Use USB/FT245 at **115200, 8N1, no flow control**. Reset and press **`S`**;
without a usable boot record, B3F defaults to recovery. Enter redisplays `B3F>`.

| Command | Action |
| --- | --- |
| `?` | Built-in help |
| `L` / `LL` | Load and execute a raw BIN at `$0200` |
| `C1` / `C2` / `C3` | USB / ACIA / both |
| `J0` / `J1` / `J2` | Follow the B0 / B1 / B2 reset vector |
| `RTCC PROBE` | Read EDU RTC oscillator and power-fail status |

ACIA (`C2` / `C3`) has limited hardware qualification as described above;
use USB/FT245 for the established recovery path.

For uploads, wait for `SEND BIN`, then send raw data. The range is
**`$0200-$64FF`**; execution starts after about three seconds of silence.
Use `LL` if the first byte is `$03`. Ctrl+C cancels before data starts;
afterward it is program data. An interrupted transfer can run a partial program.

`J0` selects a preserved monitor in B0. Physical RESET, then `S`, returns
to B3F recovery. No boot catalog or extension setup is needed for `J0`.

**ROM ABI 2:** console I/O, FT245 block transfers, ACIA byte I/O, interrupt
handlers, bare-SXB chip-select animations and EDU buzzer calls.

## What's next

**Onboard assembler:** in development and testing. The standalone version
runs on B3F without other installed extensions. Not included in this release.

**Flash layout:** B3F occupies **B3:F**. ASM runs in RAM and may be stored
across other assigned flash sectors (`Bx:y`). Allocating space per firmware
image can leave unused gaps: the "Swiss cheese" effect.

**Longer-term ideas:** tighter packing, compaction, compression, dynamic
loading and linking, discovery, catalogs, and WTOR services. These would be
optional layers above B3F, with no committed schedule.

## Build and license

Use Python 3.11+ and separately installed `WDC02AS` / `WDCLN` on `PATH`:

```text
python -B tools/foundation_build.py --out build/foundation
python -B tools/build_migrator.py --out build/migrator
```

The builders verify the pinned Foundation image and sources.
B3F and its installer use the [MIT License](LICENSE).
