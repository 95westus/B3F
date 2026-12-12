; F is mapped on every entry and exit. Its resident RAM reader restores B3
; after copying one journal page without touching the OPAQUE sector buffer.

BOOT_MAP_VALIDATE:
        LDA STR8V2_SC_MAP_START+STR8V2_SC_MAP_COMMIT
        BEQ SCJ_MAP_PRESENT
        LDX #STR8V2_SC_MAP_BYTES-1
SCJ_MAP_ERASED:
        LDA STR8V2_SC_MAP_START,X
        INC A
        BNE SCJ_MAP_BAD
        DEX
        BPL SCJ_MAP_ERASED
        JSR SCJ_DEFAULT_PEERS
        STX SCJ_EXT              ; erased record scan exits with X = $FF.
        SEC
        RTS
SCJ_MAP_BAD:
        CLC
        RTS
SCJ_MAP_PRESENT:
        LDA #<STR8V2_SC_MAP_START
        STA V2_PTR
        LDA #>STR8V2_SC_MAP_START
        STA V2_PTR+1
        LDA #STR8V2_SC_MAP_CRC
        JSR BOOT_RECORD_CRC
        BCC SCJ_MAP_BAD

; Validate either the committed ROM table or CONFIG's staged RAM table.
; V2_PTR points at 32 roles followed by format and options.
SCJ_VALIDATE_ROLES:
        LDY #STR8V2_SC_MAP_VERSION
        LDA (V2_PTR),Y
        CMP #STR8V2_SC_MAP_FORMAT
        BNE SCJ_MAP_BAD
        INY
        LDA (V2_PTR),Y
        CMP #8
        BCS SCJ_MAP_BAD
        STA SCJ_OPTIONS
        LDX #3
        LDA #$FF
SCJ_CLEAR_ROLES:
        STA SCJ_A,X
        DEX
        BPL SCJ_CLEAR_ROLES
        LDY #31
        LDA (V2_PTR),Y
        INC A                   ; B3:F is always owned by F.
        BNE SCJ_MAP_BAD
        DEY
SCJ_ROLE_LOOP:
        LDA (V2_PTR),Y
        CMP #STR8V2_SC_ROLE_UNASSIGNED
        BEQ SCJ_ROLE_NEXT
        DEC A
        CMP #STR8V2_SC_ROLE_EXT_STORAGE
        BCS SCJ_MAP_BAD
        TAX
        CMP #STR8V2_SC_ROLE_JOURNAL_B
        BCC SCJ_ROLE_JOURNAL
        CPY #26                 ; A and D are the default journal sectors.
        BEQ SCJ_MAP_BAD
        CPY #29
        BEQ SCJ_MAP_BAD
        CPX #STR8V2_SC_ROLE_MANAGER-1
        BCC SCJ_ROLE_NEXT
        BEQ SCJ_ROLE_MANAGER
        CPX #STR8V2_SC_ROLE_EXT-1
        BEQ SCJ_ROLE_EXT
        CPX #STR8V2_SC_ROLE_PAGING-1
        BNE SCJ_ROLE_NEXT        ; extension storage may span sectors or use SPI SRAM for paging.
        LDA SCJ_OPTIONS
        AND #STR8V2_SC_SPI_SRAM
        BNE SCJ_ROLES_BAD
        BRA SCJ_ROLE_NEXT
SCJ_ROLE_MANAGER:
        LDX #3
        BRA SCJ_ROLE_SINGLE
SCJ_ROLE_EXT:
        LDA SCJ_OPTIONS
        AND #STR8V2_SC_NO_EXT
        BNE SCJ_ROLES_BAD
        LDX #2
        BRA SCJ_ROLE_SINGLE
SCJ_ROLE_JOURNAL:
        LDA SCJ_OPTIONS
        AND #STR8V2_SC_NO_JOURNAL
        BNE SCJ_ROLES_BAD
SCJ_ROLE_SINGLE:
        LDA SCJ_A,X
        INC A
        BNE SCJ_ROLES_BAD
        TYA
        AND #$18
        ASL A
        STA SCJ_PACKED
        TYA
        AND #7
        ORA #8
        ORA SCJ_PACKED
        CMP #STR8V2_DEFAULT_CONFIG_CATALOG
        BEQ SCJ_ROLES_BAD
        CMP STR8V2_SC_CONFIG_CATALOG
        BEQ SCJ_ROLES_BAD
        STA SCJ_A,X
SCJ_ROLE_NEXT:
        DEY
        BPL SCJ_ROLE_LOOP

        LDA SCJ_A
        EOR SCJ_B
        BMI SCJ_ROLES_BAD       ; exactly one journal role was set.
        LSR SCJ_OPTIONS
        BCS SCJ_ROLES_NO_JOURNAL
        LDA SCJ_A
        BPL SCJ_ROLES_EXT_SHIFTED
        JSR SCJ_DEFAULT_PEERS
SCJ_ROLES_EXT_SHIFTED:
        LSR SCJ_OPTIONS
        BCC SCJ_ROLES_OK
        BRA SCJ_ROLES_DISABLE_EXT
SCJ_ROLES_NO_JOURNAL:
        LDA #$FE
        STA SCJ_A
        STA SCJ_B
        LDA SCJ_EXT
        BPL SCJ_ROLES_OK
SCJ_ROLES_DISABLE_EXT:
        LDA #$FE
        STA SCJ_EXT
SCJ_ROLES_OK:
        SEC
        RTS
SCJ_ROLES_BAD:
        CLC
        RTS
SCJ_DEFAULT_PEERS:
        LDA #STR8V2_DEFAULT_JOURNAL_A
        STA SCJ_A
        LDA #STR8V2_DEFAULT_JOURNAL_B
        STA SCJ_B
        RTS

; A=packed sector, F mapped, previously validated table.
; C=set for generic boot/install; preserve A, X and Y.
SCJ_OWNER_ALLOWED:
        BIT #8
        BEQ SCJ_ROLES_BAD
        CMP #STR8V2_DEFAULT_JOURNAL_B
        BEQ SCJ_ROLES_BAD
        CMP #STR8V2_DEFAULT_JOURNAL_A
        BEQ SCJ_ROLES_BAD
        CMP #STR8V2_DEFAULT_CONFIG_CATALOG
        BEQ SCJ_ROLES_BAD
        CMP STR8V2_SC_CONFIG_CATALOG
        BEQ SCJ_ROLES_BAD
        CMP #$3F
        BEQ SCJ_ROLES_BAD
SCJ_OWNER_LOOKUP:
        PHX
        PHA
        AND #$30
        LSR A
        STA SCJ_PACKED
        PLA
        PHA
        AND #7
        ORA SCJ_PACKED
        TAX
        LDA STR8V2_SC_MAP_START,X
        CMP #STR8V2_SC_ROLE_UNASSIGNED
        BEQ SCJ_OWNER_EXIT
        CMP #STR8V2_SC_ROLE_MANAGER
        BEQ SCJ_OWNER_EXIT
        ; Role validation has limited values to FF or 01-08.
        CMP #STR8V2_SC_ROLE_EXT_STORAGE
SCJ_OWNER_EXIT:
        PLA
        PLX
        RTS

BOOT_READ_RECORD:
        JSR BOOT_MAP_VALIDATE
        BCC SCJ_NO_JOURNAL
SCJ_SCAN_JOURNAL:
        LDA SCJ_A
        BPL SCJ_HAVE_JOURNAL     ; FE/FE disables the boot/wear journal.
SCJ_NO_JOURNAL:
        STZ J_BEST+1
        CLC
        RTS
SCJ_HAVE_JOURNAL:
        LDX SCJ_B
SCJ_SCAN_START:
        STX SCJ_SCAN_PEER        ; zero means there is no second peer.
        STZ BR_CONFLICT
        STZ J_BEST+1
SCJ_SCAN_SECTOR:
        TAX
        LSR A
        LSR A
        LSR A
        LSR A
        STA SCJ_SCAN_BANK
        TXA
        ASL A
        ASL A
        ASL A
        ASL A
        STA SCJ_SCAN_PAGE
BR_SCAN:
        LDX SCJ_SCAN_BANK
        LDA SCJ_SCAN_PAGE
        JSR SCJ_READ_PAGE
        LDA JE_FRAME+$FF
        BNE BR_NEXT
        LDX #5
BR_RECORD_MAGIC:
        LDA JE_FRAME,X
        CMP BR_SIGNATURE,X
        BNE BR_NEXT
        DEX
        BPL BR_RECORD_MAGIC
        LDA #30
        JSR BOOT_RECORD_CRC
        BCC BR_NEXT
        LDA #$FC
        JSR BOOT_RECORD_CRC
        BCC BR_NEXT
        JSR BOOT_CHECK_FIELDS
        BCC BR_NEXT
        LDA J_BEST+1
        BEQ BR_NEW
        LDX #3
BR_SEQUENCE:
        LDA JE_FRAME+8,X
        CMP SCJ_SCRATCH+8,X
        BCC BR_NEXT
        BNE BR_NEW
        DEX
        BPL BR_SEQUENCE
        ; A duplicate sequence must describe the same whole committed record.
        LDA J_BEST+1
        LDX SCJ_BEST_BANK
        JSR SCJ_COMPARE_PAGE
        BCS BR_NEXT
        INC BR_CONFLICT
        BRA BR_NEXT
BR_NEW:
        LDX #3
BR_COPY:
        LDA JE_FRAME+8,X
        STA SCJ_SCRATCH+8,X
        DEX
        BPL BR_COPY
        STZ BR_CONFLICT
        LDA SCJ_SCAN_PAGE
        STA J_BEST+1
        LDA SCJ_SCAN_BANK
        STA SCJ_BEST_BANK
BR_NEXT:
        INC SCJ_SCAN_PAGE
        LDA SCJ_SCAN_PAGE
        AND #15
        BNE BR_SCAN
SCJ_SCAN_FINISHED_PEER:
        LDA SCJ_SCAN_PEER
        BEQ SCJ_SCAN_DONE
        STZ SCJ_SCAN_PEER
        JMP SCJ_SCAN_SECTOR
SCJ_SCAN_DONE:
        LDA BR_CONFLICT
        BNE SCJ_SCAN_INVALID
        LDA J_BEST+1
        BEQ SCJ_SCAN_INVALID
        LDX SCJ_BEST_BANK
        SEC
        JMP SCJ_READ_PAGE
SCJ_SCAN_INVALID:
        JMP SCJ_NO_JOURNAL
