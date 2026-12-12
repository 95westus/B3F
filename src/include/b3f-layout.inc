; Canonical Foundation CPU memory boundaries. Values are exclusive at END.
; Firmware, the discoverable MLY record, and build assertions share these.
B3F_APP_ZP_START        EQU $0000
B3F_APP_ZP_END          EQU $00E0
B3F_FOUNDATION_ZP_END   EQU $0100
B3F_STACK_END           EQU $0200
B3F_APP_RAM_START       EQU $0200
B3F_APP_RAM_END         EQU $6700
B3F_FOUNDATION_RAM_END  EQU $7F00
B3F_IO_END              EQU $8000
B3F_CPU_END             EQU $10000
B3F_UPLOAD_START        EQU $0200
B3F_UPLOAD_END          EQU $6500
