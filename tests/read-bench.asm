// C64 KERNAL LOAD. The monitor times each call at $c000-$c003.
.pc = $c000
    jmp loadFile
    rts                 // breakpoint on successful return
loadFile:
    lda #8
    ldx #8
    ldy #0
    jsr $ffba
    lda nameLen
    ldx #<name
    ldy #>name
    jsr $ffbd
    lda #0
    ldx #0
#if GAME_IMAGE
    ldy #$08             // Leave room below BASIC ROM for the 146-block intro.
#else
    ldy #$40
#endif
    jsr $ffd5
    bcs failed
    jmp $c003
failed:
    jmp failed
.pc = $c100
nameLen: .byte 1
name: .text "$"

// Correctness checks following the timed LOADs.
.pc = $c110
saveFile:
    lda #1
    ldx #8
    ldy #1
    jsr $ffba
    lda nameLen
    ldx #<name
    ldy #>name
    jsr $ffbd
    lda #0
    sta $fb
    lda #$40
    sta $fc
    lda #$fb
    ldx #0
    ldy #$41
    jsr $ffd8
    bcs saveError
    jmp $c003
saveError:
    jmp saveError
.pc = $c150
command:
    lda #15
    ldx #8
    ldy #15
    jsr $ffba
    lda nameLen
    ldx #<name
    ldy #>name
    jsr $ffbd
    jsr $ffc0
    lda #15
    jsr $ffc3
    jmp $c003

#if FAT12_TEST
.pc = $c180
// Read four raw bytes through a sequential channel, including the PRG header.
    lda #2
    ldx #8
    ldy #2
    jsr $ffba
    lda nameLen
    ldx #<name
    ldy #>name
    jsr $ffbd
    jsr $ffc0
    ldx #2
    jsr $ffc6
    .for (var i=0; i<4; i++) {
        jsr $ffcf
        sta $4000+i
    }
    jsr $ffcc
    lda #2
    jsr $ffc3
    jmp $c003
#endif
