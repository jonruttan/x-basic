# GW-BASIC: COLOR in text mode

COLOR's checks are the OEM's SETCLR, which is not in the source; they
are as PC-BASIC documents them for text mode.  COLOR FORE, BACK, BORDER
takes FORE 0 to 31, 16 to 31 blinking, BACK 0 to 15 taken mod 8, and
BORDER 0 to 15, and Illegal function call else.  One not given keeps
what it was, and one at least must be.  What is written after is in the
attribute BACK times 16 plus FORE's colour, with bit 7 for blinking, which
SCREEN(Y,X,1) reads, and the terminal is sent the escape for its colours:
the screen's colours 0 to 7 are black, blue, green, cyan, red, magenta,
brown and white, 8 to 15 their bright forms.  The screen starts white on
black, attribute 7, and CLS blanks it in the current attribute.

## the attribute

### written in the current attribute, a colour not given kept

```x
(do (%gw-typed "10 CLS:COLOR 14,1:PRINT \"A\";:COLOR 20:PRINT \"B\";:COLOR ,2:PRINT \"C\"\n20 PRINT SCREEN(1,1,1);SCREEN(1,2,1);SCREEN(1,3,1);SCREEN(1,4,1);SCREEN(1,1)\nRUN")
    ())
```
---
```output
10 CLS:COLOR 14,1:PRINT "A";:COLOR 20:PRINT "B";:COLOR ,2:PRINT "C"
20 PRINT SCREEN(1,1,1);SCREEN(1,2,1);SCREEN(1,3,1);SCREEN(1,4,1);SCREEN(1,1)
RUN
<ESC>[2J<ESC>[H<ESC>[0;93;44mA<ESC>[0;31;44;5mB<ESC>[0;31;42;5mC
 30  148  164  7  65 
Ok
```

### CLS blanks the screen in the current attribute

```x
(do (%gw-typed "COLOR 7,4\nCLS\nPRINT SCREEN(10,10,1)")
    ())
```
---
```output
COLOR 7,4
<ESC>[0;37;41mOk
CLS
<ESC>[2J<ESC>[HOk
PRINT SCREEN(10,10,1)
 71 
Ok
```

## errors

### out of range, none given, bad endings and extra parameters

```x
(do (%gw-typed "COLOR\nCOLOR 32\nCOLOR ,16\nCOLOR ,,16\nCOLOR 1 X\nCOLOR 1,2,3,4")
    ())
```
---
```output
COLOR
Illegal function call
Ok
COLOR 32
Illegal function call
Ok
COLOR ,16
Illegal function call
Ok
COLOR ,,16
Illegal function call
Ok
COLOR 1 X
Illegal function call
Ok
COLOR 1,2,3,4
Syntax error
Ok
```
