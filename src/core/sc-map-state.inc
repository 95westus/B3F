; Private SC map and reader state. The full selected journal page is
; returned in $6700. Keep the OPAQUE sector buffer at $6800-$77FF free.
SCJ_A           EQU $7D30
SCJ_B           EQU $7D31
SCJ_EXT         EQU $7D32
SCJ_BEST_BANK   EQU $7D33  ; temporary fourth slot for manager validation
SCJ_SCAN_BANK   EQU $E4
SCJ_SCAN_PAGE   EQU $E5
SCJ_SCAN_PEER   EQU $E6
SCJ_OPTIONS     EQU SCJ_SCAN_PEER
SCJ_PACKED      EQU SCJ_SCAN_BANK
SCJ_SCRATCH     EQU $7C80
