# GW-BASIC: CHAIN and COMMON

CHAIN [MERGE] E [,[LINE] [,ALL] [,DELETE RANGE]] runs another program,
as FIVEO.ASM does.  The file is opened first; LINE is a formula, and
RANGE is checked as DELETE checks it.  The variables and arrays the
program's COMMON statements name are kept, every one with ALL; a name
with parens is an array's, and a string between them is an Illegal
function call in the COMMON's line.  A string in the program's text is
copied, so it outlives the program.  RANGE's lines are taken out, then
the file replaces the program, or with MERGE its lines are entered among
the program's and the letters' types (DEFINT and the like) are kept.
OPTION BASE is kept either way, the files are left open, and the program
runs from LINE, or its start when there is none.  Run, COMMON is passed
over as DATA is.

## chaining

### COMMON keeps the variables, strings and arrays it names

```x
(do (%gw-files-remove! (list "C2.BAS"))
    (%gw-file-write! "C2.BAS" "10 PRINT A;B;S$;X(2);C\r\n")
    (%gw-typed "10 A=1:B=2:S$=\"HI\":DIM X(3):X(2)=7:C=9\n20 COMMON A,S$,X(),Q\n30 CHAIN \"C2\"\nRUN\nLIST")
    (%gw-files-remove! (list "C2.BAS"))
    ())
```
---
```output
10 A=1:B=2:S$="HI":DIM X(3):X(2)=7:C=9
20 COMMON A,S$,X(),Q
30 CHAIN "C2"
RUN
 1  0 HI 7  0 
Ok
LIST
10 PRINT A;B;S$;X(2);C
Ok
```

### ALL keeps every variable, LINE is where the program starts, and a line not there is Undefined line number

```x
(do (%gw-files-remove! (list "C3.BAS"))
    (%gw-file-write! "C3.BAS" "10 PRINT \"TEN\"\r\n20 PRINT A;B\r\n")
    (%gw-typed "10 A=1:B=2\n20 CHAIN \"C3\",10+10,ALL\nRUN\nA=3\nCHAIN \"C3\",,ALL\nCHAIN \"C3\",30")
    (%gw-files-remove! (list "C3.BAS"))
    ())
```
---
```output
10 A=1:B=2
20 CHAIN "C3",10+10,ALL
RUN
 1  2 
Ok
A=3
Ok
CHAIN "C3",,ALL
TEN
 3  2 
Ok
CHAIN "C3",30
Undefined line number
Ok
```

### MERGE with DELETE keeps the program around its lines, and the letters' types

```x
(do (%gw-files-remove! (list "M3.BAS"))
    (%gw-file-write! "M3.BAS" "100 PRINT \"NEW\";A;I\r\n")
    (%gw-typed "10 A=5:DEFINT I:I=3\n20 CHAIN MERGE \"M3\",100,ALL,DELETE 100-200\n100 PRINT \"OLD\"\n200 PRINT \"OLD2\"\nRUN\nLIST")
    (%gw-files-remove! (list "M3.BAS"))
    ())
```
---
```output
10 A=5:DEFINT I:I=3
20 CHAIN MERGE "M3",100,ALL,DELETE 100-200
100 PRINT "OLD"
200 PRINT "OLD2"
RUN
NEW 5  3 
Ok
LIST
10 A=5:DEFINT I:I=3
20 CHAIN MERGE "M3",100,ALL,DELETE 100-200
100 PRINT "NEW";A;I
Ok
```

### OPTION BASE is kept

```x
(do (%gw-files-remove! (list "C4.BAS"))
    (%gw-file-write! "C4.BAS" "10 PRINT Y(1)\r\n20 PRINT Y(0)\r\n")
    (%gw-typed "10 OPTION BASE 1:DIM Y(2):Y(1)=4\n20 CHAIN \"C4\",,ALL\nRUN")
    (%gw-files-remove! (list "C4.BAS"))
    ())
```
---
```output
10 OPTION BASE 1:DIM Y(2):Y(1)=4
20 CHAIN "C4",,ALL
RUN
 4 
Subscript out of range in 20
Ok
```

## errors

### a string in COMMON's parens, bad options, no file, and a range not in the program

```x
(do (%gw-files-remove! (list "C5.BAS"))
    (%gw-file-write! "C5.BAS" "10 END\r\n")
    (%gw-typed "10 COMMON A(\"X\")\n20 CHAIN \"C5\"\nRUN\nCHAIN \"C5\",,X\nCHAIN \"C5\",,ALL,X\nCHAIN \"NONE\"\nCHAIN MERGE \"C5\",,DELETE 15\nLIST")
    (%gw-files-remove! (list "C5.BAS"))
    ())
```
---
```output
10 COMMON A("X")
20 CHAIN "C5"
RUN
Illegal function call in 10
Ok
CHAIN "C5",,X
Syntax error
Ok
CHAIN "C5",,ALL,X
Syntax error
Ok
CHAIN "NONE"
File not found
Ok
CHAIN MERGE "C5",,DELETE 15
Illegal function call
Ok
LIST
10 COMMON A("X")
20 CHAIN "C5"
Ok
```

### COMMON run is passed over

```x
(do (%gw-typed "10 COMMON A,B(),C$\n20 PRINT \"DONE\"\nRUN")
    ())
```
---
```output
10 COMMON A,B(),C$
20 PRINT "DONE"
RUN
DONE
Ok
```
