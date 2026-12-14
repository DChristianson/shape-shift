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
;   222-223  the power rail, through the ship's middle: line 3 (twice)
;   224      the bottom rail: line 5, the fluid's lowest line (below the
;            ship's middle)
;   225-227  the bottom rail: the image's bottom border (teal while any
;            power is left)
;   228      the last line: in play, return power while the rail is lit
; The ship is on 219-226 (TANK_TRACK has the line map). The tank: a teal
; square with the shape's shadow below the waterline (tank_lines dry lines,
; counted down in hm_vars), the shape lit in IMAGE_DRY above; the left wall
; (M0, TANK_WALL_COLOR) from its top to the track. A line takes its colour
; but a row's last line (and the power rail's second, 223) shows the one
; above's.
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
;   play: 1 for the game's screen (the beam's dots, the power rail, return
;     power), 0 for the chrome's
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
; them): the countdown (then W, the last row's dry lines), the row's cells
; (G), line 5's cells (P1G), the bottom border's, and their colour.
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
{4}                                         ;       (a bank's own tank jumps here)
            lda #SHIP_ROW_0                 ; 2 66-67  TANK_TRACK's entry
            ldx #0                          ; 2 68-69
            ldy #$ff                        ; 2 70-71
            TANK_TRACK {2}, {3}
  ENDM

; TANK_TRACK gfx, play: the ship on its track (lines 219-227) and the
; return-power line (228). Ends at the game bank's far_footer.
;
;   line  playfield                 ship (P0)     image (P1, from pixel 128)
;   219   top rail     RAIL_COLOR_0  row 0         last row, line 0
;   220   top rail     RAIL_COLOR_1  row 1         last row, line 1
;   221   top rail     RAIL_COLOR_2  row 2         last row, line 2
;   222   power rail                 row 3         last row, line 3
;   223   power rail                 row 4 treads  (line 3 again)
;   224   bottom rail  RAIL_COLOR_2  row 5         last row, line 5 (P1G)
;   225   bottom rail  RAIL_COLOR_1  row 6         bottom border
;   226   bottom rail  RAIL_COLOR_0  row 7         bottom border
;   227   bottom rail  RAIL_COLOR_0                bottom border
;   228   return power (play, while the rail is lit), else black
;
; The rails are the playfield reflected; the power rail is power_pf, not
; reflected (black, empty, in the chrome: play = 0).
;
; Entry: the WSYNC that starts line 219 is the first thing here, with
;   A = SHIP_ROW_0, X = 0, Y = $ff (line 219 has no time to load them), and
;   hm_vars as TANK_TAIL leaves them: W (the last row's dry lines: line k is
;   wet when k >= W), G (its cells), P1G (line 5's cells), the border's
;   cells, and their colour. gfx: the bank's ship graphics (SHIP_TABLES).
;
; Each line's deadlines, in cycles: COLUBK and the left PF0 by 22 (pixel 0),
; GRP0/COLUP0 by 24 (the ship from pixel 5), the left PF0's lit pixels by 25
; (pixel 8), the left PF1 by 28, the left PF2 by 38, the right half (CTRLPF,
; and an unreflected line's right PF0/PF1/PF2 after their left copies) from
; 49, GRP1/COLUP1 by 65 (pixel 128), the walls (M0) off by 64 (pixel 124).
  MAC TANK_TRACK
;; 219: the top rail's first line. The tank ends: the background black, the
;; beam (it ends at the ship) and the walls off
            sta WSYNC
            stx COLUBK                      ; 3  3
            sta GRP0                        ; 3  6  row 0 (the same in every frame)
            stx ENABL                       ; 3  9
            lda #SHIP_COLOR_0               ; 2 11
            sta COLUP0                      ; 3 14
            lda #RAIL_COLOR_0               ; 2 16
            sta COLUPF                      ; 3 19
            lda #$c0                        ; 2 21
            sta PF0                         ; 3 24  pixels 8-15
            sty PF1                         ; 3 27
            sty PF2                         ; 3 30
            lda #1                          ; 2 32  reflected (the ball 1 clock)
            sta CTRLPF                      ; 3 35
            ldy TANK_TREAD                  ; 3 38  the ship's rows: its tread frame
            lda hm_vars                     ; 3 41  line 0 wet if W = 0
            bne .dry_0                      ; 2 43 (3 44)
            lda hm_vars+1                   ; 3 46
            eor #IMAGE_BORDER               ; 2 48  wet: the shape's cells dark
            sta GRP1                        ; 3 51
            lda #ENERGY_COLOR               ; 2 53
            bne .color_0                    ; 3 56  always
.dry_0
            lda hm_vars+1                   ; 3 47
            sta GRP1                        ; 3 50
            lda #IMAGE_DRY                  ; 2 52
.color_0
            sta COLUP1                      ; 3 55-59
            stx ENAM0                       ; 3 58-62
            iny                             ; 2 60-64

;; 220: the top rail's second line; in play, the power rail's colour for 222
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 1
            lda #SHIP_COLOR_1               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_1               ; 2 14
            sta COLUPF                      ; 3 17
            iny                             ; 2 19
            lda hm_vars                     ; 3 22  line 1 wet if W < 2
            cmp #2                          ; 2 24
            bcs .dry_1                      ; 2 26 (3 27)
            lda hm_vars+1                   ; 3 29
            eor #IMAGE_BORDER               ; 2 31
            sta GRP1                        ; 3 34
            lda #ENERGY_COLOR               ; 2 36
            bne .color_1                    ; 3 39  always
.dry_1
            lda hm_vars+1                   ; 3 30
            sta GRP1                        ; 3 33
            lda #IMAGE_DRY                  ; 2 35
.color_1
            sta COLUP1                      ; 3 38-42
      IF {2}
            lda power_level                 ; 3 41-45  X: the power rail's colour
            ora rail_hue                    ; 3 44-48  (ENERGY_HUE, or a turn's flash)
            tax                             ; 2 46-50
      ENDIF

;; 221: the top rail's third line. Line 3's image now, into G and W (free
;; after this line), for the power line, which has no time to work it out
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 2
            lda #SHIP_COLOR_2               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_2               ; 2 14
            sta COLUPF                      ; 3 17
            iny                             ; 2 19
            lda hm_vars                     ; 3 22  line 2 wet if W < 3
            cmp #3                          ; 2 24
            bcs .dry_2                      ; 2 26 (3 27)
            lda hm_vars+1                   ; 3 29
            eor #IMAGE_BORDER               ; 2 31
            sta GRP1                        ; 3 34
            lda #ENERGY_COLOR               ; 2 36
            bne .color_2                    ; 3 39  always
.dry_2
            lda hm_vars+1                   ; 3 30
            sta GRP1                        ; 3 33
            lda #IMAGE_DRY                  ; 2 35
.color_2
            sta COLUP1                      ; 3 38-42
            lda hm_vars                     ; 3 41-45  line 3 wet if W < 4: its
            cmp #4                          ; 2 43-47  cells to G, colour to W
            bcs .dry_3                      ; 2 45-49 (3 46-50)
            lda hm_vars+1                   ; 3 48-52
            eor #IMAGE_BORDER               ; 2 50-54
            sta hm_vars+1                   ; 3 53-57
            lda #ENERGY_COLOR               ; 2 55-59
            bne .color_3                    ; 3 58-62  always
.dry_3
            lda #IMAGE_DRY                  ; 2 48-52  (G as it is)
.color_3
            sta hm_vars                     ; 3 51-65
      IF SHIP_COLOR_3 != SHIP_COLOR_2 || SHIP_COLOR_6 != SHIP_COLOR_5
            ECHO "TANK_TRACK: rows 3 and 6 keep the colour of the row above"
            ERR
      ENDIF

;; 222: the power rail's first line (no time for row 3's colour: row 2's).
;; Not reflected: the left half, then the right as the left's copy passes
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 3
      IF {2}
            stx COLUPF                      ; 3 10
            lda #0                          ; 2 12
            sta PF0                         ; 3 15  the left PF0 dark
            lda power_pf+0                  ; 3 18
            sta PF1                         ; 3 21  left PF1
            lda power_pf+1                  ; 3 24
            sta PF2                         ; 3 27  left PF2
            lda #0                          ; 2 29
            sta CTRLPF                      ; 3 32  not reflected: by 49
            lda power_pf+2                  ; 3 35
            sta PF0                         ; 3 38  right PF0 (after the left's, 28)
            lda hm_vars+1                   ; 3 41
            sta GRP1                        ; 3 44  line 3
            lda power_pf+3                  ; 3 47
            sta PF1                         ; 3 50  right PF1 (after 38, by 54)
            lda hm_vars                     ; 3 53
            sta COLUP1                      ; 3 56
            lda power_pf+4                  ; 3 59
            sta PF2                         ; 3 62  right PF2 (after 49, by 65)
      ELSE
            lda #0                          ; 2  9  empty
            sta PF0                         ; 3 12
            sta PF1                         ; 3 15
            sta PF2                         ; 3 18
            lda hm_vars+1                   ; 3 21
            sta GRP1                        ; 3 24  line 3
            lda hm_vars                     ; 3 27
            sta COLUP1                      ; 3 30
      ENDIF
            iny                             ; 2 64 (32)

;; 223: the power rail's second line; the image keeps line 3
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 4: the treads
            lda #SHIP_COLOR_4               ; 2  9
            sta COLUP0                      ; 3 12
      IF {2}
            lda #0                          ; 2 14
            sta PF0                         ; 3 17  the left PF0 dark again
            lda power_pf+0                  ; 3 20
            sta PF1                         ; 3 23
            lda power_pf+1                  ; 3 26
            sta PF2                         ; 3 29
            lda power_pf+2                  ; 3 32
            sta PF0                         ; 3 35  right PF0
            lda power_pf+3                  ; 3 38
            sta PF1                         ; 3 41  right PF1 (after 38)
            lda power_pf+4                  ; 3 44
            SLEEP 3                         ; 3 47
            sta PF2                         ; 3 50  right PF2 (after 49)
      ENDIF
            iny                             ; 2 52 (14)

;; 224: the bottom rail's first line, reflected again; line 5 of the image
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 5
            lda #SHIP_COLOR_5               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_2               ; 2 14
            sta COLUPF                      ; 3 17
            lda #$c0                        ; 2 19
            sta PF0                         ; 3 22  by pixel 0 (the right PF0 was the power's)
            lda #$ff                        ; 2 24
            sta PF1                         ; 3 27
            sta PF2                         ; 3 30
            lda #1                          ; 2 32
            sta CTRLPF                      ; 3 35  reflected: by 49
            lda hm_vars+2                   ; 3 38  P1G
            sta GRP1                        ; 3 41
            lda hm_vars+4                   ; 3 44  its colour, and the border's
            sta COLUP1                      ; 3 47
            iny                             ; 2 49

;; 225: the bottom rail; the bottom border (no time for row 6's colour: 5's)
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 6
            lda #RAIL_COLOR_1               ; 2  9
            sta COLUPF                      ; 3 12
            lda hm_vars+3                   ; 3 15
            sta GRP1                        ; 3 18  the border, to 227
            iny                             ; 2 20

;; 226: the bottom rail
            sta WSYNC
            lda {1},y                       ; 4  4
            sta GRP0                        ; 3  7  row 7
            lda #SHIP_COLOR_7               ; 2  9
            sta COLUP0                      ; 3 12
            lda #RAIL_COLOR_0               ; 2 14
            sta COLUPF                      ; 3 17

;; 227: the bottom rail's last line, no ship. Return power's colour for 228
            sta WSYNC
            lda #0                          ; 2  2
            sta GRP0                        ; 3  5
            ldx #0                          ; 2  7  the last line: in play, return
      IF {2}
            lda power_level                 ; 3 10  power across the screen while the
            beq .return                     ; 2 12  rail is lit, in its colour
            ora rail_hue                    ; 3 15
            tax                             ; 2 17
.return
      ENDIF

;; 228: the last line
            sta WSYNC
            stx COLUBK                      ; 3  3
            lda #0                          ; 2  5
            sta GRP0                        ; 3  8
            sta GRP1                        ; 3 11
            sta PF0                         ; 3 14
            sta PF1                         ; 3 17
            sta PF2                         ; 3 20
            JMP_LBL far_footer
  ENDM
