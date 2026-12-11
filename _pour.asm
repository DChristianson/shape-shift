; bank 4: after a match, with the board gone (its win exit, GM_WIN_COLLAPSE
; or GM_WIN_ERASE, has taken it out), the target image's own transition,
; from the canvas's "Dissolve & refill":
;
; GM_POUR: the matched target sinks into the liquid and out of the image
;   (a row every POUR_SINK_FRAMES), then fresh pixels pour down the sidebar
;   from its top and the tank fills (tank_tick, in the logic bank, raises
;   the waterline from POUR_FILL_AT). It ends with NEXT_SHAPE: the next
;   shape loads, and next_board_mode sends a load from here to GM_FORM.
; GM_FORM: the new target forms under the surface, a cell at a time, then
;   NEXT_ENTRANCE: its board enters as any new board does.
;
; Each draws its own screen, as the text screens do (_text.asm): the game
; bank runs the frame up to its input and the dispatcher jumps here
; (pour_vblank) for the rest of vblank, which waits out the timer and
; draws the band's lines blank, the board's lines empty (black, with the
; sidebar and the stream) and the chrome (CHROME_TAIL), ending at the game
; bank's far_footer. The image is drawn from pour_img, which pour_vblank
; builds from target_shape each frame: target_shape itself is left alone.
;
; The stream: P0 at quad width over the image, each line's GRP0 from
; POUR_DROPS (scripts/pour.py), visible between its head and its tail as
; they fall POUR_SPEED lines a frame. The sidebar is the text screens':
; the reflected playfield, COLUPF black by cycle 22, SIDEBAR_COLOR from
; cycle 35 to 64.

; RAM, in these modes only (as the text screens': the game bank resets or
; recomputes it all before it reads it)
pour_ptr     = target_row   ; (2, with target_col) POUR_DROPS + the fall
pour_head    = ball_slot    ; the stream shows on lines Y >= pour_head
pour_tail    = beam_fire    ; and Y < pour_tail (Y: 139 at the top, 1 last)
pour_tread   = beam_enabl   ; the ship's tread frame * 8, for the track
pour_img     = board_pos    ; (5) the image's rows, as target_shape

POUR_LINES = 175 - 36       ; the board's lines, 37 to 175, below line 36
POUR_SPEED = 3              ; lines a frame, the stream's head and tail

; GM_POUR, in frames from its start
POUR_SINK_FRAMES = 8        ; a row: the target is gone by 5 rows' worth
POUR_START = 36             ; the stream's head leaves the top
POUR_FILL_AT = 80           ; tank_tick fills a line a frame from here
POUR_STOP = 96              ; its tail leaves the top
POUR_FRAMES = POUR_STOP + POUR_LINES / POUR_SPEED + 2 ; the tail is past the bottom
    IF POUR_FILL_AT + IMAGE_LINES > POUR_FRAMES
        ECHO "POUR_FILL_AT: an empty tank must fill before GM_POUR ends"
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

;; GM_POUR: the target sinks a row at a time: row x shows target_shape's
;; row x + k (rows above 4: empty)
            lda #POUR_FRAMES
            sec
            sbc mode_timer                  ; the frames in
            tax
            lsr
            lsr
            lsr                             ; / POUR_SINK_FRAMES
            cmp #NUM_COLUMNS
            bcc ._pour_sink
            lda #NUM_COLUMNS
._pour_sink
            tay
            stx pour_head                   ; (the frames in, for the stream)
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
;; the stream: its head from POUR_START, its tail from POUR_STOP
            lda pour_head
            sec
            sbc #POUR_STOP
            jsr pour_edge
            sta pour_tail
            lda pour_head
            sec
            sbc #POUR_START
            jsr pour_edge
            sta pour_head
            jmp ._pour_resp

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
            sta pour_head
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
            lda #POUR_LINES + 1             ; no stream
            sta pour_head

;; the stream's P0 over the image, and the falling pattern
._pour_resp
            lda frame                       ; the fall: frame * POUR_SPEED, mod 64
            asl
            clc
            adc frame
            and #$3f
            sta pour_ptr                    ; (POUR_DROPS: page aligned)
            lda #>POUR_DROPS
            sta pour_ptr + 1
            lda #POUR_DROP_COLOR
            sta COLUP0
            lda #7                          ; quad width: a bit per image column
            sta NUSIZ0
            lda #IMAGE_X
            ldx #0
            jsr pour_resp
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

; A = the frames since an edge left the top (signed): the Y it has
; reached, as the kernel compares it: POUR_LINES + 1 before it leaves (above
; every line), down POUR_SPEED a frame, then 1 once it is past the bottom.
; hm_vars: scratch (the chrome's, later)
pour_edge
            bmi ._pour_edge_top
            cmp #POUR_LINES / POUR_SPEED + 1
            bcs ._pour_edge_bottom
            sta hm_vars                     ; * POUR_SPEED
            asl
            adc hm_vars                     ; carry clear: 46 * 2 < 256
            eor #$ff
            sec
            adc #POUR_LINES + 1             ; POUR_LINES + 1 - lines fallen
            rts
._pour_edge_top
            lda #POUR_LINES + 1
            rts
._pour_edge_bottom
            lda #1
            rts

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
    CHROME_RESP pour_resp

; the end of vblank: wait out the timer, then the score band's lines
; (SCORE_LINES), blank, then the screen at cycle 35 of its first line (as
; the text screens' text_vblank_end)
pour_vblank_end
            ldx #0
._pour_vblank_wait
            cpx INTIM
            bmi ._pour_vblank_wait
            sta WSYNC
            stx VBLANK                      ; 3
            ldx #SCORE_LINES                ; 2  5
._pour_band_line                            ;       (COLUPF black from vblank)
            SLEEP 32                        ;32 37
            lda #SIDEBAR_COLOR              ; 2 39
            sta COLUPF                      ; 3 42
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5  black: the left copy
            dex                             ; 2  7
            bne ._pour_band_line            ; 3 10 (9: then the kernel's first line)
            SLEEP 23                        ;23 32
            jmp pour_kernel                 ; 3 35
    IF (._pour_band_line & $ff00) != ((. - 1) & $ff00)
        ECHO "pour_vblank_end: the band's loop crosses a page"
        ERR
    ENDIF

; the screen, from the first line after vblank (36), cycle 35: the board's
; lines, empty but for the sidebar and the stream, to line 175; then the
; chrome. Each line: black by cycle 22, the stream's byte for the line by
; cycle 27 (P0 is at pixel 128: cycle 65), the sidebar from 36-38
pour_kernel
            lda #SIDEBAR_COLOR              ; 37
            sta COLUPF                      ; 40  line 36: the sidebar alone
            ldy #POUR_LINES
._pour_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            lda (pour_ptr),y                ; 5 10  (no page cross: 63 + 139 < 256)
            cpy pour_head                   ; 3 13
            bcs ._pour_head_ok              ; 2 15 (3 16)
            lda #0                          ; 2 17
._pour_head_ok
            cpy pour_tail                   ; 3 19-20
            bcc ._pour_tail_ok              ; 2 22 (3 22-23)
            lda #0                          ; 2 24
._pour_tail_ok
            sta GRP0                        ; 3 25-27
            SLEEP 6                         ; 6 31-33
            lda #SIDEBAR_COLOR              ; 2 33-35
            sta COLUPF                      ; 3 36-38
            dey                             ; 2
            bne ._pour_line                 ; 3
            jmp pour_chrome
    IF (._pour_line & $ff00) != ((. - 1) & $ff00)
        ECHO "pour_kernel: its loop crosses a page"
        ERR
    ENDIF

    CHROME_TAIL pour_chrome, pour_resp, pour_tread, POUR_SHIP_GFX, POUR_SHIP_COLOR, POUR_RAIL_COLOR, pour_img

    ; the tables the kernels index: each in one page
    IN_ONE_PAGE 32 + 8 + 3
    SHIP_TABLES POUR_SHIP_GFX, POUR_SHIP_COLOR, POUR_RAIL_COLOR

    include "_pour_data.asm"
