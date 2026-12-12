        INCLUDE "b3f-layout.inc"
; "ROM", format, then the fixed ROM jump table.
; Fetching these ROM entries requires the resident flash bank to be visible;
; their returning targets are the same RAM implementations published below.
; Applications in any flash bank call the fixed STR8V2_RAM_* entries after
; checking STR8V2_RAM_SIGNATURE. IRQ must be disabled and decimal mode clear.
; On 816: E=1, D=0, DBR=0, PBR=0. Calls are neither native nor reentrant.
STR8V2_SIGNATURE        EQU     $F000
STR8V2_ROM_FORMAT       EQU     $02
STR8V2_RESET            EQU     $F004
STR8V2_HOLD             EQU     $F007
STR8V2_CON_INIT         EQU     $F00A
STR8V2_PUTC             EQU     $F00D
STR8V2_GETC             EQU     $F010
STR8V2_RAW_POLL         EQU     $F013
STR8V2_CHECK_CANCEL     EQU     $F016
STR8V2_RX_RESET         EQU     $F019
; PR02 prototype uses this ROM slot for line editing, requiring B3 visible.
; It remains reserved in the stock g0034 ABI; no bank-independent line call.
STR8V2_RESERVED_LINE    EQU     $F01C
STR8V2_HEX_OUT          EQU     $F01F
STR8V2_NEWLINE          EQU     $F022
STR8V2_HEX_NIBBLE       EQU     $F025
STR8V2_CAPS_QUERY       EQU     $F028
STR8V2_BOARD_QUERY      EQU     $F02B
; Source-compatible name for the slot that BOARD_QUERY now occupies.
STR8V2_RESERVED1        EQU     STR8V2_BOARD_QUERY
STR8V2_RESERVED2        EQU     $F02E
STR8V2_RESERVED3        EQU     $F031
STR8V2_CAPS_DATA        EQU     $F034
STR8V2_WEAR_DESCRIPTOR  EQU     $F040   ; "WJR", format 1
; BASE1 identity discovery, B3 visible. F03B contains "LOC" followed by a
; little-endian descriptor pointer. Validate NFI1, length/format and CRC.
; Formats 2/3 locate the public calls below. Format 3 embeds compact MLY2
; where format 2 stored product/version/profile strings. Words are LE.
STR8V2_ID_LOCATOR       EQU     $F03B
STR8V2_ID_BYTES         EQU     $40
STR8V2_ID_FORMAT        EQU     $03
STR8V2_ID_LAYOUT        EQU     $0C      ; embedded MLY2, identity format 3
STR8V2_ID_LAYOUT_BYTES  EQU     $18
STR8V2_ID_PRIVATE_CONTRACT EQU  $24
STR8V2_ID_RAM_SIGNATURE EQU     $28
STR8V2_ID_ROM_RESET     EQU     $2A
STR8V2_ID_SET_HANDLER   EQU     $30
STR8V2_ID_BRK_XX        EQU     $32
STR8V2_ID_CS_ANIMATE    EQU     $34
STR8V2_ID_PIEZO         EQU     $36
STR8V2_ID_CS_FORMAT     EQU     $38
STR8V2_ID_CS_TOTAL      EQU     $39
STR8V2_ID_PIEZO_FORMAT  EQU     $3A
STR8V2_ID_PIEZO_CALLS   EQU     $3B
STR8V2_ID_FEATURES      EQU     $3C      ; word pointer, zero in older format-2 records

; "INV", format, byte length, then five little-endian words.
STR8V2_FEATURES_FORMAT  EQU     $03
STR8V2_FEATURES_BYTES   EQU     $0F
STR8V2_FEATURES_BUILTIN EQU     $05      ; firmware feature flags
STR8V2_FEATURES_TOOLS   EQU     $07      ; matching loadable tool flags
STR8V2_FEATURES_SC_ADDR EQU     $09      ; physical B3 CPU address
STR8V2_FEATURES_SC_SIZE EQU     $0B      ; reserved bytes
STR8V2_FEATURES_BOARD   EQU     $0D      ; board-service support flags

STR8V2_FEATURE_RECOVERY EQU     $0001
STR8V2_FEATURE_RAM_LOAD EQU     $0002
STR8V2_FEATURE_JOURNAL_BOOT EQU $0004
STR8V2_FEATURE_VECTOR_BOOT EQU  $0008
STR8V2_FEATURE_RAM_CONSOLE EQU  $0020
STR8V2_FEATURE_EMU_HANDLERS EQU $0040
STR8V2_FEATURE_BRK_XX   EQU     $0080
STR8V2_FEATURE_CS_ANIMATE EQU   $0100
STR8V2_FEATURE_PIEZO    EQU     $0200
STR8V2_FEATURE_SC_SLOT  EQU     $0400
STR8V2_FEATURE_NATIVE_VECTORS EQU $0800
STR8V2_FEATURE_FT245_BLOCK EQU  $1000
STR8V2_FEATURE_SC_AUTOSTART EQU $2000
STR8V2_FEATURE_SC_PROGRAM_BYTE EQU $4000
STR8V2_FEATURE_ACIA_BYTE EQU    $8000
STR8V2_FEATURES_FLAGS   EQU     $FFEF

STR8V2_BOARD_RTCC_PROBE EQU     $0001
STR8V2_BOARD_BOOT_LOG   EQU     $0002
STR8V2_BOARD_EXT_LAUNCH EQU     $0004
STR8V2_BOARD_SC_MAP     EQU     $0008
STR8V2_BOARD_FEATURES   EQU     $000F

; EXT slot launch requires "XPK", format, at the owner sector base.
STR8V2_EXT_LAUNCH_FORMAT EQU    $01
STR8V2_EXT_LAUNCH_ENTRY  EQU    $04

STR8V2_TOOL_CONFIG      EQU     $0001
STR8V2_TOOL_OPAQUE      EQU     $0002
STR8V2_TOOL_READBACK    EQU     $0004
STR8V2_TOOL_FLAGS       EQU     $0007

; SXB Configuration slot. An erased boot mode uses the C/D journal.
STR8V2_SC_SLOT          EQU     $FFA0
STR8V2_SC_BYTES         EQU     $40
STR8V2_SC_CONFIG_CATALOG EQU $FFAE
STR8V2_DEFAULT_CONFIG_CATALOG EQU $3C
STR8V2_DEFAULT_JOURNAL_A EQU $3D
STR8V2_DEFAULT_JOURNAL_B EQU $3A
STR8V2_SC_MAP_START     EQU     STR8V2_SC_SLOT+$16
STR8V2_SC_ROLE_COUNT    EQU     $20
STR8V2_SC_MAP_FORMAT    EQU     $02
STR8V2_SC_MAP_BYTES     EQU     $25
STR8V2_SC_MAP_VERSION   EQU     $20
STR8V2_SC_MAP_OPTIONS   EQU     $21
STR8V2_SC_MAP_CRC       EQU     $22
STR8V2_SC_MAP_COMMIT    EQU     $24
STR8V2_SC_ROLE_JOURNAL_A EQU    $01
STR8V2_SC_ROLE_JOURNAL_B EQU    $02
STR8V2_SC_ROLE_RESERVED EQU     $03
STR8V2_SC_ROLE_OVERLAY  EQU     $04
STR8V2_SC_ROLE_MANAGER  EQU     $05
STR8V2_SC_ROLE_EXT      EQU     $06
STR8V2_SC_ROLE_PAGING   EQU     $07
STR8V2_SC_ROLE_EXT_STORAGE EQU $08
STR8V2_SC_ROLE_UNASSIGNED EQU   $FF
STR8V2_SC_NO_JOURNAL    EQU     $01
STR8V2_SC_NO_EXT        EQU     $02
STR8V2_SC_SPI_SRAM      EQU     $04
STR8V2_SC_BOOT_LOG      EQU     STR8V2_SC_SLOT+$3B  ; three append-only policy bytes
STR8V2_SC_BOOT_LOG_COUNT EQU    $03
STR8V2_SC_BOOT_LOG_ON   EQU     $FE
STR8V2_SC_BOOT_LOG_OFF  EQU     $FD
STR8V2_SC_BOOT_MODE     EQU     STR8V2_SC_SLOT+$3E  ; FF=journal, one cleared bit selects J0-J3 or 0-3
STR8V2_SC_BOOT_INHIBIT  EQU     STR8V2_SC_SLOT+$3F  ; any programmed value disables autostart

; Call after F init. IRQ masked, hardware NMI sources quiesced. On 816 use
; emulation mode, direct page/DBR/PBR zero. A=new byte ($00-$FE), X=selector.
; C=set only after verified program. A/X/Y and $E4-$E5,$F0,$F6 clobbered.
; B3 is selected temporarily and the original bank/PCR is restored.
STR8V2_RAM_SC_PROGRAM_BYTE EQU  $7EE4
STR8V2_SC_PROGRAM_MODE  EQU     $00
STR8V2_SC_PROGRAM_INHIBIT EQU   $01
STR8V2_SC_PROGRAM_LOG_FIRST EQU $02     ; log selectors accept only FE or FD
STR8V2_SC_PROGRAM_LOG_LAST EQU  $04

; CS0-CS3 animation in F ROM. Discover through the format-2 F identity.
; A=animation number, C=completed. A/X/Y, flags and console scratch clobbered.
; Call after B3F initializes, from foreground code on a bare SXB with all four
; windows unused. Leave B3 mapped until the routine returns.
STR8V2_CS_ANIMATE        EQU     $FD60
STR8V2_CS_FORMAT        EQU     $01
STR8V2_CS_FORWARD       EQU     $01
STR8V2_CS_REVERSE       EQU     $02
STR8V2_CS_BOUNCE        EQU     $03
STR8V2_CS_ALTERNATING   EQU     $04
STR8V2_CS_FILL_DRAIN    EQU     $05
STR8V2_CS_OUTSIDE_INSIDE EQU    $06
STR8V2_CS_BLINK         EQU     $07
STR8V2_CS_ADJACENT      EQU     $08
STR8V2_CS_TOTAL         EQU     $10
STR8V2_CS_PAIR_BOUNCE   EQU     $09
STR8V2_CS_SKIP_CHASE    EQU     $0A
STR8V2_CS_OUTSIDE_FILL  EQU     $0B
STR8V2_CS_CENTER_FILL   EQU     $0C
STR8V2_CS_SPARKLE       EQU     $0D
STR8V2_CS_DOUBLE_FLASH  EQU     $0E
STR8V2_CS_DARK_CHASE    EQU     $0F
STR8V2_CS_CROSSING      EQU     $10

; EDU buzzer in F ROM. Discover through the format-2 F identity.
; A=operation. BEEP also takes X=1-255 ticks (~10 ms at 8 MHz) and ends off.
; C=completed. A/X/Y and flags may change. BEEP uses console scratch.
; Caller owns PIA CA2, which must already be in manual output mode.
STR8V2_PIEZO             EQU     $FD1B
STR8V2_PIEZO_FORMAT     EQU     $01
STR8V2_PIEZO_CALLS      EQU     $03
STR8V2_PIEZO_OFF        EQU     $00
STR8V2_PIEZO_ON         EQU     $01
STR8V2_PIEZO_BEEP       EQU     $02

; CAPS_QUERY returns A=format, X=flags, Y=descriptor length, C=1.
; The fixed descriptor is "CAP", flags. Format is returned in A by the query.
; Native vectors are supported;
; The resident callable ABI uses emulation mode.
STR8V2_CAPS_FORMAT      EQU     $01
STR8V2_CAP_65C02        EQU     $01
STR8V2_CAP_816_EMULATION EQU    $02
STR8V2_CAP_816_NATIVE_VECTORS EQU $04
STR8V2_CAP_816_NATIVE_CALLS EQU $08
STR8V2_CAP_BANK_INDEPENDENT EQU $10
STR8V2_CAP_FEATURES     EQU     $20
STR8V2_CAP_ACIA_GET     EQU     $40
STR8V2_CAPS_FLAGS       EQU     $77
STR8V2_CAPS_LENGTH      EQU     $04

; BOARD_QUERY returns A=format, X=detected CPU, Y=board/console flags, C=1.
STR8V2_BOARD_FORMAT     EQU     $01
STR8V2_CPU_65C02        EQU     $02
STR8V2_CPU_65C816       EQU     $16
STR8V2_BOARD_FT245      EQU     $01
STR8V2_BOARD_ACIA       EQU     $02
STR8V2_BOARD_ACIA_TIMED EQU     $04
STR8V2_BOARD_SELECTED_ACIA EQU  $08
STR8V2_BOARD_FT245_PRESENT EQU  $10

STR8V2_LINE             EQU     $7C00
STR8V2_LINE_LIMIT       EQU     $28

; RAM interrupt handler pointers. Each is a 16-bit bank-$00 address.
STR8V2_EMU_NMI_PTR      EQU     $7E00
STR8V2_EMU_BRK_PTR      EQU     $7E02
STR8V2_EMU_IRQ_PTR      EQU     $7E04
STR8V2_EMU_COP_PTR      EQU     $7E06
STR8V2_EMU_ABORT_PTR    EQU     $7E08
STR8V2_BRK_XX_PTR       EQU     $7E0A
STR8V2_NATIVE_COP_PTR   EQU     $7E10
STR8V2_NATIVE_BRK_PTR   EQU     $7E12
STR8V2_NATIVE_ABORT_PTR EQU     $7E14
STR8V2_NATIVE_NMI_PTR   EQU     $7E16
STR8V2_NATIVE_IRQ_PTR   EQU     $7E18

; Publish native NMI pointers while E=1: increment this gate, write both
; pointer bytes, then clear it. Native handlers own their register widths,
; direct page/data bank requirements, interrupt source, frame, and RTI.
STR8V2_NMI_GATE         EQU     $00F4

; Optional emulation-mode interrupt ABI. Check "INT",1 at $7D90.
; SET_HANDLER: A=selector, X/Y=low/high address. C=accepted. X/Y and
; caller status except carry preserved. Call from foreground code.
STR8V2_RAM_HANDLER_SIGNATURE EQU $7D90
STR8V2_RAM_HANDLER_FORMAT    EQU $01
STR8V2_RAM_SET_HANDLER       EQU $7D94
STR8V2_HANDLER_NMI           EQU $00
STR8V2_HANDLER_BRK           EQU $02
STR8V2_HANDLER_IRQ           EQU $04
STR8V2_HANDLER_BRK_XX        EQU $0A
STR8V2_RAM_DEFAULT_RTI       EQU $7E57
; Install as the raw BRK vector to dispatch BRK xx. Callback gets A=xx,
; original X/Y and the original hardware frame. It exits with RTI.
; The decoder uses $E0-$E1 scratch. Invoke BRK xx from foreground code.
STR8V2_RAM_BRK_XX            EQU $7CE0

; Initialized RAM ABI. Applications launched through STR8-N may call these
; entries with any flash bank visible. The RA descriptor is format, count.
STR8V2_RAM_SIGNATURE    EQU     $7E60
STR8V2_RAM_CALL_COUNT   EQU     $7E94   ; byte containing STR8V2_RAM_CALLS
STR8V2_RAM_RESET        EQU     $7E64
STR8V2_RAM_HOLD         EQU     $7E67
STR8V2_RAM_CON_INIT     EQU     $7E6A
STR8V2_RAM_PUTC         EQU     $7E6D
STR8V2_RAM_GETC         EQU     $7E70
STR8V2_RAM_RAW_POLL     EQU     $7E73
STR8V2_RAM_CHECK_CANCEL EQU     $7E76
STR8V2_RAM_RX_RESET     EQU     $7E79
STR8V2_RAM_HEX_OUT      EQU     $7E7C
STR8V2_RAM_NEWLINE      EQU     $7E7F
STR8V2_RAM_HEX_NIBBLE   EQU     $7E82
STR8V2_RAM_CAPS_QUERY   EQU     $7E85
STR8V2_RAM_BOARD_QUERY  EQU     $7E88
; String output is part of RA format 2, with the original 13 slots intact.
; JSR with X=address low and Y=address high. Print to NUL without adding CR/LF.
; X/Y preserved. A, flags and Foundation console scratch are clobbered.
STR8V2_RAM_PUTSTRING    EQU     $7E8B
; FT245-only block I/O. Set the buffer pointer and X=count (0 means 256).
; C=complete; X=remaining and Y=transferred, modulo 256. A and flags clobbered.
STR8V2_RAM_FT245_BULK_RX EQU    $7E8E
STR8V2_RAM_FT245_BULK_TX EQU    $7E91
STR8V2_RAM_FT245_GET    EQU     STR8V2_RAM_FT245_BULK_RX
STR8V2_RAM_FT245_PUT    EQU     STR8V2_RAM_FT245_BULK_TX
STR8V2_FT245_BUFFER     EQU     $00E0
STR8V2_RAM_FORMAT       EQU     $02
STR8V2_RAM_CALLS        EQU     $10

; Direct W65C51N byte I/O. Discover with BF bit $8000 after F initializes.
; Own the ACIA exclusively. RX polls once, C=ready and A=byte if ready.
; GET waits for RX and returns A=byte, C=set. Discover through CAPS bit $40.
; RX latches a receive error in ACIA_RX_BAD; RX_RESET clears it.
; TX takes A=byte and waits at least one 9600 8N1 frame at 8 MHz.
; All preserve X/Y. TX clobbers A and flags. TDRE and TX IRQ are unused.
STR8V2_RAM_ACIA_RX      EQU     $7EF9
STR8V2_RAM_ACIA_TX      EQU     $7EFC
STR8V2_RAM_ACIA_GET     EQU     $7C76
STR8V2_ACIA_RX_BAD      EQU     $00F1

; F publishes the latest valid snapshot from the SC-selected journal peers.
; The 16-byte range is zero when no usable committed record is found.
; Use the matching CONFIG helper to save persistent settings.
STR8V2_CONFIG EQU $7D80
STR8V2_CONFIG_SIZE EQU $10
STR8V2_CONFIG_FORMAT EQU $01
STR8V2_APPLICATION_END EQU B3F_APP_RAM_END-1
STR8V2_WEAR_FORMAT EQU $01
; Legacy C and D address constants. Use SC for current peer selection.
STR8V2_WEAR_JOURNAL_C EQU $C000
STR8V2_WEAR_JOURNAL_D EQU $D000

; PR02 prototype only: B3 must remain visible; shared line/scratch are not reentrant.
; READ_LINE: C=valid; X=length; Y=0/overflow=1/invalid=2/cancel=3.
; HEX_WORD/BYTE: X=line offset; C=valid; V2_VALUE=result; X=delimiter.
STR8V2_PROTO_READ_LINE EQU $F01C
STR8V2_PROTO_HEX_WORD EQU $F02E
STR8V2_PROTO_HEX_BYTE EQU $F031

; PR03 dual-console extension, identified by "DC" at $7E5E.
STR8V2_PROTO_CON_POLL EQU $7E58
STR8V2_PROTO_CHKC EQU $7E5B
STR8V2_PROTO_CON_SIGNATURE EQU $7E5E
