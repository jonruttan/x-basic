GW-BASIC's LIST spells each line from the bytes CRUNCH stored
(`lib/basic/gwbasic.x`, `lib/basic/lex.x`), as GWMAIN.ASM's CRUNCH stores
them and GWLIST.ASM's BUFLIN reads them back.  A number is kept as a
constant, a line number after a word of LINRES as LINCON and its word;
LIST prints each through FOUT, a single without a point or exponent with
! after it and such a double with #.

## constants

### numbers as FIN reads them, spelled by FOUT

```x
(%gw-typed "10 A=1.50:B=100000:C=12345678:D=1.5#:E%=7%:F=1E3:G=2.5E-10\nLIST")
```
---
```output
10 A=1.50:B=100000:C=12345678:D=1.5#:E%=7%:F=1E3:G=2.5E-10
LIST
10 A=1.5:B=100000!:C=12345678#:D=1.5#:E%=7:F=1000!:G=2.5E-10
Ok
```

### & constants, octal shown with its O

```x
(%gw-typed "10 PRINT &H1F;&O17;&17;&HFFFF;&h1a\nLIST\nRUN")
```
---
```output
10 PRINT &H1F;&O17;&17;&HFFFF;&h1a
LIST
10 PRINT &H1F;&O17;&O17;&HFFFF;&H1A
Ok
RUN
 31  15  15 -1  26 
Ok
```

### a blank between a number and the word after it, and blanks inside numbers gone

```x
(%gw-typed "10 FOR I=1TO 3:NEXT\n20 IF I=4THEN 40 ELSE 10\n30 GOTO 0010\n40 PRINT 2.0;1 2;I\nLIST\nRUN")
```
---
```output
10 FOR I=1TO 3:NEXT
20 IF I=4THEN 40 ELSE 10
30 GOTO 0010
40 PRINT 2.0;1 2;I
LIST
10 FOR I=1 TO 3:NEXT
20 IF I=4 THEN 40 ELSE 10
30 GOTO 10
40 PRINT 2!;12;I
Ok
RUN
 2  12  4 
Ok
```

### strings, remarks and DATA keep their text

```x
(%gw-typed "10 PRINT \"1.50\":REM 1.50\n20 DATA 1.50,&H1F\n30 'X 1.50\nLIST")
```
---
```output
10 PRINT "1.50":REM 1.50
20 DATA 1.50,&H1F
30 'X 1.50
LIST
10 PRINT "1.50":REM 1.50
20 DATA 1.50,&H1F
30 'X 1.50
Ok
```

## the bytes

### WHILE has a + after it, and 0 is ONECON

The text starts at $1004, past the link and the line number.

```x
(%gw-typed "10 WHILE 0\n20 WEND\nPRINT PEEK(4100);PEEK(4101);PEEK(4102);PEEK(4103);PEEK(4104)\nLIST")
```
---
```output
10 WHILE 0
20 WEND
PRINT PEEK(4100);PEEK(4101);PEEK(4102);PEEK(4103);PEEK(4104)
 177  233  32  17  0 
Ok
LIST
10 WHILE 0
20 WEND
Ok
```

### a line number LINGET stops at past 6552, the digit after it another

```x
(%gw-typed "10 GOTO 65535\nPRINT PEEK(4100);PEEK(4101);PEEK(4102);PEEK(4103);PEEK(4104);PEEK(4105);PEEK(4106)\nLIST")
```
---
```output
10 GOTO 65535
PRINT PEEK(4100);PEEK(4101);PEEK(4102);PEEK(4103);PEEK(4104);PEEK(4105);PEEK(4106)
 137  32  14  153  25  14  5 
Ok
LIST
10 GOTO 65535
Ok
```
