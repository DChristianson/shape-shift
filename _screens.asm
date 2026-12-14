; bank 1: power on, and the screens before play. The load screen (startup:
; a mosaic of shapes, broken by blasts of static that grow until the
; FHORMENTER logo comes through them), the title (the logo, formed, glitches;
; PRESS START; it unforms on a fire press; from game over it forms in blocks
; first), and the intro (a black hold). Every bank's reset vector switches to
; this bank. The screens have their own frame loop, timed like the game's;
; when the intro runs out it sets up a new game and its overscan jumps to the
; game bank (game_start), which loads the shape.

    DEF_LBL CleanStart
            CLEAN_START
            lda #PLAYER_START_X             ; under the board's middle column
            sta player_x
            sta title_seed                  ; the static's LFSR (not 0)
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
            bne ._screen_load_update
            jsr title_update
._screen_load_update
            lda game_mode
            cmp #GM_STARTUP
            bne ._screen_vblank_wait_start
            jsr load_update
._screen_vblank_wait_start

            ldx #0
._screen_vblank_wait
            cpx INTIM
            bmi ._screen_vblank_wait
            sta WSYNC
            stx VBLANK

            ldy game_mode                   ; 3  6
            lda #BLACK                      ; 2  8  every screen's background, before
            sta COLUBK                      ; 3 11  pixel 0
            cpy #GM_TITLE
            bne ._screen_not_title
            jmp title_kernel
._screen_not_title
            cpy #GM_STARTUP
            bne ._screen_plain
            jmp load_kernel
._screen_plain
            ; the intro: a black hold
            ldy #SCREEN_LINES
._screen_loop
            sta WSYNC
            dey
            bne ._screen_loop
            sty COLUBK

            ; overscan, on the game's timer: startup times out to the title,
            ; the intro to the game (screen_timeout)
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
            jmp screen_timeout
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
            inc title_tick                  ; (stops at 255: the audio's rumble
            bne ._title_tick_ok             ; runs on it once)
            dec title_tick
._title_tick_ok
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
    byte LOAD_FRAMES, 0, MODE_FRAMES

    include "_title.asm"

;-----------------------------------------------------------------------
; the load screen (GM_STARTUP): a mosaic of shapes from the library
; (_load.asm, from scripts/shapes.py --emit-load), a cell a playfield pixel,
; LOAD_CELL_LINES lines, each cell row its colour. Blasts of static break
; it: at the end of each LOAD_WINDOW frames, for BLAST_LEN of them, cell
; rows turn to noise at random, longer and denser blasts toward the end.
; Then LOAD_LOGO_FRAMES of static (static_kernel) with the FHORMENTER logo
; coming through it, line by line, where the title draws it; the title
; takes over formed, on black. SCREEN_LINES lines in all, from the line
; VBLANK turns off; then the overscan
LOAD_TOP_LINES = (SCREEN_LINES - LOAD_ENTRIES * LOAD_CELL_LINES) / 2
LOAD_BOTTOM_LINES = SCREEN_LINES - LOAD_ENTRIES * LOAD_CELL_LINES - LOAD_TOP_LINES
LOAD_WINDOW = 32         ; frames: a blast ends each window
LOAD_WINDOWS = 5
LOAD_LOGO_FRAMES = 48    ; the static with the logo in it
LOAD_FRAMES = LOAD_WINDOWS * LOAD_WINDOW + LOAD_LOGO_FRAMES
LOAD_NOISE_PAGE = >BANK_RORG ; the noise: this bank's code, from its first 4 pages
; the static kernel's lines, as the title's: lines 1 to TITLE_TOP_LINES,
; the logo's TITLE_LINES, then the rest
STATIC_BOTTOM_LINES = SCREEN_LINES - TITLE_TOP_LINES - TITLE_LINES - 1

; RAM, the load screen's only (the title's, after: it sets its own up)
load_rows    = title_mask       ; per cell row (or logo line): bit 7, noise
load_noise_l = title_mask + 38  ; (2) the left half's noise: a pointer into ROM
load_noise_r = title_mask + 40  ; (2) the right's
load_tmp     = title_mask + 42
    IF load_rows + LOAD_ENTRIES > load_noise_l || load_rows + TITLE_LINES > load_noise_l
        ECHO "load_rows runs into the noise pointers"
        ERR
    ENDIF
    IF load_tmp > stream_hmbl
        ECHO "the load screen's RAM runs past the screens' borrowed RAM"
        ERR
    ENDIF

; per window, from the last (the one before the logo): its blast's frames,
; and its noise cut (a row is noise when a random byte is >= it)
  MAC BLAST_LENS ; (the audio's static follows them: _audio.asm)
    byte 24, 12, 7, 3, 0
  ENDM
BLAST_LEN
    BLAST_LENS
BLAST_CUT
    byte 24, 96, 150, 200, 255

; vblank, on the load screen: the noise pointers, and which rows (or logo
; lines) are noise this frame. (jsr: title_random's the second level)
load_update
            jsr title_random                ; the noise: two places in the
            sta load_noise_l                ; bank's code, its first pages
            jsr title_random
            sta load_noise_r
            and #3
            ora #LOAD_NOISE_PAGE
            sta load_noise_l + 1
            eor #2
            sta load_noise_r + 1
            lda mode_timer
            sec
            sbc #LOAD_LOGO_FRAMES + 1
            bcc ._load_logo
            ; the mosaic: A = frames left before the logo's
            tay
            and #LOAD_WINDOW - 1
            sta load_tmp                    ; frames left in this window
            tya
            lsr
            lsr
            lsr
            lsr
            lsr
            tay                             ; Y = the window, 0 the last
            ldx #LOAD_ENTRIES - 1
            lda load_tmp
            cmp BLAST_LEN,y
            bcc ._load_blast
            lda #0                          ; no blast: all mosaic
._load_clear
            sta load_rows,x
            dex
            bpl ._load_clear
            rts
._load_blast
            lda BLAST_CUT,y
            bne ._load_cut                  ; (always)
._load_logo
            ; the logo through the static. (The rumble starts here, on the
            ; first of these frames, mode_timer = LOAD_LOGO_FRAMES: a low
            ; note under the logo. No audio driver yet: trigger it from here
            ; when bank 7 has one.) A logo line shows more often each
            ; frame, then all of them
            lda #LOAD_LOGO_FRAMES
            sec
            sbc mode_timer                  ; 0 to LOAD_LOGO_FRAMES - 1
            asl
            sta load_tmp
            asl
            adc load_tmp                    ; * 6
            ldx #TITLE_LINES - 1
            bcc ._load_cut
            lda #0                          ; past 255: the whole logo
            beq ._load_clear                ; (always)
._load_cut
            sta load_tmp
._load_row
            jsr title_random
            cmp load_tmp                    ; C: noise
            ror                             ; into bit 7
            sta load_rows,x
            dex
            bpl ._load_row
            rts

load_kernel
            lda mode_timer
            cmp #LOAD_LOGO_FRAMES + 1
            bcs ._load_mosaic
            jmp static_kernel
._load_mosaic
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
            lda load_rows,y                 ; 4  4
            bmi ._load_noise                ; 2  6
            lda LOAD_COLOR,y                ; 4 10
            sta COLUPF                      ; 3 13
            lda LOAD_PF0L,y                 ; 4 17
            sta PF0                         ; 3 20
            lda LOAD_PF1L,y                 ; 4 24
            sta PF1                         ; 3 27
            lda LOAD_PF2L,y                 ; 4 31
            sta PF2                         ; 3 34
            lda LOAD_PF0R,y                 ; 4 38
            sta PF0                         ; 3 41
            lda LOAD_PF1R,y                 ; 4 45
            sta PF1                         ; 3 48
            lda LOAD_PF2R,y                 ; 4 52
            sta PF2                         ; 3 55
            dex                             ; 2 57
            bne ._load_line                 ; 3 60  (+1 across a page)
._load_next_row
            iny                             ; 2 61  (noise: 60, 61 across a page)
            cpy #LOAD_ENTRIES               ; 2 63
            bne ._load_cell                 ; 3 66: ldx 68, sta WSYNC 71 (noise: 70, +2 across pages)
            jmp ._load_bottom_start
            ; a noise row: two bytes of the bank's code, xor'd, for pixels
            ; and colour; the left pointer a byte on each line
._load_noise                                ; 3  7  (+1 across a page)
            inc load_noise_l                ; 5 12
            lda (load_noise_l),y            ; 6 18  (worst: across a page)
            eor (load_noise_r),y            ; 6 24
            sta COLUPF                      ; 3 27
            sta PF0                         ; 3 30
            sta PF1                         ; 3 33
            eor frame                       ; 3 36
            sta PF2                         ; 3 39
            sta PF0                         ; 3 42
            adc load_noise_r                ; 3 45
            sta PF1                         ; 3 48
            sta PF2                         ; 3 51
            dex                             ; 2 53
            bne ._load_line                 ; 3 56  (+1 across a page)
            beq ._load_next_row             ; 3 58  (+1 across a page)
._load_bottom_start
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

; a line of static: Y = the line, its noise from the pointers
        MAC STATIC_LINE
            lda (load_noise_l),y            ; 6  6  (worst: across a page)
            eor (load_noise_r),y            ; 6 12
            sta COLUPF                      ; 3 15
            sta PF0                         ; 3 18
            sta PF1                         ; 3 21
            eor frame                       ; 3 24
            sta PF2                         ; 3 27
            sta PF0                         ; 3 30
            adc load_noise_r                ; 3 33
            sta PF1                         ; 3 36
            sta PF2                         ; 3 39
        ENDM

; the logo through the static: static, then the logo's lines (each the
; logo's, or static: load_rows), then static. Lines as the title's: its
; logo on the same lines
static_kernel
            lda #0
            sta COLUBK
            sta CTRLPF
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta ENABL
            ldy #TITLE_TOP_LINES
._static_top
            sta WSYNC
            STATIC_LINE                     ;39 39
            dey                             ; 2 41
            bne ._static_top                ; 3 44
            ldy #TITLE_LINES - 1            ; Y = line, as the title's
._static_logo
            sta WSYNC
            lda load_rows,y                 ; 4  4
            bmi ._static_noise              ; 2  6
            lda #TITLE_COLOR                ; 2  8
            sta COLUPF                      ; 3 11
            lda TITLE_LINE_PF0L,y           ; 4 15
            sta PF0                         ; 3 18  by 22
            lda TITLE_LINE_PF1L,y           ; 4 22
            sta PF1                         ; 3 25  by 28
            lda TITLE_LINE_PF2L,y           ; 4 29
            sta PF2                         ; 3 32  by 38
            lda TITLE_LINE_PF0R,y           ; 4 36
            sta PF0                         ; 3 39  28-49
            lda TITLE_LINE_PF1R,y           ; 4 43
            sta PF1                         ; 3 46  39-54
            lda TITLE_LINE_PF2R,y           ; 4 50
            sta PF2                         ; 3 53  49-65
            dey                             ; 2 55
            bpl ._static_logo               ; 3 58  (+1 across a page)
            bmi ._static_bottom_start       ; 3 (always)
._static_noise                              ; 3  7  (+1 across a page)
            STATIC_LINE                     ;39 46
            dey                             ; 2 48
            bpl ._static_logo               ; 3 51
._static_bottom_start
            ldy #STATIC_BOTTOM_LINES
._static_bottom
            sta WSYNC
            STATIC_LINE                     ;39 39
            dey                             ; 2 41
            bne ._static_bottom             ; 3 44
            sta WSYNC
            lda #0
            sta PF0
            sta PF1
            sta PF2
            jmp screen_overscan

; a screen mode ran out (overscan, timer running): the load screen to the
; title, the intro to the game
screen_timeout
            lda game_mode
            cmp #GM_INTRO
            beq ._timeout_new_game
            ; the logo came through the static: the title, formed, on black
            lda #GM_TITLE
            jsr screen_set_mode
            lda #TITLE_STEPS - 1
            sta title_step
            jmp ._screen_overscan_wait
._timeout_new_game
            ; a new game: a full tank, the board
            ; in its place, the first shape
            lda #0
            sta level_counter
            ldx #tank_dry - board_x
._timeout_clear
            sta board_x,x                   ; board_x, board_y, (free), tank_dry
            dex
            bpl ._timeout_clear
            lda #TANK_START_DRY             ; the tank near empty: the first
            sta tank_dry                    ; shift's title, then its pour
            lda #PLAYER_START_X             ; the ship under the board's middle
            sta player_x
            JMP_LBL game_start              ; loads the shape, finishes this overscan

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
