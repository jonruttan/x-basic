# GW-BASIC: KEY ON, KEY OFF, KEY LIST and KEY N,TEXT

The function keys as GWSTS.ASM's KEYS runs them.  KEY N,TEXT gives key N,
1 to 10, its text, 15 characters at most.  KEY LIST lists them.  KEY ON
shows them on the screen's line 25 and KEY OFF takes them off; text stays
on the 24 lines above, and LOCATE to line 25 is ?FC.  Each key takes 8
columns: its number, 6 characters of its text in reverse, and a blank.
The texts at the start are PC-BASIC's.  A return shows as <.

While a line runs the terminal is held to 24 lines by its scroll region
(ESC [1;24r), which is let go (ESC [r) before the next is typed; the
terminal is drawn again when that one is entered.

## KEY N,TEXT and KEY LIST

### the texts at the start, one changed, one emptied, one cut at 15

```x
(do (%gw-typed "KEY 1,\"FILES\"+CHR$(13):KEY 2,\"\":KEY 10,\"ABCDEFGHIJKLMNOPQ\"\nKEY LIST")
    ())
```
---
```output
KEY 1,"FILES"+CHR$(13):KEY 2,"":KEY 10,"ABCDEFGHIJKLMNOPQ"
Ok
KEY LIST
F1 FILES<
F2 
F3 LOAD"
F4 SAVE"
F5 CONT<
F6 ,"LPT1:"<
F7 TRON<
F8 TROFF<
F9 KEY 
F10 ABCDEFGHIJKLMNO
Ok
```

## KEY ON and KEY OFF

### ten keys in 80 columns, and the lines above move up under them

```x
(do (%gw-typed "10 CLS:KEY ON:LOCATE 23,1:PRINT \"A\":PRINT \"B\":PRINT CSRLIN\nRUN")
    (%gw-screen-shown)
    ())
```
---
```output
10 CLS:KEY ON:LOCATE 23,1:PRINT "A":PRINT "B":PRINT CSRLIN
RUN
<ESC>[2J<ESC>[H<ESC>[r<ESC>[2J<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m 2<ESC>[7mRUN<  <ESC>[27m 3<ESC>[7mLOAD" <ESC>[27m 4<ESC>[7mSAVE" <ESC>[27m 5<ESC>[7mCONT< <ESC>[27m 6<ESC>[7m,"LPT1<ESC>[27m 7<ESC>[7mTRON< <ESC>[27m 8<ESC>[7mTROFF<<ESC>[27m 9<ESC>[7mKEY   <ESC>[27m 0<ESC>[7mSCREEN<ESC>[27m <ESC>[1;1H<ESC>[23;1HA
B
 24 
Ok
<ESC>[r<ESC>[24;1H|
|
|
|
|
|
|
|
|
|
|
|
|
|
|
|
|
|
|
A|
B|
 24|
Ok|
|
1LIST   2RUN<   3LOAD"  4SAVE"  5CONT<  6,"LPT1 7TRON<  8TROFF< 9KEY    0SCREEN|
```

### one key in 8 columns, the screen drawn again at the next line typed

```x
(do (%gw-typed "WIDTH 8\nKEY ON\nKEY OFF")
    ())
```
---
```output
WIDTH 8
Ok
KEY ON
<ESC>[r<ESC>[2J<ESC>[1;1HWIDTH 8<ESC>[2;1HOk<ESC>[3;1HKEY ON<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[4;1HOk
<ESC>[r<ESC>[5;1HKEY OFF
<ESC>[r<ESC>[2J<ESC>[1;1HWIDTH 8<ESC>[2;1HOk<ESC>[3;1HKEY ON<ESC>[4;1HOk<ESC>[5;1HKEY OFF<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[6;1H<ESC>[r<ESC>[25;1H<ESC>[K<ESC>[6;1HOk
```

### text on line 25 moves up a line, keeping its colour

X is 88 and white on black; the key's text is black on blue, 16.

```x
(do (%gw-typed "10 WIDTH 8:CLS:LOCATE 25,1:PRINT \"X\";:COLOR 1:KEY ON\n20 A=SCREEN(24,1):B=SCREEN(25,2,1):KEY OFF:PRINT A\n30 PRINT B\nRUN")
    ())
```
---
```output
10 WIDTH 8:CLS:LOCATE 25,1:PRINT "X";:COLOR 1:KEY ON
20 A=SCREEN(24,1):B=SCREEN(25,2,1):KEY OFF:PRINT A
30 PRINT B
RUN
<ESC>[2J<ESC>[H<ESC>[25;1HX<ESC>[0;34;40m<ESC>[r<ESC>[2J<ESC>[24;1H<ESC>[0;37;40mX<ESC>[0;34;40m<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[24;2H<ESC>[r<ESC>[25;1H<ESC>[K<ESC>[24;2H 88 
 16 
Ok
```

### CLS and KEY N,TEXT draw the line again, and KEY ON twice does nothing

```x
(do (%gw-typed "10 WIDTH 8:CLS:KEY ON:CLS:KEY 1,\"A\"+CHR$(7)+\"BCDEF\":KEY ON:KEY OFF:KEY OFF\nRUN")
    ())
```
---
```output
10 WIDTH 8:CLS:KEY ON:CLS:KEY 1,"A"+CHR$(7)+"BCDEF":KEY ON:KEY OFF:KEY OFF
RUN
<ESC>[2J<ESC>[H<ESC>[r<ESC>[2J<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[1;1H<ESC>[2J<ESC>[H<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[1;1H<ESC>[25;1H<ESC>[K1<ESC>[7mA BCDE<ESC>[27m <ESC>[1;1H<ESC>[r<ESC>[25;1H<ESC>[K<ESC>[1;1HOk
```

## errors

### no such key, a number for a text, none, more after ON, and a key's event

```x
(do (%gw-typed "KEY 0,\"A\"\nKEY 11,\"A\"\nKEY 1,2\nKEY 1\nKEY ON 5\nKEY(1) ON")
    ())
```
---
```output
KEY 0,"A"
Illegal function call
Ok
KEY 11,"A"
Illegal function call
Ok
KEY 1,2
Type mismatch
Ok
KEY 1
Syntax error
Ok
KEY ON 5
Syntax error
Ok
KEY(1) ON
KEY(N) is not in x-basic yet
Ok
```

### LOCATE to line 25 with the key line on

```x
(do (%gw-typed "10 ON ERROR GOTO 20:WIDTH 8:CLS:KEY ON:LOCATE 25\n20 PRINT ERR:KEY OFF:END\nRUN")
    ())
```
---
```output
10 ON ERROR GOTO 20:WIDTH 8:CLS:KEY ON:LOCATE 25
20 PRINT ERR:KEY OFF:END
RUN
<ESC>[2J<ESC>[H<ESC>[r<ESC>[2J<ESC>[1;24r<ESC>[25;1H<ESC>[K1<ESC>[7mLIST  <ESC>[27m <ESC>[1;1H 5 
<ESC>[r<ESC>[25;1H<ESC>[K<ESC>[2;1HOk
```
