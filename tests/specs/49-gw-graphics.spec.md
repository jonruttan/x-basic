# GW-BASIC: SCREEN, PSET, PRESET and POINT

A graphics screen's driver is the OEM's (SCRSTT, PIXSIZ, MAPXYC, SETC,
READC), not in the source; here the modes are IBM's as PC-BASIC
documents them, SCREEN 1 320 by 200 pixels of attributes 0 to 3 with 40
columns of text, and SCREEN 2 640 by 200 of 0 and 1 with 80, and the
machine keeps the pixels (basic/pixels).  SCREEN MODE, BURST, APAGE,
VPAGE needs one at least; a new mode, or BURST from 0 to not, clears the
screen and in a graphics mode puts the last point at its middle.  PSET
draws the mode's highest attribute when none is given and PRESET 0, an
attribute past the highest the highest; a point off the screen is not
drawn (SCALXY), and STEP is from the last point (SCAND).  POINT is a
pixel's attribute, -1 off the screen.  The pixels are shown a row each,
an attribute a digit.

## drawing

### PSET and PRESET in SCREEN 1, and POINT reading them back

```x
(do (%gw-typed "10 SCREEN 1\n20 PSET (1,1):PSET (2,1),1:PSET (3,1),9:PSET STEP (1,0),2:PRESET (1,1)\n30 PSET (-1,0):PSET (320,0):PSET (319,199),2\n40 PRINT POINT(2,1);POINT(4,1);POINT(1,1);POINT(-1,0);POINT(319,199);POINT(0,200)\nRUN")
    (%gw-pixels-shown 0 0 5 2)
    (%gw-pixels-shown 317 199 319 199)
    ())
```
---
```output
10 SCREEN 1
20 PSET (1,1):PSET (2,1),1:PSET (3,1),9:PSET STEP (1,0),2:PRESET (1,1)
30 PSET (-1,0):PSET (320,0):PSET (319,199),2
40 PRINT POINT(2,1);POINT(4,1);POINT(1,1);POINT(-1,0);POINT(319,199);POINT(0,200)
RUN
<ESC>[2J<ESC>[H 1  2  0 -1  2 -1 
Ok
000000|
001320|
000000|
002|
```

### SCREEN 2's two attributes, and STEP from the middle

```x
(do (%gw-typed "10 SCREEN 2:PSET STEP (1,1)\n20 PSET (639,0):PSET (0,0),5:PRESET (1,0),1\n30 PRINT POINT(321,101);POINT(639,0);POINT(0,0);POINT(1,0);POINT(640,0)\nRUN")
    (%gw-pixels-shown 0 0 2 0)
    ())
```
---
```output
10 SCREEN 2:PSET STEP (1,1)
20 PSET (639,0):PSET (0,0),5:PRESET (1,0),1
30 PRINT POINT(321,101);POINT(639,0);POINT(0,0);POINT(1,0);POINT(640,0)
RUN
<ESC>[2J<ESC>[H 1  1  1  1 -1 
Ok
110|
```

### the same mode again keeps the pixels; a new burst and CLS clear them

```x
(do (%gw-typed "10 SCREEN 1:PSET (5,5):SCREEN 1:PRINT POINT(5,5)\n20 SCREEN 1,1:PRINT POINT(5,5)\n30 PSET (6,6):CLS:PRINT POINT(6,6)\nRUN")
    ())
```
---
```output
10 SCREEN 1:PSET (5,5):SCREEN 1:PRINT POINT(5,5)
20 SCREEN 1,1:PRINT POINT(5,5)
30 PSET (6,6):CLS:PRINT POINT(6,6)
RUN
<ESC>[2J<ESC>[H 3 
<ESC>[2J<ESC>[H 0 
<ESC>[2J<ESC>[H 0 
Ok
```

## errors

### text mode, the modes and pages, attributes, COLOR and the point's form; the mode outlasts RUN

```x
(do (%gw-typed "PSET (1,1)\nPRINT POINT(1,1)\nSCREEN\nSCREEN 3\nSCREEN 256\nSCREEN 0,0,1\nSCREEN ,,,1\nPSET (40000,1)\nPSET (1,1\nPSET 1,1\n10 SCREEN 1:LOCATE 1,41\nRUN\n10 SCREEN 1:PSET (1,1),256\nRUN\n10 SCREEN 2:COLOR 1\nRUN\n10 SCREEN 1:COLOR 1,0:SCREEN 0:PRINT POINT(1,1)\nRUN")
    ())
```
---
```output
PSET (1,1)
Illegal function call
Ok
PRINT POINT(1,1)
Illegal function call
Ok
SCREEN
Missing operand
Ok
SCREEN 3
Illegal function call
Ok
SCREEN 256
Illegal function call
Ok
SCREEN 0,0,1
Illegal function call
Ok
SCREEN ,,,1
Illegal function call
Ok
PSET (40000,1)
Overflow
Ok
PSET (1,1
Syntax error
Ok
PSET 1,1
Syntax error
Ok
10 SCREEN 1:LOCATE 1,41
RUN
<ESC>[2J<ESC>[HIllegal function call in 10
Ok
10 SCREEN 1:PSET (1,1),256
RUN
Illegal function call in 10
Ok
10 SCREEN 2:COLOR 1
RUN
<ESC>[2J<ESC>[HIllegal function call in 10
Ok
10 SCREEN 1:COLOR 1,0:SCREEN 0:PRINT POINT(1,1)
RUN
<ESC>[2J<ESC>[H<ESC>[2J<ESC>[HIllegal function call in 10
Ok
```
