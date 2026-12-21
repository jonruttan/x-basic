# GW-BASIC: WIDTH and how PRINT fits a line

WIDTH sets a line's width, as GIO86.ASM's WIDTHS runs it.  WIDTH X [,Y]
sets the screen's width, X the current one when not given (GWWID); each
is read as SCNINT reads it, and one that ends other than at a comma is
an Illegal function call.  WIDTH "SCRN:",W is the screen's too, WIDTH
LPRINT W and WIDTH "LPT1:",W the printer's; any other name is a disk's,
a Bad file name.  WIDTH #N,W sets file N's
width (F_WID), Bad file mode when it is not open.  A width is 1 to 255,
and 255 is a line with no end.  The last comma column is a zone short
of the width, less what is left over, as a byte (PTRWDC).

PRINT fits each item to its line (GIO86.ASM's PRINT): an item that would
pass the line's end, not at its start, begins a new line (LINCHK), and a
number before a comma that would end one short of a comma column has no
blank after it (MODCOM).  The screen breaks a line still too long at its
width; a file does not (DSKSOT).

## the screen

### a width of 20, 40, 255, and back to 80

```x
(do (%gw-typed "WIDTH 20\nPRINT \"ABCDEFGHIJ\";\"KLMNOPQRSTU\"\nPRINT \"ABCDEFGHIJKLMNOPQRSTUVWXY\"\nPRINT 1,2\nWIDTH 40\nPRINT 1,2,3\nWIDTH 255\nPRINT 1,2,3,4,5,6\nWIDTH \"SCRN:\",80\nPRINT 1,2,3,4,5,6")
    ())
```
---
```output
WIDTH 20
Ok
PRINT "ABCDEFGHIJ";"KLMNOPQRSTU"
ABCDEFGHIJ
KLMNOPQRSTU
Ok
PRINT "ABCDEFGHIJKLMNOPQRSTUVWXY"
ABCDEFGHIJKLMNOPQRST
UVWXY
Ok
PRINT 1,2
 1 
 2 
Ok
WIDTH 40
Ok
PRINT 1,2,3
 1             2 
 3 
Ok
WIDTH 255
Ok
PRINT 1,2,3,4,5,6
 1             2             3             4             5             6 
Ok
WIDTH "SCRN:",80
Ok
PRINT 1,2,3,4,5,6
 1             2             3             4             5 
 6 
Ok
```

### a number one short of a comma column has no blank after it

```x
(do (%gw-typed "PRINT 123456789012#,1\nPRINT 123456789012#;1")
    ())
```
---
```output
PRINT 123456789012#,1
 123456789012  1 
Ok
PRINT 123456789012#;1
 123456789012  1 
Ok
```

## a file

### WIDTH #N fits PRINT # to the file's width, and 255 has no end

```x
(do (%gw-files-remove! (list "W1"))
    (%gw-typed "10 OPEN \"O\",#1,\"W1\"\n20 WIDTH #1,10\n30 PRINT #1,\"ABCDEFGH\";\"XYZ\"\n40 PRINT #1,\"ABCDEFGHIJKLMNO\"\n50 PRINT #1,1,2\n60 WIDTH #1,255\n70 PRINT #1,\"ABCDEFGH\";\"XYZ\"\n80 CLOSE\nRUN")
    (basic-term-out (%gw-file-shown "W1"))
    (%gw-files-remove! (list "W1"))
    ())
```
---
```output
10 OPEN "O",#1,"W1"
20 WIDTH #1,10
30 PRINT #1,"ABCDEFGH";"XYZ"
40 PRINT #1,"ABCDEFGHIJKLMNO"
50 PRINT #1,1,2
60 WIDTH #1,255
70 PRINT #1,"ABCDEFGH";"XYZ"
80 CLOSE
RUN
Ok
ABCDEFGH<CR><LF>
XYZ<CR><LF>
ABCDEFGHIJKLMNO<CR><LF>
 1            <CR><LF>
 2 <CR><LF>
ABCDEFGHXYZ<CR><LF>
<^Z>
```

## errors

### widths out of range, bad endings, names and files

```x
(do (%gw-typed "WIDTH 0\nWIDTH 256\nWIDTH 40 X\nWIDTH 40,25,3\nWIDTH \"F\",40\nWIDTH \"F\"\nWIDTH #3,40\nWIDTH LPRINT 80\nWIDTH ,25\nPRINT 1,2,3,4,5,6")
    ())
```
---
```output
WIDTH 0
Illegal function call
Ok
WIDTH 256
Illegal function call
Ok
WIDTH 40 X
Illegal function call
Ok
WIDTH 40,25,3
Syntax error
Ok
WIDTH "F",40
Bad file name
Ok
WIDTH "F"
Syntax error
Ok
WIDTH #3,40
Bad file mode
Ok
WIDTH LPRINT 80
Ok
WIDTH ,25
Ok
PRINT 1,2,3,4,5,6
 1             2             3             4             5 
 6 
Ok
```
