BITS 16

CPU 8086

ORG 0

; DOS Request Packet layout
RPHlen	equ	0	; Length
RPSubU	equ	1
RPOp	equ	2	; Command code
RPStat	equ	3	; Status code; set bit 15 and then low bits are error code
			; Always set bit 8 on return
			; Would set bit 9 if in driver but that can't happen
RPdosQ	equ	5
RPdevQ	equ	9
RPunit	equ	13
RPlen	equ	14
RPSeg	equ	16
RPCL	equ	18	; far pointer to command line or BPB
RPDN	equ	22	; 1 byte, 0 = A, 1 = B, etc.
RWBuf	equ	14
RWSct	equ	18
RWSec	equ	20
RWSecl	equ	26	; 4 bytes

header:
	dd	-1
	dw	2802h		; Block Device, has open/close, non-IBM
	dw	strat
.i	dw	interrupt_startup
	db	'TINYRD $'
XMShandle	dw	0
	; XMS transfer packet
XMSlength	dd	512
XMSsrchandle	dw	0	; 0 = conventional memory pointer
XMSsrcaddr	dd	0
XMSdsthandle	dw	0
XMSdstaddr	dd	0
XMSfunc		dd	0
rqpkt		dd	0
rambpbptr	dw	rambpb
rambpb	dw	512	; +0 Bytes per sector
	db	1	; +2 Sectors per cluster
	dw	0	; +3 Reserved sector count
	db	1	; +5 Number of FATS, always 1
	dw	464	; +6 Number of root directory entries
	dw	0	; +8 Number of sectors
	db	0F8h	; +10 Media descriptor byte
	dw	0	; +11 Sectors per FAT
	dw	63	; +13 Sectors per track (unused)
	dw	255	; +15 Number of heads (always 255)
	dd	0	; +17 Hidden sector count, always 0
totsecs	dd	0	; +21 Big Number of sectors

strat:
	mov	[cs:rqpkt], bx
	mov	[cs:rqpkt + 2], es
	retf

interrupt:
	; Commands:
	; 0 = init (but not reached because of startup swap trick
	; 1 = media check
	; 2 = build DPB (documentation muddy)
	; 4 = read
	; 6 = status
	; 8 = write
	; 9 = writeverify
	; 10 = status
	; 13 = open
	; 14 = close
	; 15 = removable media check (set BUSY+SUCCESS)

	; Error Codes
	; 0 = Write Protect
	; 1 = Unknown Unit
	; 2 = Drive not Ready
	; 3 = Unknown Command
	; 4 = CRC Error
	; 5 = Bad Drive Request Structure length
	; 6 = seek error
	; 7 = unknown media
	; 8 = sector not found
	; 9 = Printer out of paper
	; A = write fault
	; B = read fault
	; C = general failure
	push	ds
	push	es
	push	di
	push	si
	push	bx
	push	dx
	push	cx
	push	ax
	push	cs
	pop	ds
	les	di, [rqpkt]
	mov	al, [es:di + RPOp]
	cmp	al, 1
	je	.media
	cmp	al, 2
	je	.getbpb
	cmp	al, 4
	je	short .readwrite
	cmp	al, 8
	je	short .readwrite
	cmp	al, 9
	je	short .readwrite
	cmp	al, 13
	jb	.ecmd
	cmp	al, 15
	mov	ax, 300h
	je	.bcmd
	ja	.ecmd
.succ	mov	ax, 100h
.bcmd	mov	[es:di + RPStat], ax
.out	pop	ax			;Back to DOS
	pop	cx
	pop	dx
	pop	bx
	pop	si
	pop	di
	pop	es
	pop	ds
	retf
.ecmd	mov	ax, 8103h
	jmp	.bcmd
.media	mov	[es:di + RPlen], al
	jmp	.succ
.getbpb	mov	[es:di + 12h], word rambpb
	mov	[es:di + 14h], cs
	jmp	.succ
.readwrite:
	mov	ax, [es:di + RWSct]
	mov	si, XMSlength
	mov	dl, 0
	shl	ax, 1
	rcl	dl, 1
	mov	[si + 1], ax
	mov	[si + 3], dl
	xor	dx, dx
	mov	ax, [es:di + RWSec]
	cmp	ax, 0FFFFh
	jne	.h
	mov	ax, [es:di + RWSecl]
	mov	dx, [es:di + RWSecl + 2]
.h	cmp	dx, [totsecs + 2]
	jb	.sg
	ja	.sb
	cmp	ax, [totsecs]
	jb	.sg
.sb	mov	ax, 8108h
	jmp	.bcmd
.sg	mov	dh, dl
	mov	dl, ah
	mov	ah, al
	mov	al, 0
	shl	ax, 1
	rcl	dx, 1
	mov	cx, [XMShandle]
	mov	[si + XMSsrchandle - XMSlength], cx
	mov	[si + XMSdsthandle - XMSlength], cx
	mov	cx, [es:di + RWBuf]
	mov	bx, [es:di + RWBuf + 2]
	cmp	[es:di + RPOp], byte 4
	ja	.write
	mov	[si + XMSsrcaddr - XMSlength], ax
	mov	[si + XMSsrcaddr + 2 - XMSlength], dx
	mov	[si + XMSdstaddr - XMSlength], cx
	mov	[si + XMSdstaddr + 2 - XMSlength], bx
	mov	[si + XMSdsthandle - XMSlength], word 0
	jmp	.rwxms
.write	mov	[si + XMSdstaddr - XMSlength], ax
	mov	[si + XMSdstaddr + 2 - XMSlength], dx
	mov	[si + XMSsrcaddr - XMSlength], cx
	mov	[si + XMSsrcaddr + 2 - XMSlength], bx
	mov	[si + XMSsrchandle - XMSlength], word 0
.rwxms	mov	ah, 0Bh
	call	far [XMSfunc]
	cmp	ax, 1
	mov	ax, 100h
	je	.rwd
	mov	ax, 810Bh
	cmp	[es:di + RPOp], byte 4
	ja	.rwd
	dec	ax
.rwd	jmp	.bcmd

interrupt_zero:
	rep	stosw
	pop	cx
	mov	[si + XMSsrcaddr - XMSlength], word stash
	mov	ah, 0Bh
	call	far [XMSfunc]
	mov	[si + XMSsrcaddr - XMSlength], word stash + 4
.loop	add	[si + XMSdstaddr + 1 - XMSlength], word 2
	mov	ah, 0Bh
	call	far [XMSfunc]
	loop	.loop
	lds	bx, [rqpkt]
	mov	[bx + RPStat], word 0100h		; Driver ready
	mov	[bx + RPlen], word interrupt_zero
	mov	[bx + RPCL], word rambpbptr
	mov	[bx + RPCL + 2], cs
.seg	mov	[bx + RPSeg], cs
	mov	[bx + RPunit], byte 1			; Number of devices
	jmp	interrupt.out
align 4, db 0CCh
stash:
	db	0F8h, 0FFh, 0FFh, 0FFh
interrupt_startup:
	push	ds
	push	es
	push	di
	push	si
	push	bx
	push	dx
	push	cx
	push	ax
	lds	si, [cs:rqpkt]
	lds	si, [si + RPCL]
.scan1	lodsb
	cmp	al, 0Dh
	je	.def
	cmp	al, ' '
	je	.scan2
	cmp	al, ' '
	jne	.scan1
.scan2	lodsb
	cmp	al, ' '
	je	.scan2
	cmp	al, 9
	je	.scan2
	cmp	al, 0Dh
	je	.def
	xor	ax, ax
	mov	bx, 10
	dec	si
.scan3	mov	di, ax
	mul	bx
	or	dx, dx
	jnz	.ov
	xchg	ax, dx
	lodsb
	sub	al, '0'
	jb	.grab
	cmp	al, 9
	ja	.grab
	xchg	ax, dx
	add	ax, dx
	jmp	.scan3
.ov	mov	di, 65535
.grab	mov	dx, di		; Undo last MUL for the digit that isn't there
	mov	ax, 14 + 128 + 32767
	cmp	dx, ax
	jbe	.got
	mov	dx, ax
	jmp	.got
.def	mov	dx, 32767
.got	cmp	dx, 64
	jae	.got2
	mov	dx, 64			; Won't make disk smaller than 64KB
.got1	mov	ax, 14 + 3 + 2047
	cmp	dx, ax
	jbe	.got2
	cmp	dx, 14 + 8 + 2047	; Min FAT16: actually 7.5 + 2047.5
	jae	.got2
	mov	dx, ax
.got2	push	cs
	pop	ds
	mov	[XMShandle], dx
	mov	ax, 4300h
	int	2Fh
	mov	bl, 80h
	cmp	al, bl
	jne	.nalloc
	mov	ax, 4310h
	int	2Fh
	mov	[XMSfunc], bx
	mov	[XMSfunc + 2], es
	mov	ah, 9h
	call	far [XMSfunc]
	or	ax, ax
	jnz	.alloc
.nalloc	mov	dx, error_handles
	cmp	bl, 0A1h
	je	.nmsg
	mov	dx, error_ram
	cmp	bl, 0A0h
	je	.nmsg
	mov	dx, error_ifunc		; NIMPL (high/UMB driver only) or VDISK already loaded
.nmsg	mov	ah, 9
	int	21h
	lds	bx, [rqpkt]
	xor	ax, ax
	mov	[bx + RPHlen], ax
	mov	[bx + RPOp], al
	mov	[bx + RPStat], word 8107h	; Unknown media
	mov	[bx + RPlen], ax
	mov	[bx + RPSeg], cs
	jmp	interrupt.out
.alloc	xchg	dx, [XMShandle]
	cmp	dx, 14 + 3 + 2047
	mov	cx, 100h
	ja	.fat16
	mov	[stash + 2], word 0Fh
	mov	cx, 155h
.fat16	xchg	ax, dx
	xor	dx, dx
	shl	ax, 1
	rcl	dx, 1
	mov	bx, ax		; SI:BX = total sectors
	mov	si, dx
	sub	ax, 26
	sbb	dx, 0
	div	cx		; There are no poison numbers in 1 sector per cluster
	test	dx, dx
	jz	.noi
	inc	ax		; AX = sectors in FAT
.noi	mov	[rambpb + 11], ax
	test	si, si
	jnz	.big
	mov	[rambpb + 8], bx
.big	mov	[rambpb + 21], bx
	mov	[rambpb + 23], si

	push	ds
	pop	es
	mov	cx, [rambpb + 11]
	add	cx, 27			; There are 28 non-data, non FAT sectors; first write is inline
	mov	[header.i], word interrupt
	;Zero the FAT and root sector of the RAMDISK
	mov	si, XMSlength
	mov	dx, [XMShandle]
	mov	[si + XMSdsthandle - XMSlength], dx
	mov	[si + XMSsrcaddr + 2 - XMSlength], cs
	mov	di, stash + 4
	push	cx
	mov	cx, 100h
	xor	ax, ax
	jmp	interrupt_zero

error_ifunc	db	'XMS allocation function not available', 13, 10, '$'
error_handles	db	'Out of XMS handles.', 13, 10, '$'
error_ram	db	'Insufficient XMS RAM to allocate ramdisk.', 13, 10, '$'
copyright	db	'Copyright (C) Joshua Hudson 2026'

times ((stash + 516 - $) > 0) * (stash + 516 - $) db 0	; Driver must be at least this many bytes long or it might not load correctly
