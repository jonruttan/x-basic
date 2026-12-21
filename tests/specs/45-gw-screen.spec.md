# GW-BASIC: the text screen, CLS, LOCATE, CSRLIN, POS and SCREEN

The screen's driver is the OEM's, not in the source.  Here the screen is
25 lines of 80 cells (basic/crt), with the function key line off.  What
is written to the screen goes in its cells as well as to the terminal,
and what is typed goes in them as the terminal shows it.  CLS blanks
every cell and puts the cursor at the top left; the terminal is sent
the escapes that clear it.  LOCATE Y,X puts the cursor at line Y and
column X, each from 1 and the current one when not given, and Illegal
function call past the screen (GWSTS.ASM's LOCATE); the terminal is
sent the escape that moves its cursor there.  CSRLIN is the cursor's
line (GTLINE) and POS its column (GIOSCN.ASM's POS), each from 1.
SCREEN(Y,X) is the character at line Y and column X; SCREEN(Y,X,Z) with
Z not 0 its attribute, 7 with no COLOR here (SCRENF).  Past the last
line the lines move up.  The screen shown is its lines, the blank ones
at the bottom left out, a | after each.

## CLS and LOCATE

### CLS clears the screen, LOCATE moves the cursor, CSRLIN and POS read it

```x
(do (%gw-typed "10 CLS\n20 LOCATE 5,10\n30 PRINT \"HI\";\n40 A=CSRLIN:B=POS(0)\n50 LOCATE 1,1:PRINT A;B\nRUN")
    (%gw-screen-shown)
    ())
```
---
```output
10 CLS
20 LOCATE 5,10
30 PRINT "HI";
40 A=CSRLIN:B=POS(0)
50 LOCATE 1,1:PRINT A;B
RUN
<ESC>[2J<ESC>[H<ESC>[5;10HHI<ESC>[1;1H 5  12 
Ok
 5  12|
Ok|
|
|
         HI|
```

### a reply typed to INPUT takes its line

```x
(do (%gw-typed-input "10 CLS:INPUT A$:PRINT CSRLIN\nRUN" (list "X"))
    (%gw-screen-shown)
    ())
```
---
```output
10 CLS:INPUT A$:PRINT CSRLIN
RUN
<ESC>[2J<ESC>[H? X
 2 
Ok
? X|
 2|
Ok|
```

## the lines move up

### past the last line, and SCREEN reads a cell

```x
(do (%gw-typed "10 CLS:FOR I=1 TO 26:PRINT I:NEXT\n20 PRINT SCREEN(1,2);SCREEN(25,1);SCREEN(1,2,1)\nRUN")
    (%gw-screen-shown)
    ())
```
---
```output
10 CLS:FOR I=1 TO 26:PRINT I:NEXT
20 PRINT SCREEN(1,2);SCREEN(25,1);SCREEN(1,2,1)
RUN
<ESC>[2J<ESC>[H 1 
 2 
 3 
 4 
 5 
 6 
 7 
 8 
 9 
 10 
 11 
 12 
 13 
 14 
 15 
 16 
 17 
 18 
 19 
 20 
 21 
 22 
 23 
 24 
 25 
 26 
 51  32  7 
Ok
 5|
 6|
 7|
 8|
 9|
 10|
 11|
 12|
 13|
 14|
 15|
 16|
 17|
 18|
 19|
 20|
 21|
 22|
 23|
 24|
 25|
 26|
 51  32  7|
Ok|
```

## errors

### past the screen, bad endings and extra parameters

```x
(do (%gw-typed "LOCATE 0\nLOCATE 26\nLOCATE 1,81\nLOCATE 1,0\nLOCATE 1,1,1,2,3,4\nCLS 1 X\nPRINT SCREEN(0,1)\nPRINT SCREEN(1,81)\nPRINT SCREEN(1)\nWIDTH 40\nLOCATE 1,41")
    ())
```
---
```output
LOCATE 0
Illegal function call
Ok
LOCATE 26
Illegal function call
Ok
LOCATE 1,81
Illegal function call
Ok
LOCATE 1,0
Illegal function call
Ok
LOCATE 1,1,1,2,3,4
Syntax error
Ok
CLS 1 X
Illegal function call
Ok
PRINT SCREEN(0,1)
Illegal function call
Ok
PRINT SCREEN(1,81)
Illegal function call
Ok
PRINT SCREEN(1)
Syntax error
Ok
WIDTH 40
Ok
LOCATE 1,41
Illegal function call
Ok
```
