GW-BASIC puts a line back to be corrected (`lib/basic/exec.x`), as
SCNEDT.ASM's ERREDT and EREDIT do: after the Ok for a syntax error in a
line of the program, and for EDIT.  The line is spelled as LIST spells it
and handed to the machine's edit, which shows it and answers the line as
corrected, typed then as any line is; at the prompt that is the line
editor, with the line already typed.  These cases give the machine an edit
that shows each line put back and answers the next correction, nil leaving
the line as it was.

## a syntax error

### the line is put back after Ok, and the correction stored

```x
(%gw-typed-edits "10 PRIT 5\nRUN\nRUN" (list "10 PRINT 5"))
```
---
```output
10 PRIT 5
RUN
Syntax error in 10
Ok
10 PRIT 5
10 PRINT 5
RUN
 5 
Ok
```

### a line left is kept as it was

```x
(%gw-typed-edits "10 PRIT 5\nRUN\nLIST" (list ()))
```
---
```output
10 PRIT 5
RUN
Syntax error in 10
Ok
10 PRIT 5
LIST
10 PRIT 5
Ok
```

### with no edit, the line is printed as the screen shows it

```x
(%gw-typed "10 PRIT 5\nRUN")
```
---
```output
10 PRIT 5
RUN
Syntax error in 10
Ok
10 PRIT 5
```

### not for the line typed, nor for another error

```x
(%gw-typed-edits "PRIT 5\n10 GOTO 50\nRUN" (list "10 PRINT 5"))
```
---
```output
PRIT 5
Syntax error
Ok
10 GOTO 50
RUN
Undefined line number in 10
Ok
```

## EDIT

### EDIT N puts line N back, with no Ok

```x
(%gw-typed-edits "10 PRINT 1\n20 PRINT 2\nEDIT 20\nLIST" (list "20 PRINT 3"))
```
---
```output
10 PRINT 1
20 PRINT 2
EDIT 20
20 PRINT 2
20 PRINT 3
LIST
10 PRINT 1
20 PRINT 3
Ok
```

### EDIT . is the last line listed

```x
(%gw-typed-edits "10 PRINT 1\n20 PRINT 2\nLIST 10\nEDIT ." (list ()))
```
---
```output
10 PRINT 1
20 PRINT 2
LIST 10
10 PRINT 1
Ok
EDIT .
10 PRINT 1
```

### a line not there is an Undefined line number, and the current line all the same

```x
(%gw-typed-edits "10 PRINT 1\nEDIT 50\nEDIT ." ())
```
---
```output
10 PRINT 1
EDIT 50
Undefined line number
Ok
EDIT .
Undefined line number
Ok
```

### EDIT in a program ends the run there

```x
(%gw-typed-edits "10 PRINT 1\n20 EDIT 10\n30 PRINT 3\nRUN" (list ()))
```
---
```output
10 PRINT 1
20 EDIT 10
30 PRINT 3
RUN
 1 
10 PRINT 1
```
