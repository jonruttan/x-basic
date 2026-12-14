# GW-BASIC: SAVE, LOAD, RUN and MERGE of a program file

SAVE, LOAD, RUN and MERGE with a file, as DSKCOM.ASM runs them.  A name
with no dot has .BAS put after it (NAMBAS).  SAVE writes the program
binary, 255 and then its bytes from TXTTAB to VARTAB (BINSAV); with ,A it
writes the program as LIST spells it.  CLOSE writes a Control-Z after
either (DSKCLS).  LOAD reads a binary file back to TXTTAB and relinks it;
any other file's lines are entered one by one as typed lines are, a line
with no number being Direct statement in file.  A line ends at a carriage
return; a line feed that starts a line is passed over, and a line left
at the file's end with no carriage return is dropped (DSKCHI, INCHR).
LOAD closes every file and ends at the ready prompt; RUN with a name loads
and runs; ,R runs the program with the files left open.  MERGE enters a
file's lines among the program's, and a binary file is Bad file mode.
The files are in the temporary directory, named for the suite's process.

## saving and loading

### SAVE ,A writes the listing; LOAD reads it back

```x
(do (%gw-files-remove! (list "P1.BAS"))
    (%gw-typed "10 PRINT \"HI\";2\n20 END\nSAVE \"P1\",A\nNEW\nLIST\nLOAD \"P1\"\nLIST\nRUN")
    (basic-term-out (%gw-file-shown "P1.BAS"))
    (%gw-files-remove! (list "P1.BAS"))
    ())
```
---
```output
10 PRINT "HI";2
20 END
SAVE "P1",A
Ok
NEW
Ok
LIST
Ok
LOAD "P1"
Ok
LIST
10 PRINT "HI";2
20 END
Ok
RUN
HI 2 
Ok
10 PRINT "HI";2<CR><LF>
20 END<CR><LF>
<^Z>
```

### SAVE writes the program's bytes; LOAD ,R loads and runs them

The line is at TXTTAB, 4096: its link to the next line, 4104, its number,
PRINT's token 145, a blank and ONECON's 18 for 1, then the zero that ends
it and the zero link that ends the program.

```x
(do (%gw-files-remove! (list "B1.BAS"))
    (%gw-typed "10 PRINT 1\nSAVE \"B1\"\nNEW\nLOAD \"B1\",R\nLIST")
    (basic-term-out (Str8 append (%gw-file-bytes "B1.BAS") "\n"))
    (%gw-files-remove! (list "B1.BAS"))
    ())
```
---
```output
10 PRINT 1
SAVE "B1"
Ok
NEW
Ok
LOAD "B1",R
 1 
Ok
LIST
10 PRINT 1
Ok
255 8 16 10 0 145 32 18 0 0 0 26
```

### a direct line in the file, line feeds, and a last line with no carriage return

D1's second line has no number: the line before it stays.  L1 starts with
a line feed, has one after a carriage return, and ends in a line with no
carriage return.

```x
(do (%gw-files-remove! (list "D1.BAS" "L1.BAS"))
    (%gw-file-write! "D1.BAS" "10 PRINT 1\r\nPRINT 2\r\n20 END\r\n")
    (%gw-file-write! "L1.BAS" "\n10 PRINT 1\r\n20 END\r30 X")
    (%gw-typed "LOAD \"D1\"\nLIST\nLOAD \"L1\"\nLIST")
    (%gw-files-remove! (list "D1.BAS" "L1.BAS"))
    ())
```
---
```output
LOAD "D1"
Direct statement in file
Ok
LIST
10 PRINT 1
Ok
LOAD "L1"
Ok
LIST
10 PRINT 1
20 END
Ok
```

## MERGE, RUN and the files

### MERGE enters a file's lines among the program's; a binary file is Bad file mode

```x
(do (%gw-files-remove! (list "M1.BAS" "B2.BAS"))
    (%gw-file-write! "M1.BAS" "20 PRINT \"M\"\r\n30 END\r\n")
    (%gw-typed "10 PRINT \"A\"\n20 PRINT \"B\"\nMERGE \"M1\"\nLIST\nRUN\nSAVE \"B2\"\nMERGE \"B2\"")
    (%gw-files-remove! (list "M1.BAS" "B2.BAS"))
    ())
```
---
```output
10 PRINT "A"
20 PRINT "B"
MERGE "M1"
Ok
LIST
10 PRINT "A"
20 PRINT "M"
30 END
Ok
RUN
A
M
Ok
SAVE "B2"
Ok
MERGE "B2"
Bad file mode
Ok
```

### ,R keeps the files open; RUN with a name closes them

R1 prints to file 1.  Loaded with ,R it finds it open; run by RUN "R1" it
finds it closed, which is Bad file mode.

```x
(do (%gw-files-remove! (list "R1.BAS" "F1" "F2"))
    (%gw-file-write! "R1.BAS" "10 PRINT #1,\"X\"\r\n20 CLOSE\r\n")
    (%gw-typed "OPEN \"O\",1,\"F1\":LOAD \"R1\",R\nOPEN \"O\",1,\"F2\":RUN \"R1\"")
    (basic-term-out (Str8 append (%gw-file-shown "F1") (%gw-file-shown "F2") "\n"))
    (%gw-files-remove! (list "R1.BAS" "F1" "F2"))
    ())
```
---
```output
OPEN "O",1,"F1":LOAD "R1",R
Ok
OPEN "O",1,"F2":RUN "R1"
Bad file mode in 10
Ok
X<CR><LF>
<^Z><^Z>
```

### File not found, Syntax error, and SAVE with ,P of no program

```x
(do (%gw-files-remove! (list "X.BAS"))
    (%gw-typed "LOAD \"NONE\"\nSAVE \"X\",Q\nSAVE \"X\",AB\nLOAD \"X\",S\nSAVE \"X\",P\nSAVE \"\"")
    (basic-term-out (Str8 append (%gw-file-bytes "X.BAS") "\n"))
    (%gw-files-remove! (list "X.BAS"))
    ())
```
---
```output
LOAD "NONE"
File not found
Ok
SAVE "X",Q
Syntax error
Ok
SAVE "X",AB
Syntax error
Ok
LOAD "X",S
Syntax error
Ok
SAVE "X",P
Ok
SAVE ""
Bad file name
Ok
254 79 119 26
```
