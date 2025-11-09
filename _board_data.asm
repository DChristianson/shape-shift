; DRAW_BOARD_0
;         SET_X 0, -22
;         SET_X 1, -13
;         SET_X 2, -3
;         SET_X 3, 6
;         SET_X 4, 15
;         sta WSYNC
;         sta HMOVE
;         sta WSYNC
;         sta HMCLR
;         SKIP_LINES 19
;         UPDATE_GFX 0, 0
;         UPDATE_GFX 1, 0
;         UPDATE_GFX 2, 0
;         UPDATE_GFX 3, 0
;         UPDATE_GFX 4, 0
;         ; begin line 0
;         DRAW_LINE
;         SKIP_LINES 14
;         lda #0
;         sta grid_draw_col_0
;         sta grid_draw_col_1
;         sta grid_draw_col_2
;         sta grid_draw_col_3
;         sta grid_draw_col_4
;         ; begin line 15
;         DRAW_LINE
;         SKIP_LINES 2
;         UPDATE_GFX 0, 1
;         UPDATE_GFX 1, 1
;         UPDATE_GFX 2, 1
;         UPDATE_GFX 3, 1
;         UPDATE_GFX 4, 1
;         ; begin line 18
;         DRAW_LINE
;         SKIP_LINES 14
;         lda #0
;         sta grid_draw_col_0
;         sta grid_draw_col_1
;         sta grid_draw_col_2
;         sta grid_draw_col_3
;         sta grid_draw_col_4
;         ; begin line 33
;         DRAW_LINE
;         SKIP_LINES 2
;         UPDATE_GFX 0, 2
;         UPDATE_GFX 1, 2
;         UPDATE_GFX 2, 2
;         UPDATE_GFX 3, 2
;         UPDATE_GFX 4, 2
;         ; begin line 36
;         DRAW_LINE
;         SKIP_LINES 14
;         lda #0
;         sta grid_draw_col_0
;         sta grid_draw_col_1
;         sta grid_draw_col_2
;         sta grid_draw_col_3
;         sta grid_draw_col_4
;         ; begin line 51
;         DRAW_LINE
;         SKIP_LINES 2
;         UPDATE_GFX 0, 3
;         UPDATE_GFX 1, 3
;         UPDATE_GFX 2, 3
;         UPDATE_GFX 3, 3
;         UPDATE_GFX 4, 3
;         ; begin line 54
;         DRAW_LINE
;         SKIP_LINES 14
;         lda #0
;         sta grid_draw_col_0
;         sta grid_draw_col_1
;         sta grid_draw_col_2
;         sta grid_draw_col_3
;         sta grid_draw_col_4
;         ; begin line 69
;         DRAW_LINE
;         SKIP_LINES 2
;         UPDATE_GFX 0, 4
;         UPDATE_GFX 1, 4
;         UPDATE_GFX 2, 4
;         UPDATE_GFX 3, 4
;         UPDATE_GFX 4, 4
;         ; begin line 72
;         DRAW_LINE
;         SKIP_LINES 14
;         lda #0
;         sta grid_draw_col_0
;         sta grid_draw_col_1
;         sta grid_draw_col_2
;         sta grid_draw_col_3
;         sta grid_draw_col_4
;         ; begin line 87
;         DRAW_LINE
;         SKIP_LINES 21
;         DRAW_RETURN
DRAW_BOARD_15
        SET_X 0, -17
        SET_X 1, -8
        SET_X 2, 2
        SET_X 3, 10
        SET_X 4, 19
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        SKIP_LINES 11
        UPDATE_GFX 0, 0
        lda #0
        sta grid_draw_col_1
        sta grid_draw_col_2
        sta grid_draw_col_3
        sta grid_draw_col_4
        ; begin line 0
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 1, 0
        ; begin line 4
        DRAW_LINE
        SKIP_LINES 4
        UPDATE_GFX 2, 0
        ; begin line 9
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 3, 0
        ; begin line 13
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_0
        ; begin line 15
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 0, 1
        lda #32
        sta HMP0+0
        ; begin line 17
        DRAW_LINE
        UPDATE_GFX 4, 0
        ; begin line 18
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 19
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 1
        lda #32
        sta HMP0+1
        ; begin line 21
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_2
        ; begin line 24
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 1
        lda #32
        sta HMP0+2
        ; begin line 26
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 28
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 3, 1
        lda #16
        sta HMP0+3
        ; begin line 31
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 32
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 33
        DRAW_LINE
        UPDATE_GFX 0, 2
        lda #32
        sta HMP0+0
        ; begin line 34
        DRAW_LINE
        UPDATE_GFX 4, 1
        lda #32
        sta HMP0+4
        ; begin line 35
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 36
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 1, 2
        lda #32
        sta HMP0+1
        ; begin line 39
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 41
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 2, 2
        lda #48
        sta HMP0+2
        ; begin line 44
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 46
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 2
        lda #48
        sta HMP0+3
        ; begin line 48
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 49
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 50
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 0, 3
        lda #32
        sta HMP0+0
        ; begin line 52
        DRAW_LINE
        UPDATE_GFX 4, 2
        lda #32
        sta HMP0+4
        ; begin line 53
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 54
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 3
        lda #48
        sta HMP0+1
        ; begin line 56
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_2
        ; begin line 59
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 3
        lda #32
        sta HMP0+2
        ; begin line 61
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 63
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 3, 3
        lda #32
        sta HMP0+3
        ; begin line 66
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 67
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 68
        DRAW_LINE
        UPDATE_GFX 0, 4
        lda #48
        sta HMP0+0
        ; begin line 69
        DRAW_LINE
        UPDATE_GFX 4, 3
        lda #32
        sta HMP0+4
        ; begin line 70
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 71
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 1, 4
        lda #32
        sta HMP0+1
        ; begin line 74
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 76
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 4
        lda #32
        sta HMP0+2
        ; begin line 78
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_3
        ; begin line 81
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 4
        lda #32
        sta HMP0+3
        ; begin line 83
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 84
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 85
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 4, 4
        lda #48
        sta HMP0+4
        ; begin line 88
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 89
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_2
        ; begin line 93
        DRAW_LINE
        SKIP_LINES 4
        lda #0
        sta grid_draw_col_3
        ; begin line 98
        DRAW_LINE
        SKIP_LINES 4
        lda #0
        sta grid_draw_col_4
        ; begin line 103
        DRAW_LINE
        SKIP_LINES 13
        DRAW_RETURN
DRAW_BOARD_30
        SET_X 0, -11
        SET_X 1, -3
        SET_X 2, 6
        SET_X 3, 14
        SET_X 4, 22
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        SKIP_LINES 6
        UPDATE_GFX 0, 0
        lda #0
        sta grid_draw_col_1
        sta grid_draw_col_2
        sta grid_draw_col_3
        sta grid_draw_col_4
        ; begin line 0
        DRAW_LINE
        SKIP_LINES 7
        UPDATE_GFX 1, 0
        ; begin line 8
        DRAW_LINE
        SKIP_LINES 6
        UPDATE_GFX 0, 1
        lda #64
        sta HMP0+0
        ; begin line 15
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 0
        ; begin line 17
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_1
        ; begin line 23
        DRAW_LINE
        UPDATE_GFX 1, 1
        lda #64
        sta HMP0+1
        ; begin line 24
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 0
        ; begin line 26
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_0
        ; begin line 30
        DRAW_LINE
        UPDATE_GFX 0, 2
        lda #64
        sta HMP0+0
        ; begin line 31
        DRAW_LINE
        lda #0
        sta grid_draw_col_2
        ; begin line 32
        DRAW_LINE
        UPDATE_GFX 2, 1
        lda #64
        sta HMP0+2
        ; begin line 33
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 4, 0
        ; begin line 35
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_1
        ; begin line 39
        DRAW_LINE
        UPDATE_GFX 1, 2
        lda #64
        sta HMP0+1
        ; begin line 40
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 41
        DRAW_LINE
        UPDATE_GFX 3, 1
        lda #64
        sta HMP0+3
        ; begin line 42
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 0, 3
        lda #80
        sta HMP0+0
        ; begin line 46
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 48
        DRAW_LINE
        UPDATE_GFX 2, 2
        lda #80
        sta HMP0+2
        ; begin line 49
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 50
        DRAW_LINE
        UPDATE_GFX 4, 1
        lda #64
        sta HMP0+4
        ; begin line 51
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 1, 3
        lda #80
        sta HMP0+1
        ; begin line 55
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 57
        DRAW_LINE
        UPDATE_GFX 3, 2
        lda #80
        sta HMP0+3
        ; begin line 58
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_0
        ; begin line 61
        DRAW_LINE
        UPDATE_GFX 0, 4
        lda #64
        sta HMP0+0
        ; begin line 62
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 3
        lda #64
        sta HMP0+2
        ; begin line 64
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_4
        ; begin line 66
        DRAW_LINE
        UPDATE_GFX 4, 2
        lda #80
        sta HMP0+4
        ; begin line 67
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_1
        ; begin line 70
        DRAW_LINE
        UPDATE_GFX 1, 4
        lda #64
        sta HMP0+1
        ; begin line 71
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 3
        lda #64
        sta HMP0+3
        ; begin line 73
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_0
        ; begin line 77
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 79
        DRAW_LINE
        UPDATE_GFX 2, 4
        lda #64
        sta HMP0+2
        ; begin line 80
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 4, 3
        lda #64
        sta HMP0+4
        ; begin line 82
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_1
        ; begin line 86
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 88
        DRAW_LINE
        UPDATE_GFX 3, 4
        lda #80
        sta HMP0+3
        ; begin line 89
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_2
        ; begin line 95
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_4
        ; begin line 97
        DRAW_LINE
        UPDATE_GFX 4, 4
        lda #80
        sta HMP0+4
        ; begin line 98
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_3
        ; begin line 104
        DRAW_LINE
        SKIP_LINES 8
        lda #0
        sta grid_draw_col_4
        ; begin line 113
        DRAW_LINE
        SKIP_LINES 8
        DRAW_RETURN
DRAW_BOARD_45
        SET_X 0, -29
        SET_X 1, -23
        SET_X 2, -16
        SET_X 3, -9
        SET_X 4, -3
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        SKIP_LINES 5
        UPDATE_GFX 4, 0
        lda #0
        sta grid_draw_col_0
        sta grid_draw_col_1
        sta grid_draw_col_2
        sta grid_draw_col_3
        ; begin line 0
        DRAW_LINE
        SKIP_LINES 10
        UPDATE_GFX 3, 0
        UPDATE_GFX 4, 1
        lda #-96
        sta HMP0+4
        ; begin line 11
        DRAW_LINE
        SKIP_LINES 12
        UPDATE_GFX 2, 0
        UPDATE_GFX 3, 1
        UPDATE_GFX 4, 2
        lda #-80
        sta HMP0+3
        lda #-96
        sta HMP0+4
        ; begin line 24
        DRAW_LINE
        SKIP_LINES 12
        UPDATE_GFX 1, 0
        UPDATE_GFX 2, 1
        UPDATE_GFX 3, 2
        UPDATE_GFX 4, 3
        lda #-96
        sta HMP0+2
        lda #-112
        sta HMP0+3
        sta HMP0+4
        ; begin line 37
        DRAW_LINE
        SKIP_LINES 12
        UPDATE_GFX 0, 0
        UPDATE_GFX 1, 1
        UPDATE_GFX 2, 2
        UPDATE_GFX 3, 3
        UPDATE_GFX 4, 4
        lda #-96
        sta HMP0+1
        sta HMP0+3
        sta HMP0+4
        lda #-112
        sta HMP0+2
        ; begin line 50
        DRAW_LINE
        SKIP_LINES 11
        UPDATE_GFX 0, 1
        UPDATE_GFX 1, 2
        UPDATE_GFX 2, 3
        UPDATE_GFX 3, 4
        lda #-80
        sta HMP0+0
        lda #-96
        sta HMP0+1
        sta HMP0+2
        lda #-112
        sta HMP0+3
        ; begin line 62
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_4
        ; begin line 65
        DRAW_LINE
        SKIP_LINES 9
        UPDATE_GFX 0, 2
        UPDATE_GFX 1, 3
        UPDATE_GFX 2, 4
        lda #-96
        sta HMP0+2
        lda #-112
        sta HMP0+0
        sta HMP0+1
        ; begin line 75
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_3
        ; begin line 77
        DRAW_LINE
        SKIP_LINES 10
        UPDATE_GFX 0, 3
        UPDATE_GFX 1, 4
        lda #-96
        sta HMP0+0
        sta HMP0+1
        ; begin line 88
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 90
        DRAW_LINE
        SKIP_LINES 9
        UPDATE_GFX 0, 4
        lda #-112
        sta HMP0+0
        ; begin line 100
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_1
        ; begin line 103
        DRAW_LINE
        SKIP_LINES 11
        lda #0
        sta grid_draw_col_0
        ; begin line 115
        DRAW_LINE
        SKIP_LINES 7
        DRAW_RETURN
DRAW_BOARD_60
        SET_X 0, -29
        SET_X 1, -21
        SET_X 2, -12
        SET_X 3, -4
        SET_X 4, 4
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        SKIP_LINES 6
        UPDATE_GFX 4, 0
        lda #0
        sta grid_draw_col_0
        sta grid_draw_col_1
        sta grid_draw_col_2
        sta grid_draw_col_3
        ; begin line 0
        DRAW_LINE
        SKIP_LINES 7
        UPDATE_GFX 3, 0
        ; begin line 8
        DRAW_LINE
        SKIP_LINES 6
        UPDATE_GFX 4, 1
        lda #-64
        sta HMP0+4
        ; begin line 15
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 0
        ; begin line 17
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_3
        ; begin line 23
        DRAW_LINE
        UPDATE_GFX 3, 1
        lda #-64
        sta HMP0+3
        ; begin line 24
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 0
        ; begin line 26
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 4, 2
        lda #-64
        sta HMP0+4
        ; begin line 30
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 32
        DRAW_LINE
        UPDATE_GFX 2, 1
        lda #-64
        sta HMP0+2
        ; begin line 33
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 0, 0
        ; begin line 35
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_3
        ; begin line 39
        DRAW_LINE
        UPDATE_GFX 3, 2
        lda #-64
        sta HMP0+3
        ; begin line 40
        DRAW_LINE
        lda #0
        sta grid_draw_col_1
        ; begin line 41
        DRAW_LINE
        UPDATE_GFX 1, 1
        lda #-64
        sta HMP0+1
        ; begin line 42
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_4
        ; begin line 45
        DRAW_LINE
        UPDATE_GFX 4, 3
        lda #-80
        sta HMP0+4
        ; begin line 46
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 48
        DRAW_LINE
        UPDATE_GFX 2, 2
        lda #-80
        sta HMP0+2
        ; begin line 49
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 50
        DRAW_LINE
        UPDATE_GFX 0, 1
        lda #-64
        sta HMP0+0
        ; begin line 51
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 3, 3
        lda #-80
        sta HMP0+3
        ; begin line 55
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_1
        ; begin line 57
        DRAW_LINE
        UPDATE_GFX 1, 2
        lda #-80
        sta HMP0+1
        ; begin line 58
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_4
        ; begin line 61
        DRAW_LINE
        UPDATE_GFX 4, 4
        lda #-64
        sta HMP0+4
        ; begin line 62
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 3
        lda #-64
        sta HMP0+2
        ; begin line 64
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_0
        ; begin line 66
        DRAW_LINE
        UPDATE_GFX 0, 2
        lda #-80
        sta HMP0+0
        ; begin line 67
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_3
        ; begin line 70
        DRAW_LINE
        UPDATE_GFX 3, 4
        lda #-64
        sta HMP0+3
        ; begin line 71
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 3
        lda #-64
        sta HMP0+1
        ; begin line 73
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_4
        ; begin line 77
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 79
        DRAW_LINE
        UPDATE_GFX 2, 4
        lda #-80
        sta HMP0+2
        ; begin line 80
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 0, 3
        lda #-64
        sta HMP0+0
        ; begin line 82
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_3
        ; begin line 86
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_1
        ; begin line 88
        DRAW_LINE
        UPDATE_GFX 1, 4
        lda #-80
        sta HMP0+1
        ; begin line 89
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_2
        ; begin line 95
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_0
        ; begin line 97
        DRAW_LINE
        UPDATE_GFX 0, 4
        lda #-80
        sta HMP0+0
        ; begin line 98
        DRAW_LINE
        SKIP_LINES 5
        lda #0
        sta grid_draw_col_1
        ; begin line 104
        DRAW_LINE
        SKIP_LINES 8
        lda #0
        sta grid_draw_col_0
        ; begin line 113
        DRAW_LINE
        SKIP_LINES 8
        DRAW_RETURN
DRAW_BOARD_75
        SET_X 0, -26
        SET_X 1, -17
        SET_X 2, -8
        SET_X 3, 1
        SET_X 4, 10
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        SKIP_LINES 11
        UPDATE_GFX 4, 0
        lda #0
        sta grid_draw_col_0
        sta grid_draw_col_1
        sta grid_draw_col_2
        sta grid_draw_col_3
        ; begin line 0
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 3, 0
        ; begin line 4
        DRAW_LINE
        SKIP_LINES 4
        UPDATE_GFX 2, 0
        ; begin line 9
        DRAW_LINE
        SKIP_LINES 3
        UPDATE_GFX 1, 0
        ; begin line 13
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_4
        ; begin line 15
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 4, 1
        lda #-32
        sta HMP0+4
        ; begin line 17
        DRAW_LINE
        UPDATE_GFX 0, 0
        ; begin line 18
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 19
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 1
        lda #-32
        sta HMP0+3
        ; begin line 21
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_2
        ; begin line 24
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 1
        lda #-32
        sta HMP0+2
        ; begin line 26
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_1
        ; begin line 28
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 1, 1
        lda #-16
        sta HMP0+1
        ; begin line 31
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 32
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 33
        DRAW_LINE
        UPDATE_GFX 4, 2
        lda #-32
        sta HMP0+4
        ; begin line 34
        DRAW_LINE
        UPDATE_GFX 0, 1
        lda #-32
        sta HMP0+0
        ; begin line 35
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 36
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 3, 2
        lda #-32
        sta HMP0+3
        ; begin line 39
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 41
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 2, 2
        lda #-48
        sta HMP0+2
        ; begin line 44
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_1
        ; begin line 46
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 2
        lda #-48
        sta HMP0+1
        ; begin line 48
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 49
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 50
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 4, 3
        lda #-32
        sta HMP0+4
        ; begin line 52
        DRAW_LINE
        UPDATE_GFX 0, 2
        lda #-32
        sta HMP0+0
        ; begin line 53
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 54
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 3, 3
        lda #-48
        sta HMP0+3
        ; begin line 56
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_2
        ; begin line 59
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 3
        lda #-32
        sta HMP0+2
        ; begin line 61
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_1
        ; begin line 63
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 1, 3
        lda #-32
        sta HMP0+1
        ; begin line 66
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 67
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 68
        DRAW_LINE
        UPDATE_GFX 4, 4
        lda #-48
        sta HMP0+4
        ; begin line 69
        DRAW_LINE
        UPDATE_GFX 0, 3
        lda #-32
        sta HMP0+0
        ; begin line 70
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 71
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 3, 4
        lda #-32
        sta HMP0+3
        ; begin line 74
        DRAW_LINE
        SKIP_LINES 1
        lda #0
        sta grid_draw_col_2
        ; begin line 76
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 2, 4
        lda #-32
        sta HMP0+2
        ; begin line 78
        DRAW_LINE
        SKIP_LINES 2
        lda #0
        sta grid_draw_col_1
        ; begin line 81
        DRAW_LINE
        SKIP_LINES 1
        UPDATE_GFX 1, 4
        lda #-32
        sta HMP0+1
        ; begin line 83
        DRAW_LINE
        lda #0
        sta grid_draw_col_4
        ; begin line 84
        DRAW_LINE
        lda #0
        sta grid_draw_col_0
        ; begin line 85
        DRAW_LINE
        SKIP_LINES 2
        UPDATE_GFX 0, 4
        lda #-48
        sta HMP0+0
        ; begin line 88
        DRAW_LINE
        lda #0
        sta grid_draw_col_3
        ; begin line 89
        DRAW_LINE
        SKIP_LINES 3
        lda #0
        sta grid_draw_col_2
        ; begin line 93
        DRAW_LINE
        SKIP_LINES 4
        lda #0
        sta grid_draw_col_1
        ; begin line 98
        DRAW_LINE
        SKIP_LINES 4
        lda #0
        sta grid_draw_col_0
        ; begin line 103
        DRAW_LINE
        SKIP_LINES 13
        DRAW_RETURN
