# Blitter Commands

All instructions are 32-bit long. 

The upper 16 bits of the first word contains the command code, with a 16-bit argument field in the lower 16 bits.
The command word is followed by zero or more additional words containing the arguments for the command.

| Code   |Command    |
|--------|-----------|
| 0x0001 | SET_DEST  |
| 0x0002 | SET_SRC   |
| 0x0003 | SET_CLIP  |
| 0x0004 | FILL_RECT |

## SET_DEST

Sets the destination for subsequent blitter operations.
Arg1: Address of the destination buffer.
Arg2: Stride of the destination buffer.

## SET_SRC

Sets the source for subsequent blitter operations.
Arg1: Address of the source buffer.
Arg2: Stride of the source buffer.

## SET_CLIP

Sets the clipping rectangle for subsequent blitter operations.
Arg1: Top left corner (upper 16-bits: Y coordinate, lower 16-bits: X coordinate)
Arg2: Bottom right corner (upper 16-bits: Y coordinate, lower 16-bits: X coordinate)
The top-left corner is inclusive, and the bottom-right corner is exclusive.

## FILL_RECT

Fills a rectangle in the destination buffer with a solid color.
Arg0: Color
Arg1: Top left corner (inclusive) (upper 16-bits: Y coordinate, lower 16-bits: X coordinate)
Arg2: Bottom right corner (exclusive)(upper 16-bits: Y coordinate, lower 16-bits: X coordinate)