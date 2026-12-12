; Sector snapshot and flash polling primitives execute in RAM.
; Shared 4K desired-sector image at $6800. No polling of console mid-mutation.
V2W_SNAPSHOT:          LDA     V2_SELECTED
                        JSR     V2W_SELECT
                        STZ     V2_FLASH_PTR
                        STZ     V2_BUF_PTR
                        LDA     V2_SECTOR
                        STA     V2_FLASH_PTR+1
                        LDA     #$68
                        STA     V2_BUF_PTR+1
                        PHY
                        LDY     #0
; The two pointers stay page aligned. Increment their high bytes only
; when Y wraps, then restore the caller's Y before returning to B3.
V2W_SNAP_BYTE:         LDA     (V2_FLASH_PTR),Y
                        STA     (V2_BUF_PTR),Y
                        INY
                        BNE     V2W_SNAP_BYTE
                        INC     V2_BUF_PTR+1
                        INC     V2_FLASH_PTR+1
                        LDA     V2_BUF_PTR+1
                        CMP     #$78
                        BCC     V2W_SNAP_BYTE
                        PLY
V2W_RETURN:            LDA     V2_RESIDENT
                        BRA     V2W_SELECT

; IN A=byte, output ready and DDRA=0. X/Y preserved; A clobbered.
; Also called by the resident console after its cancellable ready wait.
V2W_SEND:              STA     V2_DATA
                        NOP
                        NOP
                        LDA     #$04
                        TSB     V2_CTRL
                        DEC     V2_DDRA
                        NOP
                        NOP
                        LDA     #$04
                        TRB     V2_CTRL
                        STZ     V2_DDRA
                        RTS
; W65C51N TDRE is not usable. Pace every write by more than one 10-bit frame
; at 9600 baud. The delay loop alone is 8,367 cycles at nominal 8 MHz.
; Preserve X/Y for the public console contract and RAM self-edit strings.
V2W_ACIA_SEND:         STA     V2_ACIA_DATA
                        PHX
                        LDA     #$08
V2W_ACIA_DELAY_OUTER:  LDX     #$D0
V2W_ACIA_DELAY_INNER:  DEX
                        BNE     V2W_ACIA_DELAY_INNER
                        DEC     A
                        BNE     V2W_ACIA_DELAY_OUTER
                        PLX
                        RTS
V2W_UNLOCK:            LDA     V2_FLASH_PTR+1
                        AND     #$01
                        ORA     #V2_LED_FLASH
                        STA     V2_LED
                        LDA     #$AA
                        STA     $D555
                        LDA     #$55
                        STA     $AAAA
                        RTS
; A counts blocks of 65536 polls (2 program / 8 erase). Preserve that count
; on the stack, using X/Y for the lower counters. Mutation callers do not
; require X/Y; I saves its record position around the complete mutation.
V2W_WAIT:              PHA
                        LDX     #$00
                        LDY     #$00
V2W_POLL:              LDA     (V2_FLASH_PTR)
                        CMP     V2_FLASH_DATA
                        BEQ     V2W_POLL_OK
; BIT is intentional three-cycle padding: BIT zp + DEX/DEY takes the same
; five cycles as DEC zp, so freeing scratch does not shorten these counters.
                        BIT     V2_FLASH_DATA
                        DEX
                        BNE     V2W_POLL
                        BIT     V2_FLASH_DATA
                        DEY
                        BNE     V2W_POLL
                        PLA
                        DEC     A
                        BEQ     V2W_TIMEOUT
                        PHA
                        BRA     V2W_POLL
V2W_TIMEOUT:
                        LDA     #$01
                        STA     V2_FLASH_ERROR
                        CLC
                        RTS
; The equal comparison above already set carry for successful completion.
V2W_POLL_OK:           PLA
                        RTS
