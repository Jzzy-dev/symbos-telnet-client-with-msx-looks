; SymTerm - fast text-cell renderer for 16-colour (4bpp) pixel rows.
;
; void tr_render(char* dst, char* text, char* attr, unsigned char n)
;
; Draws n consecutive 6x8 character cells into the scratch row buffer.
; The scratch buffer is 256-byte aligned with a 256-byte line stride, so
; moving to the next pixel line is just "inc d".  Each cell is 3 bytes
; (6 pixels, high nibble = left pixel).  dst = scratch + column*3.
;
; Globals (set up from C):
;   _tr_font3    - pointer to the expanded font: 24 bytes per glyph, one
;                  byte per pixel pair holding a 0..3 lookup index, stored in
;                  "snake" order: even lines left->right, odd lines right->left
;   _tr_ctab     - pointer to 1024-byte colour table: for each attribute,
;                  4 bytes = pixel pair (bg,bg) (bg,fg) (fg,bg) (fg,fg)
;   _tr_curpage  - high byte of a 256-aligned 4-byte scratch area
;
; Register use in the inner loop: HL = glyph data, DE = destination,
; B = lookup page, C = lookup index.  Preserves BC, IX, IY for SCC.

.z80
.code

.export _tr_render
_tr_render:
	push bc
	push ix
	push iy
	ld hl,#8
	add hl,sp            ; (hl)=dst, +2=text, +4=attr, +6=n
	ld e,(hl)
	inc hl
	ld d,(hl)
	inc hl
	ld c,(hl)
	inc hl
	ld b,(hl)
	inc hl
	push bc
	pop iy               ; IY = text pointer
	ld c,(hl)
	inc hl
	ld b,(hl)
	inc hl
	push bc
	pop ix               ; IX = attr pointer
	ld a,(hl)
	ld (tr_count),a
	; force a colour reload for the first cell
	ld a,(ix+0)
	cpl
	ld (tr_lastattr),a

tr_charloop:
	; ---- attribute -> 4-byte pixel-pair table at (curpage*256)
	ld a,(ix+0)
	inc ix
	ld hl,#tr_lastattr
	cp (hl)
	jr z,tr_samecol
	ld (hl),a
	push de
	ld l,a
	ld h,#0
	add hl,hl
	add hl,hl
	ld bc,(_tr_ctab)
	add hl,bc
	ld a,(_tr_curpage)
	ld d,a
	ld e,#0
	ldi
	ldi
	ldi
	ldi
	pop de
tr_samecol:
	; ---- glyph pointer = font3 + ch*24 -> HL
	ld l,(iy+0)
	inc iy
	ld h,#0
	add hl,hl
	add hl,hl
	add hl,hl            ; ch*8
	ld b,h
	ld c,l
	add hl,hl
	add hl,bc            ; ch*24
	ld bc,(_tr_font3)
	add hl,bc
	ld a,(_tr_curpage)
	ld b,a

	; line 0 (left -> right)
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 1 (right -> left)
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 2
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 3
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 4
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 5
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 6
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	inc d
	; line 7
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	inc hl
	ld a,(bc)
	ld (de),a
	dec e
	ld c,(hl)
	ld a,(bc)
	ld (de),a
	; back to line 0, next cell (+3 bytes)
	ld a,d
	sub #7
	ld d,a
	inc e
	inc e
	inc e
	ld hl,#tr_count
	dec (hl)
	jp nz,tr_charloop

	pop iy
	pop ix
	pop bc
	ret

; void tr_pack(char* src, char* dst, unsigned char n)
;
; Packs a rendered part of the scratch row buffer for screens with 2 or 4
; colours: 2 bytes with 2 pixels each -> 1 byte with 4 pixels.  n = bytes per
; pixel line after packing.  src and dst are in the first line of the scratch
; buffer, dst <= src.  The colour table (see build_ctab) already contains the
; pixels at the position of the left pair, the right pair is only shifted.
;
;   _tr_msxenc   - 0 = CPC encoding (pair in bits 7,6 and 3,2, shift by 2)
;                  1 = MSX encoding (pair in bits 7-4, shift by 4)

.export _tr_pack
_tr_pack:
	push bc
	ld a,(_tr_msxenc)
	or a
	ld hl,#0x0000        ; nop, nop
	jr z,tr_pkenc
	ld hl,#0x0F0F        ; rrca, rrca
tr_pkenc:
	ld (tr_pkshift),hl
	ld hl,#4
	add hl,sp            ; (hl)=src, +2=dst, +4=n
	ld c,(hl)
	inc hl
	ld b,(hl)
	inc hl
	ld e,(hl)
	inc hl
	ld d,(hl)
	inc hl
	ld a,(hl)
	ld (tr_pkbytes),a
	ld h,b
	ld l,c               ; HL = src, DE = dst
	ld a,#8
	ld (tr_count),a
tr_pkline:
	push hl
	push de
	ld a,(tr_pkbytes)
	ld c,a
tr_pkbyte:
	ld b,(hl)            ; left pair
	inc l
	ld a,(hl)            ; right pair
	inc l
	rrca
	rrca
tr_pkshift:
	nop
	nop
	or b
	ld (de),a
	inc e
	dec c
	jr nz,tr_pkbyte
	pop de
	pop hl
	inc d
	inc h
	ld a,(tr_count)
	dec a
	ld (tr_count),a
	jr nz,tr_pkline
	pop bc
	ret

tr_pkbytes:
	.ds 1
tr_lastattr:
	.ds 1
tr_count:
	.ds 1
