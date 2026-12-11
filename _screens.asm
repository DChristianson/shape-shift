; bank 1: power on, and the screens before play: startup and intro (a colour
; each, placeholders) and the title (the FHORMENTER logo forms in blocks,
; glitches, and unforms on a fire press). F6 carts start in this bank. The screens
; have their own frame loop, timed like the game's; when the intro runs out
; its overscan jumps to the game bank (game_start), which loads the shape.

    DEF_LBL CleanStart
            CLEAN_START
            lda #80
            sta player_x
            lda #GM_STARTUP
            jsr screen_set_mode

screen_frame
            ; 3 lines of vertical sync
            ldx #%00000010
            stx VSYNC
            ldx #0
            sta WSYNC
            sta WSYNC
            sta WSYNC
            stx VSYNC

            ; vertical blank, on the same timer as the game's
            lda #%00000010
            sta VBLANK
            lda #42
            sta TIM64T

            lda #$01                        ; reset switch
            bit SWCHB
            bne ._screen_switches
            jmp CleanStart
._screen_switches
            inc frame

            ; input, as the game reads it: fire (bit 7, 0 = pressed) | stick
            lda SWCHA
            lsr
            lsr
            lsr
            lsr
            sta jx_player_input
            lda #$80
            and INPT4
            ora jx_player_input
            tay
            ; a fresh fire press on the title (not one held over) unforms it
            bmi ._screen_input_save
            lda game_mode
            cmp #GM_TITLE
            bne ._screen_input_save
            bit player_input
            bpl ._screen_input_save
            sta title_unform                ; A = GM_TITLE: nonzero
._screen_input_save
            sty jx_player_input
            sty player_input

            lda game_mode
            cmp #GM_TITLE
            bne ._screen_vblank_wait_start
            jsr title_update
._screen_vblank_wait_start

            ldx #0
._screen_vblank_wait
            cpx INTIM
            bmi ._screen_vblank_wait
            sta WSYNC
            stx VBLANK

            lda game_mode
            cmp #GM_TITLE
            bne ._screen_plain
            jmp title_kernel
._screen_plain
            ; the screen: a colour per mode
            ldy game_mode
            lda SCREEN_COLOR-GM_STARTUP,y
            sta COLUBK
            ldy #SCREEN_LINES
._screen_loop
            sta WSYNC
            dey
            bne ._screen_loop
            sty COLUBK

            ; overscan, on the game's timer: startup times out to the title,
            ; the intro to the game
screen_overscan
            lda #36
            sta TIM64T
            lda mode_timer
            beq ._screen_overscan_wait
            dec mode_timer
            bne ._screen_overscan_wait
            lda game_mode
            cmp #GM_INTRO
            bne ._screen_to_title
            JMP_LBL game_start              ; loads the shape, finishes this overscan
._screen_to_title
            lda #GM_TITLE
            jsr screen_set_mode
._screen_overscan_wait
            lda INTIM
            bne ._screen_overscan_wait
            sta WSYNC
            jmp screen_frame

; A = screen mode: start its timer
screen_set_mode
            sta game_mode
            tax
            lda SCREEN_TIMER-GM_STARTUP,x
            sta mode_timer
            cpx #GM_TITLE
            bne ._set_mode_done
            ; the title starts black and forms
            lda #0
            sta title_step
            sta title_tick
            sta title_unform
            lda #$a5
            sta title_seed
            lda #20
            sta title_x
            lda #100
            sta title_x + 1
            lda #60
            sta title_x + 2
            lda #140
            sta title_x + 3
            lda #$ff
            sta title_m0_row
            sta title_m1_row
            lda #>GLITCH_GFX
            sta title_g0 + 1
            sta title_g1 + 1
._set_mode_done
            rts

;-----------------------------------------------------------------------
; title

TITLE_COLOR       = ENERGY_COLOR
TITLE_FORM_FRAMES = 3  ; frames a form step shows
TITLE_UNFORM_FRAMES = 2
TITLE_TOP_LINES   = 56 ; blank lines above the logo
TITLE_GAP_LINES   = 28 ; between the logo and PRESS START
PRESS_X           = 56 ; PRESS START's first pixel (48 wide: centred)
; every line ends in a WSYNC: top, logo, its clear line, gap, 2 resp_obj and
; an HMOVE line, PRESS START, its clear line, bottom
TITLE_BOTTOM_LINES = SCREEN_LINES - TITLE_TOP_LINES - TITLE_LINES - 1 - TITLE_GAP_LINES - 3 - PRESS_LINES - 1

; vblank, on the title: the form step and the glitches; positions the four
; glitch objects (5 lines)
title_update
            ; form, hold, or unform
            inc title_tick
            lda title_unform
            bne ._title_unforming
            lda title_tick
            cmp #TITLE_FORM_FRAMES
            bcc ._title_base
            lda title_step
            cmp #TITLE_STEPS - 1
            bcs ._title_base                ; formed: hold
            inc title_step
            bcc ._title_next_step           ; (always)
._title_unforming
            lda title_tick
            cmp #TITLE_UNFORM_FRAMES
            bcc ._title_base
            lda title_step
            bne ._title_unform_step
            lda #GM_INTRO                   ; gone: on to the intro
            jsr screen_set_mode
            jmp ._title_base
._title_unform_step
            dec title_step
._title_next_step
            lda #0
            sta title_tick
._title_base
            lda title_step                  ; base = step * 10
            asl
            asl
            adc title_step
            asl
            sta title_base

            ; glitches: every 4 frames one of the four objects jumps somewhere
            ; new; the players also drift a pixel a frame
            lda frame
            and #3
            bne ._title_drift
            jsr title_random
            cmp #160
            bcc ._title_x
            sbc #96                         ; 64-159
._title_x
            tay
            lda frame
            lsr
            lsr
            and #3
            tax
            sty title_x,x
            jsr title_random
            cpx #2
            bcs ._title_missile
            and #$3f                        ; a player: a new run of glitch lines
            cpx #1
            beq ._title_g1
            sta title_g0
            bpl ._title_drift               ; (always: $3f or less)
._title_g1
            sta title_g1
            bpl ._title_drift               ; (always)
._title_missile
            and #$8f                        ; a missile: a row, or none (bit 7)
            cmp #TITLE_ROWS
            bcc ._title_m_row
            lda #$ff
._title_m_row
            sta title_m0_row - 2,x
._title_drift
            inc title_x
            lda title_x
            cmp #160
            bcc ._title_drift_1
            lda #0
            sta title_x
._title_drift_1
            dec title_x + 1
            lda title_x + 1
            cmp #160
            bcc ._title_m_rows
            lda #159
            sta title_x + 1

            ; the missiles' rows as table indexes for this step
._title_m_rows
            ldx #1
._title_m_index
            lda title_m0_row,x
            bmi ._title_m_none
            clc
            adc title_base
._title_m_none
            sta title_m0,x
            dex
            bpl ._title_m_index

            ; position P0, P1, M0, M1
            ldx #3
._title_position
            lda title_x,x
            jsr screen_resp
            dex
            bpl ._title_position
            sta WSYNC
            sta HMOVE
            rts

; the title's LFSR: A = next value
title_random
            lda title_seed
            lsr
            bcc ._title_random_save
            eor #$b4
._title_random_save
            sta title_seed
            rts

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
screen_resp
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec
            sta WSYNC               ;-- --
._screen_resp_loop
            sbc #15                 ;2   2
            bcs ._screen_resp_loop  ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23
            rts

; the title: SCREEN_LINES lines, from the line vblank ends on
title_kernel
            lda #0
            sta COLUBK
            sta COLUP0                      ; the glitches are black: cut into the logo
            sta COLUP1
            sta NUSIZ0                      ; one copy, missiles 1 clock
            sta NUSIZ1
            sta VDELP0
            sta VDELP1
            sta CTRLPF                      ; no reflect; players over the playfield
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta HMCLR
            lda #TITLE_COLOR
            sta COLUPF

            ldx #TITLE_TOP_LINES
._title_top
            sta WSYNC
            dex
            bne ._title_top
            ; the last top line: set up. php writes ENAM1 then ENAM0 (the
            ; status register's Z, bit 1, from cpx: on on the glitch's row)
            tsx
            stx title_sp
            ldx #ENAM1
            txs
            lda title_base
            clc
            adc #TITLE_ROWS - 1
            tax                             ; X = the top row's table index
            ldy #TITLE_LINES - 1            ; Y = line, for the glitch players

            ; a row: 4 lines, unrolled. Left PF0, PF1, PF2 by 22, 28, 38;
            ; right PF0 28-49, PF1 39-54, PF2 49-65. A player write lands
            ; mid line: the pixel's left part shows a line late (it's a glitch)
._title_row
            sta WSYNC
            ; line A: M1's row?
            lda TITLE_PF0L,x                ;4  4
            sta PF0                         ;3  7
            lda TITLE_PF1L,x                ;4 11
            sta PF1                         ;3 14
            lda TITLE_PF2L,x                ;4 18
            sta PF2                         ;3 21
            lda (title_g0),y                ;5 26
            sta GRP0                        ;3 29
            lda TITLE_PF0R,x                ;4 33
            sta PF0                         ;3 36
            lda TITLE_PF1R,x                ;4 40
            sta PF1                         ;3 43
            lda (title_g1),y                ;5 48
            sta GRP1                        ;3 51
            lda TITLE_PF2R,x                ;4 55
            sta PF2                         ;3 58
            dey                             ;2 60
            cpx title_m1                    ;3 63
            php                             ;3 66  ENAM1
            sta WSYNC
            ; line B: M0's row?
            lda TITLE_PF0L,x                ;4  4
            sta PF0                         ;3  7
            lda TITLE_PF1L,x                ;4 11
            sta PF1                         ;3 14
            lda TITLE_PF2L,x                ;4 18
            sta PF2                         ;3 21
            lda (title_g0),y                ;5 26
            sta GRP0                        ;3 29
            lda TITLE_PF0R,x                ;4 33
            sta PF0                         ;3 36
            lda TITLE_PF1R,x                ;4 40
            sta PF1                         ;3 43
            lda (title_g1),y                ;5 48
            sta GRP1                        ;3 51
            lda TITLE_PF2R,x                ;4 55
            sta PF2                         ;3 58
            dey                             ;2 60
            cpx title_m0                    ;3 63
            php                             ;3 66  ENAM0
            sta WSYNC
            ; line C: the stack back to ENAM1
            lda TITLE_PF0L,x                ;4  4
            sta PF0                         ;3  7
            lda TITLE_PF1L,x                ;4 11
            sta PF1                         ;3 14
            lda TITLE_PF2L,x                ;4 18
            sta PF2                         ;3 21
            lda (title_g0),y                ;5 26
            sta GRP0                        ;3 29
            lda TITLE_PF0R,x                ;4 33
            sta PF0                         ;3 36
            lda TITLE_PF1R,x                ;4 40
            sta PF1                         ;3 43
            lda (title_g1),y                ;5 48
            sta GRP1                        ;3 51
            lda TITLE_PF2R,x                ;4 55
            sta PF2                         ;3 58
            dey                             ;2 60
            pla                             ;4 64
            pla                             ;4 68
            sta WSYNC
            ; line D: next row
            lda TITLE_PF0L,x                ;4  4
            sta PF0                         ;3  7
            lda TITLE_PF1L,x                ;4 11
            sta PF1                         ;3 14
            lda TITLE_PF2L,x                ;4 18
            sta PF2                         ;3 21
            lda (title_g0),y                ;5 26
            sta GRP0                        ;3 29
            lda TITLE_PF0R,x                ;4 33
            sta PF0                         ;3 36
            lda TITLE_PF1R,x                ;4 40
            sta PF1                         ;3 43
            lda (title_g1),y                ;5 48
            sta GRP1                        ;3 51
            lda TITLE_PF2R,x                ;4 55
            sta PF2                         ;3 58
            dex                             ;2 60
            dey                             ;2 62
            bmi ._title_rows_done           ;2 64
            jmp ._title_row                 ;3 67
._title_rows_done
            sta WSYNC
            lda #0                          ;   clear before the left PF0 (22)
            sta PF0
            sta PF1
            sta PF2
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            ldx title_sp
            txs

            ldx #TITLE_GAP_LINES
._title_gap
            sta WSYNC
            dex
            bne ._title_gap

            ; PRESS START: 48 pixels, both players 3 copies close, P1 8 right
            ; of P0, both vertically delayed
            lda #PRESS_X
            ldx #0
            jsr screen_resp
            lda #PRESS_X + 8
            ldx #1
            jsr screen_resp
            sta WSYNC
            sta HMOVE
            lda #3
            sta NUSIZ0
            sta NUSIZ1
            sta VDELP0
            sta VDELP1
            ; shown once formed, pulsing; drawn black otherwise
            lda #0
            ldx title_unform
            bne ._press_color
            ldx title_step
            cpx #TITLE_STEPS - 1
            bne ._press_color
            lda frame
            and #$20
            beq ._press_dim
            lda #TITLE_COLOR
            bne ._press_color               ; (always)
._press_dim
            lda #ENERGY_HUE | $06
._press_color
            sta COLUP0
            sta COLUP1
            ldy #PRESS_LINES - 1
            sty press_line

            ; the 48 pixel loop: GRP0 d0, GRP1 d1, GRP0 d2 before P0's first
            ; copy; then d3 d4 d5 and a last write, 3 cycles apart, each as
            ; the copy before it ends
._press_loop
            sta WSYNC
            ldy press_line                  ;3  3
            lda PRESS_0,y                   ;4  7
            sta GRP0                        ;3 10
            lda PRESS_1,y                   ;4 14
            sta GRP1                        ;3 17
            lda PRESS_2,y                   ;4 21
            sta GRP0                        ;3 24
            lda PRESS_3,y                   ;4 28
            sta press_tmp                   ;3 31
            ldx PRESS_4,y                   ;4 35
            lda PRESS_5,y                   ;4 39
            ldy press_tmp                   ;3 42
            sty GRP1                        ;3 45
            stx GRP0                        ;3 48
            sta GRP1                        ;3 51
            sta GRP0                        ;3 54
            dec press_line                  ;5 59
            bpl ._press_loop                ;3 62

            sta WSYNC
            lda #0
            sta GRP0
            sta GRP1
            sta GRP0
            sta VDELP0
            sta VDELP1
            sta NUSIZ0
            sta NUSIZ1

            ldx #TITLE_BOTTOM_LINES
._title_bottom
            sta WSYNC
            dex
            bne ._title_bottom
            jmp screen_overscan

; per screen mode, from GM_STARTUP
SCREEN_TIMER
    byte MODE_FRAMES, 0, MODE_FRAMES
SCREEN_COLOR ; placeholders
    byte BLACK, SKY_BLUE, DARK_WATER+4

    include "_title.asm"
