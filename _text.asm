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
; the kernel reads a line's six columns through six pointers (lda (ptr),y,
; Y the row): each column's rows, from its table's page (TEXT_HI_k: bit 0
; of the line's colour picks TEXT or the tutorial's TUTOR) at the line's
; offset (column 4's own). The gap line before the line sets their high
; bytes, its setup line their low
txt_p0       = target_row   ; (2) column 0's pointer
txt_p1       = hm_vars + 1  ; (2) column 1's (the chrome's once the text is
                            ; drawn; hm_vars + 2: the audio's in overscan)
txt_p2       = board_ball_x ; (2) column 2's
txt_p3       = grid_test_0  ; (2) column 3's
txt_p4       = grid_test_2  ; (2) column 4's
txt_p5       = beam_fire    ; (2) column 5's
txt_tmp      = ball_slot    ; the kernel's: column 4's byte
txt_k        = hm_vars + 4  ; the text line drawn next, 0-2
txt_tread    = grid_test_4  ; the ship's tread frame * 8, for the track
txt_line_ofs = board_pos    ; (3) each line's TEXT_<NAME>: columns 0-3 and 5,
txt_line_dig = board_pos + 3 ; (3) column 4's: a digit's, or the line's _C4
                            ; (the third: hm_vars, the chrome's once the
                            ; text is drawn)
txt_line_col = grid_copy    ; (3) and colour; bit 0 (the TIA ignores it):
                            ; the tutorial's tables (TUTOR_*), set at
                            ; vblank's end

    include "_text_data.asm"   ; (constants and macros: no bytes here)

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
            ldy #%001                       ; SHIFT n: set B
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
            ldy #0                          ; all set A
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
            ldy #%110                       ; SHIFT n, FHORM m: set B
            bne ._text_gameover_color       ; always
._text_gameover_boss
            jsr text_boss_name
            sta txt_line_ofs + 2
            stx txt_line_dig + 2
            ldy #%010                       ; SHIFT n: set B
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
            ldy #0                          ; all set A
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
            ldy #0                          ; all set A
            jmp text_vblank_end

HOWTO_COLOR
    byte ENERGY_COLOR, WHITE, WHITE

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj
    CHROME_RESP text_resp

; the end of vblank, Y = the lines in set B (bit k: line k): bit 0 of
; each line's colour says which tables it is drawn from (the gap line's
; TEXT_HI); wait out the timer, then the screen at cycle 35 of its first
; line
text_vblank_end
            sty txt_tmp
            ldx #0
._text_vblank_set
            lda txt_line_col,x
            lsr
            lsr txt_tmp
            rol
            sta txt_line_col,x
            inx
            cpx #3
            bne ._text_vblank_set
            ldx #0
._text_vblank_wait
            cpx INTIM
            bmi ._text_vblank_wait
            sta WSYNC
            stx VBLANK                      ; 3
            SLEEP 29                        ;29 32
            jmp text_kernel                 ; 3 35

; TEXT_TAIL row: the rest of a text line (or the setup line before one),
; from cycle 48: the next line's first two bytes (row `row`), stored now
; that this line's copies are drawn (past pixel 86: cycle 52). The players
; are delayed: GRP0, GRP1 here put byte 0 on screen for P0's first copy,
; byte 1 waits for P1's. Leaves Y the row, for TEXT_HEAD
  MAC TEXT_TAIL
            SLEEP 5                         ; 5 53
            ldy #{1}                        ; 2 55
            lda (txt_p0),y                  ; 5 60
            sta GRP0                        ; 3 63
            lda (txt_p1),y                  ; 5 68
            sta GRP1                        ; 3 71
            sta WSYNC                       ; 3 74
  ENDM

; TEXT_HEAD: a text line's row (Y, from TEXT_TAIL) to cycle 48: byte 2,
; then bytes 3, 4, 5 and a last write, 3 cycles apart, each as the copy
; before it ends (P0 at TEXT_X: its copies end at pixels 45, 61, 77 and
; P1's at 53, 69: cycles 38, 43, 48 and 41, 46)
  MAC TEXT_HEAD
            lda (txt_p2),y                  ; 5  5
            SLEEP 4                         ; 4  9
            sta GRP0                        ; 3 12  byte 2 (and P1's byte 1)
            lda (txt_p4),y                  ; 5 17
            sta.w txt_tmp                   ; 4 21
            lda (txt_p5),y                  ; 5 26
            tax                             ; 2 28
            lda (txt_p3),y                  ; 5 33
            ldy txt_tmp                     ; 3 36
            sta GRP1                        ; 3 39  byte 3 (P0: byte 2)
            sty GRP0                        ; 3 42  byte 4 (P1: byte 3)
            stx GRP1                        ; 3 45  byte 5 (P0: byte 4)
            sta GRP0                        ; 3 48  (P1: byte 5)
  ENDM

; TEXT_KERNEL: the screen, from the first line after vblank (36), cycle
; 35: the gaps and the three text lines (each from its tables: TEXT, or
; the tutorial's TUTOR), to line 175; then the chrome. Every line ends
; with a WSYNC; all but the text lines' are the gap's, with nothing on
; them (the last before a text line sets its pointers' high bytes)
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
            bne ._text_pointers             ; 3  9
            lda #0                          ; 2 10  the text is done
            sta VDELP0                      ; 3 13
            sta VDELP1                      ; 3 16
            jmp text_chrome                 ; 3 19
    IF (._text_gap_line & $ff00) != ((. - 1) & $ff00)
        ECHO "text_kernel: the gap's loop crosses a page"
        ERR
    ENDIF

;; the gap's last line, from cycle 9 (10 past a page): the pointers'
;; high bytes, the line's tables' pages
._text_pointers
            lda txt_line_col,x              ; 4 13
            and #1                          ; 2 15
            tay                             ; 2 17  0 TEXT, 1 TUTOR
            lda TEXT_HI_0,y                 ; 4 21
            sta txt_p0 + 1                  ; 3 24
            lda TEXT_HI_1,y                 ; 4 28
            sta txt_p1 + 1                  ; 3 31
            lda TEXT_HI_2,y                 ; 4 35
            sta txt_p2 + 1                  ; 3 38
            lda TEXT_HI_3,y                 ; 4 42
            sta txt_p3 + 1                  ; 3 45
            lda TEXT_HI_4,y                 ; 4 49
            sta txt_p4 + 1                  ; 3 52
            lda TEXT_HI_5,y                 ; 4 56
            sta txt_p5 + 1                  ; 3 59
;; a text line's setup line: its colour and its pointers' low bytes, then
;; the first line's bytes 0 and 1
            sta WSYNC
            lda song_audf_mid               ; 3  3  a song's ring tuning: AUDF0's
            sta AUDF0                       ; 3  6  second step (the same, if not)
            lda txt_line_col,x              ; 4 10
            sta COLUP0                      ; 3 13
            sta COLUP1                      ; 3 16
            lda txt_line_ofs,x              ; 4 20
            sta txt_p0                      ; 3 23
            sta txt_p1                      ; 3 26
            sta txt_p2                      ; 3 29
            sta txt_p3                      ; 3 32
            sta txt_p5                      ; 3 35
            lda txt_line_dig,x              ; 4 39
            sta txt_p4                      ; 3 42
            SLEEP 6                         ; 6 48
            TEXT_TAIL 0
;; the text line: TEXT_ROWS rows, each TEXT_ROW_LINES lines
TXT_ROW_I       SET 0
    REPEAT TEXT_ROWS
TXT_LINE_I      SET 1
      REPEAT TEXT_ROW_LINES
            TEXT_HEAD
        IF TXT_LINE_I < TEXT_ROW_LINES
            TEXT_TAIL TXT_ROW_I
        ELSE
          IF TXT_ROW_I < TEXT_ROWS - 1
            TEXT_TAIL TXT_ROW_I + 1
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
    TEXT_KERNEL

; each column's table pages, set A's then set B's (_text_data.asm,
; scripts/text.py). A line's offset is its pointers' low byte: set A's
; columns start their pages, set B's 0-3 and 5 start theirs at
; TEXT_B_LOW, its column 4 at the start
    MAC TEXT_LOW_CHECK
      IF (TEXT_A_C0 | TEXT_A_C1 | TEXT_A_C2 | TEXT_A_C3 | TEXT_A_C4 | TEXT_A_C5 | TEXT_B_C4) & $ff
        ECHO "TEXT_A_C*, TEXT_B_C4: each must start a page (a line's offset is its pointers' low byte)"
        ERR
      ENDIF
      IF ((TEXT_B_C0 & TEXT_B_C1 & TEXT_B_C2 & TEXT_B_C3 & TEXT_B_C5) & $ff) != TEXT_B_LOW || ((TEXT_B_C0 | TEXT_B_C1 | TEXT_B_C2 | TEXT_B_C3 | TEXT_B_C5) & $ff) != TEXT_B_LOW
        ECHO "TEXT_B_C*: columns 0-3 and 5 must start at TEXT_B_LOW in their pages"
        ERR
      ENDIF
    ENDM
; pad to the next address whose low byte is {1}
    MAC TEXT_AT
      ds ({1} - .) & $ff, 0
    ENDM
TEXT_HI_0
    byte >TEXT_A_C0, >TEXT_B_C0
TEXT_HI_1
    byte >TEXT_A_C1, >TEXT_B_C1
TEXT_HI_2
    byte >TEXT_A_C2, >TEXT_B_C2
TEXT_HI_3
    byte >TEXT_A_C3, >TEXT_B_C3
TEXT_HI_4
    byte >TEXT_A_C4, >TEXT_B_C4
TEXT_HI_5
    byte >TEXT_A_C5, >TEXT_B_C5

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
            ldy #%001                       ; SHIFT n: set B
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
            cmp #TUTOR_BLANK                ; a blank line, no rows of its
            bne .text_tutor_shown           ; own: any, drawn black
            lda #0
            sta txt_line_col,x
.text_tutor_shown
            sta txt_line_ofs,x
            lda TUTOR_PAGE_C4,y
            sta txt_line_dig,x
            iny
            inx
            cpx #3
            bne .text_tutor_line
            ldy #%111                       ; all set B
            jmp text_vblank_end

; the text's tables, each in the page the layout gives it, with the rest
; of the bank in the room they leave (TEXT_LOW_CHECK):
;   page 4: the kernel's end, the code above, set B's column 0
;   page 5: the chrome's tail and its tables, set B's column 1
;   page 6: set B's column 4; pages 7-11: set A's columns 0-3 and 5
;   page 12: the bosses' names, set B's column 2; page 13: the lines'
;   indexes, set B's column 3; page 14: set B's column 5
;   page 15: set A's column 4, then the hotspots
    TEXT_AT TEXT_B_LOW
    TEXT_B_C0_TABLE

TEXT_GAP
    byte TEXT_GAP_1, TEXT_GAP_2, TEXT_GAP_3

    CHROME_TAIL text_chrome, text_resp, tank_chrome

    ; the tables the kernels index: each in one page
    IN_ONE_PAGE 32 + 8 + 3
    SHIP_TABLES TEXT_SHIP_GFX, TEXT_SHIP_COLOR, TEXT_RAIL_COLOR

    TEXT_AT TEXT_B_LOW
    TEXT_B_C1_TABLE
    TEXT_AT 0
    TEXT_B_C4_TABLE
    TEXT_AT 0
    TEXT_A_C0_TABLE
    TEXT_AT 0
    TEXT_A_C1_TABLE
    TEXT_AT 0
    TEXT_A_C2_TABLE
    TEXT_AT 0
    TEXT_A_C3_TABLE
    TEXT_AT 0
    TEXT_A_C5_TABLE

    TEXT_AT 0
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

    TEXT_AT TEXT_B_LOW
    TEXT_B_C2_TABLE

    TEXT_LINE_TABLES
    TEXT_AT TEXT_B_LOW
    TEXT_B_C3_TABLE
    TEXT_AT TEXT_B_LOW
    TEXT_B_C5_TABLE
    TEXT_AT 0
    TEXT_A_C4_TABLE
    TEXT_LOW_CHECK
