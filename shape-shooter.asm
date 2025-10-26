    processor 6502
    include "vcs.h"
    include "macro.h"

NTSC = 0
PAL60 = 1

    IFNCONST SYSTEM
SYSTEM = NTSC
    ENDIF

; ----------------------------------
; constants


#if SYSTEM = NTSC
; NTSC Colors
SKY_BLUE = $A0
SKY_YELLOW = $FA
DARK_WATER = $A0
SUN_RED = $30
CLOUD_ORANGE = $22
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $F1
TIMER_RED = $4f
GREEN = $B3
RED = $43
YELLOW = $1f
WHITE = $0f
BLACK = 0
BROWN = $F1
SCANLINES = 262
#else
; PAL Colors
; Mapped by Al_Nafuur @ AtariAge
SKY_BLUE = $92
SKY_YELLOW = $2A
DARK_WATER = $92
SUN_RED = $42
CLOUD_ORANGE = $44
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $21
TIMER_RED = $6f
GREEN = $72
RED = $65
YELLOW = $2E
WHITE = $0E
BLACK = 0
BROWN = $21
SCANLINES = 262
#endif


AUDIO_VOLUME = 8

; ----------------------------------
; vars

  SEG.U VARS

    ORG $80

frame       ds 1
player_x    ds 1
shape_rot   ds 1


; ----------------------------------
; code

  SEG
    ORG $F000


Reset
CleanStart
    ; do the clean start macro
            CLEAN_START


newFrame

    ; 3 scanlines of vertical sync signal to follow

            ldx #%00000010
            stx VSYNC               ; turn ON VSYNC bit 1
            ldx #0

            sta WSYNC               ; wait a scanline
            sta WSYNC               ; another
            sta WSYNC               ; another = 3 lines total

            stx VSYNC               ; turn OFF VSYNC bit 1

    ; 37 scanlines of vertical blank to follow

;--------------------
; VBlank start

            lda #%00000010
            sta VBLANK

            lda #42    ; vblank timer will land us ~ on scanline 34
            sta TIM64T

    ; check reset switches
            lda #$01
            bit SWCHB
            bne _end_switches
            jmp CleanStart
_end_switches


; ;; input
;             lda SWCHA
;             rol
;             bcs _input6
; _right
;             inc player_x
;             jmp _input5
; _input6
;             rol
;             bcs _input5
; _left
;             dec player_x
; _input5
;             rol
;             bcs _input4
; _down       
;             dec shape_rot
;             jmp _input_end
; _input4
;             rol
;             bcs _input_end
; _up
;             inc shape_rot
; _input_end
            inc shape_rot


;;
            ldx #4
_resp_all_loop
            lda OBJ_Y,x
            jsr resp_obj
            dex
            bpl _resp_all_loop
            sta WSYNC
            sta HMOVE
            lda #$0f
            sta COLUP0
            sta COLUP1
            sta COLUPF
            lda #$30
            sta NUSIZ0
            sta NUSIZ1
            sta CTRLPF
            lda shape_rot 
            sta HMP0
            sta HMP1
            sta HMM0
            sta HMM1
            sta HMBL

;;;

vblankEnd
            ldx #$00
waitOnVBlank            
            cpx INTIM
            bmi waitOnVBlank
            sta WSYNC
            stx VBLANK
            

            ldx #20
_header_loop
            sta WSYNC
            dex
            bpl _header_loop

            ldy #4
_margin_loop
            lda #$ff
            jsr enable_all
            ldx #12
_row_loop
            sta WSYNC
            dex
            bpl _row_loop
            lda #$00
            jsr enable_all
            sta WSYNC
            sta HMOVE
            sta WSYNC
            dey
            bpl _margin_loop

            ldx #20
_mid_loop
            sta WSYNC
            dex
            bpl _mid_loop

            ldx #1
            lda player_x
            jsr resp_obj
            sta WSYNC
            sta HMOVE
            ldx #12
_player_loop
            sta WSYNC
            lda PLAYER_GFX,x
            sta GRP0
            dex
            bpl _player_loop



            ldx #20
_footer_loop
            sta WSYNC
            dex
            bpl _footer_loop

overscanStart
            ldx #30
waitOnOverscan
            sta WSYNC
            dex
            bne waitOnOverscan

            jmp newFrame


enable_all
            ldx #4
_enable_loop
            sta GRP0,x
            dex 
            bpl _enable_loop
            rts


resp_obj
            sta WSYNC               ;-- --
            sec                     ;2   2
_resp_obj_loop
            sbc #15                 ;2   4
            bcs _resp_obj_loop       ;2*  6
            tay                     ;2   8
            lda LOOKUP_STD_HMOVE,y  ;4  12
            sta HMP0,x              ;4  16
            sta RESP0,x             ;4  20    
            rts

   ORG $FF00
    
    ;
    ; Lookup tables for graphics
    ;

LOOKUP_STD_HMOVE = STD_HMOVE_END - 256
    ; standard lookup for hmoves
STD_HMOVE_BEGIN
    byte $80, $70, $60, $50, $40, $30, $20, $10, $00, $f0, $e0, $d0, $c0, $b0, $a0, $90
STD_HMOVE_END

PLAYER_GFX
    byte $00, $24, $ff, $ff, $ff, $ff, $e7, $e7, $c3, $c3, $c3, $c3
OBJ_Y
    byte 90, 80, 70, 60, 50, 40


;-----------------------------------------------------------------------------------
; the CPU reset vectors

    ORG $FFFA

    .word Reset          ; NMI
    .word Reset          ; RESET
    .word Reset          ; IRQ

    END