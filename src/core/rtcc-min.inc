; Read MCP79411 RTCWKDAY on EDU VIA1 (PA0 SCL, PA7 SDA).
; B3 must be visible. On 816 use emulation mode with D/DBR/PBR zero.
; A=$01-$3F status, $80 bus fault, $81 NACK, $82 malformed register.
; X/Y/P and B3F scratch preserved. The RTC register pointer is set to $03.
; No device data writes, ACK of power failure, or clock configuration.
RTM_ORA         EQU $7FCF       ; no-handshake Port A
RTM_DDRA        EQU $7FC3
RTM_SHIFT       EQU V2_PTR

RTCC_PROBE_MIN:
        PHP
        SEI
        PHX
        PHY
        LDA V2_NMI_HOLD
        PHA
        LDA #1
        STA V2_NMI_HOLD
        LDA RTM_SHIFT
        PHA
        LDX RTM_ORA
        LDA RTM_DDRA
        PHA
        PHX
        AND #$7E
        STA RTM_DDRA
        TXA
        AND #$7E
        STA RTM_ORA
        JSR RTM_START
        BCC RTM_STOP_FAULT
        LDA #$DE               ; $6F with write bit for register pointer
        JSR RTM_SEND
        BCC RTM_STOP
        LDA #3
        JSR RTM_SEND
        BCC RTM_STOP
        JSR RTM_START          ; repeated START
        BCC RTM_STOP
        LDA #$DF               ; $6F with read bit
        JSR RTM_SEND
        BCC RTM_STOP
        JSR RTM_RECEIVE
        BCC RTM_STOP
        CMP #$40               ; top two bits are reserved and read zero
        BCS RTM_MALFORMED
        BIT #7
        BNE RTM_STOP
RTM_MALFORMED:
        LDA #$82               ; weekday zero is invalid
RTM_STOP:
        TAX                     ; the clock-high poll preserves X.
        LDA #$80
        TSB RTM_DDRA
        JSR RTM_CLOCK_HIGH
        BCC RTM_STOP_FAULT
        LDA #$80
        TRB RTM_DDRA
        NOP
        LDA RTM_ORA
        BMI RTM_RESTORE_REGS
RTM_STOP_FAULT:
        LDX #$80
RTM_RESTORE_REGS:
        LDA #$81
        TRB RTM_DDRA
        PLA
        STA RTM_ORA
        PLA
        STA RTM_DDRA
        PLA
        STA RTM_SHIFT
        PLA
        STA V2_NMI_HOLD
        TXA
        PLY
        PLX
        PLP
        RTS

RTM_START:
        JSR RTM_RELEASE_HIGH
        ASL A
        ASL A                   ; SDA into carry; the $80 timeout also gives C=0
        BCC RTM_BUS_FAULT
        LDA #$80
        TSB RTM_DDRA
        BRA RTM_CLOCK_LOW

RTM_SEND:
        STA RTM_SHIFT
        LDX #8
RTM_SEND_BIT:
        LDA #$80
        ASL RTM_SHIFT
        BCC RTM_SEND_ZERO
        TRB RTM_DDRA
        BRA RTM_SEND_PULSE
RTM_SEND_ZERO:
        TSB RTM_DDRA
RTM_SEND_PULSE:
        JSR RTM_CLOCK_HIGH
        BCC RTM_BUS_FAULT
        JSR RTM_CLOCK_LOW
        DEX
        BNE RTM_SEND_BIT
        JSR RTM_RELEASE_HIGH
        BCC RTM_BUS_FAULT
        JSR RTM_CLOCK_LOW       ; preserves the clock-high sample in A
        AND #$40
        BEQ RTM_EDGE_DONE
        ASL A                   ; NACK: $40 becomes $80 with carry clear
        INC A                   ; return $81 without changing carry
RTM_EDGE_DONE:
        RTS

RTM_RECEIVE:
        LDX #8
RTM_READ_BIT:
        JSR RTM_CLOCK_HIGH
        BCC RTM_BUS_FAULT
        ASL A
        ASL A                  ; shift sampled SDA into carry
        ROL RTM_SHIFT
        JSR RTM_CLOCK_LOW
        DEX
        BNE RTM_READ_BIT
        JSR RTM_CLOCK_HIGH     ; final NACK with SDA released
        BCC RTM_BUS_FAULT
        LDA RTM_SHIFT
        ; Finish the read by falling through to the clock-low return.
RTM_CLOCK_LOW:
        INC RTM_DDRA            ; preserve carry from the clock-high poll
        RTS
RTM_RELEASE_HIGH:
        LDA #$80
        TRB RTM_DDRA
RTM_CLOCK_HIGH:
        LDA #1
        TRB RTM_DDRA
        LDY #$FF
RTM_WAIT_CLOCK:
        LDA RTM_ORA
        LSR A
        BCS RTM_HIGH_DONE
        DEY
        BNE RTM_WAIT_CLOCK
RTM_BUS_FAULT:
        LDA #$80                ; all fault paths arrive with carry clear
RTM_HIGH_DONE:
        RTS
