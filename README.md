# B3F

**Connect a terminal. Start using your W65C02SXB or W65C816SXB immediately.**

B3F gives your SXB an onboard starting point for booting, recovery, and
experimenting with your own programs.

## Overview

B3F is a standalone boot and recovery foundation for W65C02SXB (65C02)
and W65C816SXB (65C816) boards in the 6502 family, with or without the
matching EDU. It occupies one 4 KiB flash sector: **B3:F**, CPU addresses
**`$F000-$FFFF`**. The 65C816 runs B3F in emulation mode.

This release contains the frozen B3F foundation and a RAM-based installer.
Other optional components remain outside this release.

## Authorship and purpose

B3F was designed by a human for general use on SXB boards, with optional
EDU support. Its code was written with AI under human direction.

## A starting point on the board

Many board workflows I have encountered depend heavily on a host
computer. A host was used to develop B3F too, but its boot and recovery
foundation lives on the SXB itself.

B3F lets you choose among up to three installed WDCMONv2 images\*, or
retain one monitor bank and use the others as
a canvas for your own programs. Some of the paint is already supplied:
a recovery console, RAM loader, console I/O, and callable ROM services.

I hope this gives other SXB/EDU owners a useful place to start experimenting.

\* Compatible images in B0-B2 run one at a time and share RAM and
peripherals; separate session state is not preserved. The supplied
migrator can preserve one monitor copy in B0. Additional monitor images
need separate installation. WDCMONv2 code is not included.

A terminal is still needed for interaction; a host computer can provide
that terminal and transfer programs. The included "paint" is the existing
services described above; the public B3F sector does not include a resident
editor or assembler.

## Frozen and tested

B3F **g30 / BASE1**, version **0.3.1**, has been frozen since
**2026-11-19**. Its startup output begins with a blank line followed by:

```text
This is B3F.
261119.010739Z
```

The fixed timestamp identifies the firmware build. It is not the board's
current time.

The frozen foundation has CPU-model coverage on both W65C02 and W65C816
emulation, and has been exercised on physical 65C02 and 65C816 boards.
Later full-flash readbacks, including checks on 2026-12-07, confirm the
installed foundation still matches the frozen g30 image. Model checks cover
startup and recovery, console selection and receive-error isolation, the
RAM loader, reset-vector handoff, and the public ROM interfaces.

The RAM migrator has separate qualification from the installed foundation.
Its CPU-model checks exercise its actual assembled code. Physical
factory-to-B3F migration and launch of a preserved WDCMONv2 copy remain to
be qualified on hardware. The release manifest records the package's build
and verification results.

## Release files

| File | Purpose |
| --- | --- |
| `B3F.bin` | The exact 4,096-byte B3:F image for a programmer |
| `B3F-MIGRATE.bin` | RAM installer, including that same B3F image |
| `B3F-MIGRATE.s19` | RAM installer with the 65C02 entry address |
| `B3F-MIGRATE-816.s19` | RAM installer with the 65C816 entry address |
| `RELEASE.json` | Image hashes, addresses, build and verification results |

`B3F.bin` SHA-256:

```text
e11bb79d226429a99668c7299144527d2a0dd9e4c5059174ff3d285d20513988
```

## T48 programming

For the 128 KiB flash chip's linear B0-B3 layout:

| Item | Address or size |
| --- | --- |
| File | `B3F.bin` |
| Flash device | SST39SF010A, 128 KiB |
| Length | `0x1000` bytes |
| Physical chip start address | **`0x1F000`** |
| Physical chip end address | `0x1FFFF` inclusive |
| Board bank and CPU address | `B3:$F000-$FFFF` |

File byte zero maps to physical chip address `0x1F000`.

## RAM installation from WDCMONv2

Use this installer on a machine whose existing WDCMONv2 occupies
**B3:8-F** (`B3:$8000-$FFFF`). Load the RAM image at **`$2000`**.
Use the entry address for the board's CPU:

| CPU | Raw BIN entry | S-record file |
| --- | --- | --- |
| W65C02 | `$2000` | `B3F-MIGRATE.s19` |
| W65C816 | `$2010` | `B3F-MIGRATE-816.s19` |

The 65C816 entry normalizes CPU state for the installer. The program runs
from RAM and uses its own USB/FT245 console. It checks the existing monitor
and flash device before offering installation.

At the installer prompt, enter a choice followed by Enter:

- **`P`** preserves the board's original **B3:8-F in B0:8-F**, then installs
  B3F. The entire B0 bank must be erased. The installer compares the saved
  copy byte for byte before erasing B3:F.
- **`I`** installs B3F without making that monitor copy.
- **`Q`** or **Ctrl+C** cancels before programming.

Enter **`Y`** followed by Enter to confirm the selected operation. Only
B3:F is erased for the B3F installation; B3:8-E stay unchanged. The
preservation option uses B0 for the complete original 32 KiB monitor bank.
No persistent boot catalog, journal or extension setup is required.

After successful installation, reset and press **`S`** at B3F's boot
chooser to enter recovery. From `B3F>`, **`J0`** follows the preserved B0
reset vector. Physical RESET returns to B3F; press `S` again for recovery.

Preservation copies the monitor already on that board at run time. Keep
monitor backups and any images containing those bytes private. This release
contains no WDC monitor code, monitor binaries, vendor documentation or
vendor toolchain files.

## Recovery console

Connect to USB/FT245 with the usual **115200, 8N1, no flow control** terminal
settings. Press `S` at the boot chooser. With no usable boot record, B3F
selects recovery. Press Enter to display **`B3F>`** again.

| Command | Action |
| --- | --- |
| `?` | Show the built-in help |
| `L` | Receive a raw RAM program at `$0200`, then execute it |
| `LL` | Receive a raw RAM program whose first byte must be treated as data |
| `C1` | Select USB/FT245 for this session |
| `C2` | Select ACIA for this session |
| `C3` | Enable both console paths for this session |
| `J0`, `J1`, `J2` | Start the selected bank through its reset vector |
| `RTCC PROBE` | Read the EDU RTC's basic oscillator and power-fail status |

For a RAM upload, enter `L`, wait for `SEND BIN`, then send the program as
a raw binary file. The load range is **`$0200-$64FF`**. B3F executes at
`$0200` after about three seconds without more data. Ctrl+C cancels at
`SEND BIN` before the first data byte; after data begins, every byte is
program data. Use `LL` when the first byte is `$03`. An interrupted raw
transfer can leave a partial executable in RAM.

B3F also provides resident console calls, FT245 block I/O, ACIA byte I/O,
interrupt-handler entry points, bare-SXB chip-select animations and the EDU
buzzer interface. Its public ROM ABI is version 2. Boot and recovery work
with the foundation sector alone.

## Building

The published source builds with Python 3.11 or later and separately
installed `WDC02AS` and `WDCLN` on `PATH`:

```text
python -B tools/foundation_build.py --out build/foundation
python -B tools/build_migrator.py --out build/migrator
```

The foundation builder checks its frozen source and output hashes. The
migrator embeds the pinned `B3F.bin`. The toolchain must be obtained
separately; its executables, source and documentation are not distributed
with B3F.

## License

B3F and its installer are released under the [MIT License](LICENSE).
The license applies to the project's own published files.
