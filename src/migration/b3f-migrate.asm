; B3F RAM migration utility. Project-authored code; no vendor ROM or routines.
; Load $2000-$4FFF. 65C02 entry $2000; 65C816 entry $2010 (bank zero).
; Embedded B3F payload $4000-$4FFF; image CRC $3FFE. Stage $6000-$6FFF.
; Scratch $7000-$701F, zero page $E0-$E9, stack $0100-$01FF.
; Runtime copies of the board's original monitor never enter release files.
        MODULE B3F_MIGRATE
        XDEF MIG_END
PTR EQU $E0
BUF EQU $E2
TEXT EQU $E4
CRC EQU $E6
STOP EQU $E8
MODE EQU $7000
SECTOR EQU $7001
FLASH_DATA EQU $7002
TIMER EQU $7003
TXBYTE EQU $7004
LOW_CRC EQU $7005
HIGH_CRC EQU $7007
CHIP EQU $7009
IMAGE_CRC EQU $3FFE
PAYLOAD EQU $4000
STAGE EQU $6000
FT_CTRL EQU $7FE0
FT_DATA EQU $7FE1
FT_DDRB EQU $7FE2
FT_DDRA EQU $7FE3
PCR EQU $7FEC
        CODE
ENTRY_65C02:
        JMP START
        DS 13,$EA
ENTRY_65C816:
        SEC
        DB $FB                 ; XCE: force emulation before immediate operands.
        SEI
        CLD
        LDX #$FF
        TXS
        DB $F4,$00,$00,$2B     ; PEA 0000 / PLD: D=0.
        DB $4B,$AB             ; PHK / PLB: DBR=0 for bank-zero entry.
        JMP START
START:
        SEI
        CLD
        LDX #$FF
        TXS
        ; Disable both VIAs' interrupt sources before any flash operation.
        LDA #$7F
        STA $7FCE
        STA $7FEE
        LDA #$0C
        STA FT_CTRL
        STA FT_DDRB
        STZ FT_DDRA
        LDX #<TITLE
        LDY #>TITLE
        JSR PRINT
        JSR CHECK_IMAGE
        BCC FAIL_IMAGE
        JSR CHECK_SOURCE
        BCC FAIL_SOURCE
        JSR IDENTIFY_FLASH
        BCC FAIL_CHIP
        LDX #<OPTIONS
        LDY #>OPTIONS
        JSR PRINT
        JSR GET_BYTE
        BCC FAIL_INPUT
        CMP #'P'
        BEQ CHOOSE_PRESERVE
        CMP #'I'
        BNE CANCEL
        STZ MODE
        BRA READ_CHOICE_END
CHOOSE_PRESERVE:
        LDA #1
        STA MODE
READ_CHOICE_END:
        JSR EXPECT_ENTER
        BCC CANCEL
        LDA MODE
        BEQ CONFIRM_INSTALL
        LDA #0
        JSR SELECT_BANK
        STZ PTR
        LDA #$80
        STA PTR+1
        STZ STOP
        STZ STOP+1
        JSR BLANK_RANGE
        BCC FAIL_BACKUP
        LDX #<PRESERVE_PLAN
        LDY #>PRESERVE_PLAN
        BRA CONFIRM_PRINT
CONFIRM_INSTALL:
        LDX #<INSTALL_PLAN
        LDY #>INSTALL_PLAN
CONFIRM_PRINT:
        JSR PRINT
        LDX #<CONFIRM
        LDY #>CONFIRM
        JSR PRINT
        JSR GET_BYTE
        BCC FAIL_INPUT
        CMP #'Y'
        BNE CANCEL
        JSR EXPECT_ENTER
        BCC CANCEL
        JSR CHECK_IMAGE
        BCC FAIL_IMAGE
        JSR CHECK_SOURCE
        BCC FAIL_SOURCE
        LDA MODE
        BEQ INSTALL_F
        LDX #<COPY_TEXT
        LDY #>COPY_TEXT
        JSR PRINT
        LDA #$80
        STA SECTOR
COPY_NEXT:
        JSR SNAPSHOT
        JSR CHECK_IMAGE
        BCC FAIL_IMAGE
        LDA #0
        JSR SELECT_BANK
        JSR SET_SECTOR
        LDA #$60
        STA BUF+1
        STZ BUF
        JSR PROGRAM_SECTOR
        BCC FAIL_FLASH
        LDA #$60
        STA BUF+1
        STZ BUF
        JSR VERIFY_SECTOR
        BCC FAIL_FLASH
        LDA SECTOR
        CLC
        ADC #$10
        STA SECTOR
        BNE COPY_NEXT
        ; Compare each copied byte against the still-intact original bank.
        LDA #$80
        STA SECTOR
COPY_COMPARE:
        JSR SNAPSHOT
        LDA #0
        JSR SELECT_BANK
        STZ BUF
        LDA #$60
        STA BUF+1
        JSR VERIFY_SECTOR
        BCC FAIL_FLASH
        LDA SECTOR
        CLC
        ADC #$10
        STA SECTOR
        BNE COPY_COMPARE
        LDX #<BACKUP_OK
        LDY #>BACKUP_OK
        JSR PRINT
INSTALL_F:
        JSR CHECK_IMAGE
        BCC FAIL_IMAGE
        JSR CHECK_SOURCE
        BCC FAIL_SOURCE
        LDX #<INSTALL_TEXT
        LDY #>INSTALL_TEXT
        JSR PRINT
        LDA #$F0
        STA SECTOR
        JSR SET_SECTOR
        JSR ERASE_RAW
        BCC FAIL_FLASH
        JSR SET_SECTOR
        STZ STOP
        STZ STOP+1
        JSR BLANK_RANGE
        BCC FAIL_FLASH
        STZ BUF
        LDA #>PAYLOAD
        STA BUF+1
        JSR PROGRAM_SECTOR
        BCC FAIL_FLASH
        STZ BUF
        LDA #>PAYLOAD
        STA BUF+1
        JSR VERIFY_SECTOR
        BCC FAIL_FLASH
        LDX #<DONE_TEXT
        LDY #>DONE_TEXT
        JSR PRINT
        JMP HALT
CANCEL:
        LDX #<CANCEL_TEXT
        LDY #>CANCEL_TEXT
        BRA STOP_MESSAGE
FAIL_IMAGE:
        LDX #<BAD_IMAGE
        LDY #>BAD_IMAGE
        BRA STOP_MESSAGE
FAIL_SOURCE:
        LDX #<BAD_SOURCE
        LDY #>BAD_SOURCE
        BRA STOP_MESSAGE
FAIL_CHIP:
        LDX #<BAD_CHIP
        LDY #>BAD_CHIP
        BRA STOP_MESSAGE
FAIL_BACKUP:
        LDX #<BAD_BACKUP
        LDY #>BAD_BACKUP
        BRA STOP_MESSAGE
FAIL_INPUT:
        LDX #<BAD_INPUT
        LDY #>BAD_INPUT
        BRA STOP_MESSAGE
FAIL_FLASH:
        LDX #<BAD_FLASH
        LDY #>BAD_FLASH
STOP_MESSAGE:
        PHX
        LDA #3
        JSR SELECT_BANK
        PLX
        JSR PRINT
HALT:
        JMP HALT

; Complete RAM image integrity, excluding only the stored CRC itself.
CHECK_IMAGE:
        JSR CRC_INIT
        STZ PTR
        LDA #$20
        STA PTR+1
        LDA #$FE
        STA STOP
        LDA #$3F
        STA STOP+1
        JSR CRC_RANGE
        STZ PTR
        STZ STOP
        LDA #$40
        STA PTR+1
        LDA #$50
        STA STOP+1
        JSR CRC_RANGE
        LDA CRC
        CMP IMAGE_CRC
        BNE GUARD_BAD
        LDA CRC+1
        CMP IMAGE_CRC+1
        BNE GUARD_BAD
        SEC
        RTS
CHECK_SOURCE:
        LDA #3
        JSR SELECT_BANK
        LDX #3
MARKER_CHECK:
        LDA $8000,X
        CMP WDC_MARKER,X
        BNE GUARD_BAD
        DEX
        BPL MARKER_CHECK
        LDA $FFFC
        CMP #$18
        BNE GUARD_BAD
        LDA $FFFD
        CMP #$F8
        BNE GUARD_BAD
        STZ PTR
        STZ STOP
        LDA #$80
        STA PTR+1
        LDA #$C0
        STA STOP+1
        JSR CRC_INIT
        JSR CRC_RANGE
        LDA CRC
        STA LOW_CRC
        LDA CRC+1
        STA LOW_CRC+1
        STZ STOP+1
        JSR CRC_INIT
        JSR CRC_RANGE
        LDA CRC
        STA HIGH_CRC
        LDA CRC+1
        STA HIGH_CRC+1
        LDX #0
FIND_VARIANT:
        LDA LOW_CRC
        CMP FINGERPRINTS,X
        BNE NEXT_VARIANT
        LDA LOW_CRC+1
        CMP FINGERPRINTS+1,X
        BNE NEXT_VARIANT
        LDA HIGH_CRC
        CMP FINGERPRINTS+2,X
        BNE NEXT_VARIANT
        LDA HIGH_CRC+1
        CMP FINGERPRINTS+3,X
        BEQ GUARD_OK
NEXT_VARIANT:
        TXA
        CLC
        ADC #4
        TAX
        CPX #12
        BCC FIND_VARIANT
GUARD_BAD:
        CLC
        RTS
GUARD_OK:
        SEC
        RTS
CRC_INIT:
        LDA #$FF
        STA CRC
        STA CRC+1
        RTS
CRC_RANGE:
        LDA (PTR)
        EOR CRC+1
        STA CRC+1
        LDX #8
CRC_BITS:
        ASL CRC
        ROL CRC+1
        BCC CRC_NEXT_BIT
        LDA CRC
        EOR #$21
        STA CRC
        LDA CRC+1
        EOR #$10
        STA CRC+1
CRC_NEXT_BIT:
        DEX
        BNE CRC_BITS
        INC PTR
        BNE CRC_TEST
        INC PTR+1
CRC_TEST:
        LDA PTR
        CMP STOP
        BNE CRC_RANGE
        LDA PTR+1
        CMP STOP+1
        BNE CRC_RANGE
        RTS
SNAPSHOT:
        LDA #3
        JSR SELECT_BANK
        JSR SET_SECTOR
        STZ BUF
        LDA #>STAGE
        STA BUF+1
SNAPSHOT_BYTE:
        LDA (PTR)
        STA (BUF)
        INC PTR
        INC BUF
        BNE SNAPSHOT_BYTE
        INC PTR+1
        INC BUF+1
        LDA BUF+1
        CMP #$70
        BNE SNAPSHOT_BYTE
        RTS
BLANK_RANGE:
        LDA (PTR)
        CMP #$FF
        BNE GUARD_BAD
        INC PTR
        BNE BLANK_TEST
        INC PTR+1
BLANK_TEST:
        LDA PTR
        CMP STOP
        BNE BLANK_RANGE
        LDA PTR+1
        CMP STOP+1
        BNE BLANK_RANGE
        SEC
        RTS
SET_SECTOR:
        STZ PTR
        LDA SECTOR
        STA PTR+1
        RTS
PROGRAM_SECTOR:
        JSR SET_SECTOR
        LDA #16
        STA TIMER
PROGRAM_NEXT:
        LDA (BUF)
        CMP #$FF
        BEQ PROGRAM_ADVANCE
        STA FLASH_DATA
        JSR PROGRAM_RAW
        BCC GUARD_BAD
PROGRAM_ADVANCE:
        INC BUF
        INC PTR
        BNE PROGRAM_NEXT
        INC BUF+1
        INC PTR+1
        DEC TIMER
        BNE PROGRAM_NEXT
        SEC
        RTS
VERIFY_SECTOR:
        JSR SET_SECTOR
        LDA #16
        STA TIMER
VERIFY_NEXT:
        LDA (BUF)
        CMP (PTR)
        BNE GUARD_BAD
        INC BUF
        INC PTR
        BNE VERIFY_NEXT
        INC BUF+1
        INC PTR+1
        DEC TIMER
        BNE VERIFY_NEXT
        SEC
        RTS
SELECT_BANK:
        TAX
        LDA PCR
        AND #$11
        ORA BANK_BITS,X
        STA PCR
        RTS
IDENTIFY_FLASH:
        JSR UNLOCK
        LDA #$90
        STA $D555
        LDA $8000
        STA CHIP
        LDA $8001
        STA CHIP+1
        LDA #$F0
        STA $D555
        LDA CHIP
        CMP #$BF
        BNE GUARD_BAD
        LDA CHIP+1
        CMP #$B5
        BNE GUARD_BAD
        SEC
        RTS
UNLOCK:
        LDA #$AA
        STA $D555
        LDA #$55
        STA $AAAA
        RTS
ERASE_RAW:
        JSR UNLOCK
        LDA #$80
        STA $D555
        JSR UNLOCK
        LDA #$30
        STA (PTR)
        LDA #$FF
        STA FLASH_DATA
        LDA #8
        BRA WAIT_FLASH
PROGRAM_RAW:
        JSR UNLOCK
        LDA #$A0
        STA $D555
        LDA FLASH_DATA
        STA (PTR)
        LDA #2
WAIT_FLASH:
        PHA
        LDX #0
        LDY #0
FLASH_POLL:
        LDA (PTR)
        CMP FLASH_DATA
        BEQ FLASH_OK
        DEX
        BNE FLASH_POLL
        DEY
        BNE FLASH_POLL
        PLA
        DEC A
        BEQ FLASH_TIMEOUT
        PHA
        BRA FLASH_POLL
FLASH_TIMEOUT:
        LDA #$F0
        STA $D555
        CLC
        RTS
FLASH_OK:
        PLA
        LDA #$F0
        STA $D555
        SEC
        RTS
; All console routines execute from RAM and use bounded waits.
POLL_BYTE:
        STZ FT_DDRA
        LDA #2
        BIT FT_CTRL
        BNE POLL_EMPTY
        LDA #8
        TRB FT_CTRL
        NOP
        NOP
        LDA FT_DATA
        PHA
        LDA #8
        TSB FT_CTRL
        PLA
        SEC
        RTS
POLL_EMPTY:
        CLC
        RTS
GET_BYTE:
        LDX #0
        LDY #0
        LDA #32
        STA TIMER
GET_POLL:
        JSR POLL_BYTE
        BCS GET_DONE
        DEX
        BNE GET_POLL
        DEY
        BNE GET_POLL
        DEC TIMER
        BNE GET_POLL
        CLC
GET_DONE:
        RTS
EXPECT_ENTER:
        JSR GET_BYTE
        BCC GET_DONE
        CMP #13
        BNE ENTER_BAD
        ; Accept one queued LF from a CR/LF terminal; no prequeued commands.
        JSR POLL_BYTE
        BCC ENTER_OK
        CMP #10
        BNE ENTER_BAD
ENTER_OK:
        SEC
        RTS
ENTER_BAD:
        CLC
        RTS
PUT_BYTE:
        STA TXBYTE
        PHX
        PHY
        LDX #0
        LDY #0
PUT_WAIT:
        LDA #1
        BIT FT_CTRL
        BEQ PUT_READY
        DEX
        BNE PUT_WAIT
        DEY
        BNE PUT_WAIT
        ; A failed terminal must never allow an unseen confirmation to write.
        JMP HALT
PUT_READY:
        STZ FT_DDRA
        LDA TXBYTE
        STA FT_DATA
        NOP
        NOP
        LDA #4
        TSB FT_CTRL
        DEC FT_DDRA
        NOP
        NOP
        LDA #4
        TRB FT_CTRL
        STZ FT_DDRA
        PLY
        PLX
        RTS
PRINT:
        STX TEXT
        STY TEXT+1
        LDY #0
PRINT_NEXT:
        LDA (TEXT),Y
        BEQ PRINT_DONE
        JSR PUT_BYTE
        INY
        BNE PRINT_NEXT
        INC TEXT+1
        BRA PRINT_NEXT
PRINT_DONE:
        RTS
BANK_BITS: DB $CC,$CE,$EC,$EE
; Opaque compatibility fingerprints only; no monitor instructions or payload.
WDC_MARKER: DB "WDC",0
FINGERPRINTS: DW $3484,$996E,$B45A,$31C7,$E6F4,$31C7
TITLE: DB 13,10,"B3F RAM MIGRATOR / FT245",13,10,0
OPTIONS: DB "P + Enter: preserve original B3:8-F in erased B0:8-F",13,10,"I + Enter: install without monitor backup",13,10,"Q or Ctrl-C: cancel",13,10,"Choice> ",0
PRESERVE_PLAN: DB "Plan: copy and verify B3:8-F to B0:8-F; replace B3:F only.",13,10,0
INSTALL_PLAN: DB "Plan: replace B3:F only; original monitor will no longer boot.",13,10,0
CONFIRM: DB "Keep power stable. Y + Enter confirms; any other input cancels.",13,10,"Confirm> ",0
COPY_TEXT: DB "Copying original monitor to B0...",13,10,0
BACKUP_OK: DB "Backup byte comparison passed.",13,10,0
INSTALL_TEXT: DB "Installing B3:F...",13,10,0
DONE_TEXT: DB "DONE: B3:F verified. Reset the board for B3F.",13,10,0
CANCEL_TEXT: DB "CANCELLED. Reset the board.",13,10,0
BAD_IMAGE: DB "STOP: RAM image integrity failed. Reset and reload.",13,10,0
BAD_SOURCE: DB "STOP: B3 is not a recognized stock WDCMONv2 bank.",13,10,0
BAD_CHIP: DB "STOP: expected SST39SF010A flash ID BF/B5.",13,10,0
BAD_BACKUP: DB "STOP: B0 must be completely erased for preservation.",13,10,0
BAD_INPUT: DB "STOP: input timeout. Reset the board.",13,10,0
BAD_FLASH: DB "STOP: flash operation or verification failed. Keep RAM running; use programmer recovery.",13,10,0
MIG_END:
        ENDMOD
        END
