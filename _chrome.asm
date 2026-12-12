; The chrome: the part of a board screen below the board: the positioning
; lines, the tank in the sidebar, and the ship on its track. A bank that
; draws its own board screen (a transition, a text screen) puts CHROME_TAIL
; after its last line; the game bank's play screen jumps to bank 6's copy
; of the tank and track (TANK_TAIL with the beam's dots and the power rail)
; after its own positioning lines.
;
; The screen from the board's last line (176):
;   177-182  positioning, in score mode, black: the image (P1), the tank's
;            left wall (M0), the ship (P0)
;   183      the HMOVE line: the tank's top, TANK_COLOR from pixel 124
;   184-188  the tank's empty top (TANK_TOP_LINES with 183)
;   189-218  the image's top border row, then target rows 4..1
;   219-224  the track's setup line, top rail, ties, the first power line,
;            and on them the image's last row (target row 0): the fluid's
;            lowest line (224) is below the ship's middle
;   225-227  the second power line, ties, the bottom rail: the image's
;            bottom border (teal while any power is left)
;   228      the last line: in play, return power while the rail is lit
; The ship is on 219-226. The tank: a teal square with the shape's shadow
; below the waterline (tank_lines dry lines, counted down in hm_vars), the
; shape lit in IMAGE_DRY above; the left wall (M0, TANK_WALL_COLOR) from
; its top to the track. A line takes its colour but a row's last line (and
; the ties line, 223) shows the one above's.
;
; The sidebar on the bank's own lines is its business: black above the
; tank (SIDEBAR_COLOR).

; CHROME_TREAD tread: in vblank, the ship's tread frame * 8 (as the game
; bank picks it: player_x & 3) into RAM for CHROME_TAIL
  MAC CHROME_TREAD
            lda player_x                    ; the ship's treads, as bank 0 picks them
            and #3
            asl
            asl
            asl
            sta {1}
  ENDM

; CHROME_RESP label: the positioning routine CHROME_TAIL calls (A = x,
; X = object: 0 P0, 1 P1, 2 M0, 3 M1, 4 BL), as the game's resp_obj. Its
; loop must not cross a page (checked)
  MAC CHROME_RESP
{1}
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec
            sta WSYNC               ;-- --
.loop
            sbc #15                 ;2   2
            bcs .loop               ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23
            rts
    IF (.loop & $ff00) != ((. - 1) & $ff00)
        ECHO "CHROME_RESP: its loop crosses a page"
        ERR
    ENDIF
  ENDM

; CHROME_TAIL entry, resp, tank
;   entry: a label to jump (or fall) to after the bank's last board line's
;     code; that line's WSYNC is the first thing here
;   resp: the bank's CHROME_RESP
;   tank: a TANK_TAIL's label (bank 4's tank_chrome for the target image,
;     tank_pour for the pour's), jumped to at cycle 30 of the HMOVE line
; Ends at the game bank's far_footer, as a transition's screen does.
  MAC CHROME_TAIL
;; the line after: the positioning lines (as the game's draw_return), in
;; score mode with both halves black
{1}
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            sta COLUP0                      ; 3  8  the playfield's left half: black
            sta COLUP1                      ; 3 11  and its right
            lda #3                          ; 2 13
            sta CTRLPF                      ; 3 16  reflected, score mode: by cycle 22
            lda #0                          ; 2 18
            sta GRP0                        ; 3 21
            sta GRP1                        ; 3 24
            sta ENAM0                       ; 3 27
            sta ENAM1                       ; 3 30
            sta ENABL                       ; 3 33
            sta HMCLR                       ; 3 36
            SLEEP 23                        ;23 59  the tank's left wall (M0) and the
            sta RESM0                       ; 3 62  image (P1): fixed places, set
            sta RESP1                       ; 3 65  here, finished by the HMOVE
            lda #TANK_WALL_HM               ; 2 67
            sta HMM0                        ; 3 70
            lda #IMAGE_HM                   ; 2 72
            sta HMP1                        ; 3 75
            ldx #0                          ; the ship: its WSYNC is the next line's
            lda player_x
            jsr {2}
      REPEAT TANK_PAD_LINES
            sta WSYNC
      REPEND
            sta WSYNC                       ; the HMOVE line: the tank's top
            sta HMOVE                       ; 3  3
            ldx #NUM_COLUMNS                ; 2  5
      IF {3}_BANK == BANK_NUM
            SLEEP 22                        ;22 27
            jmp {3}                         ; 3 30
      ELSE
            JMP_LBL {3}                     ;25 30
      ENDIF
  ENDM

; TANK_TAIL image, gfx, color, rail, play, track: the tank and the track,
; from cycle 30 of the HMOVE line (183) after its HMOVE at cycle 3, with
; X = NUM_COLUMNS, GRP0, GRP1 and ENAM1 clear, P1 at the image, M0 at the
; tank's left wall, P0 at the ship.
;   image: the target image's 5 rows in zero page
;   gfx, color, rail: the bank's SHIP_TABLES; play: 1 for the game's screen
;   (the beam's dots, the power rail, return power), 0 for the chrome's
;   track: a label for its TANK_TRACK (a bank that draws its own tank, the
;   pour's kernel B, jumps there with TANK_TRACK's Y, X and hm_vars)
; The ship's tread frame * 8 goes to TANK_TREAD on the tank's third line.
; hm_vars to hm_vars+4 are its own from here (the kernels are done with
; them): the countdown (then W, the last row's first wet line), the row's
; cells (G), the first power line's cells and the second's (P1G, the
; border), and their colour (BC). Ends at the game bank's far_footer.
  MAC TANK_TAIL
            sta HMCLR                       ; 3 33  past the HMOVE's 24 cycles
            lda #0                          ; 2 35
            sta PF0                         ; 3 38  no playfield: COLUBK is the tank
            sta PF1                         ; 3 41
            sta PF2                         ; 3 44
            lda #$20                        ; 2 46  M0 4 clocks (P0 single)
            sta NUSIZ0                      ; 3 49
            lda #TANK_WALL_COLOR            ; 2 51
            sta COLUP0                      ; 3 54
            lda #2                          ; 2 56
            sta ENAM0                       ; 3 59  the left wall, to the track
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64  from pixel 124: the tank's top
            lda #7                          ; 2 66  the image: quad width
            sta NUSIZ1                      ; 3 69
            ldy #TANK_TOP_LINES - 1         ; 2 71

;; the tank's empty top: nothing in it but the beam's dots. Its first two
;; lines work out the numbers the track will want
.top_line                                   ;       Y = 5..1
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
      IF {5}
            tya                             ; 2  7  the dots: as the image's rows'
            clc                             ; 2  9  (y + 6 here: above them)
            adc image_dots                  ; 3 12
            adc #IMAGE_CELL_LINES           ; 2 14
            and #4                          ; 2 16
            lsr                             ; 2 18
            and beam_fire                   ; 3 21
            sta ENABL                       ; 3 24
      ELSE
            SLEEP 19                        ;19 24
      ENDIF
            cpy #TANK_TOP_LINES - 1         ; 2 26
            bne .top_2                      ; 2 28 (3 29)
            lda tank_lines                  ; 3 31  the first: the countdown, the
            sta hm_vars                     ; 3 34  border row's cells (blank), the
            lda #0                          ; 2 36  bottom border's
            sta hm_vars+1                   ; 3 39
            lda #IMAGE_BORDER               ; 2 41
            sta hm_vars+3                   ; 3 44
            SLEEP 13                        ;13 57
            jmp .top_tail                   ; 3 60
.top_2                                      ;   29
            cpy #TANK_TOP_LINES - 2         ; 2 31
            bne .top_3                      ; 2 33 (3 34)
            lda tank_lines                  ; 3 36  the second: the last row's cells
            cmp #IMAGE_LINES                ; 2 38  on the first power line, and its
            bcs .top_empty                  ; 2 40 (3 41)  and the border's colour
            lda {1}                         ; 3 43  any power left: wet, teal
            lsr                             ; 2 45  (bits 7-3: the image's 6-2)
            eor #IMAGE_BORDER               ; 2 47
            sta hm_vars+2                   ; 3 50
            lda #ENERGY_COLOR               ; 2 52
            sta hm_vars+4                   ; 3 55
            nop                             ; 2 57
            jmp .top_tail                   ; 3 60
.top_empty                                  ;   41  empty: dry, grey
            lda {1}                         ; 3 44
            lsr                             ; 2 46
            sta hm_vars+2                   ; 3 49
            lda #IMAGE_DRY                  ; 2 51
            sta hm_vars+4                   ; 3 54
            SLEEP 3                         ; 3 57
            jmp .top_tail                   ; 3 60
.top_3                                      ;   34
            cpy #TANK_TOP_LINES - 3         ; 2 36
            bne .top_idle                   ; 2 38 (3 39)
            lda player_x                    ; 3 41  the third: the ship's treads
            and #3                          ; 2 43
            asl                             ; 2 45
            asl                             ; 2 47
            asl                             ; 2 49
            sta TANK_TREAD                  ; 3 52
            SLEEP 5                         ; 5 57
            jmp .top_tail                   ; 3 60
.top_idle                                   ;   39
            SLEEP 21                        ;21 60
.top_tail
            lda #TANK_COLOR                 ; 2 62
            sta COLUBK                      ; 3 65  (the wall covers 124-127)
            dey                             ; 2 67
            bne .top_line                   ; 3 70
            ldy #IMAGE_CELL_LINES           ; 2 71

;; the image: its top border row, then target rows 4..1. The last row (0)
;; is on the track (TANK_TRACK). A row's last line sets up the next.
.img_line                                   ;       Y = 6..2
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
      IF {5}
            tya                             ; 2  7  the beam's dots: (row * 6 + y
            clc                             ; 2  9  - frame) & 4, rising a line
            adc image_dots                  ; 3 12  a frame
            and #4                          ; 2 14
            lsr                             ; 2 16
            and beam_fire                   ; 3 19
            sta ENABL                       ; 3 22  the beam from pixel 40: cycle 36
      ELSE
            SLEEP 17                        ;17 22
      ENDIF
            lda hm_vars+1                   ; 3 25
            dec hm_vars                     ; 5 30  the tank: negative once wet
            bit hm_vars                     ; 3 33
            bpl .img_dry                    ; 2 35 (3 36)
            eor #IMAGE_BORDER               ; 2 37  wet: the shadow
            sta GRP1                        ; 3 40  image from pixel 128: cycle 65
            lda #ENERGY_COLOR               ; 2 42
            bne .img_color                  ; 3 45  always
.img_dry
            sta GRP1                        ; 3 39  dry: lit
            lda #IMAGE_DRY                  ; 2 41
            SLEEP 4                         ; 4 45
.img_color
            sta COLUP1                      ; 3 48
            SLEEP 11                        ;11 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            dey                             ; 2 66
            cpy #1                          ; 2 68
            bne .img_line                   ; 3 71
            sta WSYNC                       ;       Y = 1: the row's last line
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
      IF {5}
            lda image_dots                  ; 3  8
            clc                             ; 2 10
            adc #1                          ; 2 12
            and #4                          ; 2 14
            lsr                             ; 2 16
            and beam_fire                   ; 3 19
            sta ENABL                       ; 3 22
            lda image_dots                  ; 3 25  the next row's dots
            sec                             ; 2 27
            sbc #IMAGE_CELL_LINES           ; 2 29
            sta image_dots                  ; 3 32
      ELSE
            SLEEP 27                        ;27 32
      ENDIF
            dex                             ; 2 34
            beq .img_done                   ; 2 36 (3 37)
            lda {1},x                       ; 4 40  the next row's cells: the shape's
            lsr                             ; 2 42  bits 7-3, the image's 6-2
            sta hm_vars+1                   ; 3 45
            ldy #IMAGE_CELL_LINES           ; 2 47
            dec hm_vars                     ; 5 52  (this line keeps the line above's colour)
            SLEEP 7                         ; 7 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            jmp .img_line                   ; 3 67
.img_done                                   ;   37  (218: row 1's last line)
            lda {1}                         ; 3 40  G: the last row's cells
            lsr                             ; 2 42
            sta hm_vars+1                   ; 3 45
            dec hm_vars                     ; 5 50  (this line counts too)
            lda hm_vars                     ; 3 53  W: the last row's dry lines, 0
            bpl .img_w                      ; 2 55 (3 56)  if it is all wet
            lda #0                          ; 2 57
.img_w
            sta hm_vars                     ; 3 59-60
            lda #TANK_COLOR                 ; 2 61-62
            sta COLUBK                      ; 3 64-65  (the wall covers 124-127)
{6}                                         ;       (a bank's own tank jumps here)
            ldy TANK_TREAD                  ; 3 67-68  the ship's treads
            ldx #0                          ; 2 69-70
            TANK_TRACK {2}, {3}, {4}, {5}
  ENDM

; TANK_TRACK gfx, color, rail, play: the ship on its track, 9 lines from the
; setup line (219), with the image's last row on its first six and the
; image's bottom border on the last three; then the last line (228). With
; Y = the ship's tread frame * 8, X = 0, and hm_vars to hm_vars+4 as
; TANK_TAIL leaves them (W, G, P1G, the border's cells, their colour). X
; counts the lines, the ship's line (0-7) and the last row's line (0-5).
; Ends at the game bank's far_footer.
  MAC TANK_TRACK
            sta WSYNC                       ;       the setup line (219)
            stx COLUBK                      ; 3  3  no sidebar on the track
            lda {1},y                       ; 4  7  the ship: line 0
            sta GRP0                        ; 3 10  (from pixel 5: cycle 24)
            lda {2}                         ; 4 14
            sta COLUP0                      ; 3 17
            iny                             ; 2 19
            lda hm_vars+1                   ; 3 22  the last row: line 0 wet if
            cpx hm_vars                     ; 3 25  0 >= W
            bcc .setup_dry                  ; 2 27 (3 28)
            eor #IMAGE_BORDER               ; 2 29
            sta GRP1                        ; 3 32
            lda #ENERGY_COLOR               ; 2 34
            bne .setup_color                ; 3 37  always
.setup_dry
            sta GRP1                        ; 3 31
            lda #IMAGE_DRY                  ; 2 33
            nop                             ; 2 35
            nop                             ; 2 37
.setup_color
            sta COLUP1                      ; 3 40  before the image: cycle 65
            stx ENABL                       ; 3 43  the beam ends at the ship
            stx ENAM0                       ; 3 46  the wall ends at the track
            stx COLUPF                      ; 3 49  black: the rail is set up below
            lda #1                          ; 2 51  rails and ties reflect
            sta CTRLPF                      ; 3 54
            lda #$c0                        ; 2 56
            sta PF0                         ; 3 59
            lda #$ff                        ; 2 61
            sta PF1                         ; 3 64
            sta PF2                         ; 3 67
            inx                             ; 2 69
.rail_loop                                  ;       X = 1-3: the top rail (220-222)
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7
            lda {2},x                       ; 4 11
            sta COLUP0                      ; 3 14
            lda {3}-1,x                     ; 4 18
            sta COLUPF                      ; 3 21  PF0 starts at cycle 22.6
            lda hm_vars+1                   ; 3 24  the last row: line X wet if
            cpx hm_vars                     ; 3 27  X >= W
            bcc .rail_dry                   ; 2 29 (3 30)
            eor #IMAGE_BORDER               ; 2 31
            sta GRP1                        ; 3 34
            lda #ENERGY_COLOR               ; 2 36
            bne .rail_color                 ; 3 39  always
.rail_dry
            sta GRP1                        ; 3 33
            lda #IMAGE_DRY                  ; 2 35
            nop                             ; 2 37
            nop                             ; 2 39
.rail_color
            sta COLUP1                      ; 3 42
            iny                             ; 2 44
            inx                             ; 2 46
            cpx #4                          ; 2 48
            bne .rail_loop                  ; 3 51
            sta WSYNC                       ;       X = 4: ties (223); the image keeps line 3's
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7
            lda #SHIP_COLOR_4               ; 2  9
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
            lda #0                          ; 2 49  (no tie under the tank:
            sta PF2                         ; 3 52  right PF2, 49-65; a dry row shows it)
            iny                             ; 2 54
            inx                             ; 2 56
            lda #0                          ; 2 58
            sta PF0                         ; 3 61  the power lines' left PF0 (right PF0 ends at 54)
      IF {4}
            lda power_level                 ; 3 64
            ora rail_hue                    ; 3 67  ENERGY_HUE, or a turn's flash
            sta COLUPF                      ; 3 70  past the ties' last pixel (67)
.power_loop                                 ;       X = 5, 6: the power rail (224-225)
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7
            lda {2},x                       ; 4 11
            sta COLUP0                      ; 3 14
            lda power_pf+0                  ; 3 17
            sta PF1                         ; 3 20  left PF1: by 28
            lda power_pf+1                  ; 3 23
            sta PF2                         ; 3 26  left PF2: by 38
            lda power_pf+2                  ; 3 29
            sta PF0                         ; 3 32  right PF0: 28-49
            lda hm_vars+2-5,x               ; 4 36  the last row's line 5 (P1G),
            sta GRP1                        ; 3 39  then the bottom border
            lda power_pf+3                  ; 3 42
            sta PF1                         ; 3 45  right PF1: 39-54
            lda hm_vars+4                   ; 3 48  their colour
            sta COLUP1                      ; 3 51  before the image: cycle 65
            lda power_pf+4                  ; 3 54
            sta PF2                         ; 3 57  right PF2: 49-65
            lda #0                          ; 2 59
            sta PF0                         ; 3 62  left PF0 dark again (right PF0 ends at 54)
            iny                             ; 2 64
            inx                             ; 2 66
            cpx #7                          ; 2 68
            bne .power_loop                 ; 3 71
      ELSE
.power_loop                                 ;       X = 5, 6: the power rail, empty
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7
            lda {2},x                       ; 4 11
            sta COLUP0                      ; 3 14
            lda #0                          ; 2 16
            sta PF1                         ; 3 19  left PF1: by 28
            sta PF2                         ; 3 22  left PF2: by 38
            lda hm_vars+2-5,x               ; 4 26  the last row's line 5 (P1G),
            sta GRP1                        ; 3 29  then the bottom border
            lda hm_vars+4                   ; 3 32
            sta COLUP1                      ; 3 35
            iny                             ; 2 37
            inx                             ; 2 39
            cpx #7                          ; 2 41
            bne .power_loop                 ; 3 44
      ENDIF
            sta WSYNC                       ;       X = 7: ties, reflected (226)
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7
            lda #SHIP_COLOR_7               ; 2  9
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #1                          ; 2 19
            sta CTRLPF                      ; 3 22
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            sta WSYNC                       ;       X = 8: the bottom rail (227), no ship
            lda #0                          ; 2  2
            sta GRP0                        ; 3  5
            SLEEP 7                         ; 7 12
            lda #$02                        ; 2 14
            sta COLUPF                      ; 3 17
            lda #$c0                        ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$ff                        ; 2 24
            sta PF1                         ; 3 27
            sta PF2                         ; 3 30
            ldx #0                          ; 2 32  the last line: in play, return
      IF {4}
            lda power_level                 ; 3 35  power across the screen while the
            beq .return                     ; 2 37  rail is lit, in its colour
            ora rail_hue                    ; 3 40
            tax                             ; 2 42
.return
      ENDIF
            sta WSYNC                       ;       the last line (228)
            stx COLUBK                      ; 3  3
            lda #0                          ; 2  5
            sta GRP0                        ; 3  8
            sta GRP1                        ; 3 11
            sta PF0                         ; 3 14
            sta PF1                         ; 3 17
            sta PF2                         ; 3 20
            JMP_LBL far_footer
  ENDM
