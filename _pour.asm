; bank 4: after a match, with the board gone (its win exit, GM_WIN_COLLAPSE
; or GM_WIN_ERASE, has taken it out), the target image's own transition,
; from the canvas's "Dissolve & refill":
;
; GM_POUR: the matched target sinks into the liquid and out of the image
;   (a row every POUR_SINK_FRAMES), then fresh pixels pour down the sidebar
;   from its top into the tank. Where they hit the surface it ripples (two
;   lines of waves), and while they hit it the tank fills a line every
;   POUR_FILL_MASK + 1 frames, to the next board's need (pour_gain) or full (after a boss:
;   a line a frame, to full, for the next shift). It
;   ends with NEXT_SHAPE: the next shape loads, and next_board_mode sends a
;   load from here to GM_FORM.
; GM_FORM: the new target forms under the surface, a cell at a time, then
;   NEXT_ENTRANCE: its board enters as any new board does.
;
; Each draws its own screen, as the text screens do (_text.asm): the game
; bank runs the frame up to its input and the dispatcher jumps here
; (pour_vblank) for the rest of vblank, which waits out the timer and
; then one of two kernels to the track
; (CHROME_TRACK) and the game bank's far_footer:
;
; - kernel A (the sinking, and GM_FORM): the board's lines empty, then the
;   chrome (CHROME_TAIL), its image drawn from pour_img, which pour_vblank
;   builds from target_shape each frame (target_shape is left alone).
; - kernel B (the pour, once the target is gone): vblank puts P1 at the
;   image and P0 at the ship, so the chrome's positioning lines are free
;   and one loop runs from the board's first line to the image's last
;   (POUR_B_LINES): the stream (P1, quad width, a bit per image column,
;   from POUR_DROPS) on the dry lines, the waves on the two just above the
;   water, the water (the image's teal square, empty) below it.
;
; The sidebar is the text screens': the reflected playfield, COLUPF black
; by cycle 22, SIDEBAR_COLOR from cycle 35 to 64.

; RAM, in these modes only (as the text screens': the game bank resets or
; recomputes it all before it reads it)
pour_ptr     = target_row   ; (2, with target_col) POUR_DROPS + the fall
pour_head    = ball_slot    ; the stream shows on lines Y >= pour_head
pour_tail    = beam_fire    ; and Y < pour_tail (kernel B's Y: see below)
pour_tread   = beam_enabl   ; the ship's tread frame * 8, for the track
pour_img     = board_pos    ; (5) kernel A's image rows, as target_shape
pour_water   = drip_state   ; kernel B: lines Y < this are under water
pour_crest   = stream_row   ; and the waves' lines are Y < this (above it)
pour_wptr    = stream_ptr   ; (2) the waves' two bytes, less pour_water
pour_kernel_b = grid_copy   ; nonzero: kernel B
; (not hm_vars: TANK_TRACK's, which kernel B jumps to with them set)
pour_filled  = beam_hmbl    ; the lines this pour has filled (0 while it sinks)
pour_gain    = melt_y       ; and will: the next board's need (set while it sinks)
; (kernel A's chrome takes hm_vars and hm_vars + 1 once kernel B's are
; known not to be wanted)

POUR_A_LINES = 175 - 36     ; kernel A: the board's lines, 37 to 175
POUR_HEAD_LINES = 5         ; the chrome's lines before the image's first
POUR_B_LINES = POUR_A_LINES + POUR_HEAD_LINES + IMAGE_LINES ; kernel B: 37 on,
                            ; Y from POUR_B_LINES at the top to 1, the
                            ; image's lines IMAGE_LINES to 1
POUR_SPEED = 3              ; lines a frame, the stream's head and tail

; GM_POUR, in frames from its start
POUR_SINK_FRAMES = 8        ; a row: the target is gone after 5 rows' worth
POUR_B_AT = POUR_SINK_FRAMES * NUM_COLUMNS ; kernel B from here
POUR_START = POUR_B_AT      ; the stream's head leaves the top
POUR_FILL_MASK = 3          ; a line every 4 frames the stream hits
POUR_STOP = POUR_START + (POUR_GAIN_MAX + 3) * (POUR_FILL_MASK + 1) ; its tail leaves the top
POUR_FRAMES = POUR_STOP + POUR_B_LINES / POUR_SPEED + 2 ; the tail is past the bottom
; the stream is on the surface for about POUR_STOP - POUR_START frames,
; less the climb of the surface as it fills: the gain must fit in that
    IF (POUR_GAIN_MAX + 1) * (POUR_FILL_MASK + 1) + POUR_GAIN_MAX / POUR_SPEED + 2 > POUR_STOP - POUR_START
        ECHO "POUR_STOP: the stream must last long enough to pour POUR_GAIN_MAX"
        ERR
    ENDIF

; GM_FORM: a cell every FORM_STEP_FRAMES, then held to the end
FORM_STEP_FRAMES = 2
FORM_FRAMES = 25 * FORM_STEP_FRAMES + 14

POUR_DROP_COLOR = ENERGY_HUE | $0e ; fresh pixels: lighter than the tank's

; the rest of vblank, from the dispatcher after the game bank's input
    DEF_LBL pour_vblank
            lda #0
            sta board_mirror                ; overscan swaps no columns
            sta pour_kernel_b
            sta VDELP0
            sta VDELP1
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta ENABL
            sta COLUBK
            sta COLUPF                      ; black: no left copy on the first line
    CHROME_TREAD pour_tread
            lda game_mode
            cmp #GM_FORM
            beq ._pour_form
            cmp #GM_SINK
            beq ._pour_sink
            lda #POUR_FRAMES                ; GM_POUR: the frames in, from its
            sec                             ; stream's start (POUR_B_AT: its
            sbc mode_timer                  ; timer leaves out GM_SINK's)
            cmp #POUR_B_AT
            beq ._pour_start
            jmp pour_stream

;; GM_POUR's first frame: what it will pour (pour_gain), from empty
;; (pour_filled), into a tank no drier than empty
._pour_start
            ldx #0
            stx pour_filled
            ldx tank_dry
            cpx #TANK_EMPTY
            bcc ._pour_start_dry
            ldx #TANK_EMPTY                 ; (past it: a dry tank's wait)
            stx tank_dry
._pour_start_dry
;; the gain: the board's blocks to shoot (SHAPE_SHOTS) at the shift's
;; shot cost, and POUR_TURNS turns at its turn cost. The board: the
;; level's (GM_SINK's end moved it on), its position's shape
;; (SHIFT_FIRST_4), or at SHIFT_SHAPES the boss's (a shift's first, at 0,
;; fills the tank instead)
            lda level_counter
            lsr
            lsr
            lsr
            lsr
            tax                             ; the shift
            lda level_counter
            and #$0f                        ; the position
            cmp #SHIFT_SHAPES
            bcs ._pour_gain_boss
            adc SHIFT_FIRST_4,x             ; carry clear
            tay
            bcc ._pour_gain_shape           ; always
._pour_gain_boss
            ldy SHIFT_BOSS_4,x
._pour_gain_shape
            lda SHAPE_SHOTS,y
            sta pour_gain                   ; the blocks
            lda #0
            ldy SHIFT_SHOT_LINES_4,x
            beq ._pour_gain_turns
._pour_gain_shots
            clc
            adc pour_gain
            dey
            bne ._pour_gain_shots
._pour_gain_turns
            ldy SHIFT_TURN_LINES_4,x
            beq ._pour_gain_cap
._pour_gain_turn
            clc
            adc #POUR_TURNS
            dey
            bne ._pour_gain_turn
._pour_gain_cap
            cmp #POUR_GAIN_MAX + 1
            bcc ._pour_gain_save
            lda #POUR_GAIN_MAX
._pour_gain_save
            sta pour_gain
            lda #POUR_B_AT
            jmp pour_stream

;; GM_SINK: the target sinks a row at a time: row x shows target_shape's
;; row x + k (rows above 4: empty)
._pour_sink
            lda #POUR_B_AT
            sec
            sbc mode_timer                  ; the frames in
            lsr
            lsr
            lsr                             ; / POUR_SINK_FRAMES: below 5
            tay
            ldx #0
._pour_sink_row
            lda #0
            cpy #NUM_COLUMNS
            bcs ._pour_sink_put
            lda target_shape,y
._pour_sink_put
            sta pour_img,x
            iny
            inx
            cpx #NUM_COLUMNS
            bne ._pour_sink_row
            jmp pour_hmove

;; GM_FORM: the new target, through the mask of its step
._pour_form
            lda #FORM_FRAMES
            sec
            sbc mode_timer                  ; the frames in
            lsr                             ; / FORM_STEP_FRAMES
            cmp #25
            bcc ._pour_form_step
            lda #25
._pour_form_step
            sta pour_head                   ; (scratch)
            asl
            asl
            adc pour_head                   ; * 5 (carry clear: 25 * 4 < 256)
            tay
            ldx #0
._pour_form_row
            lda target_shape,x
            and POUR_FORM_MASK,y
            sta pour_img,x
            iny
            inx
            cpx #NUM_COLUMNS
            bne ._pour_form_row
            jmp pour_hmove

;; the pour (A: the frames in): kernel B
pour_stream
            tax
            sec
            sbc #POUR_STOP
            jsr pour_edge
            sta pour_tail
            txa
            sec
            sbc #POUR_START
            jsr pour_edge
            sta pour_head
            jsr pour_surface
            cmp pour_head
            bcc ._pour_dry                  ; the head is above the waves
            beq ._pour_dry                  ; (just above them)
            lda level_counter               ; the stream hits the water: it fills,
            and #$0f                        ; for a shift's first to the top, a
            beq ._pour_fill                 ; line a frame
            lda frame                       ; else a line every few frames,
            and #POUR_FILL_MASK             ; to the next board's need
            bne ._pour_dry
            lda pour_filled
            cmp pour_gain
            bcs ._pour_dry                  ; poured its gain
._pour_fill
            lda tank_dry
            beq ._pour_dry                  ; full
            sec
            sbc #TANK_UNITS                 ; a line
            bcs ._pour_fill_save
            lda #0
._pour_fill_save
            sta tank_dry
            inc pour_filled
            jsr pour_surface
._pour_dry
;; the waves while the stream hits them: POUR_WAVES' phase, else none
            ldx #<POUR_WAVES_NONE
            lda pour_head
            cmp pour_crest
            bcs ._pour_waves                ; not down yet
            lda pour_tail
            cmp pour_crest
            bcc ._pour_waves                ; gone past
            lda frame
            lsr
            and #$0e                        ; (frame / 4 mod 8) * 2
            clc
            adc #<POUR_WAVES                ; (one page: _pour_data.asm)
            tax
._pour_waves
            txa                             ; pour_wptr = the bytes - pour_water
            sec
            sbc pour_water
            sta pour_wptr
            lda #>POUR_WAVES
            sbc #0
            sta pour_wptr + 1
;; the fall: POUR_DROPS + frame * POUR_SPEED, mod 64
            lda frame
            asl
            clc
            adc frame
            and #$3f
            sta pour_ptr                    ; (POUR_DROPS: page aligned)
            lda #>POUR_DROPS
            sta pour_ptr + 1
;; P1 at the image, M0 at the tank's left wall, P0 at the ship: kernel B
;; doesn't stop to place them
            lda #7                          ; quad width: a bit per image column
            sta NUSIZ1
            lda #$20                        ; M0 4 clocks (P0 single)
            sta NUSIZ0
            lda #2
            sta ENAM0                       ; (black above the tank: COLUP0, a line)
            lda #0
            sta COLUP0
            lda #IMAGE_X
            ldx #1
            jsr pour_resp
            lda #TANK_WALL_X
            ldx #2
            jsr pour_resp
            lda player_x
            ldx #0
            jsr pour_resp
            inc pour_kernel_b
;; the track's numbers (TANK_TRACK, which kernel B jumps to): the tank's
;; last row (on the track) is the empty square's, wet from line W
            lda tank_dry
            lsr
            lsr                             ; the dry lines
            sec
            sbc #IMAGE_LINES - IMAGE_CELL_LINES ; less the rows above the track's
            bcs ._pour_track_w
            lda #0
._pour_track_w
            sta hm_vars                     ; W
            lda #0
            sta hm_vars+1                   ; G: no cells
            lda #IMAGE_BORDER
            sta hm_vars+3                   ; the bottom border
            ldx #IMAGE_DRY
            ldy #0
            lda tank_dry
            cmp #TANK_EMPTY
            bcs ._pour_track_empty
            ldx #ENERGY_COLOR               ; any power left: the first power line
            ldy #IMAGE_BORDER               ; wet, the border teal
._pour_track_empty
            sty hm_vars+2                   ; P1G
            stx hm_vars+4                   ; their colour
            lda pour_tread
            sta TANK_TREAD

;; the HMOVE line, the sidebar's playfield
pour_hmove
            sta WSYNC
            sta HMOVE                       ; 3
            lda #SIDEBAR_PF0                ; 5
            sta PF0                         ; 8
            lda #SIDEBAR_PF1                ; 10
            sta PF1                         ; 13
            lda #0                          ; 15
            sta PF2                         ; 18
            SLEEP 10                        ; 28
            sta HMCLR                       ; 31  past the HMOVE's 24 cycles
            lda #1                          ; the sidebar's reflected playfield
            sta CTRLPF
            jmp pour_vblank_end

; pour_water and pour_crest from tank_dry; A = pour_crest
pour_surface
            lda tank_dry
            lsr                             ; the dry lines (TANK_UNITS 4)
            lsr
            sta pour_water
            lda #IMAGE_LINES + 1 - TANK_TOP_LINES ; kernel B's last line (Y 1) is
            sec                             ; the image's line 29: its last row
            sbc pour_water                  ; is on the track. A surface in that
            bcs ._pour_surface_up           ; row: no water here, the waves on
            lda #0                          ; kernel B's last line
._pour_surface_up
            sta pour_water
            clc
            adc #2
            sta pour_crest
            rts

; A = the frames since an edge left the top, carry clear if it hasn't yet
; (as the sbc of its start leaves it: a count to 255, not signed, so a
; long pour's head stays down): the Y it has reached, as kernel B compares
; it: POUR_B_LINES + 1 before it leaves (above every line), down
; POUR_SPEED a frame, then 1 once it is past the bottom. pour_water:
; scratch (set after)
pour_edge
            bcc ._pour_edge_top
            cmp #POUR_B_LINES / POUR_SPEED + 1
            bcs ._pour_edge_bottom
            sta pour_water                  ; * POUR_SPEED
            asl
            adc pour_water                  ; carry clear: 60 * 2 < 256
            eor #$ff
            sec
            adc #POUR_B_LINES + 1           ; POUR_B_LINES + 1 - lines fallen
            rts
._pour_edge_top
            lda #POUR_B_LINES + 1
            rts
._pour_edge_bottom
            lda #1
            rts
    IF POUR_B_LINES / POUR_SPEED * POUR_SPEED > 255 || POUR_B_LINES + 1 > 255
        ECHO "POUR_B_LINES: too many for a byte"
        ERR
    ENDIF

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
    CHROME_RESP pour_resp

; the end of vblank: wait out the timer, then a kernel at cycle 35-36 of
; its first line (as the text screens' text_vblank_end)
pour_vblank_end
            ldx #0
._pour_vblank_wait
            cpx INTIM
            bmi ._pour_vblank_wait
            sta WSYNC
            stx VBLANK                      ; 3
            SLEEP 24                        ;24 27
            lda pour_kernel_b               ; 3 30
            beq ._pour_kernel_a               ; 2 32 (3 33)
            jmp pour_kernel_b_line_36       ; 3 35
._pour_kernel_a
            jmp pour_kernel_a               ; 3 36

; kernel A, from the first line after vblank (36), cycle 36: the board's
; lines, empty but for the sidebar, to line 175; then the chrome
    IN_ONE_PAGE 64                  ; (pour_kernel_a to its end: under 64 bytes)
pour_kernel_a
            lda #SIDEBAR_COLOR              ; 38
            sta COLUPF                      ; 41  line 36: the sidebar alone
            ldy #POUR_A_LINES
._pour_a_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            SLEEP 30                        ;30 35
            lda #SIDEBAR_COLOR              ; 2 37
            sta COLUPF                      ; 3 40
            dey                             ; 2 42
            bne ._pour_a_line               ; 3 45
            jmp pour_chrome
pour_kernel_a_end
    IF pour_kernel_a_end - pour_kernel_a > 64
        ECHO "pour_kernel_a: more than its IN_ONE_PAGE's 64 bytes"
        ERR
    ENDIF
    IF (._pour_a_line & $ff00) != ((. - 1) & $ff00)
        ECHO "pour_kernel_a: its loop crosses a page"
        ERR
    ENDIF

    CHROME_TAIL pour_chrome, pour_resp, tank_pour

; kernel B, from line 36, cycle 35: lines 37 to the image's last, Y from
; POUR_B_LINES down. Under the water (Y < pour_water): the image's empty
; square, teal. The two lines above it (Y < pour_crest): the waves. Above
; those: the stream between its head and tail. P1 is drawn from pixel 128
; (cycle 65): GRP1 and COLUP1 by then; the sidebar's COLUPF from 35 to 64
    IN_ONE_PAGE pour_kernel_b_end - pour_kernel_b_line_36
pour_kernel_b_line_36
            lda #SIDEBAR_COLOR              ; 37
            sta COLUPF                      ; 40  line 36: the sidebar alone
            ldy #POUR_B_LINES
._pour_b_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            cpy pour_water                  ; 3  8
            bcc ._pour_b_wet                ; 2 10 (3 11)
            cpy pour_crest                  ; 3 13
            bcc ._pour_b_wave               ; 2 15 (3 16)
            lda (pour_ptr),y                ; 5 20  (no page cross: 63 + 180 < 256)
            cpy pour_head                   ; 3 23
            bcs ._pour_b_head               ; 2 25 (3 26)
            lda #0                          ; 2 27
._pour_b_head
            cpy pour_tail                   ; 3 29-30
            bcc ._pour_b_tail               ; 2 32 (3 32-33)
            lda #0                          ; 2 34
._pour_b_tail
            sta GRP1                        ; 3 35-37
            lda #POUR_DROP_COLOR            ; 2 39
            sta COLUP1                      ; 3 42
            cpy #IMAGE_LINES + 1            ; 2 44  the tank's lines (Y <= IMAGE_LINES):
            bcs ._pour_b_above              ; 2 46 (3 47)  its background and left
            lda #TANK_COLOR                 ; 2 48  wall; above its top, black
            ldx #TANK_WALL_COLOR            ; 2 50
            bne ._pour_b_side               ; 3 53  always
._pour_b_above
            lda #SIDEBAR_COLOR              ; 2 49
            ldx #0                          ; 2 51
            nop                             ; 2 53
._pour_b_side
            sta COLUPF                      ; 3 56
            stx COLUP0                      ; 3 59  the wall (M0) from pixel 124
            dey                             ; 2 61
            bne ._pour_b_line               ; 3 64
            jmp tank_pour_track             ; 3 66  (Y, X there: 71)
._pour_b_wave
            lda (pour_wptr),y               ; 6 22  (5, + 1 for a page cross)
            sta GRP1                        ; 3 25
            lda #ENERGY_COLOR               ; 2 27
            sta COLUP1                      ; 3 30
            lda #TANK_WALL_COLOR            ; 2 32
            sta COLUP0                      ; 3 35
            lda #TANK_COLOR                 ; 2 37
            sta COLUPF                      ; 3 40
            dey                             ; 2 42
            bne ._pour_b_line               ; 3 45
            jmp tank_pour_track
._pour_b_wet
            lda #IMAGE_BORDER               ; 2 13  the square: its border cells
            sta GRP1                        ; 3 16
            lda #ENERGY_COLOR               ; 2 18
            sta COLUP1                      ; 3 21
            lda #TANK_WALL_COLOR            ; 2 23
            sta COLUP0                      ; 3 26
            SLEEP 7                         ; 7 33
            lda #TANK_COLOR                 ; 2 35
            sta COLUPF                      ; 3 38
            dey                             ; 2 40
            bne ._pour_b_line               ; 3 43
            jmp tank_pour_track
pour_kernel_b_end

; the tank and track for the chrome: the target image's (the text screens,
; the entrances) and the pour's own (kernel A's image, pour_img; kernel B
; jumps to its track)
    ds TANK_CHROME_PAD, 0                   ; (none of its branches crosses a page)
    DEF_LBL tank_chrome
    TANK_TAIL target_shape, POUR_SHIP_GFX, POUR_SHIP_COLOR, POUR_RAIL_COLOR, 0, tank_chrome_track
    ds TANK_POUR_PAD, 0
    DEF_LBL tank_pour
    TANK_TAIL pour_img, POUR_SHIP_GFX, POUR_SHIP_COLOR, POUR_RAIL_COLOR, 0, tank_pour_track

    ; the tables the kernels index: each in one page
    IN_ONE_PAGE 32 + 8 + 3
    SHIP_TABLES POUR_SHIP_GFX, POUR_SHIP_COLOR, POUR_RAIL_COLOR

; the shift table's column this bank reads (shape-shooter.asm)
; the shift table's columns this bank reads (shape-shooter.asm), and the
; shapes' blocks to shoot, for the next board's need
SHIFT_SHOT_LINES_4
    SHIFT_COLUMN SHIFT_COL_SHOT
SHIFT_TURN_LINES_4
    SHIFT_COLUMN SHIFT_COL_TURN
SHIFT_FIRST_4
    SHIFT_FIRST_TABLE
SHIFT_BOSS_4
    SHIFT_BOSS_TABLE
    include "_shape_shots.asm"
    IF SHAPE_SHOTS_MAX + POUR_TURNS > POUR_GAIN_MAX
        ECHO "POUR_GAIN_MAX: less than the hardest board's need at a line a shot and turn"
        ERR
    ENDIF

    include "_pour_data.asm"
