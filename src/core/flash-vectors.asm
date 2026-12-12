; CPU vectors at $FFE4-$FFFF in the B3F flash sector.
        MODULE B3F_FLASH_VECTORS
        XDEF FLASH_VECTORS_END
        INCLUDE "str8n-v2-public.inc"
        INCLUDE "vectors-symbols.inc"
        CODE
        DW V2V_NATIVE_COP
        DW V2V_NATIVE_BRK
        DW V2V_NATIVE_ABORT
        DW V2V_NATIVE_NMI
        DW $FFFF
        DW V2V_NATIVE_IRQ
        DW $FFFF,$FFFF
        DW V2V_COP
        DW $FFFF
        DW V2V_ABORT
        DW $FF66   ; emulation NMI ROM guard
        DW STR8V2_RESET
        DW V2V_IRQ_BRK
FLASH_VECTORS_END:
        ENDMOD
        END
