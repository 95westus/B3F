FC_READ_LINE:
        LDA V2_RX_BAD
        ORA V2_RX_COUNT
        BNE FC_KEEP_OWNER
        STZ DC_OWNER
FC_KEEP_OWNER:
                        LDX     #$00
                        LDY     #$00
FC_LINE_BYTE:          JSR     V2W_GETC
; RX_BAD is boolean: shift it into carry and clear it without changing A.
                        LSR     V2_RX_BAD
                        BCC FC_LINE_INPUT_OK
                        LDY     #$02
FC_LINE_INPUT_OK:      CMP     #$0A
                        BNE FC_NOT_LF
                        LDA     DC_LAST
                        BIT     DC_SKIP
                        BEQ     FC_LINE_END
                        TRB     DC_SKIP
                        BRA     FC_LINE_BYTE
FC_NOT_LF:
                        CMP     #$0D
                        BNE FC_NOT_CR
                        LDA     DC_LAST
                        TSB     DC_SKIP
                        BRA     FC_LINE_END
FC_NOT_CR:             PHA
                        LDA     DC_LAST
                        TRB     DC_SKIP
                        PLA
                        CMP     #$1B
                        BEQ FC_CANCEL
                        CMP     #$03
                        BEQ FC_CANCEL
                        CPY     #$00
                        BNE FC_LINE_BYTE
                        CMP     #$08
                        BEQ FC_BACKSPACE
                        CMP     #$09
                        BNE FC_NOT_TAB
                        LDA     #' '
FC_NOT_TAB:
                        CMP     #$20
                        BCC FC_INVALID_BYTE
                        CMP     #$7F
                        BCC FC_CHECK_LENGTH
                        BEQ FC_BACKSPACE
                        BRA FC_INVALID_BYTE
FC_CHECK_LENGTH:
                        CPX     #V2_LINE_LIMIT
                        BCS FC_OVERFLOW
                        PHA
                        CMP     #'a'
                        BCC FC_STORE_CHAR
                        CMP     #'z'+1
                        BCS FC_STORE_CHAR
                        AND     #$DF
FC_STORE_CHAR:         STA     V2_LINE,X
                        INX
                        PLA
FC_ECHO:                JSR     V2W_PUTC
                        BRA FC_LINE_BYTE
FC_INVALID_BYTE:       INY
FC_OVERFLOW:           INY
                        BRA FC_LINE_BYTE
FC_BACKSPACE:          TXA
                        BEQ FC_LINE_BYTE
                        DEX
                        LDA     #$08
                        JSR     V2W_PUTC
                        LDA     #' '
                        JSR     V2W_PUTC
                        LDA     #$08
                        BRA FC_ECHO
FC_CANCEL:             LDX     #$00
                        LDY     #$03
FC_LINE_END:           STZ     V2_LINE,X
                        JSR     V2V_RAM_NEWLINE
                        CPY     #$01
                        BCS FC_LINE_FAIL
                        SEC
                        RTS
FC_LINE_FAIL:          CLC
                        RTS

FC_EDITOR_END:
