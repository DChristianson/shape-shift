; The chrome: the part of a board screen below the board: the positioning
; lines, the tank in the sidebar, and the ship on its track. A bank that
; draws its own board screen (a transition, a text screen) puts CHROME_TAIL
; after its last line; the game bank's play screen jumps to bank 6's copy
; of the tank and track (TANK_TAIL with the beam's dots and the power rail)
; after its own positioning lines.
;
; The screen from the board's last line (176):
;   177-182  positioning, black: the image (P1), the tank's
;            left wall (M0), the ship (P0)
;   183      the HMOVE line: the tank's top, TANK_COLOR from pixel 124
;   184-188  the tank's empty top (TANK_TOP_LINES with 183)
;   189-218  the image's top border row, then target rows 4..1
;   219-221  the top rail (3 greys): the image's last row, lines 0-2
;   222-224  the power rail, through the ship's middle: line 3 (3 times)
;   225      the bottom rail: line 5, the tank's lowest level (always wet:
;            empty is all dry above it)
;   226-227  the bottom rail: the image's bottom border
;   228      the last line, black
; The ship is on 219-226 (TANK_TRACK has the line map). The tank: a teal
; square with the shape's shadow below the waterline (tank_lines dry lines,
; counted down in hm_vars), the shape lit in IMAGE_DRY above, TANK_COLOR in
; its clear cells; the left wall (M0, TANK_WALL_COLOR) from its top to the
; track. A line takes its colour but a row's last line (and the power
; rail's second and third) shows the one above's.
;
; The sidebar on the bank's own lines is its business: black above the
; tank.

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
;; the line after: the positioning lines (as the game's draw_return), the
;; players black. No playfield here (a pour's kernel A leaves the sidebar's
;; on, in COLUPF black: the tank's first line clears it)
{1}
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUP0                      ; 3  5
            sta COLUP1                      ; 3  8
            SLEEP 10                        ;10 18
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

; TANK_TAIL image, gfx, play, track: the tank (lines 183-218), then its
; TANK_TRACK (219-228).
;   image: the target image's 5 rows in zero page
;   gfx: the bank's ship graphics (SHIP_TABLES)
;   play: 1 for the game's screen (the beam's dots, the power rail's
;     colour), 0 for the chrome's
;   track: a label at its TANK_TRACK's entry (the pour's kernel B, which
;     draws its own tank, jumps there at its cycle 66 with hm_vars set)
; Entry: cycle 30 of the HMOVE line (183), after its HMOVE at cycle 3, with
; X = NUM_COLUMNS, GRP0, GRP1 and ENAM1 clear, P1 at the image, M0 at the
; tank's left wall, P0 at the ship.
;
;   line     what
;   183-188  the tank's empty top (TANK_TOP_LINES): the beam's dots. Its
;            first lines work out the track's numbers, the third puts the
;            ship's tread frame * 8 in TANK_TREAD
;   189-218  the image: its top border row, then the target's rows 4 to 1,
;            6 lines each, wet (teal, the shape dark) below the waterline
;
; hm_vars to hm_vars+4 are its own from here (the kernels are done with
; them): the countdown (W on the track), the row's cells, then the track's:
; line 5's cells (wet), and line 0's cells and colour.
  MAC TANK_TAIL
            sta HMCLR                       ; 3 33  past the HMOVE's 24 cycles
            lda #0                          ; 2 35
            sta PF0                         ; 3 38  no playfield: COLUBK is the tank
            sta PF1                         ; 3 41
            sta PF2                         ; 3 44
            lda #$22                        ; 2 46  M0 4 clocks - med space (P0 single)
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

;; the tank's empty top: nothing in it but the beam's dots. Its first lines
;; work out the numbers the track will want
.top_line                                   ;       Y = 5..1
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
      IF {3}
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
            lda {1}                         ; 3 31  the first: the last row's cells
            lsr                             ; 2 33  (bits 7-3: the image's 6-2), dry
            sta hm_vars+3                   ; 3 36
            eor #IMAGE_BORDER               ; 2 38  and wet, for line 5: the lowest
            sta hm_vars+2                   ; 3 41  level, always wet
            lda tank_lines                  ; 3 44  the countdown, the border row's
            sta hm_vars                     ; 3 47  cells (blank)
            lda #0                          ; 2 49
            sta hm_vars+1                   ; 3 52
            SLEEP 5                         ; 5 57
            jmp .top_tail                   ; 3 60
.top_2                                      ;   29
            cpy #TANK_TOP_LINES - 2         ; 2 31
            bne .top_3                      ; 2 33 (3 34)
            lda tank_lines                  ; 3 36  the second: line 0 wet if
            cmp #IMAGE_LINES - IMAGE_CELL_LINES + 1 ; 2 38  W (tank_lines - 30) <= 0
            bcs .top_dry                    ; 2 40 (3 41)
            lda hm_vars+2                   ; 3 43
            sta hm_vars+3                   ; 3 46
            lda #ENERGY_COLOR               ; 2 48
            bne .top_color                  ; 3 51  always
.top_dry
            lda #IMAGE_DRY                  ; 2 43
            SLEEP 8                         ; 8 51
.top_color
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
      IF {3}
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
      IF {3}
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
            dec hm_vars                     ; 5 37  (this line keeps the line above's colour)
            dex                             ; 2 39
            beq .img_done                   ; 2 41 (3 42)
            lda {1},x                       ; 4 45  the next row's cells: the shape's
            lsr                             ; 2 47  bits 7-3, the image's 6-2
            sta hm_vars+1                   ; 3 50
            ldy #IMAGE_CELL_LINES           ; 2 52
            SLEEP 7                         ; 7 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            jmp .img_line                   ; 3 67
.img_done                                   ;   42  (218: row 1's last line)
            SLEEP 17                        ;17 59  hm_vars: W, the last row's dry lines
            lda #TANK_COLOR                 ; 2 61  (negative: all wet)
            sta COLUBK                      ; 3 64  (the wall covers 124-127)
{4}                                         ;       (a bank's own tank jumps here)
            lda #SHIP_ROW_0                 ; 2 66  TANK_TRACK's entry
            ldx #0                          ; 2 68
            ldy #$ff                        ; 2 70
            TANK_TRACK {2}, {3}
  ENDM

; TANK_TRACK gfx, play: the ship on its track (lines 219-227) and a black
; last line (228). Ends at the game bank's far_footer.
;
;   line  playfield                   ship (P0)    image (P1, from pixel 127)
;   219   top rail     RAIL_COLOR_0   row 0        last row, line 0
;   220   top rail     RAIL_COLOR_1   row 1        line 1
;   221   top rail     RAIL_COLOR_2   row 2        line 2
;   222   power rail                  row 3        line 3
;   223   power rail                  row 4        (line 3)
;   224   power rail                  row 5        (line 3)
;   225   bottom rail  RAIL_COLOR_2   row 6        line 5: always wet
;   226   bottom rail  RAIL_COLOR_1   row 7        bottom border
;   227   bottom rail  RAIL_COLOR_0                (bottom border)
;   228   black
;
; COLUBK stays TANK_COLOR, showing in the image's clear cells (and its
; right column, 155-158): the rails cover the rest, their PF2 cut to
; $80 (156-159 only) as the image passes. The power rail's lines are black
; to pixel 124 under power_pf (its right PF2 $80), in the rail's colour
; (play: power_level | rail_hue, its ends always lit; the chrome: black).
;
; Entry: the WSYNC that starts line 219 is the first thing here, with
;   A = SHIP_ROW_0, X = 0, Y = $ff (line 219 has no time to load them), and
;   hm_vars as TANK_TAIL leaves them: W (the last row's line k is wet when
;   k >= W), line 5's cells (wet), line 0's cells and colour.
; On 219-222 each line's image comes from hm_vars+3 and +4; from 220 W
; counts down a line, and where it reaches 0 is the waterline: from there
; they are the wet ones.
;
; Each line's deadlines, in cycles: COLUBK and the left PF0 by 22 (pixel 0),
; GRP0/COLUP0 by 24 (the ship from pixel 5), the left PF1 by 28, the left
; PF2 by 38, the right half's PF0/PF1/PF2 after their left copies (28, 39,
; 50), GRP1/COLUP1 by 65 (pixel IMAGE_X, 127), the wall (M0) off by 64.
  MAC TANK_TRACK
;; 219: the top rail's first line. The tank ends: the beam (it ends at the
;; ship) and the wall off, the ship single, the playfield not reflected
            sta WSYNC
            sta GRP0                        ; 3  3  row 0 (the same in every frame)
            stx ENABL                       ; 3  6
            lda #SHIP_COLOR_0               ; 2  8
            sta COLUP0                      ; 3 11
            lda #RAIL_COLOR_0               ; 2 13
            sta COLUPF                      ; 3 16
            sty PF0                         ; 3 19
            sty PF1                         ; 3 22
            sty PF2                         ; 3 25
            stx NUSIZ0                      ; 3 28  (the walls' $22 would draw it twice)
            stx CTRLPF                      ; 3 31
            stx ENAM0                       ; 3 34
            lda hm_vars+3                   ; 3 37
            sta GRP1                        ; 3 40  line 0
            lda hm_vars+4                   ; 3 43
            sta COLUP1                      ; 3 46
            ldy TANK_TREAD                  ; 3 49  the ship's rows: {1}+k,y
            lda #$80                        ; 2 51
            sta PF2                         ; 3 54  right PF2: 156-159
            lda #TANK_COLOR                 ; 2 56  (the pour's kernel B draws its
            sta COLUBK                      ; 3 59  tank in COLUPF: COLUBK black)

;; 220: the top rail's second line
            sta WSYNC
            lda {1}+1,y                     ; 4  4
            sta GRP0                        ; 3  7  row 1
            lda #SHIP_COLOR_1               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_1               ; 2 14
            sta COLUPF                      ; 3 17
            lda #$ff                        ; 2 19
            sta PF2                         ; 3 22
            dec hm_vars                     ; 5 27  line 1 the waterline?
            bne .dry_1                      ; 2 29 (3 30)
            lda hm_vars+2                   ; 3 32
            sta hm_vars+3                   ; 3 35
            lda #ENERGY_COLOR               ; 2 37
            sta hm_vars+4                   ; 3 40
.dry_1                                      ;   30-40
            lda hm_vars+3                   ; 3 33-43
            sta GRP1                        ; 3 36-46  line 1
            lda hm_vars+4                   ; 3 39-49
            sta COLUP1                      ; 3 42-52
            SLEEP 3                         ; 3 45-55
            lda #$80                        ; 2 47-57
            sta PF2                         ; 3 50-60
            dec hm_vars                     ; 5 55-65  line 2 the waterline? (one
            bne .dry_2                      ; 2 57 (3 58-68)  line at most is)
            lda hm_vars+2                   ; 3 60
            sta hm_vars+3                   ; 3 63
            lda #ENERGY_COLOR               ; 2 65
            sta hm_vars+4                   ; 3 68
.dry_2

;; 221: the top rail's third line; the power rail's colour, for 222
            sta WSYNC
            lda {1}+2,y                     ; 4  4
            sta GRP0                        ; 3  7  row 2
            lda #SHIP_COLOR_2               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_2               ; 2 14
            sta COLUPF                      ; 3 17
            lda #$ff                        ; 2 19
            sta PF2                         ; 3 22
            lda hm_vars+3                   ; 3 25
            sta GRP1                        ; 3 28  line 2
            lda hm_vars+4                   ; 3 31
            sta COLUP1                      ; 3 34
      IF {2}
            lda power_level                 ; 3 37  X: the rail's colour
            ora rail_hue                    ; 3 40  (ENERGY_HUE, or a turn's flash)
            tax                             ; 2 42
      ELSE
            SLEEP 8                         ; 8 42  (X = 0: black)
      ENDIF
            SLEEP 3                         ; 3 45
            lda #$80                        ; 2 47
            sta PF2                         ; 3 50
            dec hm_vars                     ; 5 55  line 3 the waterline?
            bne .dry_3                      ; 2 57 (3 58)
            lda hm_vars+2                   ; 3 60
            sta hm_vars+3                   ; 3 63
            lda #ENERGY_COLOR               ; 2 65
            sta hm_vars+4                   ; 3 68
.dry_3
            lda {1}+3,y                     ; 4 72  (222 has no time for it)

      IF SHIP_COLOR_3 != SHIP_COLOR_2
            ECHO "TANK_TRACK: row 3 keeps the colour of the row above"
            ERR
      ENDIF

;; 222: the power rail's first line. Not reflected: the left half, then the
;; right as the left's copy passes
            sta WSYNC
            sta GRP0                        ; 3  3  row 3
            stx COLUPF                      ; 3  6
            lda #0                          ; 2  8
            sta COLUBK                      ; 3 11
            lda #$f0                        ; 2 13
            sta PF0                         ; 3 16  the left PF0: the rail's end
            lda power_pf+0                  ; 3 19
            sta PF1                         ; 3 22
            lda power_pf+1                  ; 3 25
            sta PF2                         ; 3 28
            lda power_pf+2                  ; 3 31
            sta PF0                         ; 3 34  right PF0 (after 28)
            lda hm_vars+3                   ; 3 37
            sta GRP1                        ; 3 40  line 3, to 224
            lda power_pf+3                  ; 3 43
            sta PF1                         ; 3 46  right PF1 (after 39)
            lda hm_vars+4                   ; 3 49
            sta COLUP1                      ; 3 52
            lda #$80                        ; 2 54
            sta PF2                         ; 3 57  right PF2 (after 50): the rail's end
            lda #TANK_COLOR                 ; 2 59
            SLEEP 2                         ; 2 61
            sta COLUBK                      ; 3 64  (the rail's end covers 124-127)
            lda {1}+4,y                     ; 4 68

;; 223: the power rail's second line; the image keeps line 3
            sta WSYNC
            sta GRP0                        ; 3  3  row 4: the treads
            lda #SHIP_COLOR_4               ; 2  5
            sta COLUP0                      ; 3  8
            lda #0                          ; 2 10
            sta COLUBK                      ; 3 13
            lda #$f0                        ; 2 15
            sta PF0                         ; 3 18
            lda power_pf+0                  ; 3 21
            sta PF1                         ; 3 24
            lda power_pf+1                  ; 3 27
            sta PF2                         ; 3 30
            lda power_pf+2                  ; 3 33
            sta PF0                         ; 3 36
            lda power_pf+3                  ; 3 39
            sta PF1                         ; 3 42
            SLEEP 6                         ; 6 48
            lda #$80                        ; 2 50
            sta PF2                         ; 3 53
            SLEEP 6                         ; 6 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            lda {1}+5,y                     ; 4 68

;; 224: the power rail's third line; the image keeps line 3
            sta WSYNC
            sta GRP0                        ; 3  3  row 5
            lda #SHIP_COLOR_5               ; 2  5
            sta COLUP0                      ; 3  8
            lda #0                          ; 2 10
            sta COLUBK                      ; 3 13
            lda #$f0                        ; 2 15
            sta PF0                         ; 3 18
            lda power_pf+0                  ; 3 21
            sta PF1                         ; 3 24
            lda power_pf+1                  ; 3 27
            sta PF2                         ; 3 30
            lda power_pf+2                  ; 3 33
            sta PF0                         ; 3 36
            lda power_pf+3                  ; 3 39
            sta PF1                         ; 3 42
            SLEEP 6                         ; 6 48
            lda #$80                        ; 2 50
            sta PF2                         ; 3 53
            SLEEP 6                         ; 6 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            lda {1}+6,y                     ; 4 68

;; 225: the bottom rail's first line; the image's line 5, the tank's lowest
;; level: always wet
      IF SHIP_COLOR_6 != SHIP_COLOR_5
            ECHO "TANK_TRACK: row 6 keeps the colour of the row above"
            ERR
      ENDIF
            sta WSYNC
            sta GRP0                        ; 3  3  row 6
            lda #RAIL_COLOR_2               ; 2  5
            sta COLUPF                      ; 3  8
            lda #$ff                        ; 2 10
            sta PF0                         ; 3 13
            sta PF1                         ; 3 16
            sta PF2                         ; 3 19
            lda hm_vars+2                   ; 3 22
            sta GRP1                        ; 3 25  line 5
            lda #ENERGY_COLOR               ; 2 27
            sta COLUP1                      ; 3 30
            lda {1}+7,y                     ; 4 34  row 7, for 226
            tax                             ; 2 36
            SLEEP 9                         ; 9 45
            lda #$80                        ; 2 47
            sta PF2                         ; 3 50

;; 226: the bottom rail; the image's bottom border
            sta WSYNC
            stx GRP0                        ; 3  3  row 7
            lda #SHIP_COLOR_7               ; 2  5
            sta COLUP0                      ; 3  8
            lda #RAIL_COLOR_1               ; 2 10
            sta COLUPF                      ; 3 13
            lda #$ff                        ; 2 15
            sta PF2                         ; 3 18
            lda #IMAGE_BORDER               ; 2 20
            sta GRP1                        ; 3 23  to 227
            SLEEP 22                        ;22 45
            lda #$80                        ; 2 47
            sta PF2                         ; 3 50

;; 227: the bottom rail's last line, no ship
            sta WSYNC
            lda #0                          ; 2  2
            sta GRP0                        ; 3  5
            lda #RAIL_COLOR_0               ; 2  7
            sta COLUPF                      ; 3 10
            lda #$ff                        ; 2 12
            sta PF2                         ; 3 15
            SLEEP 30                        ;30 45
            lda #$80                        ; 2 47
            sta PF2                         ; 3 50

;; 228: the last line, black
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
            sta GRP1                        ; 3  8
            sta PF0                         ; 3 11
            sta PF1                         ; 3 14
            sta PF2                         ; 3 17
            JMP_LBL far_footer
  ENDM
