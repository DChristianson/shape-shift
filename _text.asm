; bank 5: text screens (stream B): the shift's instructions (GM_INSTRUCT),
; the boss's announcement (GM_BOSS), game over (GM_GAMEOVER). Each is a
; transition that draws its own screen, as the entrance does (_enter.asm):
; the game bank runs the frame up to its input and the dispatcher jumps
; here (text_vblank) for the rest of vblank, which waits out the timer and
; draws three lines of text (text_kernel) and the
; chrome (CHROME_TAIL), ending at the game bank's far_footer.
;
; level_counter: the shift in its high nibble, the shape in the shift in
; its low (0-7 the shapes, 8 the boss).
;
; The text: three lines of the 48 pixel kind (as the title's PRESS START),
; centred on the board (CENTER_X), each from scripts/text.py's tables
; (_text_data.asm): a line's rows are at TEXT_<NAME> in the column tables,
; and a live line's digit (its column 4) at TEXT_DIG_<NAME> + d * TEXT_ROWS.
; The sidebar above the tank is black: no playfield (vblank clears it).
;
; The modes run at half speed (text_vblank undoes the overscan's countdown
; on odd frames): FAR_FRAMES is half their length.

; RAM, in these modes only (the game bank resets or recomputes it all
; before it reads it: not drip_state, which it reads first)
txt_ofs      = target_row   ; this line's TEXT_<NAME>: columns 0-3 and 5 (Y)
txt_dig      = target_col   ; and its column 4's (X): a digit's, or the same
txt_tmp      = ball_slot    ; the kernel's: column 4's byte
txt_k        = beam_fire    ; the text line drawn next, 0-2; in vblank,
                            ; bit 7: the tutorial's tables (TUTOR_*)
txt_tread    = beam_enabl   ; the ship's tread frame * 8, for the track
txt_line_ofs = board_pos    ; (3) each line's txt_ofs,
txt_line_dig = board_pos + 3 ; (3) txt_dig (the third: hm_vars, the
                            ; chrome's once the text is drawn)
txt_line_col = grid_copy    ; (3) and colour

TEXT_X = CENTER_X - 24      ; the 48 pixels' first: centred on the board
TEXT_LINES = TEXT_ROWS * TEXT_ROW_LINES ; a text line's scanlines
; the screen's lines, as the entrance's (scripts/enter.py): 36 is the
; sidebar's alone, then 37 to 175, then the chrome. Each text line has a
; setup line before it; TEXT_GAP: the lines before each setup line (the
; first from 37, the others from the text line before), then those after the
; last (to 175). The text is centred on the board's middle (line 111/112)
TEXT_GAP_0 = 52
TEXT_GAP_1 = 6
TEXT_GAP_2 = 6
TEXT_GAP_3 = 175 - 36 - TEXT_GAP_0 - TEXT_GAP_1 - TEXT_GAP_2 - 3 * (1 + TEXT_LINES)
    IF TEXT_GAP_3 < 2 || TEXT_GAP_1 < 2 || TEXT_GAP_2 < 2
        ECHO "TEXT_GAP: the gaps after a text line need 2 lines at least"
        ERR
    ENDIF

; the rest of vblank, from the dispatcher after the game bank's input
    DEF_LBL text_vblank
            lda frame                       ; half speed: undo the overscan's
            lsr                             ; countdown every other frame
            bcc ._text_timer
            inc mode_timer
._text_timer
            lda #0
            sta board_mirror                ; overscan swaps no columns
            sta GRP0
            sta GRP1
            sta GRP0                        ; both players' delayed copies too
            sta ENAM0
            sta ENAM1
            sta ENABL
            sta COLUBK
    CHROME_TREAD txt_tread
            lda game_mode                   ; a shift's title, the win, a shift
            cmp #GM_VICTORY                 ; over: the tank without a target (the
            beq ._text_no_target_go         ; last dissolved; the next forms after
            cmp #GM_SHIFT_OVER              ; the pour, which loads it again), the
            bcs ._text_no_target_go         ; boss's announcement: the same (the
                                            ; tutorial's title too, past it)
            cmp #GM_INSTRUCT
            beq ._text_no_target_go
            cmp #GM_BOSS
            bne ._text_target
._text_no_target_go
            lda #0
            ldx #NUM_COLUMNS - 1
._text_no_target
            sta target_shape,x
            dex
            bpl ._text_no_target
._text_target
            lda #TEXT_X
            ldx #0
            jsr text_resp
            lda #TEXT_X + 8
            ldx #1
            jsr text_resp
            sta WSYNC
            sta HMOVE                       ; 3
            lda #0                          ; 5  no playfield above the tank
            sta PF0                         ; 8
            sta PF1                         ; 11
            sta PF2                         ; 14
            SLEEP 14                        ; 28
            sta HMCLR                       ; 31  past the HMOVE's 24 cycles
            lda #1
            sta VDELP0                      ; the 48 pixels: both delayed,
            sta VDELP1
            lda #3                          ; 3 copies close
            sta NUSIZ0
            sta NUSIZ1

;; the lines: their text and colour, for this mode
            lda #0                          ; the tables: TEXT_* (but the
            sta txt_k                       ; tutorial's pages)
            lda level_counter               ; the shift's digit: X = shift * 5
            lsr
            lsr
            lsr
            lsr
            sta txt_tmp
            asl
            asl
            adc txt_tmp                     ; (carry clear: shift < 16)
            tax
            lda game_mode
            cmp #GM_HOWTO
            bne ._text_not_howto
            jmp ._text_howto                ; (out of a branch's reach)
._text_not_howto
            cmp #GM_VICTORY
            bne ._text_not_victory
            jmp ._text_victory              ; (out of a branch's reach)
._text_not_victory
            cmp #GM_SHIFT_OVER
            bcc ._text_not_over
            jmp ._text_over                 ; (out of a branch's reach; and
._text_not_over                             ; the tutorial's title, past it)
            cmp #GM_BOSS
            beq ._text_boss
            bcs ._text_gameover

;; GM_INSTRUCT: SHIFT n / FHORM 0x8 / SHAPES; in shift 0, the tutorial,
;; the board's page (scripts/tutorial.py) from the TUTOR tables
            lda level_counter
            cmp #$10
            bcs ._text_instruct_shift
            jmp text_tutor_page             ; (after the kernels: room)
._text_instruct_shift
            clc                             ; (the adc below)
            lda #TEXT_SHIFT_N
            sta txt_line_ofs
            txa
            adc #TEXT_DIG_SHIFT_N           ; carry clear
            sta txt_line_dig
            lda #TEXT_FHORM_0X8
            sta txt_line_ofs + 1
            lda #TEXT_FHORM_0X8_C4
            sta txt_line_dig + 1
            lda #TEXT_SHAPES
            sta txt_line_ofs + 2
            lda #TEXT_SHAPES_C4
            sta txt_line_dig + 2
            lda #ENERGY_COLOR
            sta txt_line_col
            lda #WHITE
            sta txt_line_col + 1
            sta txt_line_col + 2
            jmp text_vblank_end

;; GM_BOSS: SHIFT SHAPE / INCOMING (flashing) / the boss's name
._text_boss
            lda #TEXT_SHIFT_SHAPE
            sta txt_line_ofs
            lda #TEXT_SHIFT_SHAPE_C4
            sta txt_line_dig
            lda #TEXT_INCOMING
            sta txt_line_ofs + 1
            lda #TEXT_INCOMING_C4
            sta txt_line_dig + 1
            jsr text_boss_name
            sta txt_line_ofs + 2
            stx txt_line_dig + 2
            lda #WHITE
            sta txt_line_col
            lda frame
            and #$10
            beq ._text_boss_flash
            lda #WHITE ^ RED
._text_boss_flash
            eor #RED
            sta txt_line_col + 1
            lda #ENERGY_COLOR
            sta txt_line_col + 2
            jmp text_vblank_end

;; GM_GAMEOVER: GAME OVER / SHIFT n / FHORM m (the shape reached, from 1),
;; or the boss's name if it was the boss
._text_gameover
            lda #TEXT_GAME_OVER
            sta txt_line_ofs
            lda #TEXT_GAME_OVER_C4
            sta txt_line_dig
            lda #TEXT_SHIFT_N
            sta txt_line_ofs + 1
            txa
            clc
            adc #TEXT_DIG_SHIFT_N
            sta txt_line_dig + 1
            lda level_counter
            and #$0f
            cmp #8
            bcs ._text_gameover_boss
            sta txt_tmp                     ; FHORM position + 1: X = that * 5
            asl
            asl
            adc txt_tmp                     ; carry clear
            adc #TEXT_DIG_FHORM_N + TEXT_ROWS
            sta txt_line_dig + 2
            lda #TEXT_FHORM_N
            sta txt_line_ofs + 2
            bne ._text_gameover_color       ; always
._text_gameover_boss
            jsr text_boss_name
            sta txt_line_ofs + 2
            stx txt_line_dig + 2
._text_gameover_color
            lda #RED
            sta txt_line_col
            lda #WHITE
            sta txt_line_col + 1
            sta txt_line_col + 2
            jmp text_vblank_end

;; GM_VICTORY: ALL SHIFTS / FHORMED / WELL DONE
._text_victory
            lda #TEXT_ALL_SHIFTS
            sta txt_line_ofs
            lda #TEXT_ALL_SHIFTS_C4
            sta txt_line_dig
            lda #TEXT_FHORMED
            sta txt_line_ofs + 1
            lda #TEXT_FHORMED_C4
            sta txt_line_dig + 1
            lda #TEXT_WELL_DONE
            sta txt_line_ofs + 2
            lda #TEXT_WELL_DONE_C4
            sta txt_line_dig + 2
            lda #WHITE
            sta txt_line_col
            sta txt_line_col + 2
            lda frame                       ; FHORMED in the energy's teal,
            and #$10                        ; flashing white
            beq ._text_victory_teal
            lda #WHITE
            .byte $2c
._text_victory_teal
            lda #ENERGY_COLOR
            sta txt_line_col + 1
            jmp text_vblank_end


;; GM_HOWTO: the page's 3 lines (the target shows beside them: the first
;; page points at it). Fire, once the page has shown HOWTO_SKIP_AFTER,
;; skips the rest, into the game: from the title's idle too
._text_howto
            lda how_page
            asl
            adc how_page                    ; (carry clear: a few pages)
            tay                             ; page * 3
            ldx #0
._text_howto_line
            lda TEXT_HOW,y
            sta txt_line_ofs,x
            lda TEXT_HOW_C4,y
            sta txt_line_dig,x
            lda HOWTO_COLOR,x
            sta txt_line_col,x
            iny
            inx
            cpx #3
            bne ._text_howto_line
            bit player_input
            bmi ._text_howto_done           ; fire up
            lda mode_timer
            cmp #HOWTO_FRAMES - HOWTO_SKIP_AFTER + 1
            bcs ._text_howto_done           ; too soon
            lda #HOW_PAGES                  ; past the last page: the game next
            sta how_page                    ; (the dispatcher's NEXT_HOWTO)
            lda game_opts
            and #~OPT_ATTRACT & $ff
            sta game_opts
            lda #1                          ; out this frame
            sta mode_timer
._text_howto_done
            jmp text_vblank_end

HOWTO_COLOR
    byte ENERGY_COLOR, WHITE, WHITE

; A = the shift's boss's line (its name: the shift table's), X its
; column 4's
text_boss_name
            lda level_counter
            lsr
            lsr
            lsr
            lsr
            tay
            lda SHIFT_NAME,y
            tay
            ldx TEXT_BOSS_C4,y
            lda TEXT_BOSS,y
            rts

; the shift table's column this bank reads (shape-shift.asm)
SHIFT_NAME
    SHIFT_COLUMN SHIFT_COL_NAME

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
    CHROME_RESP text_resp

; the end of vblank: wait out the timer, then the screen at cycle 35 of
; its first line
text_vblank_end
            ldx #0
._text_vblank_wait
            cpx INTIM
            bmi ._text_vblank_wait
            sta WSYNC
            stx VBLANK                      ; 3
            bit txt_k                       ; 3  6  the tutorial's pages: theirs
            bpl ._text_vblank_text          ; 2  8
            jmp text_vblank_tutor           ; 3 11
._text_vblank_text                          ;    9
    IF (._text_vblank_text & $ff00) != ((._text_vblank_text - 3) & $ff00)
        ECHO "text_vblank_end: its branch crosses a page"
        ERR
    ENDIF
            SLEEP 23                        ;23 32
            jmp text_kernel                 ; 3 35

; TEXT_TAIL row, tables: the rest of a text line (or the setup line before one),
; from cycle 35 or more: the next line's first two bytes
; (row `row`), stored now that this line's copies are drawn (past pixel 86:
; cycle 52). The players are delayed: GRP0, GRP1 here put byte 0 on screen
; for P0's first copy, byte 1 waits for P1's
  MAC TEXT_TAIL
            SLEEP 5                         ; 5 53
            ldy txt_ofs                     ; 3 56
            lda {2}_C0 + {1},y              ; 4 60
            sta GRP0                        ; 3 63
            lda {2}_C1 + {1},y              ; 4 67
            sta GRP1                        ; 3 70
            sta WSYNC                       ; 3 73
  ENDM

; TEXT_HEAD row, tables: a text line to cycle 48: byte 2,
; then bytes 3, 4, 5 and a last write, 3 cycles apart, each as the copy
; before it ends (P0 at TEXT_X: its copies end at pixels 45, 61, 77 and
; P1's at 53, 69: cycles 38, 43, 48 and 41, 46)
  MAC TEXT_HEAD
            SLEEP 5                         ; 5  5
            lda {2}_C2 + {1},y              ; 4  9
            sta GRP0                        ; 3 12  byte 2 (and P1's byte 1)
            ldx txt_dig                     ; 3 15
            lda {2}_C4 + {1},x              ; 4 19
            sta txt_tmp                     ; 3 22
            ldx {2}_C5 + {1},y              ; 4 26
            lda {2}_C3 + {1},y              ; 4 30
            ldy txt_tmp                     ; 3 33
            SLEEP 3                         ; 3 36
            sta GRP1                        ; 3 39  byte 3 (P0: byte 2)
            sty GRP0                        ; 3 42  byte 4 (P1: byte 3)
            stx GRP1                        ; 3 45  byte 5 (P0: byte 4)
            sta GRP0                        ; 3 48  (P1: byte 5)
  ENDM

; TEXT_KERNEL tables: the screen, from the first line after vblank (36),
; cycle 35: the gaps and the three text lines (from tables: TEXT, or the
; tutorial's TUTOR), to line 175; then the chrome. Every line ends with
; a WSYNC; all but the text lines' are the gap's, with nothing on them
  MAC TEXT_KERNEL
            SUBROUTINE
            ldx #0
            stx txt_k                       ; X = the text line next
            ldy #TEXT_GAP_0
._text_gap_line
            sta WSYNC
._text_gap_side
            dey                             ; 2  2
            bne ._text_gap_line             ; 3  5
            cpx #3                          ; 2  6
            bne ._text_setup                ; 3  9
            lda #0                          ; 2 10  the text is done
            sta VDELP0                      ; 3 13
            sta VDELP1                      ; 3 16
            jmp text_chrome                 ; 3 19
    IF (._text_gap_line & $ff00) != ((. - 1) & $ff00)
        ECHO "text_kernel: the gap's loop crosses a page"
        ERR
    ENDIF

;; a text line's setup line: its colour and its columns' indexes, then the
;; first line's bytes 0 and 1
._text_setup
            sta WSYNC
            lda song_audf_mid               ; 3  3  a song's ring tuning: AUDF0's
            sta AUDF0                       ; 3  6  second step (the same, if not)
            lda txt_line_col,x              ; 4 10
            sta COLUP0                      ; 3 13
            sta COLUP1                      ; 3 16
            lda txt_line_ofs,x              ; 4 20
            sta txt_ofs                     ; 3 23
            lda txt_line_dig,x              ; 4 27
            sta txt_dig                     ; 3 30
            SLEEP 2                         ; 2 32
            TEXT_TAIL 0, {1}                ;   37
;; the text line: TEXT_ROWS rows, each TEXT_ROW_LINES lines
TXT_ROW_I       SET 0
    REPEAT TEXT_ROWS
TXT_LINE_I      SET 1
      REPEAT TEXT_ROW_LINES
            TEXT_HEAD TXT_ROW_I, {1}
        IF TXT_LINE_I < TEXT_ROW_LINES
            TEXT_TAIL TXT_ROW_I, {1}
        ELSE
          IF TXT_ROW_I < TEXT_ROWS - 1
            TEXT_TAIL TXT_ROW_I + 1, {1}
          ENDIF
        ENDIF
TXT_LINE_I      SET TXT_LINE_I + 1
      REPEND
TXT_ROW_I       SET TXT_ROW_I + 1
    REPEND
;; past the last line's copies: clear both players' bytes, delayed copies
;; too, then the next gap (its first line here)
            SLEEP 5                         ; 5 53
            lda #0                          ; 2 55
            sta GRP0                        ; 3 58
            sta GRP1                        ; 3 61
            sta GRP0                        ; 3 64
            sta WSYNC
            inc txt_k                       ; 5  5
            ldx txt_k                       ; 3  8
            ldy TEXT_GAP-1,x                ; 4 12  this one and the rest
            jmp ._text_gap_side             ; 3 15
  ENDM

    TIMED_AT $200
text_kernel
    TEXT_KERNEL TEXT
tutor_kernel                                ; the tutorial's pages
    TEXT_KERNEL TUTOR

; text_vblank_end's, for the tutorial's kernel: cycle 11
text_vblank_tutor
            SLEEP 21                        ;21 32
            jmp tutor_kernel                ; 3 35

;; GM_SHIFT_OVER: SHIFT n / OVER, n the shift done (level_counter has
;; the next: X - 5; the tutorial's, 0); the third line drawn black
._text_over
            cmp #GM_TUTORIAL
            beq ._text_tutorial
            lda #TEXT_SHIFT_N
            sta txt_line_ofs
            txa
            sec
            sbc #5 - TEXT_DIG_SHIFT_N       ; (TEXT_ROWS 5: a digit's rows)
            sta txt_line_dig
            lda #TEXT_OVER
            sta txt_line_ofs + 1
            sta txt_line_ofs + 2
            lda #TEXT_OVER_C4
            sta txt_line_dig + 1
            sta txt_line_dig + 2
            lda #ENERGY_COLOR
            sta txt_line_col
            lda #WHITE
            sta txt_line_col + 1
            lda #0
            sta txt_line_col + 2
            jmp text_vblank_end

;; GM_TUTORIAL: the tutorial's title, a page of its own after the boards'
._text_tutorial
            lda #TUTOR_PAGE_TITLE

;; GM_INSTRUCT in shift 0 (A = level_counter, the board): its page's 3
;; lines, from the TUTOR tables
text_tutor_page
            sta txt_tmp                     ; board * 3
            asl
            adc txt_tmp                     ; (carry clear: A < $10)
            tay
            ldx #0
.text_tutor_line
            lda HOWTO_COLOR,x
            sta txt_line_col,x
            lda TUTOR_PAGE,y
            bpl .text_tutor_shown           ; $ff: a blank line, no rows of its
            lda #0                          ; own: the first, drawn black
            sta txt_line_col,x
.text_tutor_shown
            sta txt_line_ofs,x
            lda TUTOR_PAGE_C4,y
            sta txt_line_dig,x
            iny
            inx
            cpx #3
            bne .text_tutor_line
            lda #$80                        ; the tutorial's kernel
            sta txt_k
            jmp text_vblank_end

TEXT_GAP
    byte TEXT_GAP_1, TEXT_GAP_2, TEXT_GAP_3

    CHROME_TAIL text_chrome, text_resp, tank_chrome

    ; the tables the kernels index: each in one page
    IN_ONE_PAGE 32 + 8 + 3
    SHIP_TABLES TEXT_SHIP_GFX, TEXT_SHIP_COLOR, TEXT_RAIL_COLOR

    include "_text_data.asm"
