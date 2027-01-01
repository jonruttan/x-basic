# x-basic — BASIC on x-lang

BASIC on [x-lang](https://github.com/jonruttan/x-lang), loaded as a lang,
with one module a dialect. The first is Microsoft's 6502 BASIC 1.1 as
built for the KIM-1, read from the source Microsoft released under the
MIT licence ([microsoft/BASIC-M6502](https://github.com/microsoft/BASIC-M6502)).
Dartmouth, BASIC-80 (MBASIC), GW-BASIC, Watcom BASIC and BBC BASIC are to
follow, each a module beside it.

    x -l basic                                # a prompt, the KIM-1's 6502 BASIC
    x -l basic -- --dialect gw                # GW-BASIC's
    x -l basic -- --help                      # the options and the dialects

    10 FOR I=1 TO 3
    20 PRINT I;
    30 NEXT
    RUN
     1  2  3
    OK

## Status

Pre-release: no release has been cut. Paired with x-lang v0.65.0
(`bundle.xon` is the checkable row).

The 6502 dialect (`lib/basic/m6502.x`):

- **Lines.** A numbered line is stored and any other runs at once, then
  `OK`. Entering or deleting a line clears the variables. Reserved words
  are found inside names, as CRUNCH finds them: `FORI=1TO9`, and `SCORE`
  is `SC OR E`. `?` is `PRINT`. Names are two characters and a `$` or
  `%`.
- **Case.** Reserved words and names read in either case: a typed line
  is upper-cased, all but its strings, REM's remark and DATA's items, so
  LIST shows capitals. `--no-fold-case`, or `X_BASIC_FOLD_CASE=0` (or
  `no`, `off`, `false`),
  reads lines as typed, where only capitals are reserved words, as on
  the 6502.
- **Numbers.** The five-byte format, built of integers (`lib/basic/mbf.x`):
  a value is the floating accumulator, four mantissa bytes and the
  guard byte, rounded only where the 6502 rounds, its multiply's lost
  bit included. `?OV` past 2^127, nine digits printed, fixed notation
  from .01 to 999999999.
- **Statements.** `PRINT` (with `,` zones of 14, `;`, `TAB(`, `SPC(`),
  `LET`, `GOTO`, `GOSUB`, `RETURN`, `IF ... THEN`, `IF ... GOTO`,
  `ON ... GOTO|GOSUB`, `FOR ... TO ... STEP`, `NEXT`, `DIM`, `DATA`,
  `READ`, `RESTORE`, `INPUT`, `END`, `STOP`, `CONT`, `REM`, `RUN`,
  `LIST`, `NEW`, `CLEAR`, `NULL`, `POKE`, `WAIT`, `GET`, `SAVE`, `LOAD`,
  and `DEF FN` with `FN` calls. `GET` waits for a key, which the terminal shows, as a
  KIM's does. A `WAIT` that does not hold at once waits for ever: only
  the program writes the memory it watches, and ctrl-c leaves it.
- **Ctrl-C.** It ends a run between two statements, as `STOP` does, with
  the line in the message, and `CONT` goes on from there. `INPUT`, `GET`,
  `WAIT`, `LIST`, `USR` and GW-BASIC's `PAINT` and `FILES` are left part
  way, and `CONT` begins the statement again. In GW-BASIC a line typed,
  and a `LIST`, end with no `Break`.
- **Functions.** `SGN INT ABS LEN STR$ VAL ASC CHR$ LEFT$ RIGHT$ MID$
  POS FRE PEEK USR`, and `SQR RND LOG EXP SIN COS TAN ATN` with `^` as
  `EXP(Y*LOG(X))`, step for step from the source's tables
  (`lib/basic/mbf-math.x`). A string's bytes are kept as a list, so a
  zero byte (`CHR$(0)`) is counted, compared and stored like any other;
  `VAL` reads to it, and the terminal is not sent it.
- **Start-up.** `MEMORY SIZE?` and `WIDTH?`, as the KIM build's INIT
  asks them: a blank size takes RAM to $C000, a blank width keeps 72
  columns, and an answer that does not read is asked again. Then the
  bytes free and the banner.
- **Memory.** A 64K byte image laid out as the 6502 lays it out
  (`lib/basic/mem.x`): the crunched program from $4001, simple variables of
  seven bytes, arrays, and strings given space down from the top and
  collected as GARBA2 collects them. `FRE` is exact; `?OM` when the
  space runs out. `PEEK` and `POKE` read and write the image, and a
  variable's value is kept only there. The program runs from its parsed
  lines, so a `POKE` into its text is not seen by `RUN` or `LIST`, and
  the interpreter's pointers and the ROM are not in the image.
- **Tape.** `SAVE` and `LOAD` use a file holding what the KIM-1 monitor
  writes to cassette (`lib/basic/tape.x`): 100 SYN, `*`, the ID, the start
  address and the data as hex digit pairs, `/`, the checksum, two EOT.
  The file is `--tape FILE` (or `X_BASIC_TAPE`), else `basic.tape` in the
  current directory.
  `LOAD` takes the first record whatever its ID, puts it at $4001, says
  `LOADED` and reads the next line with no `OK`, as the KIM build does. A
  tape that cannot be read or written shows `FFFF`, the monitor's error
  display, and the program is kept.
- **USR.** A 6502 runs machine code in the image (`lib/basic/cpu.x`):
  the NMOS part's documented instructions, decimal mode included.
  `USR(X)` puts X in the floating accumulator in page zero ($B1-$B6,
  FACOV $C0) and calls through USRPOK, the JMP at $0A, its address at
  $0B and $0C; INIT points it at FCERR, so `USR` is `?FC` until a program
  `POKE`s an address there. AYINT ($2FC2) and GIVAYF ($3195), at $06 and
  $08, run as BASIC's own routines; their addresses are those of the
  KIM BASIC that shipped. Page zero holds only these and the FAC; BRK
  or an undocumented opcode stops the routine.
- **Errors.** Two-letter, as the KIM build prints them:
  `?SN ERROR IN  20`.

GW-BASIC, from Microsoft's MIT-licensed 8086 source
([microsoft/GW-BASIC](https://github.com/microsoft/GW-BASIC)), is under
way (`lib/basic/gwbasic.x`), run by the same machine with
`--dialect gw` (or `X_BASIC_DIALECT=gw`):

- **Numbers.** `lib/basic/mbf86.x`: 16-bit integers that become singles
  when they will not fit, four-byte singles and eight-byte doubles,
  added, multiplied and divided as MATH1.ASM and MATH2.ASM do it, read as
  FIN reads a constant and printed as FOUT prints one. `\`, `MOD`, `XOR`,
  `EQV` and `IMP`; `CINT`, `CSNG`, `CDBL` and `FIX`. An overflow or a
  division by zero in arithmetic prints its message and goes on with the
  largest number, as the 8086 does. So does a number too big to read: a
  constant tells of it once as its line is entered; `VAL` and `READ` as
  they read it; `INPUT` asks again. A double too big for the single it is
  stored in goes on the same way.
- **Maths.** `lib/basic/mbf86-math.x`: `^`, `SQR`, `LOG`, `EXP`, `SIN`,
  `COS`, `TAN`, `ATN` and `RND` as MATH1.ASM and MATH2.ASM compute them,
  each in single precision, with Hart's coefficients; inside one of them
  or a `^`, an overflow goes on and only the first is printed. `RND` with
  no argument, and `RANDOMIZE`, which asks for the seed when it is given
  none and keeps the old seed's lowest byte, so the same seed twice need
  not give the same numbers; `CLEAR` and `RUN` put the seed back.
- **Lines.** The 8086's tokens. A reserved word is taken only where a
  name could not go on, so `FORI` is a name and `FOR I` a loop; `'`
  starts a remark. Names keep 40 characters and a `$`, `%`, `!` or `#`;
  one without a sign is a single. `GO` and blanks before `TO` or `SUB`
  are read as CRUNCH reads them: `GO SUB` with one blank, and `GO  TO`
  with two or more, since CHRGTR steps a byte past the first.
  A number is stored as CRUNCH stores it, a constant of its type, and one
  after `GOTO`, `THEN`, `ELSE` and the other words of LINRES as a line
  number; `LIST` spells each line from those bytes as BUFLIN does, so
  `1.50` lists as `1.5`, `100000` as `100000!` and `&17` as `&O17`.
- **Memory.** Variables laid out as the 8086 lays them out: VALTYP, the
  name, then two, three, four or eight bytes of value. The program from
  $1000 and memory to 512 bytes under 64K (the build decides both), so
  60926 bytes free.
- **Messages.** The copyright line and the bytes free at start-up, `Ok`,
  and the long messages: `Undefined line number in 10`.
- **Statements.** The 6502's, and `IF ... THEN ... ELSE` (each IF
  between needing an ELSE of its own), `WHILE` and `WEND`, `DEFINT`,
  `DEFSNG`, `DEFDBL` and `DEFSTR` (set back by `CLEAR` and `RUN`),
  `SWAP`, `ERASE` and `OPTION BASE`.
- **Functions.** `DEF FN` as GWEVAL.ASM runs it: parameters, none or
  more and of any type, each argument made its parameter's type and the
  answer the function's. While the formula runs the parameters are in a
  block of 100 bytes (PRMSIZ) apart from the variables, so a function it
  calls sees the variables, not them. DEF makes the function's entry and
  each parameter's among the variables. A function with no parameters
  given arguments is a `Syntax error` here, where the 8086 leaves them to
  the statement.
- **Strings.** `HEX$` and `OCT$` of a word from -32768 to 65535 (FRQINT),
  `INSTR` with or without its start, `SPACE$` and `STRING$`, as
  BISTRS.ASM makes them. The `MID$` statement replaces a string's bytes
  where they are, its length kept, a string in the program's text copied
  to string space first. `MKI$`, `MKS$` and `MKD$` make a number the
  bytes a variable of its type holds, and `CVI`, `CVS` and `CVD` read
  them back (DSKCOM.ASM).
- **Output and input.** `WRITE`, strings in quotes and numbers without
  the blank for their sign, commas between (FIVEO.ASM); `LINE INPUT`,
  the whole line typed into a string, with no question mark. `PRINT
  USING` as BIPRTU.ASM scans its format: `#`, `.`, `,`, `+` and a
  trailing `-`, `**`, `$$`, `**$` and `^^^^`; `!`, `\ \` and `&`; `_`;
  the format again while values are left. Each number is built as PUFOUT
  builds it in FBUFF, a `%` ahead of one too wide for its field.
- **Files.** Sequential files as GIO86.ASM, GIODSK.ASM and DSKCOM.ASM
  keep them: `OPEN` in both forms for input, output and append, `CLOSE`,
  `PRINT #`, `WRITE #`, `INPUT #`, `LINE INPUT #` and `EOF`. A file has
  no line width until `WIDTH #N` gives it one; each line ends in a
  carriage return and a line feed, and
  `CLOSE` writes a Control-Z after the text, where a read ends. A name is
  the host's path from the current directory, as it is typed. `CLEAR`,
  `RUN`, `NEW`, a line entered and `END` close the files.
- **Random files.** `OPEN` for random with a record length (128 when none
  is given), `FIELD`, `LSET`, `RSET`, `GET`, `PUT`, `LOC` and `LOF`, as
  DSKCOM.ASM and GIODSK.ASM run them. Each open file's data block is taken
  from the string space and given back at `CLOSE`, as `FRE` shows; `FIELD`
  points variables into it. The file is read and written in 128-byte
  sectors, so `PUT` writes whole ones. `PRINT #`, `WRITE #`, `INPUT #`
  and `LINE INPUT #` go through the record from where the last went, `GET`
  and `PUT` starting it again; past its length is `FIELD overflow`.
- **The directory.** `KILL`, `NAME ... AS`, `FILES` and `RESET`, as
  GIODSK.ASM runs them. A name with `*` or `?` matches as DOS matches one
  against an FCB, name to name and extension to extension, in either case;
  `KILL` deletes every match and `FILES` lists them, each name filled to
  8 bytes and its extension to 3. `NAME` with a wildcard is not here yet.
- **Programs on disk.** `SAVE`, `LOAD`, `RUN` with a name, and `MERGE`,
  as DSKCOM.ASM runs them, `.BAS` put after a name with no dot. `SAVE`
  writes the program's bytes, or with `,A` its listing; `LOAD` reads
  either, a listing's lines entered as typed. `,R` runs the program with
  the files left open. `MERGE` takes a listing only.
- **Line widths.** `WIDTH N`, `WIDTH "SCRN:",N` and `WIDTH #F,N` set the
  screen's or a file's width, 1 to 255, with 255 meaning no width, as
  GIO86.ASM does. `PRINT` starts an item that won't fit on a new line,
  and a comma past the last zone starts a new line. The screen also
  breaks a line that is still too long; a file does not. The checks on
  which screen widths are allowed are machine code that isn't in the
  source, so any width in range is taken.
- **The text screen.** `CLS`, `LOCATE`, `CSRLIN`, `POS` and
  `SCREEN(Y,X)`. GW-BASIC's screen driver is machine code that isn't in
  the source, so x-basic keeps the screen itself: 25 lines of 80
  characters, with everything written or typed going into its cells as
  the terminal shows it. `CLS` and `LOCATE` send the terminal the escapes
  that clear it and move its cursor; the cursor's look (`LOCATE`'s
  last three numbers) has no effect.
  `COLOR` sets the foreground (0 to 31, 16 and up blinking) and the
  background (0 to 15, taken mod 8) of what is written next, with ranges
  as PC-BASIC documents them since GW-BASIC's checks aren't in the
  source; the terminal gets the matching colour escapes, and
  `SCREEN(Y,X,1)` reads a cell's attribute. A terminal has no border, so
  the border colour is checked and kept but shows nothing.
- **The function keys.** `KEY ON`, `KEY OFF`, `KEY LIST` and
  `KEY N,"TEXT"`, as GWSTS.ASM runs them. `KEY ON` shows the ten keys'
  texts on line 25, and everything else stays on the 24 lines above, so
  the terminal needs at least 25 lines. The texts at the start and the
  line's layout are PC-BASIC's, since the source leaves both to the
  machine's maker. The line is off until `KEY ON`. At the prompt,
  pressing a function key doesn't type its text: the terminal's line
  editor reads the keyboard, and it doesn't know them.
- **Keys while a program runs.** `INKEY$`, as GIOKYB.ASM runs it: the
  next key pressed, or an empty string. A function key gives its `KEY`
  text a character at a time; one with no text, and the cursor keys,
  Home, End, Page Up, Page Down and Delete, give a zero byte and IBM's
  code. `KEY(N) ON`, `OFF` and `STOP` and `ON KEY(N) GOSUB` trap the
  function keys (1 to 10) and the cursor's up, left, right and down (11
  to 14), and `RETURN N` goes to a line. The terminal stops showing what
  is typed from the first `INKEY$` or `KEY(N)` until the line has run.
  Keys need a terminal: with input from a file or a pipe there are none.
  A trapped key pressed while `INPUT` waits is the line editor's, not the
  trap's.
- **Graphics.** `SCREEN`, `PSET`, `PRESET`, `POINT` and `LINE`, as
  GENGRP.ASM runs them, `CIRCLE`, `PAINT`, and `GET` and `PUT` of a box
  of pixels, as ADVGRP.ASM does, and `DRAW`, its string read as
  MACLNG.ASM reads one, as PLAY's is. GW-BASIC hands a graphics screen to
  machine code that isn't in the source, so the modes are IBM's as
  PC-BASIC documents them: `SCREEN 1`, 320 by 200 pixels in 4 attributes
  with 40 columns of text, and `SCREEN 2`, 640 by 200 in 2 with 80.
  x-basic keeps the pixels and calls the machine's draw, when it has one,
  with each change; a terminal shows none of them, and text stays text on
  a graphics screen.
- **Sound.** `BEEP`, `SOUND` and `PLAY`, as GWSTS.ASM reads them, PLAY's
  string read as MACLNG.ASM reads one. GW-BASIC hands each note to
  machine code that isn't in the source, so x-basic keeps the notes it
  sends, a voice, a frequency and a duration each, and calls the machine's
  sound with each when it has one. With none, `BEEP` rings the terminal's
  bell and `SOUND` and `PLAY` are silent.
- **The printer.** `LPRINT`, `LPRINT USING`, `LLIST`, `LPOS` and `WIDTH
  LPRINT`, as GIO86.ASM and GIOLPT.ASM run them. GW-BASIC hands the
  printer's bytes to machine code that isn't in the source, so here they
  are added to the host file `LPT1` in the current directory. The printer
  is 80 wide, and each carriage return is followed by a line feed. An end
  or a stop finishes the printer's line.
- **Chaining programs.** `CHAIN "F",LINE,ALL,DELETE N-M` runs the
  program in `F` from `LINE`, as FIVEO.ASM does. It keeps the variables
  and arrays that `COMMON` names, or every one with `ALL`, along with
  `OPTION BASE` and the open files. `CHAIN MERGE` enters the file's lines
  among the program's, once `DELETE` has taken out those lines, and keeps
  the letters' types.
- **Protected programs.** `SAVE` with `,P` writes the program's bytes
  encoded as GIODSK.ASM's PENCOD encodes them; `LOAD` decodes them. The
  program then runs, and `LIST`, `EDIT`, a numbered line typed and any
  `SAVE` but `,P` are an `Illegal function call`, as are `PEEK`, `POKE`
  and `USR` in the line typed. `NEW`, or loading another program, ends
  it.
- **Leaving.** `SYSTEM`, typed or in a program, closes every file and
  ends the session, as GIODSK.ASM does, with no `Ok`.
- **Tracing.** After `TRON`, each program line prints its number in
  brackets as it begins, as GWMAIN.ASM prints it; `TROFF`, `NEW` or a
  `LOAD` ends it.
- **Deleting lines.** `DELETE N-M`, `DELETE N` or `DELETE -M` removes
  those lines, as GWLIST.ASM does: the last line must be in the program,
  so `DELETE` alone or `DELETE N-` is an `Illegal function call`. It
  prints `Ok` before the lines go and clears the variables; in a program
  nothing runs after it.
- **Renumbering.** `RENUM NN,MM,INC` numbers the lines from `MM` on,
  starting at `NN` and going up by `INC` (10, 0 and 10 when not given),
  as GWMAIN.ASM's RESEQ does. The line numbers after `GOTO`, `GOSUB`,
  `THEN`, `ELSE` and the like change with their lines; one that is not a
  line of the program prints `Undefined line` and stays. The variables
  are kept.
- **Numbering lines as they are typed.** `AUTO N,INC` prints each line's
  number before it is typed, starting at `N` and going up by `INC` (10
  and 10 when not given, the last step after a bare comma), as
  GWMAIN.ASM does. A `*` after the number says the line is there
  already: a blank line keeps it, and a line typed replaces it. Ctrl-C
  ends it, as does a number past 65529.
- **Errors.** `ON ERROR GOTO`, `RESUME` (the erring statement, `NEXT` or
  a line), `ERROR` and the numbers `ERR` and `ERL` give, as GWMAIN.ASM
  traps them: the line typed is trapped too (`ERL` 65535), an error in
  the handler is printed, `ON ERROR GOTO 0` there prints the one being
  handled, and running off the program's end in it is `No RESUME`. While
  the trap is set an overflow or a division by zero is an error it takes.
- **Editing.** After the `Ok` for a syntax error in a line of the
  program, the line is put back to be corrected, as SCNEDT.ASM's ERREDT
  puts it back: spelled as `LIST` spells it, with the cursor at its end.
  Enter stores it as corrected; ctrl-c leaves it. `EDIT N` does the same
  for line N with no `Ok`, and `EDIT .` for the last line typed, listed,
  edited or stopped by an error. Where there is no line editor (a file or
  a pipe) the line is printed.

Those it does not run, and `WAIT`, which the KIM runs and which means
another thing here, print `WAIT is not in x-basic yet`.

A
program run from a file (`x -l basic -f FILE`) or piped in waits on a
line reader in x-lang.

## Install

    make install        # into <share>/bundles/basic
    make check          # the suite, against tests/contract/known-failures.txt
    make card           # docs/card.md: its format, its row and its programs

[docs/card.md](docs/card.md) is the card: the prompt and BASIC as the KIM
takes it, in tables and programs that `make card` runs, with a table of
what GW-BASIC adds.

## Licence

MIT No Attribution (MIT-0). Microsoft and BASIC-M6502 are named only to
say which BASIC a dialect follows.
