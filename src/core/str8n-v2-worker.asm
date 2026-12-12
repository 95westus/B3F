; RAM-only bank access and flash mutation. No code/constants fetched from ROM.
                        MODULE  V2_WORKER
                        XDEF    START
                        XDEF    V2W_END
                        XDEF    V2W_PUTSTRING
                        XDEF    V2W_EXECUTE
                        XDEF    V2W_BOOT_DELAY
                        INCLUDE "str8n-v2-eq.inc"
                        INCLUDE "str8n-v2-public.inc"
                        INCLUDE "boot-symbols.inc"
                        CODE
START:
                        SEI
                        LDA     V2_TARGET
                        CMP     #$04
                        BCS     V2W_FAIL
                        JSR     V2W_SELECT
                        LDA     $FFFC
                        STA     V2_VECTOR
                        LDA     $FFFD
                        STA     V2_VECTOR+1
                        BPL     V2W_RESTORE
; Reject an erased vector only when both mapped bytes are FF.
                        AND     V2_VECTOR
                        CMP     #$FF
                        BEQ     V2W_RESTORE
V2W_GO:
                        CLD
                        LDX     #$FF
                        TXS
                        STZ     V2_LED
                        JMP     (V2_VECTOR)
; Explicit G handoff uses the preflighted address and selected overlay.
V2W_EXECUTE:
                        SEI
                        LDA     V2_SELECTED
                        JSR     V2W_SELECT
                        BRA     V2W_GO
V2W_RESTORE:
                        JSR     V2W_RETURN
V2W_FAIL:
                        CLC
                        RTS
V2W_SELECT:
                        TAX
                        LDA     V2_PCR
                        AND     #$11
                        ORA     V2W_BITS,X
                        STA     V2_PCR
                        RTS
V2W_BITS:               DB      $CC,$CE,$EC,$EE
                        INCLUDE "str8n-v2-flash-worker.inc"
                        INCLUDE "str8n-v2-ram-console.inc"
; One reset wait tick, with no console I/O and Y preserved.
V2W_BOOT_DELAY:         LDX     #$00
V2W_BOOT_DELAY_OUTER:
V2W_BOOT_DELAY_MIDDLE:  LDA     #$00
V2W_BOOT_DELAY_INNER:   DEC     A
                        BNE     V2W_BOOT_DELAY_INNER
                        DEX
                        BNE     V2W_BOOT_DELAY_OUTER
V2W_BOOT_DELAY_DONE:    RTS
; Caller supplies FLASH_PTR/DATA. All reads during busy polling stay in RAM.
V2W_BYTE:
                        JSR V2W_UNLOCK
                        LDA #$A0
                        STA $D555
                        LDA V2_FLASH_DATA
                        STA (V2_FLASH_PTR)
                        LDA #$02
                        BRA V2W_COMMAND_WAIT
V2W_ERASE_RAW:
                        JSR V2W_UNLOCK
                        LDA #$80
                        STA $D555
                        JSR V2W_UNLOCK
                        LDA #$30
                        STA (V2_FLASH_PTR)
                        LDA #$FF
                        STA V2_FLASH_DATA
                        LDA #$08
V2W_COMMAND_WAIT:
                        JSR V2W_WAIT
                        PHP
                        LDA #$F0
                        STA $D555
                        PLP
                        RTS
; Free the old eight-byte RAM-vector alignment gap for POLL/CHKC.
V2W_CAPS_QUERY:
        LDA #STR8V2_CAPS_FORMAT
        LDX #STR8V2_CAPS_FLAGS
        LDY #STR8V2_CAPS_LENGTH
        SEC
        RTS
V2W_PUTSTRING:
        STX V2_PTR
        STY V2_PTR+1
V2W_PUTSTRING_NEXT:
        LDA (V2_PTR)
        BEQ V2W_PUTSTRING_DONE
        JSR V2W_PUTC
        INC V2_PTR
        BNE V2W_PUTSTRING_NEXT
        INC V2_PTR+1
        BNE V2W_PUTSTRING_NEXT
V2W_PUTSTRING_DONE:
        RTS

V2_RAM_RESET_IMPL:
        LDA #3
        JSR V2W_SELECT
        JMP STR8V2_RESET

V2_FT245_BEGIN:
        LDY #0
        STZ V2_DDRA
        CLC
        RTS

V2_FT245_GET_IMPL:
        JSR V2_FT245_BEGIN
V2_FT245_GET_NEXT:
        JSR V2W_FT245_RX_POLL
        BCC V2_FT245_GET_DONE
        STA (V2_PTR),Y
        INY
        DEX
        BNE V2_FT245_GET_NEXT
V2_FT245_GET_DONE:
        RTS

V2_FT245_PUT_IMPL:
        JSR V2_FT245_BEGIN
V2_FT245_PUT_NEXT:
        LDA #1
        BIT V2_CTRL
        BNE V2_FT245_PUT_DONE
        LDA (V2_PTR),Y
        BRA V2_FT245_PUT_SEND    ; retain the original three-cycle jump delay
V2_FT245_PUT_SEND:
        JSR V2W_SEND
        INY
        DEX
        BNE V2_FT245_PUT_NEXT
        SEC
V2_FT245_PUT_DONE:
        RTS                     ; a blocked FIFO returns with carry clear

V2W_CS_ANIMATE:
        DEC A
        CMP #STR8V2_CS_TOTAL
        BCS CS_INCOMPLETE
        ASL A
        ASL A
        TAX
CS_NEXT:
        LDA CS_FRAMES,X
        PHA
        JSR CS_FRAME
        PLA
        BCS CS_CANCEL
        LSR A
        LSR A
        LSR A
        LSR A
        JSR CS_FRAME
        BCS CS_CANCEL
        INX
        TXA
        AND #3                 ; four packed bytes per animation
        BNE CS_NEXT
        SEC
        RTS
CS_CANCEL:
        STZ V2_CANCEL_REQUEST
CS_INCOMPLETE:
        CLC
        RTS

; Two masks per table byte. BIT asserts a chip select without changing A.
CS_FRAME:
        STA V2_VALUE
        JSR V2W_CHECK_CANCEL
        BCS CS_FRAME_DONE
        PHX
        LDX #96
CS_BURST:
        LDY #0
CS_PULSE:
        LDA V2_VALUE
        LSR A
        BCC CS_SKIP0
        BIT $7F00
CS_SKIP0:
        LSR A
        BCC CS_SKIP1
        BIT $7F20
CS_SKIP1:
        LSR A
        BCC CS_SKIP2
        BIT $7F40
CS_SKIP2:
        LSR A
        BCC CS_SKIP3
        BIT $7F60
CS_SKIP3:
        DEY
        BNE CS_PULSE
        DEX
        BNE CS_BURST
        PLX
        CLC
CS_FRAME_DONE:
        RTS

CS_FRAMES:
        DB $21,$84,$21,$84      ; forward chase
        DB $48,$12,$48,$12      ; reverse chase
        DB $21,$84,$24,$01      ; bounce
        DB $A5,$A5,$A5,$A5      ; alternating pairs
        DB $31,$F7,$37,$01      ; fill and drain
        DB $69,$69,$69,$69      ; outside / inside
        DB $0F,$0F,$0F,$0F      ; all blink
        DB $63,$9C,$63,$9C      ; adjacent pairs
        DB $63,$6C,$63,$6C      ; pair bounce
        DB $41,$82,$41,$82      ; skip chase
        DB $91,$FB,$9B,$01      ; outside fill
        DB $62,$FE,$6E,$02      ; center fill
        DB $01,$08,$02,$04      ; sparkle
        DB $0F,$0F,$00,$00      ; double flash
        DB $DE,$7B,$DE,$7B      ; dark chase
        DB $53,$CA,$5A,$03      ; crossing pairs

; A=CPU flash page, X=physical bank. Return the page at $6700 and map B3
; again before returning to F. OPAQUE's desired image at $6800 is live.
SCJ_READ_PAGE:
        STA V2_PTR+1
        STZ V2_PTR
        TXA
        JSR V2W_SELECT
        LDY #0
SCJ_READER_COPY:
        LDA (V2_PTR),Y
        STA J_BUFFER,Y
        INY
        BNE SCJ_READER_COPY
        LDA #>J_BUFFER
        STA V2_PTR+1
        JMP V2W_RETURN

; A=previous page, X=bank. Compare it with the candidate already at $6700.
; The page reader left V2_PTR's low byte zero. Restore B3 and the RAM pointer.
SCJ_COMPARE_PAGE:
        STA V2_PTR+1
        TXA
        JSR V2W_SELECT
        LDY #0
SCJ_COMPARE_BYTE:
        LDA (V2_PTR),Y
        CMP J_BUFFER,Y
        BNE SCJ_COMPARE_DIFFERENT
        INY
        BNE SCJ_COMPARE_BYTE
        BRA SCJ_COMPARE_RESTORE
SCJ_COMPARE_DIFFERENT:
        CLC
SCJ_COMPARE_RESTORE:
        LDA #>J_BUFFER
        STA V2_PTR+1
        JMP V2W_RETURN
; Consume the corrupt byte before it can reach the queue or cancel handler.
; A shared console discards only the damaged ACIA line. Its next valid
; CR/LF clears DC_DROP through the ordinary receive path.
DC_ACIA_BAD_BYTE:
        LDA #1
        BCC DC_ACIA_LATCH
        CPX #V2_CONSOLE_ACIA
        BEQ DC_ACIA_LATCH
        INC A
        BIT DC_OWNER
        BNE DC_ACIA_OWNER
        TSB DC_DROP
        BRA DC_ACIA_DISCARD
DC_ACIA_OWNER:
        DEC A
DC_ACIA_LATCH:
        STA V2_RX_BAD
        BCC DC_ACIA_BAD_DIRECT ; only the direct entry has carry clear here
DC_ACIA_DISCARD:
        LDA V2_ACIA_DATA
        CLC
        RTS
DC_ACIA_BAD_DIRECT:
        JMP DC_RAW_ACIA_OK
V2W_END:
                        ENDMOD
                        END
