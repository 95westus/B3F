; Immutable Bank-3 F bootstrap and independent binary recovery console.
; BASE1: SC selects the catalog, boot/wear journal, and reserved roles.
; Only SC policy bytes can be programmed in F. Busy execution stays in RAM.
                        MODULE V2_BOOT
                        XDEF BOOT_END
                        INCLUDE "str8n-v2-eq.inc"
                        INCLUDE "str8n-v2-public.inc"
                        INCLUDE "vectors-symbols.inc"
                        INCLUDE "sc-map-state.inc"
B14_TICKS EQU V2_TICKS     ; $F7, private to the raw receive phase
B14_FT_LO EQU 240
B14_FT_MID EQU 69
B14_TIMER_HI EQU 4
; ACIA checks RDRF before error bits, shortening each empty poll.
B14_AC_LO EQU 41
B14_AC_MID EQU 118
        CODE
                        DB "ROM",STR8V2_ROM_FORMAT
                        JMP BOOT_RESET             ; F004 RESET
                        JMP BOOT_RECOVERY          ; F007 HOLD
                        JMP V2W_CON_INIT
                        JMP V2W_PUTC
                        JMP V2W_GETC
                        JMP V2W_RAW_POLL
                        JMP V2W_CHECK_CANCEL
                        JMP V2W_RX_RESET
BOOT_API_LINE: JMP FC_READ_LINE
                        JMP V2V_RAM_HEX_OUT
                        JMP V2V_RAM_NEWLINE
                        JMP V2V_RAM_HEX_NIBBLE
                        JMP V2V_RAM_CAPS_QUERY
                        JMP V2V_RAM_BOARD_QUERY
BOOT_API_HEX_WORD: JMP EXT_BAD_LOCATOR
BOOT_API_HEX_BYTE: JMP EXT_BAD_LOCATOR
BOOT_CAPS_DATA:         DB "CAP",STR8V2_CAPS_FLAGS ; format from CAPS_QUERY
BOOT_RESERVED_F038:     JMP EXT_BAD_LOCATOR
; Stable public identity locator; descriptor may move in a later F generation.
BOOT_ID_LOCATOR:        DB "LOC"
                        DW BOOT_ID_DESCRIPTOR
BOOT_WEAR_DESCRIPTOR:   DB "WJR",$01

BOOT_RESET:             SEI
                        CLD
                        LDX #$FF
                        TXS
; XBA is a one-byte NOP on W65C02S. Keep the 816 in emulation
; throughout reset so a cold NMI always takes the emulation vector.
                        LDA #$16
                        NOP
BOOT_XCE:               DB $EB,$EA
                        LDA #$02
                        DB $EA,$EA,$EA
BOOT_XCE_RESTORE:       DB $EB,$EA
BOOT_CPU_READY:         STA V2_CPU
                        LDX #$03
                        STX V2_RESIDENT
                        STX V2_SELECTED
                        STX V2_TARGET
BOOT_CLEAR:             STZ V2_RESIDENT,X
                        INX
        BNE BOOT_CLEAR
                        STZ V2_NMI_HOLD
                        INCLUDE "worker-copy.inc"
BOOT_WORKER_OVERRUN:    BNE BOOT_WORKER_OVERRUN
BOOT_COPY_VECTORS:      LDA BOOT_VECTOR_IMAGE,X
                        STA V2_VECTOR_CODE,X
                        INX
                        CPX #V2_VECTOR_SIZE
        BNE BOOT_COPY_VECTORS
; Initialize both vector arrays, including the unused words between them.
                        LDX #V2_NATIVE_POINTERS-V2_POINTERS+$0A
BOOT_POINTERS:          LDA #<V2V_DEFAULT
                        STA V2_POINTERS,X
                        LDA #>V2V_DEFAULT
                        STA V2_POINTERS+1,X
                        DEX
                        DEX
        BPL BOOT_POINTERS
                        JSR BOOT_INIT_HANDLERS
                        LDA #$03
                        JSR V2W_SELECT
                        LDA #$30
                        STA V2_PIA_CRA
                        LDA #$FF
                        STA V2_LED
                        LDA #$34
                        STA V2_PIA_CRA
                        LDA #V2_LED_RUNNING
                        STA V2_LED
        JMP BOOT_START_CHOICES
; Read-only boot/config consumer. Never emits a flash command.
JE_FRAME EQU B3F_APP_RAM_END
BR_TARGET EQU $7C64
BR_TICKS EQU $7C66
BR_CONFLICT EQU $7C67
RL_PTR EQU $E2
BOOT_SELECT:
        JSR BOOT_READ_RECORD
        LDX #STR8V2_CONFIG_SIZE-1
BOOT_CONFIG_SNAPSHOT:
        LDA #0
        BCC BOOT_CONFIG_STORE
        LDA JE_FRAME+$20,X
BOOT_CONFIG_STORE:
        STA V2_CONFIG,X
        DEX
        BPL BOOT_CONFIG_SNAPSHOT
        BCC BR_RECOVERY_DEFAULT
        LDA JE_FRAME+7
        CMP #'4'                ; validated legacy A/B settings now select recovery
        BCC BR_USE_DEFAULT
BR_RECOVERY_DEFAULT:
        LDA #'S'
BR_USE_DEFAULT:
        STA BR_TARGET
        RTS
; BOOT_SELECT supplies the journal default for erased SC. Explicit keys
; always go through the chooser before the SC timeout policy can run.
BR_SLICES EQU $7C7D             ; countdown slice counter

; Called by the resident trampoline with B3 mapped.
BOOT_SC_PROGRAM_BYTE:
        CPX #STR8V2_SC_PROGRAM_LOG_FIRST
        BCS SC_PROGRAM_LOG
        CMP #$FF
        BEQ SC_PROGRAM_FAIL
        STA V2_FLASH_DATA
        TXA
        ORA #<STR8V2_SC_BOOT_MODE
SC_PROGRAM_ADDRESS:
        STA V2_FLASH_PTR
        LDA #>STR8V2_SC_BOOT_MODE
        STA V2_FLASH_PTR+1
        CMP (V2_FLASH_PTR)      ; A is $FF, so the destination must be erased
        BNE SC_PROGRAM_FAIL
        JSR V2W_BYTE
        BCC SC_PROGRAM_DONE
        LDA (V2_FLASH_PTR)      ; verify after the worker returns to array read mode
        CMP V2_FLASH_DATA
        BEQ SC_PROGRAM_DONE
SC_PROGRAM_FAIL:
        CLC
SC_PROGRAM_DONE:
        RTS
SC_PROGRAM_LOG:
        CPX #STR8V2_SC_PROGRAM_LOG_LAST+1
        BCS SC_PROGRAM_FAIL
        CMP #STR8V2_SC_BOOT_LOG_ON
        BEQ SC_PROGRAM_LOG_VALID
        CMP #STR8V2_SC_BOOT_LOG_OFF
        BNE SC_PROGRAM_FAIL
SC_PROGRAM_LOG_VALID:
        STA V2_FLASH_DATA
        TXA
        ; Both matching CMPs leave carry set.
        ADC #<STR8V2_SC_BOOT_LOG-STR8V2_SC_PROGRAM_LOG_FIRST-1
        BRA SC_PROGRAM_ADDRESS

BOOT_START_CHOOSER:
        LDX #<B07_CHOICES
        LDY #>B07_CHOICES
        JSR BOOT_PRINT
        LDA #6
        STA BR_TICKS
BR_COUNTDOWN:
        LDA BR_TICKS
        ORA #'0'
        JSR V2W_PUTC
        LDX BR_TICKS
        BEQ BR_COUNTDOWN_DONE
        LDA #' '
        JSR V2W_PUTC
        LDA #100
        STA BR_SLICES
BR_COUNTDOWN_DONE:
BR_WINDOW:
        JSR V2W_RAW_POLL
        BCS BR_KEY
BR_NO_KEY:
        LDA BR_TICKS
        BEQ BR_COUNTDOWN_DEFAULT
        ; One ~10 ms slice, including polling/loop overhead at 8 MHz.
        ; Poll between slices so a key never waits for a full second.
        LDX #62
        JSR V2W_BOOT_DELAY_OUTER
        DEC BR_SLICES
        BNE BR_WINDOW
        DEC BR_TICKS
        BRA BR_COUNTDOWN
BR_COUNTDOWN_DEFAULT:
        JSR V2V_RAM_NEWLINE

BR_DEFAULT:
        JSR SC_BOOT_DEFAULT
        BRA BR_DISPATCH
BR_KEY:
        AND #$DF
BR_DISPATCH:
        CMP #'S'
        BEQ BR_BAD
        CMP #3
        BEQ BR_BAD
        ; Accept digits from the startup key path and from the saved policy.
        ORA #$20
        SBC #'0'                 ; CMP #3 sets carry for all accepted digits
        CMP #4
        BCS BR_NO_KEY
        TAX
        LDA J_BEST+1
        BEQ BR_BAD
        LDA BR_BANK_MASKS,X
        AND JE_FRAME+13
        BEQ BR_BAD
        STX V2_SELECTED
        LDA JE_FRAME+14,X
        CMP #8
        BCC BR_BAD
        CMP #15
        BCS BR_BAD
        LDA SCJ_BANK_CODES,X
        ORA JE_FRAME+14,X
        JSR SCJ_OWNER_ALLOWED
        BCC BR_BAD
        ASL A
        ASL A
        ASL A
        ASL A
BR_OWNER_ENTRY:
        STA V2_VECTOR+1
        STZ V2_VECTOR
        JSR V2V_RAM_NEWLINE
        JMP V2W_EXECUTE
BR_BAD:
BOOT_RECOVERY:
        JSR V2W_RX_RESET
        JSR V2V_RAM_NEWLINE
        JMP B12_HELP
BOOT_MENU:
        STZ DC_BINARY
        LDX #<BR_PROMPT
        LDY #>BR_PROMPT
        JSR BOOT_PRINT
        JSR REC_READ_LINE
        BCS BR_HAVE_LINE
        CPY #3
        BEQ BOOT_MENU
        BRA BR_SYNTAX
BR_HAVE_LINE:
        LDA V2_LINE
        CMP #'C'
        BEQ DC_MODE_COMMAND
        LDY V2_LINE+1
        BNE BR_MULTI
        TAX
        BEQ BOOT_MENU
        CMP #'?'
        BNE B11_NOT_HELP
        JMP B12_HELP
B11_NOT_HELP:
        CMP #'L'
        BNE B14_NOT_LOAD
        JMP RL_LOAD
B14_NOT_LOAD:
        CMP #'0'
        BCC DC_MODE_COMMAND
        CMP #'4'
        BCS DC_MODE_COMMAND
        PHA
        JSR BOOT_SELECT
        PLA
        JMP BR_DISPATCH
DC_MODE_COMMAND:
        LDA V2_LINE+2
        BNE BR_SYNTAX
        LDA V2_LINE+1
        SEC
        SBC #'0'
        JSR BOOT_CON_SELECT
        BCC BR_SYNTAX
        BRA BOOT_MENU
BR_SYNTAX:
        LDX #<BR_USAGE
BR_REFUSAL:
        JSR BR_PRINT_REFUSAL
        BRA BOOT_MENU
BR_MULTI:
        JMP REC_WORD
BR_MESSAGE:
        ; Builder replaces this compact message helper with explicit pointers.
        JSR BOOT_PRINT
        BRA BOOT_MENU

BOOT_VECTOR_IMAGE: INCLUDE "vectors-image.inc"
ACIA_ENTRY_IMAGE:
        JMP V2W_ACIA_RX_POLL
        JMP V2W_ACIA_SEND
ACIA_ENTRY_IMAGE_END:

B14_MAIN_BASE:
; Raw BIN receiver. Empty polls count nominal CPU cycles; no frame/CRC/length.
; Preserve the input byte in A. B14_RELOAD reinitializes X.
RL_LOAD_BYTE:
        LDX V2_RX_BAD
        BNE B14_RX_BAD
        LDX RL_PTR+1
        CPX #>B3F_UPLOAD_END
        BCS B14_RANGE
        STA (RL_PTR)
        INC RL_PTR
        BNE B14_RELOAD
        INC RL_PTR+1
B14_RELOAD:
        LDA DC_LAST
        STA DC_BINARY
        ; DC_NEXT always equals the selected port after a successful poll.
        CMP #1
        BNE B14_ACIA_TIMER
        LDX #B14_FT_LO
        LDY #B14_FT_MID
        BRA B14_TIMER_SET
B14_ACIA_TIMER:
        LDX #B14_AC_LO
        LDY #B14_AC_MID
B14_TIMER_SET:
        LDA #B14_TIMER_HI
        STA B14_TICKS
B14_IDLE:
        JSR V2W_RAW_POLL
        BCS RL_LOAD_BYTE
        LDA V2_RX_BAD
        BNE B14_RX_BAD
        DEX
        BNE B14_IDLE
        DEY
        BNE B14_IDLE
        DEC B14_TICKS
        BNE B14_IDLE
B14_RUN:
        STZ DC_BINARY
        JSR V2W_RX_RESET
        JMP B3F_UPLOAD_START
B14_RX_BAD:
        LDX #<B14_RX_TEXT
        JMP BR_REFUSAL
B14_RANGE:
        LDX #<BR_REFUSED
        JMP BR_REFUSAL
B14_MAIN_END:
BOOT_USB_WAIT_DONE:
        JSR V2W_RX_RESET
        LDA #V2_CONSOLE_BOTH    ; drain both ports before opening the FT245 console
        STA DC_BINARY
        LDX #126
        LDY #0
BOOT_DRAIN_BEGIN:
BOOT_DRAIN_LOOP:
        JSR V2W_RAW_POLL        ; carries no command semantics
        DEY
        BNE BOOT_DRAIN_LOOP
        DEX
        BNE BOOT_DRAIN_LOOP
        JMP BOOT_DRAIN_DONE
B14_INIT_BASE:
RL_LOAD:
        LDA DC_LAST
        STA DC_BINARY
        STZ RL_PTR
        LDA #>B3F_UPLOAD_START
        STA RL_PTR+1
        ; Consume the optional LF belonging to the command before SEND BIN.
        ; Raw bytes start after that ready message; no control decoding then.
        LDA DC_SKIP
        BIT DC_BINARY
        BEQ B14_NO_PENDING
        JSR V2W_BOOT_DELAY
        JSR V2W_RAW_POLL
        BCC B14_NO_PENDING
        CMP #10
        BNE B14_HAVE_PENDING
B14_NO_PENDING:
        CLC
        BRA B14_READY
B14_HAVE_PENDING:
        SEC
B14_READY:
        PHP
        PHA
        LDX #<RL_SEND
        LDY #>RL_SEND
        JSR BOOT_PRINT
        PLA
        PLP
        BCS B14_FIRST_GOT
B14_FIRST:
        JSR V2W_RAW_POLL
        BCS B14_FIRST_GOT
        LDA V2_RX_BAD
        BEQ B14_FIRST
        JMP B14_RX_BAD
B14_FIRST_GOT:
        LDX V2_LINE+1           ; LL admits every possible first byte.
        BNE B14_START_DATA
        CMP #3
        BEQ B15_CANCEL
B14_START_DATA:
        JMP RL_LOAD_BYTE
B14_INIT_END:


B15_CANCEL:
        LDA V2_RX_BAD
        BEQ B15_CANCEL_OK
        JMP B14_RX_BAD
B15_CANCEL_OK:
        STZ DC_BINARY
        JMP BOOT_RECOVERY
        INCLUDE "sc-map-core.inc"
B12_HELP:
        LDX #<B12_HELP_TEXT
        LDY #>B12_HELP_TEXT
        JMP BR_MESSAGE
EXT_TAG: DB "EXT",1
B12_HELP_TEXT: DB "L ^C 0-3 J0-2 C1-3 EXT",13,10
RTCC_VERB: DB "RTCC PROBE",13,10,0
BOOT_CHECK_FIELDS:
        LDA JE_FRAME+6
        BNE BR_FIELDS_BAD
        LDA JE_FRAME+12
        CMP #10
        BCC BR_FIELDS_BAD
        LDA JE_FRAME+13
        AND #$F0
        BNE BR_FIELDS_BAD
BR_FIELDS_OK: RTS             ; CMP #10 left carry set
BR_FIELDS_BAD: CLC
        RTS
BOOT_START_CHOICES:
BOOT_STARTUP:
B13_USB_START:
        LDY #49
BOOT_USB_WAIT:
        ; About two seconds total at 8 MHz.
        JSR V2W_BOOT_DELAY
        DEY
        BNE BOOT_USB_WAIT
        JMP BOOT_USB_WAIT_DONE
BOOT_DRAIN_DONE:
        STZ DC_BINARY
        JSR V2W_RX_RESET
        JSR BOOT_SELECT
        JMP BOOT_SHOW_STARTUP

BOOT_CON_SELECT:
        CMP #1
        BCC BOOT_CON_SELECT_BAD
        CMP #4
        BCS BOOT_CON_SELECT_BAD
        STA V2_CONSOLE
        SEC
        JMP V2W_RX_RESET
BOOT_CON_SELECT_BAD:
        CLC
        RTS
BOOT_PRINT EQU STR8V2_RAM_PUTSTRING
BR_PRINT_REFUSAL:
        PHX
        LDX #<BR_REFUSAL_TEXT
        LDY #>BR_REFUSAL_TEXT
        JSR BOOT_PRINT
        PLX
        LDY #>BR_USAGE
        JMP BR_PRINT_SUFFIX_LINE
BR_REFUSAL_TEXT: DB "REFUSED: ",0
BR_PROMPT: DB "B3F> ",0
RL_SEND: DB "SEND BIN",13,10,0
BR_SIGNATURE: DB "SNBT",1,32
BR_BANK_MASKS: DB 1,2,4,8
EXT_EMPTY_TEXT: DB "No EXT",13,10,0
B07_CHOICES: DB "S Boot: ",0
J_CRC_INIT:             LDA #$FF
                        STA J_CRC
                        STA J_CRC+1
                        RTS
; CRC16/CCITT-FALSE, polynomial 1021, initial FFFF. Y preserved.
J_CRC_BYTE:             EOR J_CRC+1
                        STA J_CRC+1
                        LDX #$08
J_CRC_BIT:              ASL J_CRC
                        ROL J_CRC+1
                        BCC J_CRC_NEXT
                        LDA J_CRC
                        EOR #$21
                        STA J_CRC
                        LDA J_CRC+1
                        EOR #$10
                        STA J_CRC+1
J_CRC_NEXT:             DEX
                        BNE J_CRC_BIT
                        RTS

        INCLUDE "prototype-console.inc"

; Copied to resident RAM. PLA and STA preserve the program result in C.
SC_PROGRAM_IMAGE:
        TAY
        LDA V2_PCR
        PHA
        PHX
        LDA #3
        JSR V2W_SELECT
        PLX
        TYA
        JSR BOOT_SC_PROGRAM_BYTE
        PLA
        STA V2_PCR
        RTS
SC_PROGRAM_END:

BOOT_WORKER_IMAGE: INCLUDE "worker-image.inc"

; Copy one packed token into the RAM worker. The encoder is in build.py.
BOOT_UNPACK_TOKEN:
        JSR BOOT_UNPACK_READ
        CMP #$70
        BCC BOOT_UNPACK_WRITE
        BEQ BOOT_UNPACK_ESCAPE
        CMP #$77
        BCS BOOT_UNPACK_WRITE
        SBC #$6D                ; carry clear, $71-$76 become lengths 3-8
        TAX
BOOT_UNPACK_MATCH:
        JSR BOOT_UNPACK_READ
        CLC
        ADC V2_BUF_PTR          ; low byte of the negative distance
        STA V2_ADDR
        LDA V2_BUF_PTR+1
        SBC #0                  ; subtract the low-byte borrow
        STA V2_ADDR+1
        LDY #0
BOOT_UNPACK_COPY:
        LDA (V2_ADDR),Y
        JSR BOOT_UNPACK_WRITE
        INY
        DEX
        BNE BOOT_UNPACK_COPY
        RTS
BOOT_UNPACK_ESCAPE:
        JSR BOOT_UNPACK_READ
BOOT_UNPACK_WRITE:
        STA (V2_BUF_PTR)
        INC V2_BUF_PTR
        BNE BOOT_UNPACK_WRITTEN
        INC V2_BUF_PTR+1
BOOT_UNPACK_WRITTEN:
        RTS
BOOT_UNPACK_READ:
        LDA (V2_PTR)
        INC V2_PTR
        BNE BOOT_UNPACK_READ_DONE
        INC V2_PTR+1
BOOT_UNPACK_READ_DONE:
        RTS

; The public locator points here even when the private body moves.
BOOT_ID_DESCRIPTOR: INCLUDE "boot-identity.inc"
BOOT_SHOW_STARTUP:
        LDX #<BOOT_ID_TEXT
        LDY #>BOOT_ID_TEXT
        JSR BOOT_PRINT
        JSR BOOT_BOARD_AND_LOG
        BCC BOOT_CHOOSER_READY
        JSR RTCC_PROBE_MIN
        TAX                     ; the probe restores P, so set N from its result
        BMI BOOT_CHOOSER_READY
        JSR RTCC_REPORT
BOOT_CHOOSER_READY:
        JMP BOOT_START_CHOOSER

; Keep the refusal suffixes on one page for the shared printer.
B14_RX_TEXT: DB "RX error",0
REC_BAD_VECTOR: DB "vector",0
EXT_BAD_PAYLOAD: DB "EXT",0
BR_USAGE: DB "cmd",0
BR_REFUSED: DB "range",0

; Recovery-only vector launch.
REC_READ_LINE:
        JSR BOOT_API_LINE
        BCC REC_READ_DONE
        CPX #2
        BNE REC_READ_VALID
        LDA V2_LINE
        CMP #'J'
        BNE REC_READ_VALID
        LDA V2_LINE+1
        SBC #'0'                 ; matching CMP set carry
        CMP #3
        BCS REC_READ_VALID
        STA V2_TARGET
REC_TRY_VECTOR:
        ; The RAM worker selects the requested bank before reading its RESET vector.
        ; Success jumps away with a fresh stack. Refusal restores B3 and returns.
        JSR V2_WORKER
        LDX #<REC_BAD_VECTOR
        JSR BR_PRINT_REFUSAL
        STZ V2_LINE
REC_READ_VALID:
        SEC
REC_READ_DONE:
        RTS

; Copied to $7D90, after the config snapshot and below saved journal ZP.
; Keep the code position-independent. The selectors are byte offsets
; into the existing emulation vector table and the BRK xx callback word.
HANDLER_IMAGE:
        DB "INT",STR8V2_RAM_HANDLER_FORMAT
HANDLER_SET:
        PHP
        CMP #STR8V2_HANDLER_BRK_XX
        BEQ HANDLER_VALID
        CMP #STR8V2_HANDLER_IRQ+1
        BCS HANDLER_INVALID
        BIT #1
        BNE HANDLER_INVALID
HANDLER_VALID:
        SEI
        PHY
        PHX
        TAX                     ; selector is the pointer offset
        LDA V2_NMI_HOLD
        PHA
        LDA #1
        STA V2_NMI_HOLD
        TYA
        STA V2_POINTERS+1,X
        PLY                     ; saved NMI gate
        PLA
        STA V2_POINTERS,X       ; caller's X is the low byte
        TAX
        STY V2_NMI_HOLD
        PLY
        PLP
        SEC
        RTS
HANDLER_INVALID:
        PLP
        CLC
        RTS
HANDLER_IMAGE_END:

; Copied to $7CE0.
; After PHX the stacked return address starts three bytes above SP.
BRK_XX_IMAGE:
        PHX
        TSX
        INX
        INX
        INX
        LDA $0100,X
        SEC
        SBC #1                  ; IRQ/BRK entry clears D on both CPUs
        STA V2_PTR
        INX
        LDA $0100,X
        SBC #0
        STA V2_PTR+1
        LDA (V2_PTR)
        PLX
        JMP (STR8V2_BRK_XX_PTR)
BRK_XX_IMAGE_END:

; Copied to the fixed resident ACIA GET entry. The template is relocatable.
ACIA_GET_IMAGE:
        JSR STR8V2_RAM_ACIA_RX
        BCC ACIA_GET_IMAGE
        RTS
ACIA_GET_IMAGE_END:
        DB $FF                  ; keep the P227 record CRC entry at $FBC9

; A selects the number of bytes preceding the little-endian record CRC.
BOOT_RECORD_CRC:
        STA V2_COUNT
        JSR J_CRC_INIT
        LDY #0
        JSR BOOT_CRC_BYTES
BOOT_COMPARE_CRC:
        LDA (V2_PTR),Y
        CMP J_CRC
        BNE BOOT_RECORD_CRC_BAD
        INY
        LDA (V2_PTR),Y
        CMP J_CRC+1
        BNE BOOT_RECORD_CRC_BAD
        RTS
BOOT_RECORD_CRC_BAD:
        CLC
        RTS
BOOT_CRC_BYTES:
        LDA (V2_PTR),Y
        JSR J_CRC_BYTE
        INY
        CPY V2_COUNT
        BNE BOOT_CRC_BYTES
        RTS

REC_WORD:
        CPX #2
        BNE REC_WORD_LONG
        LDA V2_LINE
        CMP #'L'
        BNE EXT_SYNTAX
        CMP V2_LINE+1
        BNE EXT_SYNTAX
        JMP RL_LOAD
REC_WORD_LONG:
        CPX #3
        BEQ REC_WORD_SHORT
        CPX #5
        BEQ REC_WORD_SHORT
        CPX #10
        BNE EXT_SYNTAX
        LDY #RTCC_VERB-EXT_TAG+9
        BRA REC_WORD_MATCH
REC_WORD_SHORT:
        LDX #3
        LDY #2
REC_WORD_MATCH:
        DEX
REC_WORD_BYTE:
        LDA V2_LINE,X
        CMP EXT_TAG,Y
        BNE EXT_SYNTAX
        DEY
        DEX
        BPL REC_WORD_BYTE
        TYA
        BMI EXT_ROUTE
        JSR RTCC_PROBE_MIN
        JSR RTCC_REPORT
        JMP BOOT_MENU
EXT_SYNTAX:
        JMP BR_SYNTAX

EXT_LIST:
        JSR EXT_SELECT_RECORD
        BCC EXT_EMPTY
        LDX #EXT_ROWS
        LDY V2_PTR+1
        JMP BR_MESSAGE
EXT_EMPTY:
        LDX #<EXT_EMPTY_TEXT
        LDY #>EXT_EMPTY_TEXT
        JMP BR_MESSAGE

EXT_ROUTE:
        LDA V2_LINE+3
        BEQ EXT_LIST
        CMP #' '
        BNE EXT_SYNTAX
        LDA V2_LINE+4
        SEC
        SBC #'1'
        CMP #4
        BCS EXT_SYNTAX
        ASL A
        STA V2_DIGIT_LIMIT       ; twice the zero-based slot indexes its CRC word
        JSR EXT_SELECT_RECORD
        BCC EXT_LAUNCH_FAIL
        LDA V2_DIGIT_LIMIT
        ASL A
        ASL A
        ASL A
        ADC #EXT_ROWS+2         ; location begins at row offset 2
        TAY
        LDA JE_FRAME,Y
        CMP #'B'
        BNE EXT_LAUNCH_FAIL
        INY
        LDA JE_FRAME,Y
        EOR #'0'
        CMP #4
        BCS EXT_LAUNCH_FAIL
        TAX
        STA V2_SELECTED
        INY
        LDA JE_FRAME,Y
        CMP #':'
        BNE EXT_LAUNCH_FAIL
        INY
        LDA JE_FRAME,Y
        JSR V2V_RAM_HEX_NIBBLE
        BCC EXT_LAUNCH_FAIL
        ORA SCJ_BANK_CODES,X
        JSR SCJ_OWNER_ALLOWED
        BCS EXT_LAUNCH_SNAPSHOT
EXT_LAUNCH_FAIL:
        LDA #3
        STA V2_SELECTED
        LDX #<EXT_BAD_PAYLOAD
        JMP BR_REFUSAL
EXT_LAUNCH_SNAPSHOT:
        ASL A
        ASL A
        ASL A
        ASL A
        STA V2_SECTOR
        JSR V2W_SNAPSHOT
        LDX #3
EXT_LAUNCH_HEADER:
        LDA $6800,X
        CMP EXT_LAUNCH_TAG,X
        BNE EXT_LAUNCH_FAIL
        DEX
        BPL EXT_LAUNCH_HEADER
        LDA #$68
        STA V2_PTR+1
        ; V2_PTR low stays zero after SCJ_READ_PAGE and V2W_SNAPSHOT.
        STZ V2_COUNT            ; Y wraps at the end of every page
        JSR J_CRC_INIT
        LDY #0
EXT_LAUNCH_CRC:
        JSR BOOT_CRC_BYTES
        INC V2_PTR+1
        LDA V2_PTR+1
        CMP #$78
        BNE EXT_LAUNCH_CRC
        LDX V2_DIGIT_LIMIT
        LDA JE_FRAME+EXT_CHECKSUMS,X
        CMP J_CRC
        BNE EXT_LAUNCH_FAIL
        LDA JE_FRAME+EXT_CHECKSUMS+1,X
        CMP J_CRC+1
        BNE EXT_LAUNCH_FAIL
        LDA V2_SECTOR
        STA V2_VECTOR+1
        LDA #STR8V2_EXT_LAUNCH_ENTRY
        STA V2_VECTOR
        JMP V2W_EXECUTE
EXT_LAUNCH_TAG: DB "XPK",STR8V2_EXT_LAUNCH_FORMAT
SCJ_BANK_CODES: DB $00,$10,$20,$30

EXT_SELECT_RECORD:
        JSR BOOT_MAP_VALIDATE
        BCC EXT_BAD_LOCATOR
        LDA SCJ_EXT
        BPL EXT_SELECT_INDEPENDENT
        INC A                  ; FF uses the journal; FE disables EXT
        BNE EXT_BAD_LOCATOR
        JSR SCJ_SCAN_JOURNAL
        BRA EXT_SELECTED
EXT_SELECT_INDEPENDENT:
        LDX #0
        JSR SCJ_SCAN_START
EXT_SELECTED:
        BCC EXT_BAD_LOCATOR
        LDY #EXT_OFFSET+3
EXT_HEADER_BYTE:
        LDA (V2_PTR),Y
        CMP EXT_TAG-EXT_OFFSET,Y
        BNE EXT_BAD_LOCATOR
        DEY
        CPY #EXT_OFFSET-1
        BNE EXT_HEADER_BYTE
        LDY #EXT_TERMINATOR
        LDA (V2_PTR),Y
        BEQ EXT_SELECT_DONE     ; CPY left carry set for a matching header.
EXT_BAD_LOCATOR:
        CLC
EXT_SELECT_DONE:
        RTS
; The F identity record publishes this EDU buzzer entry.
PIEZO:
        CMP #STR8V2_PIEZO_BEEP
        BCC PIEZO_SET
        BNE PIEZO_REFUSED
        CPX #0
        BEQ PIEZO_REFUSED
        JSR V2W_CHECK_CANCEL
        BCS PIEZO_CANCEL
        LDA #STR8V2_PIEZO_ON
        JSR PIEZO_SET
        BCC PIEZO_REFUSED
PIEZO_TICK:
        PHX
        LDX #64
        JSR V2W_BOOT_DELAY_OUTER
        PLX
        JSR V2W_CHECK_CANCEL
        BCS PIEZO_CANCEL
        DEX
        BNE PIEZO_TICK
        BRA PIEZO_OFF
PIEZO_CANCEL:
        STZ V2_CANCEL_REQUEST
        JSR PIEZO_OFF
PIEZO_REFUSED:
        CLC
        RTS

PIEZO_OFF:
        LDA #STR8V2_PIEZO_OFF
PIEZO_SET:
        TAY
        LDA V2_PIA_CRA
        AND #$37                ; clear CA2 level and read-only IRQ flags
        CMP #$30                ; require manual output mode (CRA bits 5:4)
        BCC PIEZO_REFUSED
        CPY #STR8V2_PIEZO_ON
        BCC PIEZO_WRITE
        ORA #$08                ; CA2 high
PIEZO_WRITE:
        STA V2_PIA_CRA
        SEC
        RTS

; Public F ROM extension. The caller opts in by choosing an animation.
; The four XBus windows must be unused.
CS_ANIMATE:
        JMP V2W_CS_ANIMATE

BOOT_FEATURES:
        DB "INV",STR8V2_FEATURES_FORMAT,STR8V2_FEATURES_BYTES
        DW STR8V2_FEATURES_FLAGS,STR8V2_TOOL_FLAGS
        DW STR8V2_SC_SLOT,STR8V2_SC_BYTES
        DW STR8V2_BOARD_FEATURES

BOOT_INIT_HANDLERS:
        LDX #HANDLER_IMAGE_END-HANDLER_IMAGE-1
BOOT_COPY_HANDLER:
        LDA HANDLER_IMAGE,X
        STA STR8V2_RAM_HANDLER_SIGNATURE,X
        CPX #BRK_XX_IMAGE_END-BRK_XX_IMAGE
        BCS BOOT_COPY_HANDLER_NEXT
BOOT_COPY_BRK_XX:
        LDA BRK_XX_IMAGE,X
        STA STR8V2_RAM_BRK_XX,X
        CPX #SC_PROGRAM_END-SC_PROGRAM_IMAGE
        BCS BOOT_COPY_HANDLER_NEXT
        LDA SC_PROGRAM_IMAGE,X
        STA STR8V2_RAM_SC_PROGRAM_BYTE,X
        CPX #ACIA_ENTRY_IMAGE_END-ACIA_ENTRY_IMAGE
        BCS BOOT_COPY_HANDLER_NEXT
        LDA ACIA_ENTRY_IMAGE,X
        STA STR8V2_RAM_ACIA_RX,X
        LDA ACIA_GET_IMAGE,X
        STA STR8V2_RAM_ACIA_GET,X
BOOT_COPY_HANDLER_NEXT:
        DEX
        BPL BOOT_COPY_HANDLER
        JMP V2W_CON_INIT

; Return an ordinary chooser key, or transfer through the RAM vector worker.
; Each explicit mode clears exactly one bit. Invalid modes stay in recovery.
SC_BOOT_DEFAULT:
        JSR BOOT_MAP_VALIDATE
        BCC SC_BOOT_RECOVERY
        LDA STR8V2_SC_BOOT_INHIBIT
        INC A
        BNE SC_BOOT_RECOVERY
        LDA STR8V2_SC_BOOT_MODE
        EOR #$FF
        BEQ SC_BOOT_JOURNAL
        LDX #$FF
SC_BOOT_BIT:
        INX
        LSR A
        BCC SC_BOOT_BIT
SC_BOOT_CHOICE:
        BNE SC_BOOT_RECOVERY     ; another bit was cleared
        CPX #3
        BEQ SC_BOOT_RECOVERY
        BCC SC_BOOT_VECTOR
        TXA
        ADC #'0'-5              ; CPX set carry. Bits 4-7 select journal entries.
        RTS
SC_BOOT_VECTOR:
        STX V2_TARGET
        JSR REC_TRY_VECTOR
SC_BOOT_RECOVERY:               ; J3 selects B3F recovery instead of resetting F again
        LDA #'S'
        RTS
SC_BOOT_JOURNAL:
        LDA BR_TARGET
        RTS

        INCLUDE "boot-log.inc"

RTCC_REPORT:
        PHA
        LDX #<RTCC_TEXT
        LDY #>RTCC_TEXT         ; the report strings share a page, and PUTSTRING preserves Y
        JSR BOOT_PRINT
        PLA
        BPL RTCC_REPORT_STATUS
        TAX                     ; probe failures are $80 through $82
        LDA RTCC_ERRORS-$80,X
        TAX
        BRA RTCC_REPORT_SUFFIX
RTCC_REPORT_STATUS:
        PHA
        AND #$20                ; text addresses differ by the oscillator bit
        ORA #<RTCC_STOP_TEXT
        TAX
RTCC_REPORT_CLOCK:
        JSR BOOT_PRINT
        PLA
        BIT #$10
        BEQ RTCC_REPORT_END
        LDX #<RTCC_PF_TEXT
RTCC_REPORT_SUFFIX:
BR_PRINT_SUFFIX_LINE:
        JSR BOOT_PRINT
RTCC_REPORT_END:
        JMP V2V_RAM_NEWLINE
RTCC_TEXT: DB "RTCC $6F ",0
RTCC_STOP_TEXT: DB "stopped",0
RTCC_PF_TEXT: DB " PF pending",0
RTCC_NACK_TEXT: DB "no response",0
RTCC_RUN_TEXT: DB "running",0
RTCC_BUS_TEXT: DB "bus error",0
RTCC_INVALID_TEXT: DB "bad status",0

        INCLUDE "rtcc-min.inc"

BOOT_ID_TEXT: INCLUDE "boot-banner.inc"
RTCC_ERRORS: DB <RTCC_BUS_TEXT,<RTCC_NACK_TEXT,<RTCC_INVALID_TEXT

; Inspect the emulation frame without touching uninitialized RAM vectors.
; F0 contains reset and vector publication, FA contains the unpacker, and
; FF contains this guard. Defer NMIs caught in those ROM pages.
ROM_NMI:
        PHP
        PHA
        PHX
        TSX
        INX
        INX
        INX
        INX
        INX
        INX
        LDA $0100,X
        CMP #$F0
        BEQ ROM_NMI_SKIP
        CMP #$FA
        BEQ ROM_NMI_SKIP
        INC A                   ; only $FF wraps to zero
        BEQ ROM_NMI_SKIP
        PLX
        PLA
        PLP
        JMP V2V_NMI

; The B3:B companion must pass the first-page CRC with residue zero.
; Its verified first page checks the rest of the companion before running it.
BOOT_BOARD_AND_LOG:
        STZ V2_PTR
        LDA #>STR8V2_BOOT_BOARD_STAGE
        STA V2_PTR+1
        LDA #$FE
        JSR BOOT_RECORD_CRC
        BCC BOOT_BOARD_LOG
        LDA J_CRC
        ORA J_CRC+1
        BNE BOOT_BOARD_LOG
        JSR STR8V2_BOOT_BOARD_STAGE
BOOT_BOARD_LOG:
        JMP BOOT_LOG_ENABLED

BOOT_END:
 DB $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
 DB $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
 DB $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
 DB $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
 DB $FF,$FF,$FF
ROM_NMI_SKIP:
        PLX
        PLA
        PLP
        RTI
BOOT_WITH_NMI_END:
        ENDMOD
        END
