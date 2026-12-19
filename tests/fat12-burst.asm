// Native C128 KERNAL. Monitor supplies the length and bytes at $1500.
// Stop at $1309 with status at $1600 and physical sector data at $1700.
.pc = $1300
    jmp command
    jmp load
    jmp raw
stop:
    jmp stop
setup:
#if !PLUS4
    // The Plus/4 benchmark uses the same KERNAL calls without C128 SETBNK.
    lda #0
    sta $90
    tax
    jsr $ff68
#endif
    lda $1500
    ldx #1
    ldy #$15
    jmp $ffbd
command:
    jsr setup
    lda #15
    tay
    ldx #8
    jsr $ffba
    jsr $ffc0
    lda #15
    jsr $ffc3
    jmp stop
load:
    jsr setup
    lda #1
    ldx #8
    ldy $14ff
    jsr $ffba
    lda $14fe
    ldx #0
    ldy #$40
    jsr $ffd5
    sta $1600
    stx $1601
    sty $1602
    php
    pla
    sta $1603
    jmp stop
// QUERY returns seven bytes. READ returns a status and 512 bytes.
// Use the same CIA setup and handshakes as LOAD in KERNAL 318020-05.
raw:
    lda #0
    jsr $ffbd
    lda #15
    ldx #8
    tay
    jsr $ffba
    jsr $ffc0
    ldx #15
    jsr $ffc9
    ldx #0
!:
    inx
    lda $1500,x
    jsr $ffd2
    cpx $1500
    bne !-
    jsr $ffcc
    sei
    jsr $e545
    lda $1503
    and #$0f
    cmp #2
    bne !read+
    // Alternate CLK levels for 256 pairs (X, complement of X).
    // Clear the pending SDR interrupt before waiting for the last byte.
    jsr $e5d6
    ldx #0
!pair:
    bit $dd00
    bvs !pair-
    stx $dc0c
!wait:
    bit $dd00
    bvc !wait-
    txa
    eor #$ff
    bit $dc0d
    sta $dc0c
    inx
    bne !pair-
    jsr $e5bc
!read:
    jsr $e5c3
    bit $dc0d
    jsr receive
    sta $1600
    lda $1503
    and #$0f
    cmp #$0a
    beq !query+
    lda $1500
    cmp #6
    bne !done+
    lda $1503
    and #2
    bne !done+
    beq !sector+
!query:
    ldx #0
!:
    jsr receive
    sta $1601,x
    inx
    cpx #6
    bne !-
    beq !done+
!sector:
    lda $1600
    and #15
    bne !done+
    ldx #0
!:
    jsr receive
    sta $1700,x
    inx
    bne !-
!:
    jsr receive
    sta $1800,x
    inx
    bne !-
!done:
    jsr $e545
    cli
    lda #15
    jsr $ffc3
    jmp stop
receive:
    jsr $f503
    jmp $f4ba

#if SAVE_BENCH
.pc = $1420
    jsr setup
    lda #1
    ldx #8
    tay
    jsr $ffba
    lda #0
    sta $fb
    lda #$40
    sta $fc
    lda #$fb
    ldx #0
    ldy #$50
    jsr $ffd8
    jmp stop
#endif
