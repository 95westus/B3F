; B3 must be mapped. C=set for ON, clear for OFF. A and X are scratch.
; A torn or erased write leaves the previous valid policy in effect.
BOOT_LOG_ENABLED:
        LDX #STR8V2_SC_BOOT_LOG_COUNT-1
BOOT_LOG_SCAN:
        LDA STR8V2_SC_BOOT_LOG,X
        CMP #STR8V2_SC_BOOT_LOG_ON
        BEQ BOOT_LOG_DONE
        CMP #STR8V2_SC_BOOT_LOG_OFF
        BEQ BOOT_LOG_OFF
        DEX
        BPL BOOT_LOG_SCAN
BOOT_LOG_OFF:
        CLC
BOOT_LOG_DONE:
        RTS
