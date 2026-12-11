; bank 3: the transition dispatcher (at the end) and the board entrance
; (GM_ENTER), "spin & burst" from the board transitions sketches: a single
; cell spins down onto the screen, swells and glows, then bursts into the
; full board. Every new board (after the intro, a win or a fail) enters this
; way; the game bank (bank 0) runs the frame up to its input and the
; dispatcher jumps here for the rest of vblank (enter_vblank), which waits
; out the timer and draws the screen (enter_kernel), then jumps back for the
; footer (far_footer). The animation's tables are made by scripts/enter.py
; (_enter_data.asm).
;
; The sidebar (see SIDEBAR_X): the game draws it with COLUBK; here it's the
; playfield, reflected (SIDEBAR_PF0, SIDEBAR_PF1: the same edge, pixel 124),
; which also draws a copy at pixels 0-35. Every line turns COLUPF black for
; that copy (by cycle 22), then the sidebar's shade after it (cycle 35 on) and
; before pixel 124 (cycle 64). In a burst frame the ball is a board column,
; so between the two the line also gives COLUPF the board's colour while the
; ball draws (pixels 58-105, cycles 42-57). On the positioning lines, whose
; cycles aren't fixed, score mode does it instead: the playfield's left half
; is drawn in COLUP0 (black) and the right in COLUP1 (the shade), players
; and missiles off.

; the entrance's vars: grid_copy, free outside rotate_grid, test_grid_match
; and load_shape (power_pf: the entrance's track draws no power rail)
enter_ptr   = grid_copy     ; (2) hero: bitmap - bot; burst: the segment list
enter_bot   = grid_copy + 2 ; hero: Y on the bitmap's bottom line
enter_h     = grid_copy + 3 ; hero: the bitmap's lines
enter_end   = grid_copy + 3 ; burst: the segment list's length
enter_tread = grid_copy + 4 ; the ship's tread frame * 8, for the track

; the rest of vblank, from the game bank's input
    DEF_LBL enter_vblank
            lda #0
            sta board_mirror                ; overscan swaps no columns
            sta power_level                 ; play starts with the rail empty
            sta power_head
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta ENABL
            sta COLUBK
            sta COLUPF                      ; black: no left copy on the first line
            lda board_color
            sta COLUP0
            sta COLUP1
            lda player_x                    ; the ship's treads, as bank 0 picks them
            and #3
            asl
            asl
            asl
            sta enter_tread
            lda #ENTER_FRAMES               ; this frame
            sec
            sbc mode_timer
            cmp #ENTER_HERO_FRAMES
            bcs ._enter_vb_burst
            tay
            lda ENTER_HERO_PTR_LO,y
            sta enter_ptr
            lda ENTER_HERO_PTR_HI,y
            sta enter_ptr+1
            lda ENTER_HERO_BOT,y
            sta enter_bot
            lda ENTER_HERO_H,y
            sta enter_h
            lda ENTER_HERO_COLOR,y
            sta COLUP0
            lda #5                          ; the hero: double width
            sta NUSIZ0
            lda #1                          ; the sidebar's reflected playfield
            sta CTRLPF
            lda #ENTER_HERO_X
            ldx #0
            jsr enter_resp
            jmp ._enter_vb_hmove
._enter_vb_burst
            sbc #ENTER_HERO_FRAMES          ; carry set
            cmp #ENTER_BURST_FRAMES
            bcc ._enter_vb_frame
            lda #ENTER_BURST_FRAMES         ; the board, held
._enter_vb_frame
            tay
            lda ENTER_SEG_LO,y
            sta enter_ptr
            lda ENTER_SEG_HI,y
            sta enter_ptr+1
            lda ENTER_SEG_END,y
            sta enter_end
            lda ENTER_NUSIZ0,y
            sta NUSIZ0
            lda ENTER_NUSIZ1,y
            sta NUSIZ1
            lda ENTER_CTRLPF,y              ; the ball's width, reflected
            sta CTRLPF
            lda ENTER_X_P0,y                ; enter_resp keeps Y
            ldx #0
            jsr enter_resp
            lda ENTER_X_P1,y
            ldx #1
            jsr enter_resp
            lda ENTER_X_M0,y
            ldx #2
            jsr enter_resp
            lda ENTER_X_M1,y
            ldx #3
            jsr enter_resp
            lda ENTER_X_BL,y
            ldx #4
            jsr enter_resp
._enter_vb_hmove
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
            jmp enter_vblank_end            ; (at the bank's end: the kernel stays put)

; the screen, from the first line after vblank, cycle 35: the board's
; lines, then the target image and the track as the game bank draws them.
; Ends in the game's "line after" the track, at its footer. Every line
; matches the game's (scripts/enter.py: LAST_LINE).
    TIMED_AT $0d5
enter_kernel
            lda #SIDEBAR_COLOR              ; 37
            sta COLUPF                      ; 40  the first line: the sidebar alone
            lda mode_timer
            cmp #ENTER_FRAMES - ENTER_HERO_FRAMES + 1
            bcc ._enter_burst

;; the hero: P0's bitmap, HERO_TOP to LAST_LINE, Y from ENTER_HERO_LINES - 1
;; down to 0
            ldy #ENTER_HERO_LINES - 1
._enter_hero_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5  black over the left copy
            tya                             ; 2  7
            sec                             ; 2  9
            sbc enter_bot                   ; 3 12
            cmp enter_h                     ; 3 15
            bcs ._enter_hero_off            ; 2 17
            lda (enter_ptr),y               ; 5 22  (23 over a page)
            bcc ._enter_hero_gfx            ; 3 25  always
._enter_hero_off
            lda #0                          ; 2 20
._enter_hero_gfx
            sta GRP0                        ; 3 28 / 23  hero from pixel 53: cycle 40
            SLEEP 8                         ; 8 36 / 31
            lda #SIDEBAR_COLOR              ; 2 38 / 33
            sta COLUPF                      ; 3 41 / 36  the sidebar
            dey
            cpy #$ff                        ; (Y starts past 127: no bpl)
            bne ._enter_hero_line
            jmp ._enter_image

;; the burst: a segment's first line sets the columns from its GRP0 and GRP1
;; (GRP1 also enables M0, M1 and the ball); the rest only colour the line.
;; BURST_TOP to LAST_LINE. A list that runs over a page costs up to 3 cycles:
;; noted (+3)
._enter_burst
            ldy #0
._enter_seg_start
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            lda (enter_ptr),y               ; 5 10
            sta GRP0                        ; 3 13  column 2 from pixel 53: cycle 40
            iny                             ; 2 15
            lda (enter_ptr),y               ; 5 20
            sta ENAM0                       ; 3 23  column 0 from pixel 38: cycle 35
            sta GRP1                        ; 3 26  column 1
            sta ENAM1                       ; 3 29  column 3
            sta ENABL                       ; 3 32  column 4
            iny                             ; 2 34
            lda board_color                 ; 3 37
            sta COLUPF                      ; 3 40 (+2)  the ball's: from pixel 61 (cycle 43)
            lda (enter_ptr),y               ; 5 45
            tax                             ; 2 47
            iny                             ; 2 49
            SLEEP 4                         ; 4 53
            lda #SIDEBAR_COLOR              ; 2 55
            sta COLUPF                      ; 3 58 (+3)  past the ball (pixel 87: cycle 51)
            dex                             ; 2 60
            beq ._enter_seg_next            ; 2 62
._enter_seg_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            SLEEP 30                        ;30 35
            lda board_color                 ; 3 38
            sta COLUPF                      ; 3 41
            SLEEP 12                        ;12 53
            lda #SIDEBAR_COLOR              ; 2 55
            sta COLUPF                      ; 3 58
            dex                             ; 2 60
            bne ._enter_seg_line            ; 3 63
._enter_seg_next
            cpy enter_end                   ; 3 66 (+3 from a segment's first line)
            bcc ._enter_seg_start           ; 3 69 (72: its WSYNC by 75)

;; the line after: on to the target image's positioning lines (as the
;; game's draw_return), in score mode
._enter_image
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            sta COLUP0                      ; 3  8  the playfield's left half: black
            lda #SIDEBAR_COLOR              ; 2 10
            sta COLUP1                      ; 3 13  and its right half the sidebar
            lda #3                          ; 2 15
            sta CTRLPF                      ; 3 18  reflected, score mode: by cycle 22
            lda #0                          ; 2 20
            sta GRP0                        ; 3 23
            sta GRP1                        ; 3 26
            sta ENAM0                       ; 3 29
            sta ENAM1                       ; 3 32
            sta ENABL                       ; 3 35
            ldx #1                          ; the target image
            lda #IMAGE_X
            jsr enter_resp                  ; out at cycle 69, so the
            ldx #0                          ; next call runs into line 179, and
            lda player_x                    ; its WSYNC ends it: the ship on
            jsr enter_resp                  ; the ship's line
            sta WSYNC                       ; the HMOVE line
            sta HMOVE                       ; 3  3
            lda #0                          ; 2  5
            sta NUSIZ0                      ; 3  8  the ship
            lda #7                          ; 2 10
            sta NUSIZ1                      ; 3 13  the image: quad width
            lda #SIDEBAR_COLOR              ; 2 15
            sta COLUPF                      ; 3 18  (score mode: not drawn yet)
            SLEEP 14                        ;14 32
            sta HMCLR                       ; 3 35
            lda #1                          ; 2 37
            sta CTRLPF                      ; 3 40  past the left copy: no score mode
            lda #ENERGY_COLOR               ; 2 42
            sta COLUP1                      ; 3 45  the image

;; the target image, 36 lines, as the game draws it (without the beam's
;; dots): the top border, then target_shape 4..0
            ldx #NUM_COLUMNS
._enter_img_row
            ldy #IMAGE_CELL_LINES
._enter_img_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            cpy #IMAGE_CELL_LINES           ; 2  7  the row's first line: its graphics
            bne ._enter_img_side            ; 2  9
            lda #IMAGE_BORDER               ; 2 11
            cpx #NUM_COLUMNS                ; 2 13
            beq ._enter_img_gfx             ; 2 15
            lda target_shape,x              ; 4 19
            lsr                             ; 2 21  the shape's bits 7-3: the image's 6-2
            eor #IMAGE_BORDER               ; 2 23
._enter_img_gfx
            sta GRP1                        ; 3 26  image from pixel 128: cycle 65
._enter_img_side
            SLEEP 26                        ;26 52 (36 from the bne)
            lda #SIDEBAR_COLOR              ; 2 54
            sta COLUPF                      ; 3 57 (41)
            dey
            bne ._enter_img_line
            dex
            bpl ._enter_img_row

;; the ship on its track, 9 lines, as the game draws it with the power
;; rail empty (power_level 0, power_pf all clear)
            ldy enter_tread                 ; Y = frame * 8 + line
            ldx #0                          ; X = the line
            sta WSYNC                       ; the track's setup line
            stx ENABL                       ; 3  3
            stx COLUPF                      ; 3  6  black: the rail is set up below
            lda #1                          ; 2  8  rails and ties reflect
            sta CTRLPF                      ; 3 11
            lda #$c0                        ; 2 13
            sta PF0                         ; 3 16
            lda #$ff                        ; 2 18
            sta PF1                         ; 3 21
            sta PF2                         ; 3 24
            lda #IMAGE_BORDER               ; 2 26  the image's bottom border
            sta GRP1                        ; 3 29
._enter_rail_loop                           ;       lines 3-5: the top rail
            sta WSYNC
            lda ENTER_SHIP_GFX,y            ; 4  4
            sta GRP0                        ; 3  7  ship is at pixel 5+: cycle 24+
            lda ENTER_SHIP_COLOR,x          ; 4 11
            sta COLUP0                      ; 3 14
            lda ENTER_RAIL_COLOR,x          ; 4 18
            sta COLUPF                      ; 3 21  PF0 starts at cycle 22.6
            iny
            inx
            cpx #3
            bne ._enter_rail_loop
            sta WSYNC                       ;       line 6: ties
            lda ENTER_SHIP_GFX,y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+3
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #0                          ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            lda #$20                        ; 2 34
            sta PF0                         ; 3 37  right PF0: 28-49
            lda #$92                        ; 2 39
            sta PF1                         ; 3 42  right PF1: 39-54
            lda #0                          ; 2 44
            sta CTRLPF                      ; 3 47  no reflect: by 49
            lda #$02                        ; 2 49
            sta PF2                         ; 3 52  right PF2: 49-65
            iny                             ; 2 54
            inx                             ; 2 56
            lda #0                          ; 2 58
            sta PF0                         ; 3 61  (right PF0 ends at 54)
._enter_power_loop                          ;       lines 7-8: the power rail, empty
            sta WSYNC
            lda ENTER_SHIP_GFX,y            ; 4  4
            sta GRP0                        ; 3  7
            lda ENTER_SHIP_COLOR,x          ; 4 11
            sta COLUP0                      ; 3 14
            lda #0                          ; 2 16
            sta PF1                         ; 3 19  left PF1: by 28
            sta PF2                         ; 3 22  left PF2: by 38
            iny
            inx
            cpx #6
            bne ._enter_power_loop
            sta WSYNC                       ;       line 9: ties, reflected
            lda ENTER_SHIP_GFX,y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+6
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #1                          ; 2 19
            sta CTRLPF                      ; 3 22
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            iny
            sta WSYNC                       ;       line 10: the bottom rail
            lda ENTER_SHIP_GFX,y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0c                        ; 2  9  SHIP_COLOR+7
            sta COLUP0                      ; 3 12
            lda #$02                        ; 2 14
            sta COLUPF                      ; 3 17
            lda #$c0                        ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$ff                        ; 2 24
            sta PF1                         ; 3 27
            sta PF2                         ; 3 30
            sta WSYNC                       ;       the line after
            lda #0
            sta GRP0
            sta GRP1
            sta PF0
            sta PF1
            sta PF2
            JMP_LBL far_footer

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
enter_resp
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec
            sta WSYNC               ;-- --
._enter_resp_loop
            sbc #15                 ;2   2
            bcs ._enter_resp_loop   ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23
            rts

    SHIP_TABLES ENTER_SHIP_GFX, ENTER_SHIP_COLOR, ENTER_RAIL_COLOR

    include "_enter_data.asm"

; the end of the entrance's vblank: wait out the timer, then the screen at
; cycle 35 of its first line, as when the game bank jumped to it
enter_vblank_end
            ldx #0
._enter_vblank_wait
            cpx INTIM
            bmi ._enter_vblank_wait
            sta WSYNC
            stx VBLANK                      ; 3
            SLEEP 29                        ;29 32
            jmp enter_kernel                ; 3 35

;-----------------------------------------------------------------------
; the transition dispatcher. The game bank hands a transition's frame here
; after its input (far_vblank), and its overscan when the time runs out
; (far_timeout); start_mode hands a new one here to start (far_start). Each
; transition has a column in these tables, from GM_FAR: its vblank entry,
; which runs the rest of vblank and the screen and ends at the game bank's
; far_footer; its frames; its board colour; and the mode after it.
FAR_VBLANK_LO
    byte <(enter_vblank - 1)        ; GM_ENTER
FAR_VBLANK_HI
    byte >(enter_vblank - 1)
FAR_VBLANK_BANK
    byte enter_vblank_BANK
FAR_FRAMES
    byte ENTER_FRAMES
FAR_COLOR
    byte WHITE
FAR_NEXT
    byte GM_SHAPE

    DEF_LBL far_vblank
            ldx game_mode
            lda FAR_VBLANK_HI-GM_FAR,x
            pha
            lda FAR_VBLANK_LO-GM_FAR,x
            pha
            ldy FAR_VBLANK_BANK-GM_FAR,x
            jmp SWITCH_BANKS

; X = a transition
    DEF_LBL far_start
            stx game_mode
            lda FAR_FRAMES-GM_FAR,x
            sta mode_timer
            lda FAR_COLOR-GM_FAR,x
            sta board_color
            sta COLUP0
            sta COLUP1
            JMP_LBL far_rts

; X = game_mode, a transition whose time ran out
    DEF_LBL far_timeout
            lda FAR_NEXT-GM_FAR,x
            tax
            cpx #GM_FAR
            bcs far_start                   ; another transition
            JMP_LBL start_mode              ; a board mode: the game bank's tables
