The command line (`lib/basic/cli.x`): `x -l basic -- [OPTIONS]`, the
options declared once to Opts, which parses them and prints the help.
basic-cli answers what the arguments ask, given a reader of the
environment; an option wins over its environment variable.

## help

### --help lists the options and the dialects, each dialect's name and title

```x
(display (rest (basic-cli (list "--help") (fn (_ k) ()))))
```
---
```output
Usage: x -l basic -- [OPTIONS]

A BASIC's prompt: a numbered line is stored, and any other line runs at once.

	-d,--dialect NAME	The BASIC to run, one of the dialects below (m6502)
	-t,--tape FILE		The file SAVE and LOAD use (basic.tape)
	--no-fold-case		Keep lower case as typed, not read as capitals
	-V,--version		Print the version and exit
	-h,--help		Print this help and exit

Dialects:
  m6502  Microsoft's 6502 BASIC 1.1, as built for the KIM-1
  gw     Microsoft's GW-BASIC, from the 8086 source

X_BASIC_DIALECT, X_BASIC_TAPE and X_BASIC_FOLD_CASE=0 do the same; an option wins.
```

### -h is help too, -V the version, and nothing a run

```x
(List map (fn (_ args) (first (basic-cli args (fn (_ k) ())))) (list (list "-h") (list "-V") ()))
```
---
```output
('help 'version 'run)
```

### the version

```x
(display (rest (basic-cli (list "--version") (fn (_ k) ()))))
```
---
```output
x-basic 0.0.0
```

## the dialect

### none named is the first; a name in any spelling Opts reads, in any case

```x
(List map (fn (_ args) (((rest (basic-cli args (fn (_ k) ()))) get (lit dialect)) get (lit name)))
  (list () (list "-d" "gw") (list "--dialect=GW") (list "--dialect" "m6502") (list "-dgw")))
```
---
```output
("m6502" "gw" "gw" "m6502" "gw")
```

### X_BASIC_DIALECT names it when no option does

```x
(let ((env (fn (_ k) (if (str=? k "X_BASIC_DIALECT") "gw" ()))))
  (List map (fn (_ args) (((rest (basic-cli args env)) get (lit dialect)) get (lit name)))
    (list () (list "-d" "m6502"))))
```
---
```output
("gw" "m6502")
```

## the tape and case

### the tape: the option, else X_BASIC_TAPE, else none, the machine's own

```x
(let ((env (fn (_ k) (if (str=? k "X_BASIC_TAPE") "env.tape" ()))))
  (list ((rest (basic-cli (list "-t" "opt.tape") env)) get (lit tape))
        ((rest (basic-cli () env)) get (lit tape))
        ((rest (basic-cli () (fn (_ k) ()))) get (lit tape))))
```
---
```output
("opt.tape" "env.tape" ())
```

### case is folded unless --no-fold-case or X_BASIC_FOLD_CASE says not

```x
(let ((off (fn (_ k) (if (str=? k "X_BASIC_FOLD_CASE") "0" ())))
      (none (fn (_ k) ())))
  (list ((rest (basic-cli () none)) get (lit fold-case))
        ((rest (basic-cli (list "--no-fold-case") none)) get (lit fold-case))
        ((rest (basic-cli () off)) get (lit fold-case))))
```
---
```output
(#t #f #f)
```

## refusals

### an unknown dialect, named either way, an unknown option or an operand: an error, its reason, then the usage

```x
(let ((none (fn (_ k) ()))
      (env (fn (_ k) (if (str=? k "X_BASIC_DIALECT") "pdp8" ()))))
  (List map
    (fn (_ c)
      (let ((got (basic-cli (first c) (List second c))))
        (and (eq? (first got) (lit error))
             (Str8 starts? (Str8 append "x-basic: " (List third c) "\nUsage: x -l basic -- [OPTIONS]\n") (rest got)))))
    (list (list (list "-d" "pdp8") none "no such dialect: pdp8")
          (list () env "no such dialect: pdp8")
          (list (list "-q") none "no such option: -q")
          (list (list "prog.bas") none "takes no operands: prog.bas"))))
```
---
```output
(#t #t #t #t)
```
