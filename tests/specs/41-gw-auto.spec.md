# GW-BASIC: AUTO

AUTO numbers the lines typed, as GWMAIN.ASM runs it.  AUTO [N][,[INC]]
starts at N, 10 when nothing follows and 0 for a comma alone; INC is 10
after N alone, the last AUTO's after a bare comma, and ?FC when it is 0.
AUTO . starts at the current line.  MAIN prints the number before the
line is read, then * when the program has that line, else a blank, and
the line typed goes after it.  The number after it is set before the
line is stored, and past 65529 AUTO ends (AUTRES).  Under AUTO a blank
line is neither deleted nor an error; a * typed over is skipped, so a
line typed after it replaces the one there.  Ctrl-C ends AUTO with a new
line and no Ok, and in a program nothing runs after AUTO.

## numbering

### from 10 by 10, ended by ctrl-c

```x
(do (%gw-typed (Str8 append "AUTO\nPRINT 1\nPRINT 2\n" %basic-ctrl-c "\nLIST"))
    ())
```
---
```output
AUTO
10 PRINT 1
20 PRINT 2
30 
LIST
10 PRINT 1
20 PRINT 2
Ok
```

### a line there: * printed, a blank line keeps it, a line typed replaces it

```x
(do (%gw-typed (Str8 append "105 PRINT 9\nAUTO 100,5\nPRINT 1\n\nPRINT 3\n" %basic-ctrl-c
                 "\nAUTO 105\nPRINT 5\n" %basic-ctrl-c "\nAUTO .\n\n" %basic-ctrl-c "\nLIST"))
    ())
```
---
```output
105 PRINT 9
AUTO 100,5
100 PRINT 1
105*
110 PRINT 3
115 
AUTO 105
105*PRINT 5
115 
AUTO .
105*
115 
LIST
100 PRINT 1
105 PRINT 5
110 PRINT 3
Ok
```

### the last step after a bare comma, 0 for a comma first

```x
(do (%gw-typed (Str8 append "AUTO 200,5\n" %basic-ctrl-c "\nAUTO 300,\nPRINT 3\n" %basic-ctrl-c
                 "\nAUTO ,20\nPRINT 0\n" %basic-ctrl-c "\nLIST"))
    ())
```
---
```output
AUTO 200,5
200 
AUTO 300,
300 PRINT 3
305 
AUTO ,20
0 PRINT 0
20 
LIST
0 PRINT 0
300 PRINT 3
Ok
```

## ending

### past 65529 AUTO ends, and the next line is run

```x
(do (%gw-typed "AUTO 65525,3\nPRINT 1\nPRINT 2\nLIST")
    ())
```
---
```output
AUTO 65525,3
65525 PRINT 1
65528 PRINT 2
LIST
65525 PRINT 1
65528 PRINT 2
Ok
```

### in a program nothing runs after it

```x
(do (%gw-typed (Str8 append "10 AUTO 500\n20 PRINT 2\nRUN\nPRINT 9\n" %basic-ctrl-c "\nLIST"))
    ())
```
---
```output
10 AUTO 500
20 PRINT 2
RUN
500 PRINT 9
510 
LIST
10 AUTO 500
20 PRINT 2
500 PRINT 9
Ok
```

### a step of 0, and text after it

```x
(do (%gw-typed "AUTO 10,0\nAUTO 10 X\nAUTO 10,20X\nLIST\nPRINT 1")
    ())
```
---
```output
AUTO 10,0
Illegal function call
Ok
AUTO 10 X
Syntax error
Ok
AUTO 10,20X
Syntax error
Ok
LIST
Ok
PRINT 1
 1 
Ok
```
