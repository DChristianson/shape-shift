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
; playfield. Now that the sidebar above the tank is black, there is none:
; vblank clears it. In a burst frame the ball is a board column: each
; segment's first line gives COLUPF the board's colour before the ball draws
; (pixel 61: cycle 43).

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
            jsr enter_setup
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
enter_vb_frame                              ; A = the burst frame (the collapse's too)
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
            lda ENTER_CTRLPF,y              ; the ball's width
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
            lda #0                          ; 5  no playfield above the tank
            sta PF0                         ; 8
            sta PF1                         ; 11
            sta PF2                         ; 14
            SLEEP 14                        ; 28
            sta HMCLR                       ; 31  past the HMOVE's 24 cycles
            jmp enter_vblank_end            ; (at the bank's end: the kernel stays put)

; the screen, from the first line after vblank, cycle 35: the board's
; lines, then the target image and the track as the game bank draws them.
; Ends in the game's "line after" the track, at its footer. Every line
; matches the game's (scripts/enter.py: LAST_LINE).
    TIMED_AT $0d5
enter_kernel
            lda mode_timer
            cmp #ENTER_FRAMES - ENTER_HERO_FRAMES + 1
            bcc ._enter_burst

;; the hero: P0's bitmap, HERO_TOP to LAST_LINE, Y from ENTER_HERO_LINES - 1
;; down to 0
            ldy #ENTER_HERO_LINES - 1
._enter_hero_line
            sta WSYNC
            tya                             ; 2  2
            sec                             ; 2  4
            sbc enter_bot                   ; 3  7
            cmp enter_h                     ; 3 10
            bcs ._enter_hero_off            ; 2 12
            lda (enter_ptr),y               ; 5 17  (18 over a page)
            bcc ._enter_hero_gfx            ; 3 20  always
._enter_hero_off
            lda #0                          ; 2 15
._enter_hero_gfx
            sta GRP0                        ; 3 23 / 18  hero from pixel 53: cycle 40
            dey
            cpy #$ff                        ; (Y starts past 127: no bpl)
            bne ._enter_hero_line
            jmp enter_chrome

;; the burst: a segment's first line sets the columns from its GRP0 and GRP1
;; (GRP1 also enables M0, M1 and the ball); the rest only colour the line.
;; BURST_TOP to LAST_LINE. A list that runs over a page costs up to 3 cycles:
;; noted (+3)
._enter_burst
            ldy #0
._enter_seg_start
            sta WSYNC
            lda (enter_ptr),y               ; 5  5
            sta GRP0                        ; 3  8  column 2 from pixel 53: cycle 40
            iny                             ; 2 10
            lda (enter_ptr),y               ; 5 15
            sta ENAM0                       ; 3 18  column 0 from pixel 38: cycle 35
            sta GRP1                        ; 3 21  column 1
            sta ENAM1                       ; 3 24  column 3
            sta ENABL                       ; 3 27  column 4
            iny                             ; 2 29
            lda board_color                 ; 3 32
            sta COLUPF                      ; 3 35 (+2)  the ball's: from pixel 61 (cycle 43)
            lda (enter_ptr),y               ; 5 40
            tax                             ; 2 42
            iny                             ; 2 44
            dex                             ; 2 46
            beq ._enter_seg_next            ; 2 48
._enter_seg_line
            sta WSYNC
            dex                             ; 2  2
            bne ._enter_seg_line            ; 3  5
._enter_seg_next
            cpy enter_end                   ; 3 52 (+3 from a segment's first line)
            bcc ._enter_seg_start           ; 3 55

    CHROME_TAIL enter_chrome, enter_resp, tank_chrome

    ; the tables the kernels index stay put (a read across a page takes a
    ; cycle more): the chrome's code above can change
    TIMED_AT $2b8
    SHIP_TABLES ENTER_SHIP_GFX, ENTER_SHIP_COLOR, ENTER_RAIL_COLOR

    include "_enter_data.asm"

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
    CHROME_RESP enter_resp

; the entrance's and the collapse's first in vblank: the objects off, the
; background black, the board's colour
enter_setup
            lda #0
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            sta ENABL
            sta COLUBK
            lda board_color
            sta COLUP0
            sta COLUP1
    CHROME_TREAD enter_tread
            rts

; GM_WIN_COLLAPSE: on a match, the board collapses into the centre and
; vanishes in a flash: the entrance's burst backwards (frame
; ENTER_BURST_FRAMES, the full board, down to 0, a single swollen cell),
; then that cell white for a few frames, then nothing (board_color black).
; Its frames all take the kernel's burst (mode_timer below the hero's).
; The board's own cells don't show: the burst draws all 25
COLLAPSE_FLASH_FRAMES = 6 ; the last frames: burst frame 0, white then gone
COLLAPSE_GONE_FRAMES = 3  ; the last of those: black
COLLAPSE_FRAMES = ENTER_BURST_FRAMES + COLLAPSE_FLASH_FRAMES
    IF COLLAPSE_FRAMES > ENTER_FRAMES - ENTER_HERO_FRAMES
        ECHO "the collapse runs into the entrance's hero frames (enter_kernel)"
        ERR
    ENDIF
    DEF_LBL collapse_vblank
            lda mode_timer
            cmp #COLLAPSE_FLASH_FRAMES + 1
            bcs ._collapse_color_kept
            ldx #WHITE
            cmp #COLLAPSE_GONE_FRAMES + 1
            bcs ._collapse_color
            ldx #BLACK
._collapse_color
            stx board_color
._collapse_color_kept
            jsr enter_setup
            lda mode_timer                  ; the burst frame: mode_timer less
            sec                             ; the flash's frames, from 0
            sbc #COLLAPSE_FLASH_FRAMES
            bcs ._collapse_frame
            lda #0
._collapse_frame
            jmp enter_vb_frame

; the end of the entrance's vblank: wait out the timer, then the screen at
; cycle 35 of its first line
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
; far_footer (or, for a board transition, anim_vblank: see GM_FAR); its
; frames; its board colour (0: the shift's, SHIFT_COL_HUE); and the mode after it: a transition, a board
; mode, a screen mode (the screens bank's frame loop takes over), or
; NEXT_LEVEL, SAME_SHAPE, NEXT_ENTRANCE. A line per transition in each.
FAR_VBLANK_LO
    byte <(enter_vblank - 1)        ; GM_ENTER
    byte <(text_vblank - 1)         ; GM_INSTRUCT
    byte <(text_vblank - 1)         ; GM_BOSS
    byte <(text_vblank - 1)         ; GM_GAMEOVER
    byte <(anim_vblank - 1)         ; GM_ENTER_COLS
    byte <(anim_vblank - 1)         ; GM_ENTER_ROWS
    byte <(collapse_vblank - 1)     ; GM_WIN_COLLAPSE
    byte <(anim_vblank - 1)         ; GM_WIN_ERASE
    byte <(anim_vblank - 1)         ; GM_FAIL_SHAKE
    byte <(anim_vblank - 1)         ; GM_FAIL_ROWS
    byte <(anim_vblank - 1)         ; GM_FAIL_COLS
    byte <(pour_vblank - 1)         ; GM_POUR
    byte <(pour_vblank - 1)         ; GM_FORM
    byte <(pour_vblank - 1)         ; GM_SINK
    byte <(text_vblank - 1)         ; GM_VICTORY
    byte <(text_vblank - 1)         ; GM_HOWTO
    byte <(text_vblank - 1)         ; GM_SHIFT_OVER
    byte <(text_vblank - 1)         ; GM_TUTORIAL
FAR_VBLANK_HI
    byte >(enter_vblank - 1)        ; GM_ENTER
    byte >(text_vblank - 1)         ; GM_INSTRUCT
    byte >(text_vblank - 1)         ; GM_BOSS
    byte >(text_vblank - 1)         ; GM_GAMEOVER
    byte >(anim_vblank - 1)         ; GM_ENTER_COLS
    byte >(anim_vblank - 1)         ; GM_ENTER_ROWS
    byte >(collapse_vblank - 1)     ; GM_WIN_COLLAPSE
    byte >(anim_vblank - 1)         ; GM_WIN_ERASE
    byte >(anim_vblank - 1)         ; GM_FAIL_SHAKE
    byte >(anim_vblank - 1)         ; GM_FAIL_ROWS
    byte >(anim_vblank - 1)         ; GM_FAIL_COLS
    byte >(pour_vblank - 1)         ; GM_POUR
    byte >(pour_vblank - 1)         ; GM_FORM
    byte >(pour_vblank - 1)         ; GM_SINK
    byte >(text_vblank - 1)         ; GM_VICTORY
    byte >(text_vblank - 1)         ; GM_HOWTO
    byte >(text_vblank - 1)         ; GM_SHIFT_OVER
    byte >(text_vblank - 1)         ; GM_TUTORIAL
FAR_VBLANK_BANK
    byte enter_vblank_BANK          ; GM_ENTER
    byte text_vblank_BANK           ; GM_INSTRUCT
    byte text_vblank_BANK           ; GM_BOSS
    byte text_vblank_BANK           ; GM_GAMEOVER
    byte anim_vblank_BANK           ; GM_ENTER_COLS
    byte anim_vblank_BANK           ; GM_ENTER_ROWS
    byte collapse_vblank_BANK       ; GM_WIN_COLLAPSE
    byte anim_vblank_BANK           ; GM_WIN_ERASE
    byte anim_vblank_BANK           ; GM_FAIL_SHAKE
    byte anim_vblank_BANK           ; GM_FAIL_ROWS
    byte anim_vblank_BANK           ; GM_FAIL_COLS
    byte pour_vblank_BANK           ; GM_POUR
    byte pour_vblank_BANK           ; GM_FORM
    byte pour_vblank_BANK           ; GM_SINK
    byte text_vblank_BANK           ; GM_VICTORY
    byte text_vblank_BANK           ; GM_HOWTO
    byte text_vblank_BANK           ; GM_SHIFT_OVER
    byte text_vblank_BANK           ; GM_TUTORIAL
FAR_FRAMES
    byte ENTER_FRAMES               ; GM_ENTER
    byte INSTRUCT_FRAMES            ; GM_INSTRUCT: 5 s (half speed: _text.asm)
    byte BOSS_FRAMES                ; GM_BOSS: 4 s
    byte GAMEOVER_FRAMES            ; GM_GAMEOVER: 6 s
    byte ENTER_ANIM_FRAMES          ; GM_ENTER_COLS
    byte ENTER_ANIM_FRAMES          ; GM_ENTER_ROWS
    byte COLLAPSE_FRAMES            ; GM_WIN_COLLAPSE
    byte EXIT_ERASE_FRAMES          ; GM_WIN_ERASE
    byte EXIT_DROP_FRAMES           ; GM_FAIL_SHAKE
    byte EXIT_ROWS_FRAMES           ; GM_FAIL_ROWS
    byte EXIT_COLS_FRAMES           ; GM_FAIL_COLS
    byte POUR_FRAMES - POUR_B_AT    ; GM_POUR (its stream: GM_SINK had the start)
    byte FORM_FRAMES                ; GM_FORM
    byte POUR_B_AT                  ; GM_SINK
    byte VICTORY_FRAMES             ; GM_VICTORY: 8 s (half speed)
    byte HOWTO_FRAMES               ; GM_HOWTO: 4 s a page (half speed)
    byte SHIFT_OVER_FRAMES          ; GM_SHIFT_OVER: 8 s (half speed)
    byte INSTRUCT_FRAMES            ; GM_TUTORIAL: 5 s, as a shift's title
FAR_COLOR
    byte 0                          ; GM_ENTER
    byte WHITE                      ; GM_INSTRUCT
    byte WHITE                      ; GM_BOSS
    byte WHITE                      ; GM_GAMEOVER
    byte 0                          ; GM_ENTER_COLS
    byte 0                          ; GM_ENTER_ROWS
    byte GREEN                      ; GM_WIN_COLLAPSE
    byte GREEN                      ; GM_WIN_ERASE
    byte RED                        ; GM_FAIL_SHAKE
    byte RED                        ; GM_FAIL_ROWS
    byte RED                        ; GM_FAIL_COLS
    byte WHITE                      ; GM_POUR
    byte WHITE                      ; GM_FORM
    byte WHITE                      ; GM_SINK
    byte WHITE                      ; GM_VICTORY
    byte WHITE                      ; GM_HOWTO
    byte WHITE                      ; GM_SHIFT_OVER
    byte WHITE                      ; GM_TUTORIAL
FAR_NEXT
    byte GM_SHAPE                   ; GM_ENTER
    byte GM_POUR                    ; GM_INSTRUCT: then the pour fills the tank
    byte GM_POUR                    ; GM_BOSS: then the pour fills the tank
    byte GM_TITLE                   ; GM_GAMEOVER
    byte GM_SHAPE                   ; GM_ENTER_COLS
    byte GM_SHAPE                   ; GM_ENTER_ROWS
    byte GM_SINK                    ; GM_WIN_COLLAPSE
    byte GM_SINK                    ; GM_WIN_ERASE
    byte SAME_SHAPE                 ; GM_FAIL_SHAKE
    byte SAME_SHAPE                 ; GM_FAIL_ROWS
    byte SAME_SHAPE                 ; GM_FAIL_COLS
    byte SAME_SHAPE                 ; GM_POUR: load the level's, then GM_FORM (next_board_mode)
    byte NEXT_ENTRANCE              ; GM_FORM
    byte NEXT_LEVEL                 ; GM_SINK: the next level, its title or pour
    byte GM_TITLE                   ; GM_VICTORY
    byte NEXT_HOWTO                 ; GM_HOWTO: its next page, or the first shift
    byte GM_INSTRUCT                ; GM_SHIFT_OVER: the next shift's title
    byte GM_INSTRUCT                ; GM_TUTORIAL: its first board's page
    IF FAR_NEXT - FAR_COLOR != GM_LAST - GM_FAR + 1
        ECHO "the dispatcher's tables: a line per transition, GM_FAR to GM_LAST"
        ERR
    ENDIF

ENTER_SHIFT_HUE
    SHIFT_COLUMN SHIFT_COL_HUE
ENTER_BOARD_HUES
    BOARD_HUE_TABLE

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
            bne ._far_color                 ; 0: the shift's colour (an entrance)
            lda level_counter
            LEVEL_SHIFT
            tay                             ; the shift's first board's hue
            lda level_counter
            and #LEVEL_POS                  ; and on a hue a board (the
            cmp #SHIFT_SHAPES               ; boss, carry set, one more:
            adc ENTER_SHIFT_HUE,y           ; BOARD_HUE_TABLE)
            tay
            lda ENTER_BOARD_HUES,y
._far_color
            sta board_color
            sta COLUP0
            sta COLUP1
            JMP_LBL far_rts

; X = game_mode, a transition whose time ran out (the game bank's
; overscan, from its mode_timeout)
    DEF_LBL far_timeout
            lda FAR_NEXT-GM_FAR,x
            bmi ._far_next_special
            tax
            cpx #GM_FAR
            bcs far_start                   ; another transition
            cpx #GM_STARTUP
            bcs ._far_next_screen
            JMP_LBL start_mode              ; a board mode: the game bank's tables
._far_next_screen
            JMP_LBL screen_start            ; a screen mode: the screens bank's loop
._far_next_special
            cmp #NEXT_HOWTO
            beq ._far_next_howto
            cmp #NEXT_ENTRANCE
            beq ._far_next_entrance
            cmp #NEXT_LEVEL
            bne ._far_next_load             ; SAME_SHAPE: the level's shape
            ldy level_counter               ; NEXT_LEVEL: the next position
            iny
            tya
            and #LEVEL_POS
            cpy #LEVEL_STEP
            bcs ._far_next_in_shift
            cmp #TUTOR_BOARDS               ; the tutorial's: TUTOR_BOARDS,
            bcc ._far_next_level            ; no boss, then the first shift
            ldy #LEVEL_STEP
            bne ._far_next_level            ; always
._far_next_in_shift
            tax                             ; (the boss is SHIFT_SHAPES, the
            bne ._far_next_level            ; last position: past it, Y is
            tya                             ; the next shift's first)
            cmp #NUM_SHIFTS * LEVEL_STEP
            bcc ._far_next_shift
            ldx #GM_VICTORY                 ; past the last shift: won
            jmp far_start
._far_next_shift
            tay
._far_next_level
            sty level_counter
            ldx #GM_INSTRUCT                ; the pour fills the tank for it, but
            cpy #LEVEL_STEP                 ; (each of the tutorial's has its page)
            bcc ._far_next_pour
            tya                             ; a shift's first shows the shift's
            and #LEVEL_POS                  ; title before (and the one done,
            beq ._far_next_over             ; over), and the boss its announcement
            ldx #GM_BOSS
            cmp #SHIFT_SHAPES
            beq ._far_next_pour
            ldx #GM_POUR
._far_next_pour
            jmp far_start
._far_next_over                             ; a new shift: the one done (the
            ldx #GM_SHIFT_OVER              ; tutorial too) is over, then its
            jmp far_start                   ; title (FAR_NEXT)
._far_next_load
            JMP_LBL timeout_load
._far_next_entrance
            JMP_LBL next_board_mode
; the how-to pages (from the title's idle, OPT_ATTRACT): the next, if
; any, then the title again. Fire skips the rest (text_vblank: how_page
; past them, OPT_ATTRACT cleared) and starts the game: its shift's title
._far_next_howto
            inc how_page
            lda #HOW_PAGES
            ldx #GM_HOWTO
            cmp how_page
            beq ._far_howto_done
            bcc ._far_howto_done
            jmp far_start                   ; another page
._far_howto_done
            lda game_opts
            and #OPT_ATTRACT
            beq ._far_howto_play
            eor game_opts                   ; (clears it)
            sta game_opts
            ldx #GM_TITLE
            JMP_LBL screen_start
._far_howto_play
            ldx #GM_INSTRUCT                ; its shift's title (the tutorial's
            lda level_counter               ; own, GM_TUTORIAL, at board 0)
            bne ._far_howto_shift
            ldx #GM_TUTORIAL
._far_howto_shift
            jmp far_start
