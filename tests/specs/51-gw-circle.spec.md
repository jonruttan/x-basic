# GW-BASIC: CIRCLE

CIRCLE [STEP] (X,Y),R [,[ATTR] [,[START] [,[END] [,ASPECT]]]] as
ADVGRP.ASM's CIRCLE runs it.  N, the points in an eighth, is R * SQR(2)/2
CINT'd; from X = 2R and Y = 0 the sum gains 2Y + 1 each step and, when not
negative, X drops one and the sum 2X - 1; at each even Y the point
((X+1)/2, (Y+1)/2) is drawn eight ways round the centre, until Y reaches X
(CIRCLP, CPLOT8).  ASPECT scales Y, or past 1 its inverse scales X, as a
fraction of 256 (SCALE); not given it is the mode's 4 * ROWS / (3 * COLS),
5/6 in SCREEN 1, as PC-BASIC computes it.  An angle is a count of points,
8N the whole way round; the arc runs from START to END, or outside them when
END is the smaller, and a negative one draws a line to the centre.  The last
point is the centre.

## circles

### a circle of radius 3, scaled by 213/256 down, and the centre the last point

```x
(do (%gw-typed "10 SCREEN 1:CIRCLE (10,10),3:PSET STEP (0,0),1\nRUN")
    (%gw-pixels-shown 7 8 13 12)
    ())
```
---
```output
10 SCREEN 1:CIRCLE (10,10),3:PSET STEP (0,0),1
RUN
<ESC>[2J<ESC>[HOk
0333330|
3000003|
3001003|
3000003|
0333330|
```

### an aspect of 2 scales X by 128/256 instead

```x
(do (%gw-typed "10 SCREEN 1:CIRCLE (10,10),3,2,,,2\nRUN")
    (%gw-pixels-shown 8 7 12 13)
    ())
```
---
```output
10 SCREEN 1:CIRCLE (10,10),3,2,,,2
RUN
<ESC>[2J<ESC>[HOk
02220|
02020|
20002|
20002|
20002|
02020|
02220|
```

## arcs

### a quarter from a negative start to a negative end, each with a line to the centre

```x
(do (%gw-typed "10 SCREEN 1:CIRCLE (10,10),3,1,-.0001,-1.5708\nRUN")
    (%gw-pixels-shown 9 7 13 11)
    ())
```
---
```output
10 SCREEN 1:CIRCLE (10,10),3,1,-.0001,-1.5708
RUN
<ESC>[2J<ESC>[HOk
00000|
01110|
01001|
01111|
00000|
```

### an end below the start draws the arc outside them

```x
(do (%gw-typed "10 SCREEN 1:CIRCLE (10,10),3,1,1.5708,0\nRUN")
    (%gw-pixels-shown 7 8 13 12)
    ())
```
---
```output
10 SCREEN 1:CIRCLE (10,10),3,1,1.5708,0
RUN
<ESC>[2J<ESC>[HOk
0111000|
1000000|
1000001|
1000001|
0111110|
```

## errors

### text mode, a missing radius, trailing commas, an angle past 2 * PI, and a radius past a word

```x
(do (%gw-typed "CIRCLE (1,1),2\nCIRCLE (1,1)\nCIRCLE (1,1),2,\nSCREEN 1\nCIRCLE (1,1),2,,7\nCIRCLE (1,1),2,,,,,\nCIRCLE (1,1),40000")
    ())
```
---
```output
CIRCLE (1,1),2
Illegal function call
Ok
CIRCLE (1,1)
Syntax error
Ok
CIRCLE (1,1),2,
Missing operand
Ok
SCREEN 1
<ESC>[2J<ESC>[HOk
CIRCLE (1,1),2,,7
Illegal function call
Ok
CIRCLE (1,1),2,,,,,
Syntax error
Ok
CIRCLE (1,1),40000
Overflow
Ok
```
