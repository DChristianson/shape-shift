; bank 1: power on, and the screens before play: startup and intro (a colour
; each, placeholders) and the title (the FHORMENTER logo forms in blocks,
; glitches, and unforms on a fire press). Every bank's reset vector switches to this bank. The screens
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
            bit INPT4
            bpl ._screen_fire_down
            ora #$80
._screen_fire_down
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

            ldy game_mode                   ; 3  6
            lda SCREEN_COLOR-GM_STARTUP,y   ; 4 10  the plain screen's colour, before
            sta COLUBK                      ; 3 13  pixel 0 (the others' is black)
            cpy #GM_TITLE
            bne ._screen_not_title
            jmp title_kernel
._screen_not_title
            cpy #GM_STARTUP
            bne ._screen_plain
            jmp load_kernel
._screen_plain
            ; the screen: a colour per mode (the intro's)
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
            ; the frame's game logic (bank 6), then audio (bank 7)
            ldx #BANK_NUM                   ; to come back here
            JMP_LBL logic_tick
    DEF_LBL tick_return_1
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

;-----------------------------------------------------------------------
; title

TITLE_COLOR       = ENERGY_COLOR
TITLE_GAP_AGE     = 4  ; frames a gap's tick (15 ticks a life): powers of 2
TITLE_GAP_DRIFT   = 8  ; frames a gap takes to drift a line
TITLE_FORM_FRAMES = 3  ; frames a form step shows
TITLE_UNFORM_FRAMES = 2
TITLE_TOP_LINES   = 56 ; blank lines above the logo
TITLE_GAP_LINES   = 28 ; between the logo and PRESS START
PRESS_X           = 56 ; PRESS START's first pixel (48 wide: centred)
; every line ends in a WSYNC: top, logo, its clear line, gap, 2 resp_obj and
; an HMOVE line, PRESS START, its clear line, bottom
TITLE_BOTTOM_LINES = SCREEN_LINES - TITLE_TOP_LINES - TITLE_LINES - 1 - TITLE_GAP_LINES - 3 - PRESS_LINES - 1

; vblank, on the title: the form step and the gaps in the logo's mask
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
            ldx title_step
            lda TITLE_BASE,x
            sta title_base

            ; the masks: all on, then each gap clears its lane's bit on its
            ; line (two lines in mid life: it opens and closes). A closed gap
            ; opens 1 time in 8, in the next lane; an open one ages a tick
            ; every TITLE_GAP_AGE frames and drifts a line every
            ; TITLE_GAP_DRIFT, turning at its lane's ends
            lda #$ff
            ldx #TITLE_MASK_BYTES - 1
._title_mask_clear
            sta title_mask,x
            dex
            bpl ._title_mask_clear
            ldx #TITLE_GAPS - 1
._title_gap_each
            lda gap_life,x
            cmp #$10
            bcs ._title_gap_open
            jsr title_random                ; closed: open now and then
            and #7
            bne ._title_gap_skip
            ldy title_lane                  ; the lanes in turn
            iny
            cpy #TITLE_LANES
            bcc ._title_gap_lane
            ldy #0
._title_gap_lane
            sty title_lane                  ; Y = the lane
            tya
            ora #$f0                        ; 15 ticks
            sta gap_life,x
            jsr title_random                ; a line in it: (random ^ frame) mod
            eor frame                       ; its span, from its lowest
            and #31
            sec
._title_gap_mod
            sbc TITLE_LANE_SPAN,y
            bcs ._title_gap_mod
            adc TITLE_LANE_SPAN,y
            clc
            adc TITLE_LANE_LO,y
            sta gap_line,x
            lda frame                       ; and a way
            eor title_seed
            and #4
            beq ._title_gap_down
            lda gap_line,x
            ora #$80
            sta gap_line,x
._title_gap_down
            jmp ._title_gap_draw
._title_gap_skip
            jmp ._title_gap_next
._title_gap_open
            txa                             ; the gaps take turns
            eor frame
            sta press_tmp
            and #TITLE_GAP_AGE - 1
            bne ._title_gap_age_done
            lda gap_life,x                  ; a tick older
            sec
            sbc #$10
            sta gap_life,x
._title_gap_age_done
            lda press_tmp
            and #TITLE_GAP_DRIFT - 1
            bne ._title_gap_draw
            lda gap_life,x
            and #$0f
            tay                             ; Y = the lane
            lda gap_line,x                  ; a line on, turning at its ends
            bmi ._title_gap_up
            cmp TITLE_LANE_LO,y
            beq ._title_gap_turn
            bcc ._title_gap_turn
            dec gap_line,x
            jmp ._title_gap_draw
._title_gap_up
            and #$7f
            cmp TITLE_LANE_HI,y
            bcs ._title_gap_turn
            inc gap_line,x
            jmp ._title_gap_draw
._title_gap_turn
            lda gap_line,x
            eor #$80
            sta gap_line,x
._title_gap_draw
            lda gap_life,x
            cmp #$10
            bcc ._title_gap_next            ; closed
            and #$0f
            tay                             ; Y = the lane
            lda TITLE_LANE_CLEAR,y
            sta press_tmp
            lda gap_line,x
            and #$7f
            sta press_line                  ; the line
            lda gap_life,x                  ; mid life, below the lane's top:
            cmp #$40                        ; the line above too
            bcc ._title_gap_one
            cmp #$c0
            bcs ._title_gap_one
            lda press_line
            cmp TITLE_LANE_HI,y
            bcs ._title_gap_one
            lda TITLE_LANE_OFF,y
            clc
            adc press_line
            tay
            lda title_mask + 1,y
            and press_tmp
            sta title_mask + 1,y
            jmp ._title_gap_clear
._title_gap_one
            lda TITLE_LANE_OFF,y
            clc
            adc press_line
            tay
._title_gap_clear
            lda title_mask,y
            and press_tmp
            sta title_mask,y
._title_gap_next
            dex
            bmi ._title_gaps_done
            jmp ._title_gap_each
._title_gaps_done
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

    ; screen_resp and the title kernel are pinned where they were timed
    ; (and screen_resp's loop must stay in one page: checked below)
    TIMED_AT $1fa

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
    IF (._screen_resp_loop & $ff00) != ((. - 1) & $ff00)
        ECHO "screen_resp: its loop crosses a page"
        ERR
    ENDIF

; one band of the logo: lines until Y = {1}, then the next band's index
        MAC TITLE_BAND
.line
            sta WSYNC
            lda TITLE_PF0L,x                ;4  4
            sta PF0                         ;3  7  by 22
            lda TITLE_PF1L,x                ;4 11
            sta PF1                         ;3 14  by 28
            lda TITLE_PF2L,x                ;4 18
            sta PF2                         ;3 21  by 38
            lda TITLE_PF0R,x                ;4 25
            SLEEP 4                         ;4 29
            sta PF0                         ;3 32  28-49
            lda TITLE_PF1R,x                ;4 36
            SLEEP 4                         ;4 40
            sta PF1                         ;3 43  39-54
            lda TITLE_PF2R,x                ;4 47
            sta PF2                         ;3 50  49-65
            dey                             ;2 52
            cpy #{1}                        ;2 54
            bne .line                       ;3 57
            dex                             ;2 56
        ENDM

; the title: SCREEN_LINES lines, from the line vblank ends on
title_kernel
            lda #0
            sta COLUBK
            sta COLUP0
            sta COLUP1
            sta VDELP0
            sta VDELP1
            sta CTRLPF                      ; no reflect; players over the playfield
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta HMCLR
            sta NUSIZ0
            sta NUSIZ1
            lda #TITLE_COLOR
            sta COLUPF

            ldx #TITLE_TOP_LINES
._title_top
            sta WSYNC
            dex
            bne ._title_top
            ; the last top line: set up. Formed: a line at a time, with the
            ; gaps; forming or unforming: the step's bands, whole
            ldy #TITLE_LINES - 1            ; Y = line
            lda title_unform
            bne ._title_bands
            lda title_step
            cmp #TITLE_STEPS - 1
            bne ._title_bands
            jmp ._title_formed
._title_bands
            lda title_base
            clc
            adc #TITLE_ROWS - 1
            tax                             ; X = the top band's table index

            ; a band: its lines, from the band's table index (X). Left PF0,
            ; PF1, PF2 by 22, 28, 38; right PF0 28-49, PF1 39-54, PF2 49-65
            TITLE_BAND TITLE_BAND_END_0
            TITLE_BAND TITLE_BAND_END_1
            TITLE_BAND TITLE_BAND_END_2
            TITLE_BAND TITLE_BAND_END_3
            TITLE_BAND TITLE_BAND_END_4
            TITLE_BAND TITLE_BAND_END_5
            jmp ._title_rows_done

            ; the formed logo: every byte and'ed with its line's mask. Five
            ; and'ed writes would put the right PF1 past 54, so each line
            ; ends by masking the next line's left PF0, written on cycle 3
._title_formed
            lda TITLE_LINE_PF0L,y
            and title_mask + TITLE_MASK_RIGHT,y
._title_line
            sta WSYNC
            sta PF0                         ;3  3  left PF0 by 22
            lda TITLE_LINE_PF1L,y           ;4  7
            and title_mask,y                ;4 11
            sta PF1                         ;3 14  by 28
            lda TITLE_LINE_PF2L,y           ;4 18
            and title_mask,y                ;4 22
            sta PF2                         ;3 25  by 38
            lda TITLE_LINE_PF0R,y           ;4 29
            and title_mask,y                ;4 33
            sta PF0                         ;3 36  28-49
            lda TITLE_LINE_PF1R,y           ;4 40
            and title_mask + TITLE_MASK_RIGHT,y ;4 44
            sta PF1                         ;3 47  39-54
            lda TITLE_LINE_PF2R,y           ;4 51
            and title_mask + TITLE_MASK_RIGHT,y ;4 55
            sta PF2                         ;3 58  49-65
            lda TITLE_LINE_PF0L - 1,y       ;4 62  the next line's left PF0
            and title_mask + TITLE_MASK_RIGHT - 1,y ;4 66
            dey                             ;2 68
            bpl ._title_line                ;3 71
._title_rows_done
            sta WSYNC
            lda #0                          ;   clear before the left PF0 (22)
            sta PF0
            sta PF1
            sta PF2
            sta GRP0
            sta GRP1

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
SCREEN_COLOR ; placeholders: only the intro's draws (the load screen and the
    byte BLACK, BLACK, DARK_WATER+4 ; title have kernels of their own)

    include "_title.asm"

;-----------------------------------------------------------------------
; the load screen (GM_STARTUP): a mosaic of shapes from the library
; (_load.asm, from scripts/shapes.py --emit-load), a cell a playfield pixel,
; LOAD_CELL_LINES lines, each cell row its colour. SCREEN_LINES lines in
; all, from the line VBLANK turns off; then the overscan
LOAD_TOP_LINES = (SCREEN_LINES - LOAD_ENTRIES * LOAD_CELL_LINES) / 2
LOAD_BOTTOM_LINES = SCREEN_LINES - LOAD_ENTRIES * LOAD_CELL_LINES - LOAD_TOP_LINES

load_kernel
            lda #0
            sta COLUBK
            sta CTRLPF                      ; no reflect: the halves are their own
            sta PF0
            sta PF1
            sta PF2
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta ENABL
            ldx #LOAD_TOP_LINES
._load_top
            sta WSYNC
            dex
            bne ._load_top
            ldy #0                          ; Y = cell row, top first
._load_cell
            ldx #LOAD_CELL_LINES
._load_line                                 ; left PF0, PF1, PF2 by 22, 28, 38;
            sta WSYNC                       ; right PF0 28-49, PF1 39-54, PF2 49-65
            lda LOAD_COLOR,y                ; 4  4
            sta COLUPF                      ; 3  7
            lda LOAD_PF0L,y                 ; 4 11
            sta PF0                         ; 3 14
            lda LOAD_PF1L,y                 ; 4 18
            sta PF1                         ; 3 21
            lda LOAD_PF2L,y                 ; 4 25
            sta PF2                         ; 3 28
            lda LOAD_PF0R,y                 ; 4 32
            sta PF0                         ; 3 35
            lda LOAD_PF1R,y                 ; 4 39
            sta PF1                         ; 3 42
            lda LOAD_PF2R,y                 ; 4 46
            SLEEP 4                         ; 4 50
            sta PF2                         ; 3 53
            dex                             ; 2 55
            bne ._load_line                 ; 3 58
            iny                             ; 2 59
            cpy #LOAD_ENTRIES               ; 2 61
            bne ._load_cell                 ; 3 64
            ldx #LOAD_BOTTOM_LINES
._load_bottom
            sta WSYNC
            lda #0                          ; 2  2
            sta PF0                         ; 3  5  (the first: before the last row
            sta PF1                         ; 3  8  draws again)
            sta PF2                         ; 3 11
            dex
            bne ._load_bottom
            jmp screen_overscan

    include "_load.asm"

; A = screen mode: start its timer
screen_set_mode
            sta game_mode
            tax
            lda SCREEN_TIMER-GM_STARTUP,x
            sta mode_timer
            cpx #GM_TITLE
            bne ._set_mode_done
            ; the title starts black and forms; the gaps closed
            lda #0
            sta title_step
            sta title_tick
            sta title_unform
            sta title_lane
            ldx #TITLE_GAPS - 1
._set_mode_gaps
            sta gap_life,x
            dex
            bpl ._set_mode_gaps
            lda #$a5
            sta title_seed
._set_mode_done
            rts

; from a transition's end (bank 3's far_timeout, in the game bank's
; overscan, inside its jsr mode_timeout): X = a screen mode. The screens
; bank's loop takes over, so that jsr's return address is dropped; the
; overscan finishes on the game bank's timer
    DEF_LBL screen_start
            pla
            pla
            txa
            jsr screen_set_mode
            jmp ._screen_overscan_wait
