; bank 1: power on, and the screens before play. The startup: the carriers
; walk in from the left with their AI ASSIST sign (assets/assist.aseprite),
; the field of shapes shifts in a row at a time, they hop clear and drop out,
; the fourth row's landing knocks the sign apart and the fifth comes in
; where it was. The title: SHAPE and SHIFT stamped over the field (dimmed
; under them), the rows drifting, alternate rows each way; PRESS START in a
; black strip across the fifth row; a fire press fades it out. From game
; over the title starts with the rows shifting in, no carriers. Then the
; intro (a black hold). Every bank's reset vector switches to this bank. The
; screens have their own frame loop, timed like the game's; when the intro
; runs out it sets up a new game and its overscan jumps to the game bank
; (game_start), which loads the shape.

    DEF_LBL CleanStart
            CLEAN_START
            lda #PLAYER_START_X             ; under the board's middle column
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
            ; the title's input: fire, the mode (title_input, keeps Y)
            lda game_mode
            cmp #GM_TITLE
            bne ._screen_input_save
            jsr title_input
            ds 5, $ea                       ; (nop: the kernels below stay put)
._screen_input_save
            sty player_input

            lda game_mode
            cmp #GM_TITLE
            bne ._screen_startup_update
            jsr title_update
._screen_startup_update
            lda game_mode
            cmp #GM_STARTUP
            bne ._screen_vblank_wait_start
            jsr startup_update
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
            cpy #GM_INTRO
            beq ._screen_plain
            jmp title_kernel                ; the startup and the title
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
screen_overscan_timed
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
; the startup and the title

; the audio (bank 7) plays these screens from their clocks: the startup's
; mode_timer (static in the blasts BLAST_LENS gives, of LOAD_WINDOW frames
; each, before the last LOAD_LOGO_FRAMES; then the rumble), the title's
; title_tick (the rumble on), and its fade's title_step (the start chime,
; TITLE_UNFORM_FRAMES a step from TITLE_STEPS - 1)
TITLE_STEPS       = 16
TITLE_UNFORM_FRAMES = 2
LOAD_WINDOW       = 32
  MAC BLAST_LENS ; no static: the startup is quiet until the rows come
    byte 0, 0, 0, 0, 0
  ENDM

; the startup's clock (title_tick) runs twice: stage 0 (title_step 0) the
; carriers, stage 1 the rows
T_WALK            = 20      ; they start walking in (stage 0)
WALK_FRAMES       = 150     ; to the hold
STAGE0_FRAMES     = 200
ROW_SLIDE         = 20      ; frames a row takes to slide in, 2 pixels a frame
T_JUMP            = 30      ; the carriers hop clear (stage 1)
T_KNOCK           = 4 * ROW_SLIDE ; the fourth row lands on the sign: it breaks
SIGN_STAGGER      = 3       ; frames between its columns breaking off
T_BAND_GONE       = T_KNOCK + 3 * SIGN_STAGGER + JUMP_FRAMES
T_ROW4            = T_BAND_GONE ; the fifth row comes in where the band was
T_LOCK            = T_ROW4 + ROW_SLIDE ; and lands: the flash
LOCK_FLASH        = 6
STAGE1_FRAMES     = T_LOCK + 18 ; then the title
LOAD_LOGO_FRAMES  = STAGE1_FRAMES ; the rumble: from stage 1's start
SCROLL_MASK       = 7       ; the rows drift a pixel every 8 frames
; the title's clock (title_tick)
SHIFT_AT          = 12      ; SHIFT stamps this long after SHAPE
STAMP_FRAMES      = 4       ; a word's white
PRESS_AT          = 40      ; PRESS START shows
; the title's idle timer (a quarter speed: 4 frames a count). Left this
; long it shows how to play; the strip shows the mode while its bit 4 is
; clear: PRESS START first, the mode at once after a pick
TITLE_IDLE_FRAMES = $fe     ; 17 s
TITLE_PICK_FRAMES = $ee     ; a pick: the mode for 16 counts, then on

BAND_GX           = 55      ; where the carriers stop: the band's x
BAND_WALK_FROM    = 47      ; their x at the walk's start: -this
WORD_SHAPE_X      = 16      ; SHAPE's first pixel (playfield column 4)
WORD_SHIFT_X      = 76      ; SHIFT's (column 19): set off to the right
PRESS_X           = 56      ; PRESS START's first pixel (48 wide: centred)
TITLE_COLOR       = ENERGY_COLOR

; the screen: TOP_LINES, then the field's rows (ROW_LINES each, GAP_LINES
; between), then the rest. The carriers' band takes the lines from the
; fourth row's end (the fifth row's gap, the row, the bottom) while it shows
TOP_LINES         = 2
GAP_LINES         = 6
BOTTOM_LINES      = SCREEN_LINES - TOP_LINES - FIELD_ROWS * ROW_LINES - (FIELD_ROWS - 1) * GAP_LINES
; the band: 3 lines to place the players and set up, then 2 lines a row
; (a blank one first) and a last one
    IF GAP_LINES + ROW_LINES + BOTTOM_LINES != 3 + (BAND_ROWS + 1) * 2 + 1
        ECHO "the band doesn't fill the bottom"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF
; the title's black strip across the fifth row: its first STRIP_AT lines
; drawn, then a line to clean up, 2 to place, 1 to move, PRESS START, 1 to
; clear; then the rest of the row
STRIP_AT          = 6
STRIP_END         = STRIP_AT + 4 + PRESS_LINES + 1

; RAM: the board's, borrowed (play reloads it all first). The field's
; rings stay from frame to frame; the band's pointers and the masks are
; made in vblank for the kernel; band_t, band_u, band_row and band_sled are
; the band kernel's own, over the masks and over RAM the overscan writes
; (move_t to tank_dry: bank 6 resets them, play sets them)
field_f0     = title_mask                   ; (FIELD_CELLS + 1) each row's ring,
field_f1     = field_f0 + FIELD_CELLS + 1   ;   PF0, PF1 by cell row; then a
band_ptr     = field_f1 + FIELD_CELLS + 1   ;   blank one. (12) per copy: its block
slide_row    = band_ptr + 12                ; the row sliding in ($ff none)
band_x       = slide_row + 1                ; the band's x ($ff: no band)
rowend       = band_x + 1                   ; the field kernels' last line + 1
TITLE_MASK_BYTES = rowend + 1 - title_mask
field_f2     = grid_draw_line + 3           ; (FIELD_CELLS + 1) and PF2
field_mask   = hm_vars + 4                  ; (6) the sliding row's six writes
band_t       = field_mask                   ; (6) the band's row
band_sled    = move_t + 1                   ; (2) its entry into its sled
band_row     = rail_hue
band_u0      = tank_dry                     ; the next row's first 3 bytes
band_u1      = slide_row
band_u2      = rowend
scratch      = move_t + 1                   ; (4) vblank's, the kernel's gaps'
screen_line  = scratch                      ; PRESS START's
screen_tmp   = scratch + 1
; the title's, over the band's pointers
rampp_shape  = band_ptr                     ; (2) the words' colour ramps
rampp_shift  = band_ptr + 2                 ; (2)
title_words  = band_ptr + 4                 ; bit 0 SHAPE shows, bit 1 SHIFT
title_colors = band_ptr + 5                 ; (FIELD_ROWS) the rows' colours
    IF TITLE_MASK_BYTES > hm_vars + 2 - title_mask
        ECHO "the field runs into the audio's pointer"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF
    IF field_mask + 5 != move_t || scratch + 4 != tank_dry + 1 || move_t + 3 != rail_hue
        ECHO "the screens' RAM from hm_vars + 4 to tank_dry: not where it was"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF
    IF field_f2 + FIELD_CELLS + 1 > anim_state
        ECHO "the field runs into anim_state"
        byte SCREENS_RAM_OVERLAPS ; (not ERR: early passes don't know anim_state)
    ENDIF

;-----------------------------------------------------------------------
; vblank, on the startup: the clocks, the rows, the band
startup_update
            inc title_tick
            ldx #$ff                        ; no row sliding
            lda title_step
            bne ._st_stage1
            lda title_tick
            cmp #STAGE0_FRAMES
            bcs ._st_to_stage1
            lda #LOAD_LOGO_FRAMES + 1       ; quiet (between the audio's blasts)
            sta mode_timer
            bne ._st_slide_set              ; (always)
._st_to_stage1
            inc title_step
            lda #0
            sta title_tick
._st_stage1
            lda #STAGE1_FRAMES              ; the overscan times it out: the
            sec                             ; title. The audio: t = the clock
            sbc title_tick
            sta mode_timer
            ; the row sliding in: the first four one each ROW_SLIDE frames,
            ; the fifth once the band's gone
            ldx #4
            lda title_tick
            sec
            sbc #T_ROW4
            bcs ._st_row4
            ldx #0
            lda title_tick
._st_slide_div
            cmp #ROW_SLIDE
            bcc ._st_slide_on
            sbc #ROW_SLIDE
            inx
            cpx #4
            bne ._st_slide_div
            ldx #$ff                        ; (the four are in)
            bne ._st_slide_set              ; (always)
._st_row4
            cmp #ROW_SLIDE
            bcc ._st_slide_on
            ldx #$ff
            bne ._st_slide_set              ; (always)
._st_slide_on
            ; X = the row, A = frames into its slide
            sta scratch + 2
            tay
            bne ._st_slide_turn
            jsr ring_copy                   ; its first: the ring in
._st_slide_turn
            jsr rot_row                     ; 2 pixels a frame, its front too
            jsr rot_row
            lda scratch + 2
            clc
            adc #1
            asl
            sta scratch                     ; its front: pixels shown
            stx slide_row
            jsr mask_update
            ldx slide_row
._st_slide_set
            stx slide_row
            jsr band_update
            jmp field_scroll

; vblank, on the title: stamp the words, roll their colours, fade on fire
title_update
            inc title_tick                  ; (stops at 255: the audio's rumble
            bne ._title_tick_ok             ; runs on it once)
            dec title_tick
._title_tick_ok
            lda title_unform
            beq ._title_words
            lda title_tick
            cmp #TITLE_UNFORM_FRAMES
            bcc ._title_fade
            lda #0
            sta title_tick
            lda title_step
            bne ._title_fade_step
            lda #GM_INTRO                   ; faded: on to the intro
            jmp screen_set_mode
._title_fade_step
            dec title_step
._title_fade
            lda #0                          ; no words, no PRESS START
            sta title_words
            beq ._title_colors              ; (always)
._title_words
            ; SHAPE from the title's start, SHIFT SHIFT_AT on: each white
            ; for STAMP_FRAMES, then the ramp, rolling down a line every 2
            ; frames (SHIFT's a stretch behind SHAPE's)
            lda frame
            lsr
            eor #$ff
            and #RAMP_PERIOD - 1
            tax
            clc
            adc #<RAMP
            sta rampp_shape
            txa
            clc
            adc #12
            and #RAMP_PERIOD - 1
            adc #<RAMP
            sta rampp_shift
            lda #>RAMP
            sta rampp_shape + 1
            sta rampp_shift + 1
            ldx #1
            lda title_tick
            cmp #STAMP_FRAMES
            bcs ._title_shape_on
            lda #<RAMP_WHITE
            sta rampp_shape
            lda title_tick
._title_shape_on
            cmp #SHIFT_AT
            bcc ._title_words_set
            ldx #3
            cmp #SHIFT_AT + STAMP_FRAMES
            bcs ._title_words_set
            lda #<RAMP_WHITE
            sta rampp_shift
._title_words_set
            stx title_words
._title_colors
            ; the rows' colours: dim under a word; fading, darker each step
            ldx #FIELD_ROWS - 1
._title_color
            lda title_words
            and ROW_WORD,x
            beq ._title_color_full
            lda ROW_DIM,x
            bne ._title_color_fade          ; (no dim colour is black)
._title_color_full
            lda ROW_COLOR,x
._title_color_fade
            ldy title_unform
            beq ._title_color_set
            tay
            and #$0f
            cmp title_step
            bcc ._title_color_lum
            lda title_step
._title_color_lum
            and #$0e
            sta rowend                      ; (scratch)
            tya
            and #$f0
            ora rowend
._title_color_set
            sta title_colors,x
            dex
            bpl ._title_color
            lda #$ff                        ; the rows drift
            sta slide_row
            ; (falls through)

; every 8 frames: each row a pixel its way (not one sliding in)
field_scroll
            lda frame
            and #SCROLL_MASK
            bne ._scroll_done
            ldx #FIELD_ROWS - 1
._scroll_row
            cpx slide_row
            beq ._scroll_next
            jsr rot_row
._scroll_next
            dex
            bpl ._scroll_row
._scroll_done
            rts

; X = a field row: its ring into RAM
ring_copy
            stx scratch + 3
            ldy ROW_FIRST,x
            ldx #5
._ring_copy
            lda RING_F0,y
            sta field_f0,y
            lda RING_F1,y
            sta field_f1,y
            lda RING_F2,y
            sta field_f2,y
            iny
            dex
            bne ._ring_copy
            ldx scratch + 3
            rts

; X = a field row: its ring a pixel round, even rows right, odd rows
; left (X kept)
rot_row
            stx scratch + 3
            txa
            lsr                             ; C: odd, it goes left
            lda ROW_FIRST,x
            tax
            ldy #5
            bcs ._rot_left
._rot_right
            lda field_f0,x
            asl                             ; C = pixel 3, to pixel 4
            ror field_f1,x                  ; C = pixel 11, to 12
            rol field_f2,x                  ; C = pixel 19, round to 0
            bcc ._rot_right_0
            ora #$10
._rot_right_0
            sta field_f0,x
            inx
            dey
            bne ._rot_right
            ldx scratch + 3
            rts
._rot_left
            lda field_f0,x
            and #$10
            cmp #$10                        ; C = pixel 0, round to 19
            ror field_f2,x                  ; C = pixel 12, to 11
            rol field_f1,x                  ; C = pixel 4, to 3
            lda field_f0,x
            ror
            and #$f0
            sta field_f0,x
            inx
            dey
            bne ._rot_left
            ldx scratch + 3
            rts

; the sliding row's masks: its front (scratch) pixels show, from the left
; for an even row, the right for an odd one
mask_update
            lda slide_row
            lsr
            lda scratch
            ldy #0
            bcc ._mask_edge
            eor #$ff                        ; (C set) 40 - front: hidden from the left
            adc #40
            ldy #$ff
._mask_edge
            sta scratch
            sty scratch + 1
            ldx #5
._mask_reg
            lda scratch
            sec
            sbc REG_X,x
            bcs ._mask_in
            lda #0
._mask_in
            cmp REG_W,x
            bcc ._mask_n
            lda REG_W,x
._mask_n
            clc
            adc REG_BASE,x
            tay
            lda FIRSTN,y
            eor scratch + 1
            sta field_mask,x
            dex
            bpl ._mask_reg
            rts

; the carriers: where, which frame, each copy's column (a column off to the
; left or gone: zeros) and how far it has dropped; the band's first row
band_frame   = scratch
band_k       = scratch + 1  ; columns off to the left
band_d       = scratch + 2
band_c       = scratch + 3
band_update
            lda #$ff
            sta band_x
            lda title_unform                ; from game over: no carriers
            bne ._band_rts
            ldy #BAND_GX
            lda #BAND_HOLD
            sta band_frame
            lda title_step
            beq ._band_stage0
            lda title_tick
            cmp #T_BAND_GONE
            bcc ._band_set
._band_rts
            rts
._band_stage0
            lda title_tick
            sec
            sbc #T_WALK
            bcc ._band_rts                  ; not yet
            cmp #WALK_FRAMES
            bcs ._band_set                  ; holding
            tax                             ; X = w, frames into the walk
            sec
._band_cycle
            sbc #WALK_CYCLE
            bcs ._band_cycle
            adc #WALK_CYCLE
            tay
            lda WALK_FRAME,y
            sta band_frame
            txa                             ; x = w * 11 / 16 - BAND_WALK_FROM
            lsr
            lsr
            lsr
            sta band_d
            lsr
            clc
            adc band_d
            sta band_d
            txa
            lsr
            clc
            adc band_d
            sec
            sbc #BAND_WALK_FROM
            tay
._band_set
            ; Y = x: left of 0, columns shift off the left (each copy shows
            ; the next one's), the band 0-7 under the curtain
            ldx #0
            tya
            bpl ._band_k_done
._band_k
            inx
            clc
            adc #8
            bmi ._band_k
._band_k_done
            sta band_x
            stx band_k
            ldx #10                         ; copy * 2
._band_copy
            txa
            lsr
            clc
            adc band_k
            cmp #6
            bcs ._band_gone                 ; past the robot
            tay                             ; Y = its column
            lda #0
            sta band_d
            lda title_step
            beq ._band_block                ; walking and holding: no drop
            lda title_tick
            sec
            sbc DROP_AT,y
            bcc ._band_block                ; not yet
            cmp #JUMP_FRAMES
            bcs ._band_gone
            sty band_c
            tay
            lda JUMP_D,y
            sta band_d
            ldy band_c
._band_block
            lda COL_FIRST,y
            clc
            adc band_frame
            tay
            lda BAND_COL_LO,y
            clc
            adc band_d                      ; (in its page: the padding)
            sta band_ptr,x
            lda BAND_COL_HI,y
            sta band_ptr + 1,x
            jmp ._band_next
._band_gone
            lda #<BAND_OFF
            sta band_ptr,x
            lda #>BAND_OFF
            sta band_ptr + 1,x
._band_next
            dex
            dex
            bpl ._band_copy
            ; the kernel's: its sled's entry, its first row (blank). Over
            ; this routine's scratch: last
            ldy band_x
            lda BAND_SLED_LO,y
            sta band_sled
            lda #>band_sled_code
            sta band_sled + 1
            lda #BAND_ROWS + 1
            sta band_row
            rts

;-----------------------------------------------------------------------
; the kernels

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
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF

; A row's kernel: called on its gap's last line, which its first WSYNC
; ends; returns on the line after the row, at cycle 8. Y = the row's first
; FIDX entry, X = its first cell. Left PF0, PF1, PF2 by 22, 28, 38; right
; PF0 28-49, PF1 39-54, PF2 49-65 (later lines start at 3: the bne)
field_plain
            sta WSYNC
._plain_line
            lda field_f0,x                  ; 4  7
            sta PF0                         ; 3 10
            lda field_f1,x                  ; 4 14
            sta PF1                         ; 3 17
            lda field_f2,x                  ; 4 21
            sta PF2                         ; 3 24
            iny                             ; 2 26
            ldx FIDX,y                      ; 4 30
            cpy rowend                      ; 3 33
            sta WSYNC                       ; 3 36
            bne ._plain_line                ; 3  3
            rts
; the sliding row: each write and'ed with its mask, both halves
field_masked
            sta WSYNC
._masked_line
            lda field_f0,x                  ; 4  7
            and field_mask                  ; 3 10
            sta PF0                         ; 3 13
            lda field_f1,x                  ; 4 17
            and field_mask + 1              ; 3 20
            sta PF1                         ; 3 23
            lda field_f2,x                  ; 4 27
            and field_mask + 2              ; 3 30
            sta PF2                         ; 3 33
            lda field_f0,x                  ; 4 37
            and field_mask + 3              ; 3 40
            sta PF0                         ; 3 43  28-49
            lda field_f1,x                  ; 4 47
            and field_mask + 4              ; 3 50
            sta PF1                         ; 3 53  39-54
            lda field_f2,x                  ; 4 57
            and field_mask + 5              ; 3 60
            sta PF2                         ; 3 63  49-65
            iny                             ; 2 65
            ldx FIDX,y                      ; 4 69
            cpy rowend                      ; 3 72
            sta WSYNC                       ; 3 75
            bne ._masked_line               ; 3  3
            rts
    IF (field_plain & $ff00) != ((. - 1) & $ff00)
        ECHO "the field kernels cross a page"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF

; a word over a field row: {1} the row, {2} the word, {3} its ramp. Each
; line its colour (from the ramp, Y = line), its players and missiles in
; hblank, its PF2; the next line's PF0 and PF1 once the right half has
; drawn them. Y = 0, X = the row's first cell, and the first line's PF0
; and PF1 set
  MAC WORD_KERNEL
word_{2}
            sta WSYNC
.line
            lda ({3}),y                     ; 5  8
            sta COLUP0                      ; 3 11
            sta COLUP1                      ; 3 14
            lda {2}_G0,y                    ; 4 18
            sta GRP0                        ; 3 21  P0 by 28 (SHAPE)
            lda {2}_G1,y                    ; 4 25
            sta GRP1                        ; 3 28
            lda field_f2,x                  ; 4 32
            sta PF2                         ; 3 35  by 38
            lda {2}_M,y                     ; 4 39
            sta ENAM0                       ; 3 42
            asl                             ; 2 44
            sta ENAM1                       ; 3 47  M0 from 49 (SHAPE)
            iny                             ; 2 49
            ldx FIDX + {1} * ROW_PITCH,y    ; 4 53
            lda field_f0,x                  ; 4 57
            sta PF0                         ; 3 60  after 54
            lda field_f1,x                  ; 4 64
            cpy #ROW_LINES                  ; 2 66
            sta PF1                         ; 3 69  after 65
            sta WSYNC                       ; 3 72
            bne .line                       ; 3  3
            rts
  ENDM
    WORD_KERNEL 1, SHAPE, rampp_shape
    WORD_KERNEL 2, SHIFT, rampp_shift
    IF (word_SHAPE & $ff00) != ((. - 1) & $ff00)
        ECHO "the word kernels cross a page"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF

; on the line after a row (from cycle 8): all off before pixel 0
  MAC GAP_START
            lda #0                          ; 2 10
            sta PF0                         ; 3 13
            sta PF1                         ; 3 16
            sta PF2                         ; 3 19
            sta GRP0                        ; 3 22
            sta GRP1                        ; 3 25
            sta ENAM0                       ; 3 28
            sta ENAM1                       ; 3 31
  ENDM

; X = a field row: its colour this frame (the title's, from vblank; the
; startup's, white for the last row's landing). X, Y kept
row_color_of
            lda game_mode                   ; 3
            cmp #GM_TITLE                   ; 2
            bne ._color_startup             ; 2
            lda title_colors,x              ; 4
            rts
._color_startup
            lda title_step                  ; 3
            beq ._color_normal              ; 2
            lda title_tick                  ; 3
            cmp #T_LOCK                     ; 2
            bcc ._color_normal              ; 2
            cmp #T_LOCK + LOCK_FLASH        ; 2
            bcs ._color_normal              ; 3
            lda #WHITE
            rts
._color_normal
            lda ROW_COLOR,x                 ; 4
            rts                             ; 6  (41 with the jsr)

; a gap's lines but its last, row {1}'s colour on the second
  MAC FIELD_GAP_LINES
            sta WSYNC
            ldx #{1}
            jsr row_color_of
            sta COLUPF
            ldx #GAP_LINES - 2
.wait
            sta WSYNC
            dex
            bne .wait
  ENDM

; from a gap's first line (after GAP_START): its lines, row {1}'s colour on
; the second, then the row
  MAC FIELD_GAP
            sta WSYNC
            ldx #{1}
            jsr row_color_of
            sta COLUPF
            ldx #GAP_LINES - 2
.wait
            sta WSYNC
            dex
            bne .wait
            FIELD_ROW {1}
  ENDM

; the field row {1}, on its gap's last line
  MAC FIELD_ROW
            lda #{1} * ROW_PITCH + ROW_LINES
            sta rowend
            ldy #{1} * ROW_PITCH
            ldx #{1} * 5
            lda slide_row
            cmp #{1}
            bne .plain
            jsr field_masked
            jmp .done
.plain
            jsr field_plain
.done
  ENDM

; as screen_resp places an object at x (x + 1 for a missile): its RESP
; ends on cycle 5 * (x / 15 + 1) + 18 after the WSYNC, its fine move
; ((x - 15 * (x / 15 + 1)) ^ 7) << 4
  MAC LDA_HM ; {1} = x
            lda #(((({1}) - 15 * (({1}) / 15 + 1)) ^ 7) << 4) & $f0
  ENDM

; the word's objects at x {1}: P0, P1 32 right, M0 64, M1 68, straight-line
; (their x are past what screen_resp can reach in a line). From a gap's
; first line, to its fourth (its HMOVE)
  MAC WORD_POS
            LDA_HM {1}
            sta HMP0
            LDA_HM {1} + 32
            sta HMP1
            LDA_HM {1} + 65
            sta HMM0
            LDA_HM {1} + 69
            sta HMM1
            sta WSYNC
            SLEEP 5 * (({1}) / 15 + 1) + 18 - 3
            sta RESP0
            SLEEP 5 * (({1} + 32) / 15 + 1) - 5 * (({1}) / 15 + 1) - 3
            sta RESP1
            SLEEP 5 * (({1} + 65) / 15 + 1) - 5 * (({1} + 32) / 15 + 1) - 3
            sta RESM0
            sta WSYNC
            SLEEP 5 * (({1} + 69) / 15 + 1) + 18 - 3
            sta RESM1
            sta WSYNC
            sta HMOVE
            sta WSYNC
  ENDM

; row {1} with the word {2} at x {3} over it, if the title shows it (bit
; {4} of title_words); on its gap's first line, after GAP_START
  MAC WORD_ROW
            lda game_mode
            cmp #GM_TITLE
            bne .field
            lda title_words
            and #{4}
            bne .word
.field
            FIELD_GAP {1}
            jmp .done
.word
            WORD_POS {3}                    ; its objects, on the gap's lines 2-4
            ldx #{1}                        ; line 5: the row's colour
            jsr row_color_of
            sta COLUPF
            sta WSYNC
            sta HMCLR                       ; 3  3
            SLEEP 6                         ; 6  9
            lda #$27                        ; 2 11  quad players, missiles 4 wide
            sta NUSIZ0                      ; 3 14
            sta NUSIZ1                      ; 3 17
            ldy #0                          ; 2 19
            ldx #{1} * 5                    ; 2 21
            SLEEP 33                        ;33 54
            lda field_f0 + {1} * 5          ; 3 57
            sta PF0                         ; 3 60  after the gap line's right PF0
            lda field_f1 + {1} * 5          ; 3 63
            sta PF1                         ; 3 66  and its right PF1
            jsr word_{2}                    ; 6 72  its WSYNC by 75
.done
  ENDM

; the startup and the title: SCREEN_LINES lines, from the line vblank ends on
title_kernel
            lda #0
            sta CTRLPF                      ; no reflect: each half its own; players over
            sta VDELP0
            sta VDELP1
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta NUSIZ0
            sta NUSIZ1
            sta PF0
            sta PF1
            sta PF2
            sta HMCLR
            sta WSYNC
            ldx #0                          ; line 1: the first row's colour
            jsr row_color_of
            sta COLUPF
            FIELD_ROW 0
            GAP_START
            WORD_ROW 1, SHAPE, WORD_SHAPE_X, 1
            GAP_START
            WORD_ROW 2, SHIFT, WORD_SHIFT_X, 2
            GAP_START
            FIELD_GAP 3
            GAP_START                       ; 31
            lda band_x                      ; 3 34  (none on the title)
            bpl ._band_on                   ; 2 36
            FIELD_GAP_LINES 4
            lda game_mode
            cmp #GM_TITLE
            beq ._kernel_strip
            FIELD_ROW 4
            GAP_START
            ldx #BOTTOM_LINES
._kernel_bottom
            sta WSYNC
            dex
            bne ._kernel_bottom
            jmp screen_overscan
._kernel_strip
            ; the title: the fifth row's first lines, PRESS START's strip
            ; (press_kernel), the rest of the row
            lda #4 * ROW_PITCH + STRIP_AT
            sta rowend
            ldy #4 * ROW_PITCH
            ldx #4 * 5
            jsr field_plain
            GAP_START
            jmp press_kernel
._band_on
            ; the band: P0 at x, P1 8 right, 3 copies each, vertically
            ; delayed; a black curtain of playfield over pixels 0-7 (and
            ; 152-159) for the columns walking in off the left. Its first
            ; row (BAND_ROWS + 1) is blank: nothing to load for it
            lda #0                          ; 2 38
            sta band_t                      ; 3 41
            sta band_t + 1                  ; 3 44
            sta band_t + 2                  ; 3 47
            lda band_x                      ; 3 50
            ldx #0                          ; 2 52
            jsr screen_resp                 ;20 72  (its WSYNC)
            lda #3                          ; 2 46  (after P0's RESP and rts: x < 60)
            sta VDELP0                      ; 3 49
            sta VDELP1                      ; 3 52
            lda band_x                      ; 3 55
            clc                             ; 2 57
            adc #8                          ; 2 59
            ldx #1                          ; 2 61
            jsr screen_resp                 ;15 76  (its WSYNC)
            lda #3                          ; 2 51  (after P1's: x + 8 < 75)
            sta NUSIZ0                      ; 3 54
            sta NUSIZ1                      ; 3 57
            lda #%00000101                  ; 2 59  reflect, playfield over the players
            sta CTRLPF                      ; 3 62
            lda #0                          ; 2 64
            sta COLUPF                      ; 3 67
            lda #$30                        ; 2 69  the curtain, black
            sta PF0                         ; 3 72
            sta WSYNC                       ; 3 75
            sta HMOVE                       ; 3  3
            lda #WHITE                      ; 2  5
            sta COLUP0                      ; 3  8
            sta COLUP1                      ; 3 11
            ldx #0                          ; 2 13
            ldy #0                          ; 2 15
            lda #0                          ; 2 17
            jmp (band_sled)                 ; 5 22: BAND_SETUP

;-----------------------------------------------------------------------
; the carriers' band: the 48 pixel kernel, 2 lines a row, its copies'
; columns through band_ptr. Its stores must start on cycle (x +
; BAND_STORE) / 3: the sled before it delays the first line to that, and
; the loop is exactly 2 lines, so every line keeps it. A line: Y, X, A =
; the row's bytes 3, 4, 5; GRP0, GRP1 hold 0, 1, 2 (vertically delayed)
BAND_SETUP   = 22           ; the cycle the sled starts on
BAND_STORE   = 72
BAND_SLED_N  = 24           ; cmp #$c9s: a delay of 2 to BAND_SLED_N + 3
    IN_ONE_PAGE band_loop_end - band_sled_code
band_sled_code
    ds BAND_SLED_N, $c9
    byte $c5, $ea
band_loop
            ; the row's first line
            sty GRP1                        ; 3  3  P0 shows byte 2
            stx GRP0                        ; 3  6  P1 byte 3
            sta GRP1                        ; 3  9  P0 byte 4
            sta GRP0                        ; 3 12  P1 byte 5
            ldy band_row                    ; 3 15
            dey                             ; 2 17
            sty band_row                    ; 3 20
            bmi band_done                   ; 2 22  (by the line's end at any x)
            lda band_t                      ; 3 25  bytes 0-2 again, for the
            sta GRP0                        ; 3 28  second line, once the
            lda band_t + 1                  ; 3 31  copies are drawn
            sta GRP1                        ; 3 34
            lda band_t + 2                  ; 3 37
            sta GRP0                        ; 3 40
            lda (band_ptr),y                ; 5 45  the next row's bytes 0-2
            sta band_u0                     ; 3 48
            lda (band_ptr + 2),y            ; 5 53
            sta band_u1                    ; 3 56
            lda (band_ptr + 4),y            ; 5 61
            sta band_u2                    ; 3 64
            ldy band_t + 3                  ; 3 67
            lda band_t + 5                  ; 3 70
            SLEEP 6                         ; 6 76
            ; its second line
            sty GRP1                        ; 3  3
            stx GRP0                        ; 3  6
            sta GRP1                        ; 3  9
            sta GRP0                        ; 3 12
            lda band_u0                     ; 3 15  the next row's 0-2
            sta GRP0                        ; 3 18
            sta band_t                      ; 3 21
            lda band_u1                    ; 3 24
            sta GRP1                        ; 3 27
            sta band_t + 1                  ; 3 30
            lda band_u2                    ; 3 33
            sta GRP0                        ; 3 36
            sta band_t + 2                  ; 3 39
            ldy band_row                    ; 3 42
            lda (band_ptr + 10),y           ; 5 47  and 3-5
            sta band_t + 5                  ; 3 50
            lda (band_ptr + 8),y            ; 5 55
            tax                             ; 2 57
            lda (band_ptr + 6),y            ; 5 62
            sta band_t + 3                  ; 3 65
            tay                             ; 2 67
            lda band_t + 5                  ; 3 70
            SLEEP 3                         ; 3 73
            jmp band_loop                   ; 3 76
band_loop_end
band_done
            ; (the line after the last row, 25 cycles after its stores began)
            sta WSYNC
            lda #36                         ; the overscan's timer, on time
            sta TIM64T
            lda #0
            sta GRP0
            sta GRP1
            sta GRP0
            sta VDELP0
            sta VDELP1
            sta NUSIZ0
            sta NUSIZ1
            sta PF0
            sta CTRLPF
            jmp screen_overscan_timed

; per x: the sled's entry for the first store's cycle
BAND_SLED_LO
.x SET 0
    REPEAT BAND_GX + 1
    byte <(band_sled_code + BAND_SLED_N + 3 - ((.x + BAND_STORE) / 3 - BAND_SETUP))
.x SET .x + 1
    REPEND
    IF ((BAND_GX + BAND_STORE) / 3 - BAND_SETUP) > BAND_SLED_N + 3 || (BAND_STORE / 3 - BAND_SETUP) < 2
        ECHO "the band's sled is too short"
        byte SCREENS_CHECK_FAILED ; (not ERR: an early pass can run over)
    ENDIF

; PRESS START in its strip across the fifth row (from the strip's first
; line, cycle 31): 48 pixels, both players 3 copies close, P1 8 right of
; P0, both vertically delayed; then the rest of the row, and the bottom
press_kernel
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
            ; shown once the words are in, pulsing; drawn black otherwise
            lda #0
            ldx title_unform
            bne ._press_color
            ldx title_tick
            cpx #PRESS_AT
            bcc ._press_color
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
            lda press_msg                   ; the message: its lines, top first
            clc
            adc #PRESS_LINES - 1
            sta screen_line

            ; the 48 pixel loop: GRP0 d0, GRP1 d1, GRP0 d2 before P0's first
            ; copy; then d3 d4 d5 and a last write, 3 cycles apart, each as
            ; the copy before it ends
._press_loop
            sta WSYNC
            ldy screen_line                  ;3  3
            lda PRESS_0,y                   ;4  7
            sta GRP0                        ;3 10
            lda PRESS_1,y                   ;4 14
            sta GRP1                        ;3 17
            lda PRESS_2,y                   ;4 21
            sta GRP0                        ;3 24
            lda PRESS_3,y                   ;4 28
            sta screen_tmp                   ;3 31
            ldx PRESS_4,y                   ;4 35
            lda PRESS_5,y                   ;4 39
            ldy screen_tmp                   ;3 42
            sty GRP1                        ;3 45
            stx GRP0                        ;3 48
            sta GRP1                        ;3 51
            sta GRP0                        ;3 54
            lda screen_line                  ;3 57
            dec screen_line                  ;5 62
            cmp press_msg                    ;3 65  its last line drawn
            bne ._press_loop                ;3 68

            sta WSYNC
            lda #0
            sta GRP0
            sta GRP1
            sta GRP0
            sta VDELP0
            sta VDELP1
            sta NUSIZ0
            sta NUSIZ1
            lda #4 * ROW_PITCH + ROW_LINES  ; the row's last lines
            sta rowend
            ldy #4 * ROW_PITCH + STRIP_END
            ldx FIDX + 4 * ROW_PITCH + STRIP_END
            jsr field_plain
            GAP_START
            ldx #BOTTOM_LINES
            jmp ._kernel_bottom

;-----------------------------------------------------------------------
; tables

; per screen mode, from GM_STARTUP (the startup's is its vblank's)
SCREEN_TIMER
    byte LOAD_LOGO_FRAMES + 1, TITLE_IDLE_FRAMES, MODE_FRAMES

; per field row: its first cell, its colours, the word over it
ROW_FIRST
    byte 0, 5, 10, 15, 20
ROW_COLOR
    byte ENERGY_COLOR, WHITE_WATER, SUN_RED + 8, RED + 4, SKY_BLUE + 8
ROW_DIM
    byte ENERGY_HUE | 2, GREY_SCALE + 2, SUN_RED + 2, RED - 1, SKY_BLUE + 2
ROW_WORD
    byte 0, 1, 2, 0, 0
; per band column: its first BAND_COL entry, and when it drops (stage 1):
; the carriers hop clear, the sign breaks from the right (the fourth row
; comes in from the right)
COL_FIRST
    byte 0, BAND_FRAMES, 2 * BAND_FRAMES, 3 * BAND_FRAMES, 4 * BAND_FRAMES, 5 * BAND_FRAMES
DROP_AT
    byte T_JUMP, T_KNOCK + 3 * SIGN_STAGGER, T_KNOCK + 2 * SIGN_STAGGER, T_KNOCK + SIGN_STAGGER, T_KNOCK, T_JUMP
; the walk: each frame 6 frames
WALK_CYCLE = 6 * BAND_FRAMES
WALK_FRAME
.f SET 0
    REPEAT BAND_FRAMES
    ds 6, .f
.f SET .f + 1
    REPEND

    include "_title.asm"

;-----------------------------------------------------------------------

; a screen mode ran out (overscan, timer running): the startup to the
; title, the intro to the game
screen_timeout
            lda game_mode
            cmp #GM_INTRO
            beq ._timeout_new_game
            cmp #GM_TITLE                   ; the title left idle: how to play
            bne ._timeout_title             ; (a new game's pages), then the
            lda game_opts                   ; title again (OPT_ATTRACT)
            ora #OPT_ATTRACT
            sta game_opts
            lda #GM_INTRO                   ; as the intro's end
            sta game_mode
            bne ._timeout_new_game          ; always
._timeout_title
            lda #GM_TITLE
            jsr screen_set_mode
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
            lda #TANK_START_DRY             ; the tank empty: the first
            sta tank_dry                    ; shift's title, then its pour
            lda #PLAYER_START_X             ; the ship under the board's middle
            sta player_x
            JMP_LBL game_start              ; loads the shape, finishes this overscan

; A = screen mode: start its timer
screen_set_mode
            sta game_mode
            tax
            lda SCREEN_TIMER-GM_STARTUP,x
            sta mode_timer
            lda #0
            sta title_tick
            sta title_unform
            cpx #GM_STARTUP
            bne ._set_mode_title
            ; the startup: an empty field, stage 0
            sta title_step
            ldx #TITLE_MASK_BYTES - 1
._set_mode_clear
            sta title_mask,x
            dex
            bpl ._set_mode_clear
            lda #$ff
            sta slide_row
            sta band_x
            rts
._set_mode_title
            lda #TITLE_STEPS - 1            ; the title: formed (the fade's steps)
            sta title_step
            rts

; from a transition's end (bank 3's far_timeout, in the game bank's
; overscan, inside its jsr mode_timeout): X = a screen mode. The screens
; bank's loop takes over, so that jsr's return address is dropped; the
; overscan finishes on the game bank's timer. The title (from game over)
; starts at the startup's stage 1: the rows shift in, no carriers
    DEF_LBL screen_start
            pla
            pla
            txa
            cmp #GM_TITLE
            bne ._start_mode
            lda #GM_STARTUP
            jsr screen_set_mode
            lda #1
            sta title_step                  ; stage 1
            sta title_unform                ; no carriers
            lda #$ff
            sta title_tick                  ; (its first frame: 0)
            jmp ._screen_overscan_wait
._start_mode
            jsr screen_set_mode
            jmp ._screen_overscan_wait

; the title's input and idle, in vblank before title_update: Y = this
; frame's input (kept), player_input last frame's. A fresh fire press (not
; one held over) fades the title; a fresh stick left or right picks the
; other mode (OPT_EASY), shown in the strip at once. The idle timer
; (mode_timer) runs a quarter speed, and holds once fire is pressed; the
; strip shows PRESS START and the mode by turns, on it (press_msg)
title_input
            tya
            bmi ._title_fire_up
            bit player_input
            bpl ._title_fire_up             ; held over
            sta title_unform                ; (A: the stick, never all 4: nonzero)
._title_fire_up
            lda title_unform
            bne ._title_no_pick             ; fire pressed: the pick is made
            tya
            eor #$ff
            and player_input
            and #$0c                        ; left or right, pressed this frame
            beq ._title_no_pick
            lda game_opts
            eor #OPT_EASY
            sta game_opts
            lda #TITLE_PICK_FRAMES
            sta mode_timer
._title_no_pick
            lda title_unform
            bne ._title_idle_hold
            lda frame
            and #3
            beq ._title_idle_ok
._title_idle_hold
            inc mode_timer                  ; (the overscan's countdown undone)
._title_idle_ok
            ldx #PRESS_MSG_PRESS_START
            lda mode_timer
            and #$10
            bne ._title_msg
            ldx #PRESS_MSG_NORMAL
            lda game_opts
            lsr                             ; OPT_EASY
            bcc ._title_msg
            ldx #PRESS_MSG_EASY
._title_msg
            stx press_msg
            rts
