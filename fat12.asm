// Fixed 720 KiB FAT12 geometry. Three readers, one writer and the DOS status channel.
// Keep mode outside the DOS buffers. Only claim $0300-$0bff in PC mode.
.segment PCVectors []
.pc = $c3db "Select MFM header side before WRITE TRACK"
    jsr formatSide
.pc = $c453 "MFM side ID"
    lda $38
.pc = $8008 "Command / OPEN"
    jmp pcCommand
.pc = $b065 "Reset"
    jsr pcReset
.pc = $b13b "Media change while idle"
    jsr pcChanged
.pc = $ac51 "CLOSE"
    jsr pcClose
.pc = $ae35 "TALK"
    jsr pcGet
.pc = $aed3 "LISTEN"
    jsr pcPut

#if ROM1581_JIFFYDOS
.pc = $e0f8 "JiffyDOS TALK"
    jmp jiffyTalk
.pc = $e1d2 "JiffyDOS GET"
    jsr pcGet
.pc = $e1f8 "JiffyDOS LISTEN"
    jsr jiffyPut
// Keep $FEA0 at $FF for Covert Bitops Loader 3.06. Only the JiffyDOS
// RAMBOard build needs to skip over it in writeLong.
#if RAMBOARD
.segment PC [start=$e446, max=$fefe]
#else
.segment PC [start=$e446, max=$fe9f]
#endif
#else
.segment PC [start=$ddf0, max=$fe9f]
#endif
.const mode = $02c8
.const ptr = $40
.const dest = $42
.const buf = $0300
.const fat = $0600
.const cmd = $0200
.const ready = $0234
.const value = $023b
.const active = $0500
.const kind = $0501   // 2 while listing the directory
.const cwd = $0502
.const lba = $0504
.const cluster = $0506
.const next = $0508
.const remaining = $050a
.const pos = $050e
.const half = $0510
.const entry = $0511
.const index = $0512
.const first = $0513
.const start = $0515
.const count = $0517
.const page = $051a
.const op = $051b
.const mounted = $051c
.const name = $0520
.const lowerBits = $052b  // FAT NTRes bits 3 and 4 for base/extension
.const upperBits = $052c
.const suffixNo = $052d
.const column = $052e
.const suffixHi = $052f
.const display = $0530
.const formatId = display
.const seqNo = $057a
.const checksum = $057b
.const longLen = $057c
.const component = $057d
.const visible = $057e
.const wide = $057f
.const needLong = $051d
.const runLength = $051e
.const ordinal = $051f
// Directory mutations run before the writer starts. Save at most 20
// LFN slot addresses in its sector buffer, indexed by sequence number.
.const addresses = $1e40
.const savedEntry = $1f00
.const oldSlots = savedEntry+32
.const line = $0540
// Per-reader origin and size remain valid across IEC channel switches.
.const originLo = $0562   // line ends at $0561
.const originHi = originLo+4
.const sizeLo = originHi+4
.const sizeMid = sizeLo+4
.const sizeHi = sizeMid+4
.const seekLeft = sizeHi+4
.const dirty = seekLeft+3
.const record = $0580
.const location = $05a0
.const phase = $05a3
.const limit = $05a4
.const cursor = $05a5
.const scanStart = $05a6
.const ioPage = $05a7
.const tempWord = $05a8
.const extension = $05aa
.const hasLong = $05ab
.const writeState = $05ac  // 0 commit FAT, 1 untouched A/M, 2 in-place overwrite
.const pattern = $05ad
.const access = $05ae
.const replace = $05af
.const previous = $05b0
.const child = $05b2
.const upperDir = $05b4
.const resume = $05b6
.const owner = $05b7
.const slots = $05b8       // SA of each stream, $ff if free
.const readKey = $05bc
.const stream = $05c0      // 4 x 16 bytes, LBA through half
.const writeData = $1e00   // beyond the 9 x 512 byte track buffer
.const writeEntry = line   // exclusive with directory listing
.const writerSlot = 3

.macro wordCopy(src,dst) {
    lda src
    sta dst
    lda src+1
    sta dst+1
}
.macro wordSet(dst,n) {
    lda #<n
    sta dst
    lda #>n
    sta dst+1
}
.macro incWord(dst) {
    inc dst
    bne !+
    inc dst+1
!:
}
pcReset:
    lda #0
    sta mode
    jmp $89c3
pcChanged:
    lda mode
    bne !+
    jmp $926e
!:
    lda #0
    sta mounted
dropStreams:
    ldx #3
!:
    ldy slots,x
    bmi !free+
    lda #$ff
    sta $00a8,y
!free:
    dex
    bpl !-
initStreams:
    lda #$ff
    sta active
    sta owner
    ldx #3
!:
    sta slots,x
    dex
    bpl !-
    lda #0
    sta kind
    rts
pcCommand:
    jsr burstReset
    lda mode
    bne !pc+
    lda $53
    bpl !+
    and #15
    cmp #15
    beq !+
    jmp $9678
!:
    lda $cd
    cmp #5
    bcc normalCommand
    cmp #7
    bcs normalCommand
    lda cmd
    cmp #$55
    bne normalCommand
!pc:
    // Dispatch the binary P command before stripping a trailing CR.
    // OPEN of a name beginning with P must still reach the name parser.
    lda mode
    beq !+
    lda $53
    and #15
    cmp #15
    bne !+
    lda cmd
    cmp #$50
    bne !user+
    jmp seekPC
!user:
    cmp #$55
    bne !+
    jmp burstCommand
!:
textCommand:
    ldx $cd
    cpx #42
    bcc !+
    jmp $802d
!:
    lda #0
    sta cmd,x
    cpx #0
    beq !+
    lda cmd-1,x
    cmp #13
    bne !+
    lda #0
    sta cmd-1,x
!:
    lda $53
    bpl !command+
    and #15
    cmp #15
    beq !command+
    jmp pcOpen
!command:
    ldx #3
!match:
    lda cmd,x
    cmp modePrefix,x
    bne !other+
    dex
    bpl !match-
    lda cmd+5
    beq !+
    cmp #13
    bne !other+
!:
    lda cmd+4
    cmp #$32
    beq enter
    cmp #$30
    beq leave
!other:
    lda mode
    bne !+
normalCommand:
    jmp $8018
!:
    jmp pcDos
modePrefix:
    .byte $55,$30,$3e,$4d
enter:
    lda mode
    bne !existing+
    ldx #14
!check:
    lda $a8,x
    cmp #$ff
    bne busy
    dex
    bpl !check-
    lda $87
    bne busy
    lda #1
    sta mode
    jsr initStreams
!existing:
    jsr checkClosed
    jsr mount
    jmp $804c
leave:
    lda mode
    beq !+
    jsr checkClosed
    jsr resetCache
    lda #0
    sta mode
    lda #1
    sta $25
!:
    // Re-enter the native command parser exactly as for a one-byte I.
    lda #$49
    sta cmd
    lda #1
    sta $cd
    jmp normalCommand
checkClosed:
    ldx #3
!loop:
    lda slots,x
    bpl busy
    dex
    bpl !loop-
    rts
busy:
    lda #$70
    jmp burstError
discardCache:
    lda #$80
    sta $95
    lda #0
    sta $87
#if RAMBOARD
    jsr invalidate
    jsr clearDir
#endif
    rts
prepareGeometry:
    lda #0
    sta mounted
    sta cwd
    sta cwd+1
    jsr resetCache
    jsr $b0b3
    jsr $b0cf
    lda #9
    sta $92
    sta $93
    sta $01f0
    ldx #0
    lda #$c0
    jsr $959d
    cmp #2
    bcc !+
    jmp badDisk
!:
    lda #0
    sta $25
    // X is still job slot 0. Refresh $01fa with native DETWP ($b6)
    // so a previous empty or protected disk cannot block writes.
    jmp $8ef8
checkBPB:
    jsr prepareGeometry
    :wordSet(lba,0)
    jsr readBuf
    ldx #16
!b:
    lda buf+11,x
    cmp geometry,x
    bne badFormat
    dex
    bpl !b-
    rts
mount:
    jsr checkBPB
    lda #>fat
!f:
    inc lba
    jsr readPage
    lda ioPage
    clc
    adc #2
    cmp #$0c
    bne !f-
    jsr verifyMirror
    lda fat
    cmp #$f9
    bne badDisk
    lda fat+1
    and fat+2
    cmp #$ff
    bne badDisk
    inc mounted
    rts
// Fail closed if a previous write left inconsistent copies.
verifyMirror:
    lda #>fat
    sta page
!sector:
    inc lba
    jsr readBuf
    lda page
    sta ptr+1
    ldy #0
    sty ptr
!low:
    lda (ptr),y
    cmp buf,y
    bne badDisk
    iny
    bne !low-
    inc ptr+1
!high:
    lda (ptr),y
    cmp buf+256,y
    bne badDisk
    iny
    bne !high-
    inc page
    inc page
    lda page
    cmp #$0c
    bne !sector-
    rts
badFormat:
    lda #$75
    jmp fail
geometry:
    .word 512
    .byte 2,1,0,2
    .word 112,1440
    .byte $f9
    .word 3,9,2
badDisk:
    lda #$74
    jmp fail
checkMediaPC:
    bit $4000
    bpl badDisk
    lda $25
    bne badDisk
    rts
readBuf:
    lda #>buf
readPage:
    sta ioPage
    lda #$b2
    bne physical
writeBuf:
    lda #>buf
writePage:
    sta ioPage
    lda #$b4
physical:
    sta op
    lda mounted
    beq !+
    jsr checkMediaPC
!:
    :wordCopy(lba,tempWord)
    ldx #0
!div:
    lda tempWord
    sec
    sbc #18
    tay
    lda tempWord+1
    sbc #0
    bcc !done+
    sta tempWord+1
    sty tempWord
    inx
    bne !div-
!done:
    cpx #80
    bcs badDisk
    stx $0b
    ldx #$10    // 1581 head select is inverted on PC media
    lda tempWord
    cmp #9
    bcc !+
    sbc #9
    ldx #0
!:
    stx $01ce
    tay
    iny
    sty $0c
    ldx #0
    lda op
    jsr job
    lda $9f
    and #$7f
    clc
    adc $8c
    ldx ioPage
    ldy op
    cpy #$b2
    beq copyPages
    sta dest+1
    txa
    ldx dest+1
    jsr copyPages
    jsr checkMediaPC
    // SA 1, W only. The controller writes a dirty side before eviction.
    // Always flush directory writes. syncFat drains the final FAT side.
    lda $a9
    cmp #$80+writerSlot
    bne flushSide
    lda ioPage
    cmp #>buf
    beq flushSide
    rts
flushSide:
    ldx #0
    lda #$a2
job:
    jsr $959d
    cmp #2
    bcc !+
    cmp #8
    beq !protected+
    cmp #7
    bne !read+
    lda #$25
    jmp fail
!read:
    lda #$20
    jmp fail
!protected:
    lda #$26
    jmp fail
!:
    rts
copyPages:
    sta ptr+1
    stx dest+1
    ldy #0
    sty ptr
    sty dest
    ldx #2
!loop:
    lda (ptr),y
    sta (dest),y
    iny
    bne !loop-
    inc ptr+1
    inc dest+1
    dex
    bne !loop-
    rts
fail:
    pha
    cmp #$62
    beq !keep+
    cmp #$63
    beq !keep+
    cmp #$33
    beq !keep+
    lda #0
    sta mounted
    sta $87
    lda #$80
    sta $95
    jsr dropStreams
!keep:
    pla
    jmp burstError

// FAT12: byte offset n + floor(n/2). The whole table is contiguous,
// including entries 341 and 682 that straddle a sector boundary.
validCluster:
    lda cluster+1
    beq !low+
    cmp #2
    bcc !ok+
    bne corrupt
    lda cluster
    cmp #$cb
    bcs corrupt
    rts
!low:
    lda cluster
    cmp #2
    bcc corrupt
!ok:
    rts
corrupt:
    lda #$71
    jmp fail
fatPtr:
    jsr validCluster
    lda cluster+1
    lsr
    sta ptr+1
    lda cluster
    ror
    clc
    adc cluster
    sta ptr
    lda ptr+1
    adc cluster+1
    adc #>fat
    sta ptr+1
    ldy #0
    lda cluster
    and #1
    rts
getFat:
    jsr fatPtr
    lda (ptr),y
    sta next
    iny
    lda (ptr),y
    sta next+1
    lda cluster
    lsr
    bcc !even+
    ldx #4
!:
    lsr next+1
    ror next
    dex
    bne !-
!even:
    lda next+1
    and #15
    sta next+1
    rts
putFat:
    jsr fatPtr
    bne !odd+
    lda next
    sta (ptr),y
    iny
    lda (ptr),y
    and #$f0
    ora next+1
    sta (ptr),y
    rts
!odd:
    ldx #4
!:
    asl next
    rol next+1
    dex
    bne !-
    lda (ptr),y
    and #15
    ora next
    sta (ptr),y
    iny
    lda next+1
    sta (ptr),y
    rts
// LBA = 14 + (n-2)*2. Bound every directory walk to 713 clusters.
dataLba:
    jsr validCluster
    lda cluster
    asl
    sta lba
    lda cluster+1
    rol
    sta lba+1
    lda lba
    clc
    adc #10
    sta lba
    bcc !+
    inc lba+1
!:
    rts
advance:
    lda half
    eor #1
    sta half
    beq !chain+
    :incWord(lba)
    clc
    rts
!chain:
    jsr getFat
    cmp #15
    bne !+
    lda next
    cmp #$f8
    bcs !end+
!:
    :wordCopy(next,cluster)
    jsr dataLba
    clc
!end:
    rts

#if RAMBOARD
// Direct-mapped directory cache. Reserve $3f00 for CBM tags.
clearDir:
    lda #$ff
    ldx #30
!:
    sta $3c00,x
    dex
    bpl !-
    rts
readDir:
    jsr checkMediaPC
    lda lba
    and #15
    cmp #14
    bcs !miss+
    tax
    lda $3c00,x
    cmp lba
    bne !fill+
    lda $3c10,x
    cmp lba+1
    beq !cached+
!fill:
    txa
    pha
    asl
    adc #$20
    jsr readPage
    pla
    tax
    lda lba
    sta $3c00,x
    lda lba+1
    sta $3c10,x
!cached:
    txa
    asl
    adc #$20
    ldx #>buf
    jmp copyPages
!miss:
    jmp readBuf
#else
.label readDir = readBuf
#endif

rewindDir:
    lda #0
    sta suffixNo
    sta suffixHi
    sta half
    sta index
    :wordSet(count,713)
    :wordCopy(cwd,cluster)
    ora cluster
    bne !sub+
    :wordSet(lba,7)
    jmp readDir
!sub:
    jsr dataLba
    jmp readDir
// Return a private copy so a subsequent data transfer can reuse buf.
rawEntry:
    lda index
    cmp #16
    bcc !slot+
    lda cwd
    ora cwd+1
    bne !sub+
    inc lba
    lda lba
    cmp #14
    bcs !end+
    bcc !read+
!sub:
    jsr advance
    bcs !end+
    lda half
    bne !read+
    lda count
    bne !+
    dec count+1
!:
    dec count
    lda count
    ora count+1
    bne !read+
    jmp corrupt
!read:
    jsr readDir
    lda #0
    sta index
!slot:
    lda index
    sta entry
    inc index
    jsr slotPtr
    ldy #31
!:
    lda (ptr),y
    sta record,y
    dey
    bpl !-
    clc
!end:
    rts
slotPtr:
    lda entry
    .for (var i=0; i<5; i++) { asl }
    sta ptr
    lda #>buf
    adc #0
    sta ptr+1
    rts
nextEntry:
    lda #0
    sta hasLong
    sta seqNo
    sta visible
!read:
    jsr rawEntry
    bcs !end+
    lda record
    beq !end+
    cmp #$e5
    beq nextEntry
    lda record+11
    cmp #15
    bne !+
    jsr takeLong
    jmp !read-
!:
    and #8
    bne nextEntry
    jsr checkLong
    clc
    rts
!end:
    sec
    rts

// Parse one PETSCII component. X indexes the command, '=' separates R names.
parseName:
    stx component
    lda #0
    sta needLong
    sta longLen
    sta lowerBits
    sta upperBits
    lda cmd,x
    cmp #$2e
    bne !+
    jmp parseShort
!:
    lda #0
    sta extension
    ldy #0
!loop:
    lda cmd,x
    beq !end+
    cmp #$3d
    beq !end+
    cmp #$2a
    beq !short+
    cmp #$3f
    beq !short+
    jsr noteCase
    cmp #32
    bcc !bad+
    cmp #$7e
    beq !char+
    cmp #$60
    bcs !bad+
    cmp #32
    beq !long+
    cmp #$2e
    bne !char+
    lda extension
    bne !long+
    inc extension
    ldy #$ff
    bne !next+
!char:
    stx cursor
    lda cmd,x
    jsr upper
    ldx #13
!illegal:
    cmp forbidden,x
    beq !bad+
    dex
    bpl !illegal-
    ldx cursor
    cpy #8
    bcs !long+
    cpy #3
    bcc !next+
    lda extension
    beq !next+
!long:
    inc needLong
!next:
    iny
    inx
    inc longLen
    lda longLen
    cmp #17
    bcc !loop-
!bad:
    jmp syntax
!end:
    lda needLong
    beq !short+
    lda cmd-1,x
    cmp #32
    beq !bad-
    cmp #$2e
    beq !bad-
    rts
!short:
    ldx component
parseShort:
    lda #0
    sta extension
    ldy #10
    lda #32
!:
    sta name,y
    dey
    bpl !-
    ldy #0
    lda cmd,x
    cmp #$2e
    bne !loop+
    sta name
    inx
    lda cmd,x
    cmp #$2e
    beq !+
    jmp syntax
!:
    sta name+1
    inx
    lda cmd,x
    beq !+
    jmp syntax
!:
    rts
!loop:
    lda cmd,x
    beq !done+
    cmp #13
    beq !done+
    cmp #$3d
    beq !done+
    cmp #$2e
    beq !ext+
    cmp #$2a
    bne !+
    jmp star
!:
    cpy #8
    bcc !+
    lda extension
    beq syntax
!:
    cpy #11
    bcs syntax
    lda cmd,x
    cmp #$c1
    bcc !+
    and #$7f
!:
    cmp #$7e
    beq !+
    cmp #$61
    bcc !+
    cmp #$7b
    bcs syntax
    and #$df
!:
    cmp #$21
    bcc syntax
    cmp #$7f
    bcs syntax
    cmp #$3f
    bne !+
    lda pattern
    beq syntax
    lda #$3f
    bne !accept+
!:
    stx cursor
    ldx #13
!illegal:
    cmp forbidden,x
    beq syntax
    dex
    bpl !illegal-
    ldx cursor
!accept:
    sta name,y
    iny
    inx
    bne !loop-
!ext:
    cpy #0
    beq syntax
    lda extension
    bne syntax
    inc extension
    ldy #8
    inx
    bne !loop-
!done:
    cpy #0
    beq syntax
    rts
forbidden:
    .byte $22,$2a,$2b,$2c,$2f,$3a,$3b,$3c,$3e,$3f,$5b,$5c,$5d,$7c
syntax:
    lda #$33
    jmp fail
// A trailing star matches the rest of the short name. Only reads use patterns.
star:
    lda pattern
    beq syntax
    inx
    lda cmd,x
    bne syntax
    lda #$3f
!:
    cpy #11
    bcs !+
    sta name,y
    iny
    bne !-
!:
    rts
find:
    jsr rewindDir
!again:
    jsr nextEntry
    bcs !end+
    lda pattern
    beq !+
    lda record+11
    and #16
    bne !again-
!:
    lda visible
    beq !alias+
    cmp longLen
    bne !alias+
    ldx component
    ldy #0
!long:
    lda display,y
    jsr upper
    sta column
    lda cmd,x
    jsr upper
    cmp column
    bne !alias+
    inx
    iny
    cpy visible
    bne !long-
    beq !found+
!alias:
    lda needLong
    bne !again-
    ldx #10
!match:
    lda name,x
    cmp #$3f
    beq !+
    cmp record,x
    bne !again-
!:
    dex
    bpl !match-
!found:
    clc
!end:
    rts
requireName:
    jsr parseName
    lda cmd,x
    cmp #$3d
    beq syntax
    jsr find
    bcc !+
missing:
    lda #$62
    jmp fail
!:
    rts
beginPC:
    jsr checkClosed
ensureVolume:
    lda #0
    sta pattern
    lda mounted
    beq !remount+
    lda $25
    bne !remount+
    bit $4000
    bpl !remount+
    rts
!remount:
    jsr dropStreams
    jmp mount
pcDos:
    lda cmd
    cmp #$56
    bne !+
    jmp validatePC
!:
    cmp #$4e
    bne !+
    jmp formatPC
!:
    jsr beginPC
    lda cmd+1
    cmp #$44
    bne !+
    lda cmd
    cmp #$4d
    bne !rd+
    jmp makeDir
!rd:
    cmp #$52
    bne !+
    jmp removeDir
!:
    lda cmd
    cmp #$49
    bne !+
    jsr mount
    jmp $804c
!:
    cmp #$43
    beq cd
    cmp #$53
    bne !+
    jmp scratch
!:
    cmp #$52
    bne !+
    jmp rename
!:
    jmp $802d
cd:
    lda cmd+1
    cmp #$44
    bne badCD
    lda cmd+2
    cmp #$5f
    beq parent
    cmp #$2f
    bne !colon+
    lda cmd+3
    beq root
    bne !find+
!colon:
    cmp #$3a
    bne badCD
    lda cmd+3
    cmp #$5f
    bne !+
    lda cmd+4
    beq parent
    bne !find+
!:

    cmp #$2f
    bne !+
    lda cmd+4
    bne badCD
    beq root
!:
    cmp #$2e
    bne !find+
    lda cmd+4
    cmp #$2e
    bne !find+
    lda cmd+5
    beq parent
badCD: jmp syntax
parent:
    lda cwd
    ora cwd+1
    beq root
    lda #$2e
    sta cmd+3
    sta cmd+4
    lda #0
    sta cmd+5
!find:
    ldx #3
    jsr requireName
    lda record+11
    and #16
    beq noCD
    :wordCopy(record+26,cluster)
    ora cluster
    beq root
    jsr validCluster
    :wordCopy(cluster,cwd)
    jmp $804c
root:
    :wordSet(cwd,0)
    jmp $804c

noCD: jmp missing
pcOpen:
    jsr ensureVolume
    ldx $52
    lda $a8,x
    cmp #$ff
    bne noSlot
    lda kind
    cmp #2
    beq noSlot
    jsr suspend
    lda #$ff
    sta owner
    lda #0
    sta pos
    sta pos+1
    sta half
    ldx #0
    lda cmd
    cmp #$24
    bne !+
    jsr checkClosed
    jmp listing
!:
    jsr openOptions
    lda access
    cmp #$52
    beq !+
    bit mode
    bmi noSlot
    lda slots+writerSlot
    bpl noSlot
    jmp create
noSlot:
    jmp busy
!:
    inc pattern
    jsr requireName
    :wordCopy(lba,readKey)
    lda entry
    sta readKey+2
    lda slots+writerSlot
    bmi !+
    ldx #2
!compare:
    lda readKey,x
    cmp location,x
    bne !+
    dex
    bpl !compare-
    jmp busy
!:
    lda record+11
    and #16
    beq !+
    jmp missing
!:
    ldx #3
!:
    lda record+28,x
    sta remaining,x
    dex
    bpl !-
    lda remaining+3
    bne invalidFile
    lda remaining+2
    cmp #12
    bcs invalidFile
    ora remaining
    ora remaining+1
    bne !+
    jsr validateLoad
    // IEC EOI accompanies a byte. A NUL sentinel gives GET# "" and ST=64.
    lda #0
    sta buf
    inc remaining
    lda #1
    jmp openRead
!:
    jsr validateLoad
    :wordCopy(record+26,cluster)
    jsr dataLba
    jsr readBuf
    lda #0
    sta half
    lda #1
    bne openRead
invalidFile:
    jmp corrupt
listing:
    lda #1
    sta line
    lda #4
    sta line+1
    jsr blankLine
    jsr directoryTitle
    jsr rewindDir
    lda #0
    sta phase
    sta cursor
    lda #32
    sta limit
    lda #2
openRead:
    sta kind
    bit mode
    bpl !+
    jmp burstData
!:
    ldx #writerSlot-1
!slot:
    lda slots,x
    bmi !found+
    dex
    bpl !slot-
    jmp busy
!found:
    stx active
    stx owner
    lda record+26
    sta originLo,x
    lda record+27
    sta originHi,x
    lda record+28
    sta sizeLo,x
    lda record+29
    sta sizeMid,x
    lda record+30
    sta sizeHi,x
    // Last three bytes of each reader slot identify its directory entry.
    txa
    asl
    asl
    asl
    asl
    tay
    lda readKey
    sta stream+13,y
    lda readKey+1
    sta stream+14,y
    lda readKey+2
    sta stream+15,y
    stx $50
    ldy $52
    tya
    sta slots,x
    txa
    sta $00a8,y
    lda #$88
    sta ready,x
    jsr sendByte
    jmp $804c

// Save only the sector cursor. IEC keeps the prefetched byte and EOI
// independently in CHNDAT and CHNRDY for each logical channel.
suspend:
    lda active
    bmi !done+
    asl
    asl
    asl
    asl
    tay
    ldx #0
!:
    lda lba,x
    sta stream,y
    iny
    inx
    cpx #half-lba+1
    bne !-
    lda #$ff
    sta active
!done:
    rts
selectStream:
    cpx active
    beq !done+
    txa
    pha
    jsr suspend
    pla
    sta active
    asl
    asl
    asl
    asl
    tay
    ldx #0
!:
    lda stream,y
    sta lba,x
    iny
    inx
    cpx #half-lba+1
    bne !-
    ldx active
!done:
    rts
pcGet:
    lda mode
    beq !rom+
    ldx $50
    cpx #writerSlot
    bcc !reader+
    bne !rom+
    jsr selectStream
    jmp updateAdvance
!reader:
    lda ready,x
    and #8
    bne !next+
    lda #0
    sta ready,x
    rts
!rom:
    jmp $9303
!next:
    jsr selectStream
    cpx owner
    beq sendByte
    stx owner
    lda pos+1
    cmp #2
    beq sendByte
    jsr readBuf
sendByte:
    lda kind
    cmp #2
    beq listByte
    lda pos+1
    cmp #2
    bne !get+
    jsr advance
    bcc !+
    jmp corrupt
!:
    jsr readBuf
    lda #0
    sta pos+1
!get:
    ldx pos
    lda pos+1
    beq !lo+
    lda buf+256,x
    jmp !got+
!lo:
    lda buf,x
!got:
    ldx active
    sta value,x
    :incWord(pos)
    jsr consume
    bne !done+
lastByte:
    ldx active
    lda #$80
    sta ready,x
!done:
    rts
consume:
    lda remaining
    bne !+
    lda remaining+1
    bne !dec+
    dec remaining+2
!dec:
    dec remaining+1
!:
    dec remaining
    lda remaining
    ora remaining+1
    ora remaining+2
    rts
listByte:
    ldx cursor
    cpx limit
    bne !+
    jsr listLine
    ldx #2
!:
    lda line,x
    ldy active
    sta value,y
    inx
    stx cursor
    cpx limit
    bne !+
    lda phase
    bne lastByte
!:
    rts
// Each BASIC line is 30 bytes. KERNAL/BASIC relinks the nonzero links.
blankLine:
    lda #32
    ldx #30
!:
    sta line,x
    dex
    cpx #5
    bne !-
    lda #1
    sta line+2
    sta line+3
    lda #0
    sta line+4
    sta line+5
    sta line+31
    rts
.encoding "ascii"
title: .text "PC FAT12"
titleId: .text "PC 12"
prg: .text "PRG"
usr: .text "USR"
dir: .text "DIR"
seq: .text "SEQ"
freeText: .text "BLOCKS FREE."
listLine:
    jsr blankLine
!next:
    jsr nextEntry
    bcc !item+
    jmp listEnd
!item:
    lda record
    cmp #$2e
    bne !+
    lda record+1
    cmp #32
    beq !next-
!:
    // The BPB requires two 512-byte sectors per allocation unit.
    lda record+11
    and #16
    bne !align+
    lda record+30
    sta line+5
    lda record+29
    sta line+4
    and #3
    ora record+28
    pha
    lsr line+5
    ror line+4
    lsr line+5
    ror line+4
    pla
    beq !align+
    :incWord(line+4)
!align:
    // BASIC prints the line number without leading zeroes.
    ldy #6
    lda line+5
    bne !quote+
    lda line+4
    cmp #100
    bcs !quote+
    iny
    cmp #10
    bcs !quote+
    iny
!quote:
    sty column
    lda #$22
    sta line,y
    iny
    jsr displayName
    lda #$22
    sta line,y
    // Display hint only. The suffix stays part of the 8.3 name.
    ldy #dir-prg
    lda record+11
    and #16
    bne !show+
    ldy #0
    ldx #2
!:
    lda record+8,x
    cmp prg,x
    bne !usr+
    dex
    bpl !-
    bmi !show+
!usr:
    ldy #usr-prg
    ldx #2
!:
    lda record+8,x
    cmp usr,x
    bne !default+
    dex
    bpl !-
    bmi !show+
!default:
    ldy #seq-prg
!show:
    ldx column
    lda prg,y
    sta line+19,x
    lda prg+1,y
    sta line+20,x
    lda prg+2,y
    sta line+21,x
    lda record+11
    lsr
    bcc !+
    lda #$3c             // CBM locked file marker
    sta line+22,x
!:
    rts
listEnd:
    :wordSet(cluster,2)
!loop:
    jsr getFat
    ora next
    bne !+
    :incWord(line+4)
!:
    :incWord(cluster)
    lda cluster+1
    cmp #2
    bne !loop-
    lda cluster
    cmp #$cb
    bne !loop-
    ldx #11
!:
    lda freeText,x
    sta line+6,x
    dex
    bpl !-
    lda #0
    sta line+32
    sta line+33
    inc phase
    lda #34
    sta limit
    rts

pcClose:
    lda mode
    bne !+
    jmp $995c
!:
    ldy $52
    cpy #15
    beq !all+
    lda $00a8,y
    cmp #$ff
    beq !done+
    and #$0f
    tax
    cpx #writerSlot
    bne !release+
!all:
    lda slots+writerSlot
    bmi !drop+
    ldx #writerSlot
    jsr selectStream
    jsr finishWrite
    lda #$ff
    sta owner
    ldy $52
    cpy #15
    beq !drop+
    ldx #writerSlot
!release:
    lda #$ff
    sta slots,x
    sta $00a8,y
    cpx active
    bne !done+
    sta active
    lda #0
    sta kind
!done:
    rts
!drop:
    jmp dropStreams
pcPut:
    lda mode
    beq !rom+
    lda $53
    bmi !rom+
    lda $52
    cmp slots+writerSlot
    bne !rom+
    ldx #writerSlot
    jsr selectStream
    jmp receive
!rom:
    jmp $8e78
// The writer cursor points at the staged TALK byte. GET and PUT both
// advance it once. At EOF the next PUT grows the file instead.
receive:
    lda resume
    bne !store+
    lda half
    bne !second+
    jsr allocate
    jmp !fresh+
!second:
    :incWord(lba)
!fresh:
    // The unused tail of a new sector must not expose stale drive RAM.
    lda #0
    tax
!:
    sta writeData,x
    sta writeData+256,x
    inx
    bne !-
    inc resume
!store:
    jsr updatePtr
    lda $54
    sta (ptr),y
    lda #1
    sta dirty
    cmp writeState
    bne !+
    inc writeState
!:
    jsr bytesLeft
    bne updateAdvance
    sta writeState
    inc sizeLo+writerSlot
    bne !move+
    inc sizeMid+writerSlot
    bne !move+
    inc sizeHi+writerSlot
    jmp !move+
updateAdvance:
    jsr consume
!move:
    :incWord(pos)
    lda pos+1
    cmp #2
    bne updateReady
    jsr flushUpdate
    lda #0
    sta pos+1
    sta resume
    jsr bytesLeft
    beq !eof+
    jsr advance
    bcc readUpdate
    jmp corrupt
!eof:
    lda half
    eor #1
    sta half
    jmp updateReady
readUpdate:
    lda #>writeData
    jsr readPage
    lda #1
    sta resume
updateReady:
    jsr bytesLeft
    beq !end+
    jsr updatePtr
    lda (ptr),y
    sta value+writerSlot
    lda remaining
    eor #1
    ora remaining+1
    ora remaining+2
    beq !last+
    lda #$89
    bne !set+
!last:
    lda #$81
    bne !set+
!end:
    lda #1
!set:
    sta ready+writerSlot
    rts
updatePtr:
    lda #0
    sta ptr
    lda #>writeData
    ora pos+1
    sta ptr+1
    ldy pos
    rts
bytesLeft:
    lda remaining
    ora remaining+1
    ora remaining+2
    rts
flushUpdate:
    lda dirty
    beq !done+
    lda #>writeData
    jsr writePage
    lda #0
    sta dirty
!done:
    rts

// For SAVE stage one complete sector before making the job dirty.
// No FAT or directory entry is committed until CLOSE.
openOptions:
    lda #0
    sta replace
    ldx #0
    lda cmd
    cmp #$40
    bne !+
    inc replace
    inx
!:
    lda cmd,x
    cmp #$30
    bne !+
    lda cmd+1,x
    cmp #$3a
    bne !+
    inx
!:
    lda cmd,x
    cmp #$3a
    bne !+
    inx
!:
    stx scanStart
    lda #$52
    ldy $52
    cpy #1
    bne !+
    lda #$57
!:
    sta access
!scan:
    lda cmd,x
    beq !end+
    inx
    cmp #$2c
    bne !scan-
    lda #0
    sta cmd-1,x
    lda cmd,x
    cmp #$53
    beq !type+
    cmp #$50
    beq !type+
    cmp #$55
    bne !access+
!type:
    inx
    lda cmd,x
    beq !end+
    cmp #$2c
    bne invalidName
    inx
    lda cmd,x
!access:
    cmp #$57
    beq !mode+
    cmp #$52
    beq !mode+
    cmp #$41
    beq !mode+
    cmp #$4d
    bne invalidName
!mode:
    sta access
    lda cmd+1,x
    bne invalidName
!end:
    lda replace
    beq !+
    lda access
    cmp #$57
    bne invalidName
!:
    ldx scanStart
    rts
invalidName:
    jmp syntax
exists:
    lda #$63
    jmp fail
full:
    lda #$72
    jmp fail

create:
    lda cmd,x
    cmp #$2e
    beq invalidName
    jsr parseName
    lda cmd,x
    bne invalidName
    jsr resetFile
    jsr find
    bcs !new+
    jsr writable
    jsr checkReaders
    jsr validateChain
    jsr remember
    lda access
    cmp #$57
    beq !overwrite+
    inc writeState
    jsr openUpdate
    jmp writer
!overwrite:
    lda replace
    beq exists
    :wordCopy(record+26,previous)
    lda #0
    sta half
    jmp writer
!new:
    lda access
    cmp #$57
    beq !+
    jmp missing
!:
    jsr freeSlot
    lda needLong
    beq !+
    jsr writeLong
!:
    jsr initEntry
    lda needLong
    beq !+
    // Publish a valid empty short entry alongside the new VFAT slots.
    jsr commitEntry
!:
    lda #0
    sta half
writer:
    // Other readers can reuse record while this channel is suspended.
    ldx #31
!:
    lda record,x
    sta writeEntry,x
    dex
    bpl !-
    lda #writerSlot
    sta active
    ldx $52
    stx slots+writerSlot
    lda #$40+writerSlot
    ldy access
    cpy #$57
    bne !+
    lda #1
    sta ready+writerSlot
    lda #$80+writerSlot
!:
    sta $a8,x
    jmp $804c
// Do not release a chain still referenced by an open reader.
checkReaders:
    ldx #0
    ldy #0
!loop:
    lda slots,x
    bmi !next+
    lda stream+13,y
    cmp lba
    bne !next+
    lda stream+14,y
    cmp lba+1
    bne !next+
    lda stream+15,y
    cmp entry
    bne !next+
    jmp busy
!next:
    tya
    clc
    adc #16
    tay
    inx
    cpx #writerSlot
    bne !loop-
    rts
resetFile:
    lda #0
    sta resume
    sta dirty
    sta writeState
    sta sizeLo+writerSlot
    sta sizeMid+writerSlot
    sta sizeHi+writerSlot
    sta remaining
    sta remaining+1
    sta remaining+2
    sta first
    sta first+1
    sta start
    sta start+1
    sta previous
    sta previous+1
    rts
freeSlot:
    jsr chooseCase
    lda #0
    sta runLength
    lda needLong
    beq !start+
    lda longLen
    cmp #16
    bne !+
    ldx component
    lda cmd+14,x
    cmp #$23
    beq !reserved+
    lda cmd+13,x
    cmp #$23
    bne !+
!reserved:
    jmp syntax
!:
    lda #0
    sta lowerBits
    jsr makeAlias
    lda longLen
    cmp #14
    lda #1
    adc #0
    sta needLong
!start:
    jsr rewindDir
!slot:
    jsr rawEntry
    bcs !grow+
    lda record
    beq !free+
    cmp #$e5
    beq !free+
    lda #0
    sta runLength
    beq !slot-
!free:
    lda needLong
    sec
    sbc runLength
    beq !found+
    jsr saveSlot
    inc runLength
    jmp !slot-
!found:
    jmp remember
!grow:
    lda cwd
    ora cwd+1
    bne !+
    jmp full
!:
    :wordCopy(cluster,start)
    jsr allocate
    jsr clearCluster
    jsr syncFat
    jsr resetFile
    jmp freeSlot
remember:
    :wordCopy(lba,location)
    lda entry
    sta location+2
    rts
allocate:
    :wordSet(cluster,1)
!scan:
    :incWord(cluster)
    lda cluster+1
    cmp #2
    bne !+
    lda cluster
    cmp #$cb
    bcc !+
    jmp full
!:
    jsr getFat
    ora next
    bne !scan-
    :wordCopy(cluster,tempWord)
    :wordSet(next,$fff)
    jsr putFat
    lda start
    ora start+1
    bne !link+
    :wordCopy(cluster,first)
    jmp !allocated+
!link:
    :wordCopy(start,cluster)
    :wordCopy(tempWord,next)
    jsr putFat
    :wordCopy(tempWord,cluster)
!allocated:
    :wordCopy(cluster,start)
    jmp dataLba

openUpdate:
    lda record+28
    sta sizeLo+writerSlot
    lda record+29
    sta sizeMid+writerSlot
    lda record+30
    sta sizeHi+writerSlot
    :wordCopy(record+26,first)
    ora first
    beq tailPosition
    :wordCopy(first,cluster)
!last:
    jsr getFat
    cmp #15
    beq !tail+
    :wordCopy(next,cluster)
    jmp !last-
!tail:
    :wordCopy(cluster,start)
    lda access
    cmp #$4d
    bne tailPosition
    jmp modifyStart
tailPosition:
    lda #0
    sta resume
    sta half
    :wordCopy(start,cluster)
    ora cluster
    beq !done+
    jsr dataLba
    lda sizeLo+writerSlot
    sta pos
    lda sizeMid+writerSlot
    and #1
    sta pos+1
    ora pos
    pha
    lda sizeMid+writerSlot
    lsr
    and #1
    sta half
    beq !+
    pla
    beq !done+
    :incWord(lba)
    jmp readUpdate
!:
    pla
    beq !done+
    jmp readUpdate
!done:
    jmp updateReady
finishWrite:
    jsr flushUpdate
    lda writeState
    cmp #1
    beq !done+
    bcs !entry+
    jsr syncFat
!entry:
    ldx #31
!:
    lda writeEntry,x
    sta record,x
    dex
    bpl !-
    :wordCopy(first,record+26)
    lda sizeLo+writerSlot
    sta record+28
    lda sizeMid+writerSlot
    sta record+29
    lda sizeHi+writerSlot
    sta record+30
    // Keep creation time on existing files. Update access and write dates.
    ldx #3
!:
    lda fatStamp,x
    sta record+22,x
    dex
    bpl !-
    :wordCopy(fatStamp+2,record+18)
    jsr commitEntry
    :wordCopy(previous,cluster)
    ora cluster
    beq !done+
    jsr releaseChain
    jmp syncFat
!done:
    rts
// No RTC. FAT stores local time in two-second units, year relative to 1980.
.const fixedDate = ((2026-1980)<<9) | (12<<5) | 19
.const fixedTime = 12<<11
fatStamp:
    // Creation time/date, access date, high cluster word, write time/date.
    .word fixedTime, fixedDate, fixedDate, 0, fixedTime, fixedDate
initEntry:
    lda #0
    ldx #31
!:
    sta record,x
    dex
    bpl !-
    ldx #10
!:
    lda name,x
    sta record,x
    dex
    bpl !-
    lda lowerBits
    sta record+12
    ldx #11
!:
    lda fatStamp,x
    sta record+14,x
    dex
    bpl !-
    :wordCopy(first,record+26)
    rts

syncFat:
    :wordSet(lba,1)
!copy:
    lda #>fat
!sector:
    jsr writePage
    inc lba
    lda ioPage
    clc
    adc #2
    cmp #$0c
    bne !sector-
    lda lba
    cmp #4
    beq !copy-
    bit $87
    bpl !done+
    jmp flushSide
!done:
    rts
commitEntry:
#if RAMBOARD
    jsr clearDir
#endif
    :wordCopy(location,lba)
    lda location+2
    sta entry
    jsr readBuf
    jsr slotPtr
    ldy #31
!:
    lda record,y
    sta (ptr),y
    dey
    bpl !-
    jmp writeBuf

fileCommand:
    lda cmd+1
    cmp #$3a
    beq !+
    jmp syntax
!:
    ldx #2
    rts
mutableFile:
    jsr requireName
    jsr writable
    jmp remember
writable:
    lda hasLong
    bmi !reject+
    lda record+11
    and #$11
    beq !+
!reject:
    lda #$26
    jmp fail
!:
    rts
rename:
    jsr fileCommand
    jsr parseName
    lda cmd,x
    cmp #$3d
    beq !+
    jmp syntax
!:
    inx
    stx scanStart
    jsr find
    bcs !+
    jmp exists
!:
    ldx scanStart
    jsr mutableFile
    jsr saveOld
    ldx #2
    jsr parseName
    jsr chooseCase
    lda needLong
    ora oldSlots
    beq !replace+
    jsr resetFile
    jsr freeSlot
    lda needLong
    beq !replace+
    jsr writeLong
!replace:
    ldx #31
!copy:
    lda savedEntry,x
    cpx #11
    bcs !+
    lda name,x
!:
    sta record,x
    dex
    bpl !copy-
    lda lowerBits
    sta record+12
    jsr commitEntry
    lda needLong
    ora oldSlots
    beq !+
    jsr deleteOld
!:
    jmp $804c
scratch:
    jsr fileCommand
    jsr mutableFile
    jsr saveOld
    jsr validateChain
    :wordCopy(record+26,cluster)
    ora cluster
    beq eraseEntry
    jsr releaseChain
eraseEntry:
    jsr deleteOld
    jsr syncFat
    lda #1
    sta $4d
    ldy #0
    jmp $805d
releaseChain:
!free:
    jsr getFat
    :wordCopy(next,tempWord)
    :wordSet(next,0)
    jsr putFat
    :wordCopy(tempWord,cluster)
    cmp #15
    bne !free-
    lda cluster
    cmp #$f8
    bcc !free-
    rts

// Validate the exact chain length before streaming bytes or freeing clusters.
// A cyclic or truncated chain must never reach the write path.
validateChain:
    lda record+31
    bne !bad+
    lda record+30
    cmp #12
    bcs !bad+
    sta count+1
    lda record+29
    sta count
    and #3
    ora record+28
    pha
    lsr count+1
    ror count
    lsr count+1
    ror count
    pla
    beq !+
    :incWord(count)
!:
    :wordCopy(record+26,cluster)
    lda count
    ora count+1
    bne !walk+
    lda cluster
    ora cluster+1
    bne !bad+
    rts
!walk:
    jsr getFat
    lda count
    bne !+
    dec count+1
!:
    dec count
    :wordCopy(next,cluster)
    lda count
    ora count+1
    bne !walk-
    lda cluster+1
    cmp #15
    bne !bad+
    lda cluster
    cmp #$f8
    bcc !bad+
    rts
!bad:
    jmp corrupt

clearSector:
    ldx #0
    txa
!:
    sta buf,x
    sta buf+256,x
    inx
    bne !-
    rts
clearCluster:
    jsr clearSector
    jsr writeBuf
    :incWord(lba)
    jmp writeBuf

dirName:
    lda cmd+2
    cmp #$3a
    bne !bad+
    lda cmd+3
    cmp #$2e
    beq !bad+
    ldx #3
    jsr parseName
    lda cmd,x
    bne !bad+
    rts
!bad:
    jmp syntax
makeDir:
    jsr dirName
    jsr find
    bcs !+
    jmp exists
!:
    jsr resetFile
    jsr freeSlot
    jsr allocate
    lda needLong
    beq !+
    jsr writeLong
    jsr dataLba
!:
    jsr initEntry
    lda #16
    sta record+11
    jsr clearSector
    ldx #10
    lda #32
!:
    sta buf,x
    sta buf+32,x
    dex
    bpl !-
    lda #$2e
    sta buf
    sta buf+32
    sta buf+33
    lda #16
    sta buf+11
    sta buf+43
    ldx #11
!:
    lda fatStamp,x
    sta buf+14,x
    sta buf+46,x
    dex
    bpl !-
    :wordCopy(first,buf+26)
    :wordCopy(cwd,buf+58)
    jsr writeBuf
    :incWord(lba)
    jsr clearSector
    jsr writeBuf
    jsr syncFat
    jsr commitEntry
    jmp $804c

denied:
    lda #$26
    jmp fail
removeDir:
    jsr dirName
    jsr find
    bcc !+
    jmp missing
!:
    lda hasLong
    bmi denied
    lda record+11
    and #$11
    cmp #16
    bne denied
    jsr remember
    jsr saveOld
    :wordCopy(record+26,cluster)
    jsr validCluster
    :wordCopy(cwd,upperDir)
    :wordCopy(cluster,child)
    :wordCopy(child,cwd)
    jsr checkDots
!scan:
    jsr rawEntry
    bcs !empty+
    lda record
    beq !empty+
    cmp #$e5
    beq !scan-
    :wordCopy(upperDir,cwd)
    lda #$71
    jmp $807c
!empty:
    :wordCopy(upperDir,cwd)
    :wordCopy(child,cluster)
    jsr releaseChain
    jsr deleteOld
    jsr syncFat
    jmp $804c
checkDots:
    jsr rewindDir
    jsr rawEntry
    ldx #0
    jsr checkDot
    jsr rawEntry
    ldx #2
    jmp checkDot
// X selects child or upperDir. Require real dot entries before RD or V.
checkDot:
    lda record+11
    and #16
    beq !bad+
    lda record
    cmp #$2e
    bne !bad+
    lda #32
    cpx #0
    beq !+
    lda #$2e
!:
    cmp record+1
    bne !bad+
    lda child,x
    cmp record+26
    bne !bad+
    lda child+1,x
    cmp record+27
    bne !bad+
    ldy #10
!:
    lda record,y
    cmp #32
    bne !bad+
    dey
    cpy #1
    bne !-
    rts
!bad:
    jmp corrupt

// Keep the cycle count in the WD177x data loop unchanged. $96 is the
// native head number. On PC disks the ID field must use the other number.
formatSide:
    pha
    lda mode
    eor $96
    sta $38
    pla
    jmp $cfe3

// N[0]:LABEL,ID runs the ROM's verified FORMATDK job. Without the ID,
// require a compatible BPB and replace only the filesystem.
formatPC:
    jsr checkClosed
    ldx #1
    lda cmd,x
    cmp #$30
    bne !+
    inx
!:
    lda cmd,x
    cmp #$3a
    bne !bad+
    inx
    ldy #0
!label:
    lda cmd,x
    beq !end+
    cmp #$2c
    beq !end+
    cpy #11
    bcs !bad+
    jsr upper
    cmp #32
    bcc !bad+
    cmp #$5b
    bcs !bad+
    stx cursor
    ldx #13
!check:
    cmp forbidden,x
    beq !bad+
    dex
    bpl !check-
    ldx cursor
    sta name,y
    iny
    inx
    bne !label-
!bad:
    jmp syntax
!end:
    cpy #0
    beq !bad-
    lda name
    cmp #32
    beq !bad-
    lda #32
!pad:
    cpy #11
    beq !+
    sta name,y
    iny
    bne !pad-
!:
    lda cmd,x
    bne !full+
    // Always re-read the BPB. The old FATs may be damaged.
    jsr checkBPB
    lda #$38
    sta formatId
    lda #$31
    sta formatId+1
    jmp !filesystem+
!full:
    lda cmd+1,x
    beq !bad-
    sta formatId
    lda cmd+2,x
    beq !bad-
    sta formatId+1
    lda cmd+3,x
    bne !bad-
    jsr prepareGeometry
    lda #80
    sta $9a
    lda #$e5
    sta $9b
    lda #1
    sta $0b
    lda #0
    sta $0c
    tax
    lda #$f0
    jsr job
    lda #$f5
    sta $9b           // Normal verification compares against the controller cache.
    jsr resetCache
!filesystem:
    inc mounted       // Enable media-change checks during filesystem writes.
    jsr clearSector
    ldx #10
!:
    lda boot,x
    sta buf,x
    lda name,x
    sta buf+43,x
    dex
    bpl !-
    ldx #16
!:
    lda geometry,x
    sta buf+11,x
    dex
    bpl !-
    lda #$29
    sta buf+38
    :wordCopy(formatId,buf+39)
    lda #$81
    sta buf+41
    lda #$15
    sta buf+42
    ldx #9
!:
    lda fsType,x
    sta buf+54,x
    dex
    bpl !-
    lda #$55
    sta buf+510
    lda #$aa
    sta buf+511
    :wordSet(lba,0)
    jsr writeBuf
    ldx #0
    txa
!:
    .for (var i=0; i<6; i++) {
        sta fat+i*256,x
    }
    inx
    bne !-
    lda #$f9
    sta fat
    lda #$ff
    sta fat+1
    sta fat+2
    jsr syncFat
    jsr clearSector
    ldx #10
!:
    lda name,x
    sta buf,x
    dex
    bpl !-
    lda #8
    sta buf+11
    ldx #11
!:
    lda fatStamp,x
    sta buf+14,x
    dex
    bpl !-
!:
    jsr writeBuf
    jsr clearSector
    inc lba
    lda lba
    cmp #14
    bne !-
    jsr mount
    jmp $804c
boot:
    .byte $eb,$3c,$90
    .text "CBM1581 "
fsType:
    .text "FAT12   "
    .byte $cd,$18

// P on R, A or M. Normalize the offset before touching the cursor.
seekPC:
    jsr seekOffset
    lda cmd+1
    cmp #$60
    bcc !+
    sbc #$60
!:
    cmp #15
    bcs !channel+
    tay
    lda $00a8,y
    cmp #$ff
    beq !channel+
    tax
    bmi !type+
    and #15
    tax
    lda kind
    cmp #2
    bne !file+
!type:
    lda #$64
    jmp $807c
!channel:
    jmp busy
!file:
    lda cmd+5
    bne !past+
    sec
    lda sizeLo,x
    sbc cmd+2
    sta seekLeft
    lda sizeMid,x
    sbc cmd+3
    sta seekLeft+1
    lda sizeHi,x
    sbc cmd+4
    sta seekLeft+2
    bcc !past+
    ora seekLeft
    ora seekLeft+1
    bne !valid+
    cpx #writerSlot
    beq !valid+
!past:
    lda #$50
    jmp $807c
!valid:
    jsr checkMediaPC
    jsr selectStream
    cpx #writerSlot
    bne !reader+
    jsr flushUpdate
    lda seekLeft
    ora seekLeft+1
    ora seekLeft+2
    bne !inside+
    sta remaining
    sta remaining+1
    sta remaining+2
    jsr tailPosition
    jmp $804c
!inside:
    :wordCopy(first,cluster)
    jmp !size+
!reader:
    stx owner
    lda originLo,x
    sta cluster
    lda originHi,x
    sta cluster+1
!size:
    :wordCopy(seekLeft,remaining)
    lda seekLeft+2
    sta remaining+2
    // The full FAT is already in RAM. Walk offset / 1024 links.
    :wordCopy(cmd+3,count)
    lsr count+1
    ror count
    lsr count+1
    ror count
!walk:
    lda count
    ora count+1
    beq !found+
    jsr getFat
    :wordCopy(next,cluster)
    lda count
    bne !+
    dec count+1
!:
    dec count
    jmp !walk-
!found:
    jsr dataLba
    lda cmd+3
    lsr
    and #1
    sta half
    beq !+
    :incWord(lba)
!:
    lda cmd+2
    sta pos
    lda cmd+3
    and #1
    sta pos+1
    lda active
    cmp #writerSlot
    bne !+
    jsr readUpdate
    jmp $804c
!:
    jsr readBuf
    // TALK sends the prefetched byte, including after a previous EOI.
    ldx active
    lda #$88
    sta ready,x
    jsr sendByte
    jmp $804c

// VFAT stores 13 little-endian UTF-16 units per slot, highest ordinal
// first. Keep only the part that fits the Commodore directory.
lfnOffsets:
    .byte 1,3,5,7,9,14,16,18,20,22,24,28,30
upper:
    cmp #$c1
    bcc !+
    and #$7f
!:
    cmp #$61
    bcc !+
    cmp #$7b
    bcs !+
    and #$df
!:
    rts
takeLong:
    lda record
    and #$40
    beq !continue+
    lda hasLong
    bne !bad+
    lda record
    eor #$40
    cmp #21
    bcs !bad+
    sta hasLong
    sta seqNo
    lda record+13
    sta checksum
    lda #0
    sta wide
!continue:
    lda record+12
    ora record+26
    ora record+27
    bne !bad+
    lda record+13
    cmp checksum
    bne !bad+
    lda record
    and #$bf
    beq !bad+
    cmp seqNo
    bne !bad+
    dec seqNo
    ldx slots+writerSlot
    bpl !+
    jsr saveSlot
!:
    lda seqNo
    beq !first+
    cmp #1
    beq !second+
    inc wide
    rts
!bad:
    lda #$ff
    sta hasLong
    rts
!second:
    lda #13
!first:
    sta ordinal
    lda #0
    sta cursor
!char:
    ldx cursor
    ldy lfnOffsets,x
    lda record,y
    ora record+1,y
    beq !end+
    ldx ordinal
    cpx #16
    bcs !loss+
    lda record+1,y
    bne !sub+
    lda record,y
    bmi !sub+
    cpx #0
    bne !+
    cmp #$2e
    beq !sub+
    cmp #$40
    beq !sub+
    cmp #$24
    beq !sub+
!:
    cmp #$7e
    beq !store+
    cmp #$61
    bcc !+
    cmp #$7b
    bcc !store+
!:
    cmp #32
    bcc !sub+
    cmp #$60
    bcs !sub+
    ldy #13
!test:
    cmp forbidden,y
    beq !sub+
    dey
    bpl !test-
    cmp #$3d
    bne !store+
!sub:
    inc wide
    lda #$5f
!store:
    sta display,x
    inx
    stx ordinal
    inc cursor
    lda cursor
    cmp #13
    bcc !char-
!end:
    lda ordinal
    cmp visible
    bcc !done+
    sta visible
!done:
    rts
!loss:
    stx visible
    inc wide
    rts
checkLong:
    lda hasLong
    beq !done+
    bmi !bad+
    lda seqNo
    bne !bad+
    jsr sumRecord
    cmp checksum
    bne !bad+
    lda wide
    bne !shorten+
    lda visible
    cmp #16
    bne !done+
    lda display+14
    cmp #$23
    beq !shorten+
    lda display+13
    cmp #$23
    beq !shorten+
!done:
    rts
!bad:
    lda #$ff
    sta hasLong
    lda #0
    sta visible
    rts
!shorten:
    // Base 36, #1 through #ZZ. Use the existing DOS alias after that.

    ldx visible
    lda #$5f
!pad:
    cpx #14
    bcs !+
    sta display,x
    inx
    bne !pad-
!:
    lda #16
    sta visible
    lda suffixHi
    cmp #36
    bcs !alias+
    inc suffixNo
    lda suffixNo
    cmp #36
    bcc !emit+
    lda #0
    sta suffixNo
    inc suffixHi
    lda suffixHi
    cmp #36
    bcs !alias+
!emit:
    ldx #14
    lda suffixHi
    beq !one+
    lda #$23
    sta display+13
    lda suffixHi
    jsr digit
    bne !low+
!one:
    lda #$23
    sta display,x
    inx
!low:
    lda suffixNo
    jmp digit
!alias:
    lda #0
    sta visible
    rts
digit:
    cmp #10
    bcc !+
    adc #6
!:
    adc #$30
    sta display,x
    inx
    rts
sumRecord:
    lda #0
    ldx #0
!:
    pha
    lsr
    pla
    ror
    clc
    adc record,x
    inx
    cpx #11
    bne !-
    rts
saveSlot:
    tax
    lda lba
    sta addresses,x
    lda lba+1
    sta addresses+21,x
    lda entry
    sta addresses+42,x
    rts

// Preserve the entry and the old slot list across the destination scan.
saveOld:
    ldx #31
!:
    lda record,x
    sta savedEntry,x
    dex
    bpl !-
    lda hasLong
    sta oldSlots
    lda #0
    jsr saveSlot
    ldx #62
!:
    lda addresses,x
    sta oldSlots+1,x
    dex
    bpl !-
    rts
deleteOld:
#if RAMBOARD
    jsr clearDir
#endif
    lda #0
    sta ordinal
!loop:
    ldx ordinal
    lda oldSlots+1,x
    sta lba
    lda oldSlots+22,x
    sta lba+1
    lda oldSlots+43,x
    sta entry
    jsr readBuf
    jsr slotPtr
    ldy #0
    lda #$e5
    sta (ptr),y
    jsr writeBuf
    inc ordinal
    lda oldSlots
    cmp ordinal
    bcs !loop-
    rts

// Generate a collision-checked DOS alias. Preserve the last extension.
makeAlias:
    ldx #10
    lda #32
!:
    sta name,x
    dex
    bpl !-
    ldx component
    ldy #0
!copy:
    lda cmd,x
    beq !end+
    cmp #$3d
    beq !end+
    inx
    cmp #32
    beq !copy-
    cmp #$2e
    bne !char+
    lda #32
    sta name+8
    sta name+9
    sta name+10
    ldy #8
    bne !copy-
!char:
    cpy #5
    beq !copy-
    cpy #11
    beq !copy-
    jsr upper
    sta name,y
    iny
    bne !copy-
!end:
    ldx #0
!base:
    lda name,x
    cmp #32
    beq !suffix+
    inx
    cpx #5
    bcc !base-
!suffix:
    lda #$7e
    sta name,x
    lda #$30
    sta name+1,x
    sta name+2,x
    stx ordinal
    lda #0
    sta needLong
!retry:
    ldx ordinal
    inc name+2,x
    lda name+2,x
    cmp #$3a
    bcc !try+
    lda #$30
    sta name+2,x
    inc name+1,x
    lda name+1,x
    cmp #$3a
    bcc !try+
    jmp full
!try:
    txa
    pha
    jsr find
    pla
    sta ordinal
    bcc !retry-
    rts
writeLong:
    jsr initEntry
    jsr sumRecord
    sta checksum
    lda needLong
    sta ordinal
!slot:
    ldx ordinal
    lda addresses,x
    sta lba
    lda addresses+21,x
    sta lba+1
    lda addresses+42,x
    sta entry
    jsr readBuf
    jsr slotPtr
    ldy #0
    lda ordinal
    cmp needLong
    bne !+
    ora #$40
!:
    sta (ptr),y
    ldy #11
    lda #15
    sta (ptr),y
    iny
    lda #0
    sta (ptr),y
    ldy #26
    sta (ptr),y
#if ROM1581_JIFFYDOS && RAMBOARD
    bne !+              // LDY #26 cleared Z. Keep A = 0 for byte 27.
    .if (* > $fea0) .error "VFAT overlaps the 1581 identification byte"
    .fill $fea1-*, $ff
!:
#endif
    iny
    sta (ptr),y
    ldy #13
    lda checksum
    sta (ptr),y
    ldx #0
!char:
    stx cursor
    ldy lfnOffsets,x
    lda ordinal
    cmp #1
    beq !+
    txa
    clc
    adc #13             // Second slot holds characters 14 through 16.
    tax
!:
    cpx longLen
    beq !nul+
    bcs !fill+
    txa
    clc
    adc component
    tax
    lda cmd,x
    jsr toAscii
    sta (ptr),y
    iny
    lda #0
    beq !high+
!nul:
    lda #0
    beq !both+
!fill:
    lda #$ff
!both:
    sta (ptr),y
    iny
!high:
    sta (ptr),y
!next:
    ldx cursor
    inx
    cpx #13
    bcc !char-
    jsr writeBuf
    dec ordinal
    beq !done+
    jmp !slot-
!done:
    rts

// JiffyDOS occupies $e000-$e445. Use the erased area below it.
#if ROM1581_JIFFYDOS
.segment PCVectors
.pc = $ddf0 "PC directory and character conversion"
#endif

// In the mixed-case C64 character set $41 is 'a', $c1 is 'A'.
// Keep the command intact so rename can parse its destination twice.
noteCase:
    jsr upper
    cmp #$41
    bcc !done+
    cmp #$5b
    bcs !done+
    lda cmd,x
    bmi !capital+
    jsr caseBit
    ora lowerBits
    sta lowerBits
    bne !out+
!capital:
    jsr caseBit
    ora upperBits
    sta upperBits
!out:
    lda cmd,x
    jmp upper
!done:
    rts
caseBit:
    lda extension
    beq !+
    lda #16
    rts
!:
    lda #8
    rts
chooseCase:
    lda lowerBits
    and upperBits
    beq !+
    sta needLong
!:
    rts
toAscii:
    cmp #$c1
    bcs upperCase
    cmp #$41
    bcc !+
    cmp #$5b
    bcs !+
    ora #$20
!:
    rts
upperCase:
    and #$7f
    rts
toPetscii:
    cmp #$41
    bcc !+
    cmp #$5b
    bcc !capital+
    cmp #$61
    bcc !+
    cmp #$7b
    bcs !+
    and #$df
!:
    rts
!capital:
    ora #$80
    rts

// Render either the validated VFAT spelling or the 8.3 name, including
// the independent lowercase flags written by modern FAT implementations.
displayName:
    ldx #0
    lda visible
    beq !loop+
!copy:
    lda display,x
    jsr toPetscii
    sta line,y
    iny
    inx
    cpx visible
    bne !copy-
    rts
!loop:
    cpx #8
    bne !char+
    lda record+8
    cmp #32
    beq !end+
    lda #$2e
    sta line,y
    iny
!char:
    lda record,x
    cmp #32
    beq !skip+
    lda #8
    cpx #8
    bcc !+
    asl
!:
    and record+12
    bne !lower+
    lda record,x
    jsr toPetscii
    jmp !store+
!lower:
    lda record,x
    jsr upper
!store:
    sta line,y
    iny
!skip:
    inx
    cpx #11
    bne !loop-
!end:
    rts

directoryTitle:
    lda #$12
    sta line+6
    lda #$22
    sta line+7
    sta line+24
    ldx #4
!:
    lda titleId,x
    sta line+26,x
    dex
    bpl !-
    jsr rewindDir
    lda cwd
    ora cwd+1
    bne !sub+
!scan:
    jsr rawEntry
    bcs !default+
    lda record
    beq !default+
    cmp #$e5
    beq !scan-
    lda record+11
    cmp #8
    bne !scan-
    ldx #10
!label:
    lda record,x
    jsr toPetscii
    sta line+8,x
    dex
    bpl !label-
    rts
!sub:
    // Resolve the current cluster in its parent, also after CD:..
    :wordCopy(cwd,child)
    :wordCopy(buf+58,cwd)
    jsr rewindDir
!find:
    jsr nextEntry
    bcs !missing+
    lda record+11
    and #16
    beq !find-
    lda record+26
    cmp child
    bne !find-
    lda record+27
    cmp child+1
    bne !find-
    ldy #8
    jsr displayName
    jmp !restore+
!missing:
    jsr !default+
!restore:
    :wordCopy(child,cwd)
    rts
!default:
    ldx #7
!:
    lda title,x
    jsr toPetscii
    sta line+8,x
    dex
    bpl !-
    rts
// M shares the update channel with A. Keep the tail for later growth,
// but prefetch byte zero. Empty files already took the EOF path.
modifyStart:
    :wordCopy(first,cluster)
    :wordCopy(record+28,remaining)
    lda record+30
    sta remaining+2
    lda #0
    sta half
    jsr dataLba
    jmp readUpdate

// Accept 1..4 little-endian bytes. The legacy 3-byte form may end in
// CR, as may the full 4-byte form. Short binary forms must suppress CR.
seekOffset:
    ldx $cd
    cpx #3
    bcc !bad+
    cpx #6
    bcc !pad+
    beq !four+
    cpx #7
    bne !bad+
    lda cmd+6
    cmp #13
    beq !done+
!bad:
    jmp $802d
!four:
    lda cmd+5
    cmp #13
    bne !done+
    dex
!pad:
    lda #0
!:
    sta cmd,x
    inx
    cpx #6
    bcc !-
!done:
    rts

#if ROM1581_JIFFYDOS
// JiffyDOS normally bypasses GET/PUT and follows CBM buffer links.
// Keep its wire protocol, but advance the selected FAT stream instead.
jiffyTalk:
    ldx mode
    bne !pc+
    asl
    bpl !normal+
    jmp $e0fb
!normal:
    jmp $e153
!pc:
    asl
    bmi !load+
    jmp $e1c1
!load:
    // The host has read the load address. The prefetched byte is
    // buf[pos-1]. Send up to the page boundary via ($4a),Y.
    jsr $e0b9
!loop:
    ldx $50
    // Directory lines and update streams do not use the sector cursor.
    cpx #writerSlot
    bcs !single+
    lda kind
    cmp #2
    beq !single+
    ldy pos
    beq !single+        // Prefetched byte belongs to the preceding page.
    tya
    adc remaining       // C clear for files. Low byte of end offset.
    sta $4a
    lda remaining+1
    ora remaining+2
    jsr jiffyTail
    clc
    adc #>buf
    bne !send+
!single:
    jsr jiffySingle
!send:
    sta $4b
    jsr $e331
    cli
    jsr pcGet
    sei
    ldx $50
    lda ready,x
    bmi !loop-
    jmp jiffyEnd
.if (* > $e000) .error "JiffyDOS fast read too large"

.pc = $c5f3 "JiffyDOS write dispatch"
jiffyPut:
    ldx mode
    beq !rom+
    cli
    jmp pcPut
!rom:
    jmp $e3c8
.if (* > $c600) .error "JiffyDOS write dispatch too large"
.pc = $ccec "JiffyDOS short transfer"
jiffySingle:
    txa
    clc
    adc #<(value+1)
    sta $4a
    ldy #$ff
    lda #>(value-$ff)
    rts
jiffyEnd:
    jsr $e14b
    jsr $e14b
    jmp $e148
.if (* > $cd00) .error "JiffyDOS short transfer too large"

.pc = $ff42 "JiffyDOS final bytes"
jiffyLast:
    // End the block exactly at EOF, including an aligned end (C set).
    jsr lastByte
    lda remaining
    eor #$ff
    tay
    lda pos+1
    sbc #0             // Base one page earlier unless the end is aligned.
    rts
.if (* > $ff54) .error "JiffyDOS final bytes too large"

.pc = $ffa1 "JiffyDOS final page check"
// Z set if remaining fits in one byte. C and $4a hold the carry
// and low byte of pos + remaining. A sum of 256 ends on this page.
// Return the page relative to buf and the initial Y for $e331.
jiffyTail:
    bne jiffyPage
    bcc jiffyLast
    lda $4a
    beq jiffyLast
    bne jiffyPage
.if (* > $ffad) .error "JiffyDOS final page check too large"

.pc = $ffc8 "JiffyDOS page transfer"
jiffyPage:
    // The prefetched byte has already been counted. Subtract 256-pos
    // from the remaining length, leaving the next byte for pcGet.
    lda $4a
    sta remaining
    bcs !done+
    lda remaining+1
    bne !dec+
    dec remaining+2
!dec:
    dec remaining+1
!done:
    lda #0
    sta $4a
    sta pos
    dey
    lda pos+1
    inc pos+1
    rts
.if (* > $ffea) .error "JiffyDOS page transfer too large"
#endif

// V owns the writer buffer while all channels are closed. Mark every
// reachable cluster before changing either copy of the allocation table.
.const vMap = writeData+256
.segment PCVectors
.pc = $cc02 "FAT12 validate tree"
validatePC:
    lda cmd+1
    beq !ok+
    cmp #$30
    bne !bad+
    lda cmd+2
    beq !ok+
!bad:
    jmp $802d
!ok:
    jsr checkClosed
    jsr mount
    lda #0
    ldx #89
!:
    sta vMap,x
    dex
    bpl !-
    jsr rewindDir
vScan:
    jsr rawEntry
    bcs !end+
    lda record
    beq !end+
    cmp #$e5
    beq vScan
    lda record+11
    and #8
    beq !live+
    // VFAT slots and volume labels cannot own data clusters.
    lda record+26
    ora record+27
    beq vScan
!bad:
    jmp corrupt
!end:
    jmp vEnd
!live:
    lda record+20
    ora record+21
    bne !bad-
    lda record+11
    and #16
    bne !descend+
    :wordCopy(cluster,first)
    :wordCopy(count,start)
    jsr validateChain
    :wordCopy(record+26,cluster)
    ora cluster
    beq !restore+
    jsr vMarkChain
!restore:
    :wordCopy(first,cluster)
    :wordCopy(start,count)
    jmp vScan
!descend:
    :wordCopy(cwd,upperDir)
    :wordCopy(record+26,cluster)
    jsr vMarkChain
    :wordCopy(record+26,cwd)
    :wordCopy(cwd,child)
    jsr checkDots
    jmp vScan
.if (* > $ccdb) .error "FAT12 tree walk exceeds free ROM"

.pc = $dc38 "FAT12 validate directory and chains"
// Return via the verified .. link. Rescanning the parent by cluster
// avoids consuming stack space proportional to the directory depth.
vEnd:
    lda cwd
    ora cwd+1
    bne !up+
    jmp vSweep
!up:
    :wordCopy(cwd,child)
    jsr rewindDir
    :wordCopy(buf+58,cwd)
    jsr rewindDir
!resume:
    jsr rawEntry
    bcs vInvalid
    lda record
    beq vInvalid
    cmp #$e5
    beq !resume-
    lda record+11
    and #16
    beq !resume-
    lda record+26
    cmp child
    bne !resume-
    lda record+27
    cmp child+1
    bne !resume-
    jmp vScan
vInvalid:
    jmp corrupt
vMarkChain:
    jsr getFat
    jsr vBit
    and vMap,x
    bne vInvalid
    lda vMasks,y
    ora vMap,x
    sta vMap,x
    lda next+1
    cmp #15
    bne !more+
    lda next
    cmp #$f8
    bcs !done+
!more:
    :wordCopy(next,cluster)
    jmp vMarkChain
!done:
    rts
vBit:
    lda cluster+1
    sta ptr
    lda cluster
    .for (var i=0; i<3; i++) {
        lsr ptr
        ror
    }
    tax
    lda cluster
    and #7
    tay
    lda vMasks,y
    rts
vMasks:
    .byte 1,2,4,8,16,32,64,128
.if (* > $dce2) .error "FAT12 chain check exceeds free ROM"

.pc = $c765 "FAT12 reclaim lost clusters"
vSweep:
    :wordSet(cluster,2)
    lda #0
    sta dirty
!scan:
    jsr vBit
    and vMap,x
    bne !skip+
    jsr getFat
    ora next
    beq !skip+
    lda next+1
    cmp #15
    bne !free+
    lda next
    cmp #$f0
    bcc !free+
    cmp #$f8
    bcc !skip+   // Preserve reserved and bad cluster markers.
!free:
    lda #0
    sta next
    sta next+1
    jsr putFat
    lda #1
    sta dirty
!skip:
    :incWord(cluster)
    lda cluster+1
    cmp #2
    bne !scan-
    lda cluster
    cmp #$cb
    bne !scan-
    lda dirty
    beq !done+
    jsr checkMediaPC
    jsr syncFat
!done:
    jmp $804c
.if (* > $c7ca) .error "FAT12 sweep overlaps ROM signature"

// Loaders probe the drive with UI before opening a file. Return the ROM's
// own banner without a native warm start, which would lose the FAT state.
.segment Directory
identifyPC:
    lda cmd+1
    cmp #$49             // UI or U9, optionally followed by CR
    beq !length+
    cmp #$39
    bne !other+
!length:
    ldx $cd
    cpx #2
    beq !banner+
    cpx #3
    bne !other+
    lda cmd+2
    cmp #13
    bne !other+
!banner:
    ldy #0
    sty $4d
    lda #$73
    jmp $805d            // Normal DOS completion with T/S = 0, LED off
!other:
    jmp textCommand

// Native C128 LOAD uses U0 + $1f, not an ordinary IEC OPEN.
// Keep binary U0 parameters intact (including a final $0d).
.segment PCVectors
.pc = $c5b3 "PC burst dispatch"
burstCommand:
    lda cmd+1
    cmp #$30
    bne !return+
    ldx $cd
    cpx #3
    bcc !return+
    lda cmd+2
    and #31
    cmp #31
    beq !fast+
    cmp #30
    bne !raw+
    jmp burstUtility
!raw:
    jmp rawBurst
!return:
    jmp identifyPC
!fast:
    lda #8
    bit $76
    beq !slow+
    lda $76
    and #$fb
    sta $76
    jsr $acd4
    lda #$81
    sta mode
    jsr checkClosed
    jmp burstName
!slow:
    jmp $804c
.if (* > $c600) .error "Burst dispatch too large"

.pc = $c6dd "PC burst error"
burstError:
    bit mode
    bpl !+
    tax
    jsr $b9fb          // Stock file-not-found handshake, return DOS status.
    ldx #1
    stx mode
!:
    jmp $807c
// ATN may abort a burst handshake without returning to the sender.
burstReset:
    lda mode
    bpl !+
    jsr burstCleanup
!:
    jmp $a862
.if (* > $c700) .error "Burst error too large"

.pc = $c865 "PC burst fastload"
burstName:
    ldx $cd
    cpx #42
    bcc !+
    jmp syntax
!:
    lda #0
    sta cmd,x
    sta $52
    tax
!:
    lda cmd+3,x
    sta cmd,x
    inx
    cmp #0
    bne !-
    jmp pcOpen

// With all channels closed the writer buffer can hold a 254-byte
// Commodore block. Finish reading it before starting the handshake.
burstData:
    lda #$88
    sta ready
    lda #0
    sta active
    sta $cd            // ATN can skip the normal command buffer reset.
    lda #$80
    sta $3c
!block:
    cli
    lda #2
    sta $38
!byte:
    jsr sendByte
    ldy $38
    lda value
    sta writeData,y
    lda ready
    cmp #$80
    beq !last+
    inc $38
    bne !byte-
    sei
    ldx #0
    stx $3c
    jsr $01fc
    ldy #2
!send:
    ldx writeData,y
    jsr $01fc
    iny
    bne !send-
    beq !block-
!last:
    sei
    sty writeData+1
    jsr burstCleanup
    lda #0
    sta $7e
    lda #>writeData
    sta $7f
    jmp $b990
burstCleanup:
    lda #0
    sta kind
    sta ready
    lda #$ff
    sta active
    lda #1
    sta mode
    rts

// SA 0 is LOAD, including a C128 retry over ordinary IEC. Both paths
// need a load address and at least one data byte. A zero payload count
// would wrap to 256 on burst. Data channels still accept empty files.
validateLoad:
    lda $52
    ora remaining+1
    ora remaining+2
    bne !ok+
    lda remaining
    cmp #3
    bcs !ok+
    jmp missing
!ok:
    jmp validateChain
.if (* > $c900) .error "Burst fastload too large"

// Physical burst writes can return with the last track still dirty.
// Commit it before a FAT remount or U0>M0 discards the controller cache.
.pc = $ccdb "Flush raw burst writes"
resetCache:
    bit $87
    bpl !+
    jsr checkMediaPC
    ldx #0
    lda #$a2
    jsr job
!:
    jmp discardCache
.if (* > $cd00) .error "Burst writeback too large"

// A raw job may overwrite DOS buffers. Require closed file channels
// and force the next file operation to reload the BPB and both FATs.
.pc = $dce2 "PC raw burst"
rawBurst:
    ldx #3
!:
    lda slots,x
    bpl !busy+
    dex
    bpl !-
    lda #0
    sta mounted
    jmp normalCommand
!busy:
    lda $76
    and #$fb
    sta $76
    jmp $baf7          // Native burst error handshake (status $0b).
.if (* > DirectoryStart) .error "Raw burst overlaps directory cache code"

.pc = $c7ca "PC mode selection"
burstUtility:
    lda cmd+3
    cmp #$4d
    bne !other+
    lda cmd+4
    and #$fd
    cmp #$30
    bne !other+
    jmp textCommand    // U0>M2 and U0>M0
!other:
    jmp normalCommand
.if (* > signatureStart) .error "Burst utility overlaps signature"
