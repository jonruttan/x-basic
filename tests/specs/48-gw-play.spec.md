# GW-BASIC: PLAY and its music macro language

PLAY reads its string as MACLNG.ASM reads one (basic/mml), its commands
PLYTAB's.  A to G play a note, # or + after it sharp and - flat, a
length after it its own; N plays a note by its number, 1 to 84, 0 a
pause; O sets the octave, 0 to 6, L the length, 1 to 64, 4 a quarter
note, T the tempo, 32 to 255 beats a minute, P pauses; ML, MS and MN
play all of each note, 3/4 or 7/8, the rest a pause; MF and MB set the
voice, 0 the foreground and 1 the background; X NAME; plays the string
variable NAME, and =NAME; is a number variable's value.  A note's
frequency is the top octave's halved for each octave below, rounded up
from a half (NOTTAB), and its duration 96000 / (tempo x length) 400ths
of a second, half as long again for each dot (PPAUS2).  CLEAR, and so
RUN, sets tempo 120, length 4, octave 4 and MN (SNDINI).  The notes
sent are shown a line each: the voice, the frequency and the duration.

## notes

### C, D and E as they start: octave 4, quarter notes, 7/8 of each sounding

```x
(do (%gw-typed "PLAY \"CDE\"")
    (%gw-notes-shown)
    ())
```
---
```output
PLAY "CDE"
Ok
0 1047 175
0 0 25
0 1175 175
0 0 25
0 1319 175
0 0 25
```

### legato, an octave, a length, a flat with a dot, a sharp, a pause and a note by number

```x
(do (%gw-typed "PLAY \"ML O2 A8 B-. C#4 P4 N1\"")
    (%gw-notes-shown)
    ())
```
---
```output
PLAY "ML O2 A8 B-. C#4 P4 N1"
Ok
0 440 100
0 466 300
0 277 200
0 0 200
0 65 200
```

### a tempo, the background voice, a length from a variable and a string played by X

```x
(do (%gw-typed "10 A$=\"CD\":N=3\n20 PLAY \"T240 MB L=N; X A$; MF E\"\n30 PLAY \"MB\":SOUND 500,1\nRUN")
    (%gw-notes-shown)
    ())
```
---
```output
10 A$="CD":N=3
20 PLAY "T240 MB L=N; X A$; MF E"
30 PLAY "MB":SOUND 500,1
RUN
Ok
1 1047 116
1 0 16
1 1175 116
1 0 16
0 1319 116
0 0 16
1 500 22
```

### a letter from a to z is taken as its capital

```x
(do (%gw-typed "PLAY \"c\"")
    (%gw-notes-shown)
    ())
```
---
```output
PLAY "c"
Ok
0 1047 175
0 0 25
```

## errors

### commands not in the table, numbers out of range, and a number for the string

```x
(do (%gw-typed "PLAY \"H\"\nPLAY \"O7\"\nPLAY \"L0\"\nPLAY \"L65\"\nPLAY \"T31\"\nPLAY \"N85\"\nPLAY \"B#\"\nPLAY \"MX\"\nPLAY \"M\"\nPLAY \"L\"\nPLAY \"X\"\nPLAY \"C70\"\nPLAY 1")
    ())
```
---
```output
PLAY "H"
Illegal function call
Ok
PLAY "O7"
Illegal function call
Ok
PLAY "L0"
Illegal function call
Ok
PLAY "L65"
Illegal function call
Ok
PLAY "T31"
Illegal function call
Ok
PLAY "N85"
Illegal function call
Ok
PLAY "B#"
Illegal function call
Ok
PLAY "MX"
Illegal function call
Ok
PLAY "M"
Illegal function call
Ok
PLAY "L"
Illegal function call
Ok
PLAY "X"
Illegal function call
Ok
PLAY "C70"
Illegal function call
Ok
PLAY 1
Type mismatch
Ok
```
