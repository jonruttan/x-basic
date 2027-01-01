; # x-basic -- BASIC on x-lang
;
; ## lib/basic/gwbasic.x -- Microsoft GW-BASIC, the 8086 BASIC
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; Facts read from Microsoft's MIT-licensed 8086 source: the reserved words
; and their tokens (IBMRES), CRUNCH taking a word only where a name could not
; go on, names of up to 40 characters with a type sign, the long messages
; (ERRTAB), "Ok" (READY), the copyright line HEDING prints and the bytes
; free INITSA counts.  Where the program starts depends on the build; here
; it is $1000, and the top of memory 512 bytes under 64K.
;
; Its numbers are basic/mbf86's: integers, singles and doubles.

(module basic/gwbasic)
(import x/type/list)
(import x/type/dict)
(import x/core/doors int+ int- int* int< int= int<< int>> int& int| str-byte-ref)
(import x/type/str)
(import basic/mbf86
  m86-int m86-integer m86-zero? m86->single m86->double m86-cint m86-floor
  m86-neg m86-abs m86-sgn m86-add m86-sub m86-mul m86-div m86-idiv m86-mod m86-cmp
  m86->bytes m86-from-bytes m86->str m86-using m86-read)
(import basic/mbf86-math
  m86-sqr m86-log m86-exp m86-sin m86-cos m86-tan m86-atn m86-power
  m86-rnd m86-rnd-seed m86-randomize m86-logp-bytes m86-expcn-bytes)

; Each reserved word and the bytes CRUNCH stores it as: one byte, or $FD,
; $FE or $FF and one more
(def %gw-words
  (list
    (pair "AUTO" (list 170)) (pair "AND" (list 238)) (pair "ABS" (list 255 134))
    (pair "ATN" (list 255 142)) (pair "ASC" (list 255 149)) (pair "BSAVE" (list 194))
    (pair "BLOAD" (list 195)) (pair "BEEP" (list 197)) (pair "COLOR" (list 191))
    (pair "CLOSE" (list 187)) (pair "CONT" (list 153)) (pair "CLEAR" (list 146))
    (pair "CSRLIN" (list 219)) (pair "CINT" (list 255 156)) (pair "CSNG" (list 255 157))
    (pair "CDBL" (list 255 158)) (pair "COS" (list 255 140)) (pair "CHR$" (list 255 150))
    (pair "CALL" (list 179)) (pair "CLS" (list 192)) (pair "DELETE" (list 169))
    (pair "DATA" (list 132)) (pair "DIM" (list 134)) (pair "DEFSTR" (list 172))
    (pair "DEFINT" (list 173)) (pair "DEFSNG" (list 174)) (pair "DEFDBL" (list 175))
    (pair "DEF" (list 151)) (pair "ELSE" (list 161)) (pair "END" (list 129))
    (pair "ERASE" (list 165)) (pair "EDIT" (list 166)) (pair "ERROR" (list 167))
    (pair "ERL" (list 212)) (pair "ERR" (list 213)) (pair "EXP" (list 255 139))
    (pair "EOF" (list 255 163)) (pair "EQV" (list 241)) (pair "FOR" (list 130))
    (pair "FN" (list 209)) (pair "FRE" (list 255 143)) (pair "FIX" (list 255 159))
    (pair "GOTO" (list 137)) (pair "GOSUB" (list 141)) (pair "HEX$" (list 255 154))
    (pair "INPUT" (list 133)) (pair "IF" (list 139)) (pair "INSTR" (list 216))
    (pair "INT" (list 255 133)) (pair "INP" (list 255 144)) (pair "IMP" (list 242))
    (pair "INKEY$" (list 222)) (pair "KEY" (list 201)) (pair "LOCATE" (list 202))
    (pair "LPRINT" (list 157)) (pair "LLIST" (list 158)) (pair "LPOS" (list 255 155))
    (pair "LET" (list 136)) (pair "LINE" (list 176)) (pair "LOAD" (list 188))
    (pair "LIST" (list 147)) (pair "LOG" (list 255 138)) (pair "LOC" (list 255 164))
    (pair "LEN" (list 255 146)) (pair "LEFT$" (list 255 129)) (pair "LOF" (list 255 165))
    (pair "MOTOR" (list 193)) (pair "MERGE" (list 189)) (pair "MOD" (list 243))
    (pair "MID$" (list 255 131)) (pair "NEXT" (list 131)) (pair "NEW" (list 148))
    (pair "NOT" (list 211)) (pair "OPEN" (list 186)) (pair "OUT" (list 156))
    (pair "ON" (list 149)) (pair "OR" (list 239)) (pair "OCT$" (list 255 153))
    (pair "OPTION" (list 184)) (pair "OFF" (list 221)) (pair "PRINT" (list 145))
    (pair "POKE" (list 152)) (pair "POS" (list 255 145)) (pair "PEEK" (list 255 151))
    (pair "PSET" (list 198)) (pair "PRESET" (list 199)) (pair "POINT" (list 220))
    (pair "PEN" (list 255 160)) (pair "RUN" (list 138)) (pair "RETURN" (list 142))
    (pair "READ" (list 135)) (pair "RESTORE" (list 140)) (pair "REM" (list 143))
    (pair "RESUME" (list 168)) (pair "RIGHT$" (list 255 130)) (pair "RND" (list 255 136))
    (pair "RENUM" (list 171)) (pair "RANDOMIZE" (list 185)) (pair "SCREEN" (list 200))
    (pair "STOP" (list 144)) (pair "SWAP" (list 164)) (pair "SAVE" (list 190))
    (pair "SPC(" (list 210)) (pair "STEP" (list 207)) (pair "SGN" (list 255 132))
    (pair "SQR" (list 255 135)) (pair "SIN" (list 255 137)) (pair "STR$" (list 255 147))
    (pair "STRING$" (list 214)) (pair "SPACE$" (list 255 152)) (pair "SOUND" (list 196))
    (pair "STICK" (list 255 161)) (pair "STRIG" (list 255 162)) (pair "THEN" (list 205))
    (pair "TRON" (list 162)) (pair "TROFF" (list 163)) (pair "TAB(" (list 206))
    (pair "TO" (list 204)) (pair "TAN" (list 255 141)) (pair "USING" (list 215))
    (pair "USR" (list 208)) (pair "VAL" (list 255 148)) (pair "VARPTR" (list 218))
    (pair "WIDTH" (list 160)) (pair "WAIT" (list 150)) (pair "WHILE" (list 177))
    (pair "WEND" (list 178)) (pair "WRITE" (list 183)) (pair "XOR" (list 240))
    (pair "+" (list 233)) (pair "-" (list 234)) (pair "*" (list 235))
    (pair "/" (list 236)) (pair "^" (list 237)) (pair "\\" (list 244))
    (pair "'" (list 217)) (pair ">" (list 230)) (pair "=" (list 231))
    (pair "<" (list 232)) (pair "CHAIN" (list 254 140)) (pair "CVI" (list 253 129))
    (pair "CVS" (list 253 130)) (pair "CVD" (list 253 131)) (pair "COMMON" (list 254 139))
    (pair "COM" (list 254 144)) (pair "CIRCLE" (list 254 145)) (pair "CALLS" (list 254 161))
    (pair "DATE$" (list 254 141)) (pair "DRAW" (list 254 146)) (pair "FIELD" (list 254 130))
    (pair "FILES" (list 254 129)) (pair "GET" (list 254 137)) (pair "IOCTL" (list 254 150))
    (pair "KILL" (list 254 135)) (pair "LSET" (list 254 133)) (pair "LCOPY" (list 254 160))
    (pair "MKI$" (list 253 132)) (pair "MKS$" (list 253 133)) (pair "MKD$" (list 253 134))
    (pair "NAME" (list 254 132)) (pair "PUT" (list 254 136)) (pair "PAINT" (list 254 143))
    (pair "PLAY" (list 254 147)) (pair "RSET" (list 254 134)) (pair "RESET" (list 254 138))
    (pair "SYSTEM" (list 254 131)) (pair "TIME$" (list 254 142))
    ))

; --- constants in the text (CRUNCH) ---------------------------------------

; The tokens CRUNCH stores before a constant (GWMAIN.ASM)
(def %gw-octcon 11)
(def %gw-hexcon 12)
(def %gw-lincon 14)
(def %gw-in2con 15)
(def %gw-onecon 17)
(def %gw-intcon 28)
(def %gw-sngcon 29)
(def %gw-dblcon 31)

; A blank, tab or line feed, which CHRGTR steps past
(def %gw-blank? (fn (_ b) (List includes? b (list 32 9 10))))

(def %gw-digit? (fn (_ b) (and (not (int< b 48)) (int< b 58))))

(def %gw-word-bytes (fn (_ w) (list (int& w 255) (int>> w 8))))

; END moved back over the blanks before it, to I at most (BAKSP)
(def %gw-baksp
  (fn (_ text i end)
    (if (and (int< i end) (%gw-blank? (str-byte-ref text (int- end 1))))
      (%gw-baksp text i (int- end 1))
      end)))

; The line number at I in TEXT as CRUNCH stores it after a word of LINRES:
; LINCON and the word LINGET reads, digits with blanks between them taken
; while the number so far is at most 6552, so a sixth digit starts another
; constant.  (BYTES . END), END past the last digit.
(def %gw-linget
  (fn (_ text i)
    (let ((n (Str8 length text)))
      (let ((go (fn (self j acc end)
                  (let ((b (if (int< j n) (str-byte-ref text j) 0)))
                    (match
                      ((%gw-blank? b) (self (int+ j 1) acc end))
                      ((and (%gw-digit? b) (not (int< 6552 acc)))
                        (self (int+ j 1) (int+ (int* acc 10) (int- b 48)) (int+ j 1)))
                      (#t (pair (pair %gw-lincon (%gw-word-bytes acc)) end)))))))
        (go i 0 i)))))

; The constant at I in TEXT as CRUNCH stores it, I at a digit, a point or
; &: (BYTES . END).  & then H is HEXCON and the word OCTCNS reads, & alone
; or with O OCTCON; else FIN's number, an integer below 10 ONECON and up,
; one below 256 IN2CON and its byte, others INTCON and the word, a single
; SNGCON and its four bytes, a double DBLCON and its eight.  An overflow
; reading it is raised again with this answer as its value.
(def %gw-constant
  (fn (_ text i)
    (let ((raised ()))
      (let ((got (guard (e (if (eq? (Err label e) (lit basic-overflow))
                             (do (set! raised e) (Assoc get (lit value) (e data)))
                             (error e)))
                   (m86-read text i))))
        (let ((answer (%gw-constant-of text i got)))
          (if (null? raised) answer
            (Err raise (Err label raised) (Err text raised) (list (pair (lit value) answer)))))))))

; The constant's bytes for GOT, (VALUE . END) read at I in TEXT
(def %gw-constant-of
  (fn (_ text i got)
    (let ((v (first got)))
      (pair
        (if (int= (str-byte-ref text i) 38)
          (pair (if (and (int< (int+ i 1) (Str8 length text))
                         (List includes? (str-byte-ref text (int+ i 1)) (list 72 104)))
                  %gw-hexcon %gw-octcon)
                (m86->bytes v))
          (match
            ((int= (first v) 2)
              (let ((k (m86-integer v)))
                (match
                  ((int< k 10) (list (int+ %gw-onecon k)))
                  ((int< k 256) (list %gw-in2con k))
                  (#t (pair %gw-intcon (m86->bytes v))))))
            ((int= (first v) 4) (pair %gw-sngcon (m86->bytes v)))
            (#t (pair %gw-dblcon (m86->bytes v)))))
        (if (int= (str-byte-ref text i) 38) (rest got) (%gw-baksp text i (rest got)))))))

; The reserved words CRUNCH stores a line number after (LINRES)
(def %gw-line-words
  (list "RESTORE" "AUTO" "RENUM" "DELETE" "EDIT" "RESUME" "ERL" "ELSE" "RUN" "LIST"
        "LLIST" "GOTO" "RETURN" "THEN" "GOSUB"))

; --- LIST (BUFLIN) --------------------------------------------------------

(def %gw-str-bytes (fn (_ s) (List map (fn (_ i) (str-byte-ref s i)) (List range 0 (Str8 length s)))))

(def %gw-has-byte?
  (fn (_ s bs) (not (null? (List find (fn (_ b) (List includes? b bs)) (%gw-str-bytes s))))))

; W's digits, BITS a digit, as FOUTH and FOUTO give them
(def %gw-radix-digits
  (fn (_ w bits)
    (let ((mask (int- (int<< 1 bits) 1)))
      (let ((go (fn (self w acc)
                  (let ((acc (pair (str-byte-ref "0123456789ABCDEF" (int& w mask)) acc)))
                    (if (int< mask w) (self (int>> w bits) acc) acc)))))
        (bytes->str (go w ()))))))

; V as FOUT gives it, its sign's blank gone
(def %gw-fout
  (fn (_ v)
    (let ((s (m86->str v)))
      (if (Str8 starts? " " s) (Str8 sub 1 (int- (Str8 length s) 1) s) s))))

; The constant at BS, its token first, as NUMLIN spells it: (TEXT . REST).
; A line number is unsigned; a single without a point, D or E has ! after
; it, a double without D or E #.
; How many bytes follow the constant prefix T: a word for OCTCON, HEXCON,
; PTRCON, LINCON and INTCON, a byte for IN2CON, four for SNGCON, eight
; for DBLCON, none for ONECON's digits
(def %gw-constant-length
  (fn (_ t)
    (match
      ((int< t %gw-in2con) 2)
      ((int= t %gw-in2con) 1)
      ((int< t %gw-intcon) 0)
      ((int= t %gw-intcon) 2)
      ((int= t %gw-sngcon) 4)
      ((int= t %gw-dblcon) 8)
      (#t 0))))

; A line's crunched text in BYTES and the bytes past the zero that ends
; it, each constant passed over whole, as CHEAD finds the end: (TEXT .
; AFTER)
(def %gw-line-cut
  (fn (_ bytes)
    (let ((go (fn (self bs acc)
                (match
                  ((null? bs) (pair (List reverse acc) ()))
                  ((int= (first bs) 0) (pair (List reverse acc) (rest bs)))
                  ((and (not (int< (first bs) %gw-octcon)) (not (int< %gw-dblcon (first bs))))
                    (let ((k (int+ 1 (%gw-constant-length (first bs)))))
                      (self (List drop k bs) (List append (List reverse (List take k bs)) acc))))
                  (#t (self (rest bs) (pair (first bs) acc)))))))
      (go bytes ()))))

(def %gw-error-token 167)
(def %gw-goto-token 137)

; A line's crunched BYTES with each line number constant (LINCON) put
; through LOOK, as RENUM's SCCLIN and SCCPTR change them: LOOK answers the
; new number, or nil for a line not in the program, which keeps its
; number.  The 0 of ON ERROR GOTO 0 is not looked up.  Constants are
; passed over whole and blanks skipped, as CHRGTR reads them: (BYTES .
; NUMBERS NOT FOUND)
(def %gw-renumber-refs
  (fn (_ bytes look)
    (let ((go (fn (self bs state acc missing)
                (if (null? bs) (pair (List reverse acc) (List reverse missing))
                  (let ((b (first bs)))
                    (match
                      ((int= b %gw-lincon)
                        (let ((v (int| (List second bs) (int<< (List third bs) 8))))
                          (let ((new (if (and (int= state 2) (int= v 0)) v (look v))))
                            (self (List drop 3 bs) 0
                              (List append (List reverse (pair b (%gw-word-bytes (if (null? new) v new)))) acc)
                              (if (null? new) (pair v missing) missing)))))
                      ((and (not (int< b %gw-octcon)) (not (int< %gw-dblcon b)))
                        (let ((k (int+ 1 (%gw-constant-length b))))
                          (self (List drop k bs) 0 (List append (List reverse (List take k bs)) acc) missing)))
                      ((%gw-blank? b) (self (rest bs) state (pair b acc) missing))
                      ((int= b %gw-error-token) (self (rest bs) 1 (pair b acc) missing))
                      ((and (int= b %gw-goto-token) (int= state 1)) (self (rest bs) 2 (pair b acc) missing))
                      (#t (self (rest bs) 0 (pair b acc) missing))))))))
      (go bytes 0 () ()))))

(def %gw-unconstant
  (fn (_ bs)
    (let ((t (first bs)) (bs (rest bs)))
      (let ((word (fn (_ bs) (int| (first bs) (int<< (List second bs) 8)))))
        (match
          ((int= t %gw-octcon) (pair (Str8 append "&O" (%gw-radix-digits (word bs) 3)) (List drop 2 bs)))
          ((int= t %gw-hexcon) (pair (Str8 append "&H" (%gw-radix-digits (word bs) 4)) (List drop 2 bs)))
          ((int< t %gw-in2con) (pair (%gw-fout (m86->single (m86-int (word bs)))) (List drop 2 bs)))
          ((int= t %gw-in2con) (pair (%gw-fout (m86-int (first bs))) (rest bs)))
          ((int< t %gw-intcon) (pair (%gw-fout (m86-int (int- t %gw-onecon))) bs))
          ((int= t %gw-intcon) (pair (%gw-fout (m86-from-bytes 2 bs)) (List drop 2 bs)))
          (#t
            (let ((k (if (int= t %gw-sngcon) 4 8)))
              (let ((s (%gw-fout (m86-from-bytes k (List take k bs)))))
                (pair (if (%gw-has-byte? s (if (int= k 4) (list 46 68 69) (list 68 69))) s
                        (Str8 append s (if (int= k 4) "!" "#")))
                      (List drop k bs))))))))))

(def %gw-names (List map (fn (_ w) (pair (rest w) (first w))) %gw-words))

; The word whose bytes start BS, or nil
(def %gw-word-at
  (fn (_ bs)
    (let ((k (if (int< (first bs) 253) 1 2)))
      (let ((hit (List find (fn (_ p) (equal? (first p) (List take k bs))) %gw-names)))
        (if (null? hit) () (rest hit))))))

; A line's crunched BYTES as LIST spells them (BUFLIN).  A token is its
; word and a constant its number.  A blank goes between a word and a name
; or number that touch it, not after a word ending in (, and not between
; FN or USR and the name after.  The colon CRUNCH put before ELSE and the
; + after WHILE are dropped, and :REM' is shown as '.  In quotes, DATA's
; items and a remark, a byte past 127 is kept as it is.
(def %gw-buflin
  (fn (_ bytes)
    (let ((spaced (fn (_ out tempa) (if (int= tempa 255) (pair 32 out) out)))
          (put (fn (_ s out) (List append (List reverse (%gw-str-bytes s)) out))))
      (let ((go (fn (self bs out in-q in-d in-r tempa)
                  (if (null? bs) (bytes->str (List reverse out))
                    (let ((b (first bs)))
                      (match
                        ((and (not (int< b %gw-octcon)) (int< b 32))
                          (let ((got (%gw-unconstant bs)))
                            (self (rest got) (put (first got) (spaced out tempa)) in-q in-d in-r 1)))
                        ((int< b 128)
                          (let ((in-q (if (int= b 34) (not in-q) in-q)))
                            (let ((in-d (and in-d (not (and (int= b 58) (not in-q))))))
                              (if (or (int= b 46) (%gw-digit? b) (and (not (int< b 65)) (int< b 91)))
                                (self (rest bs) (pair b (spaced out tempa)) in-q in-d in-r 1)
                                (self (rest bs) (pair b out) in-q in-d in-r 0)))))
                        ((or in-q in-d
                             (and in-r (not (and (int= b 217) (equal? (List take 4 out) (list 77 69 82 58))))))
                          (self (rest bs) (pair b out) in-q in-d in-r tempa))
                        (#t
                          (let ((w (%gw-word-at bs)))
                            (if (null? w) (self (rest bs) (pair b out) in-q in-d in-r tempa)
                              (let ((out (match ((int= b 161) (rest out)) ((and in-r (int= b 217)) (List drop 4 out)) (#t out)))
                                    (bs (List drop (if (int< b 253) 1 2) bs))
                                    (lead (str-byte-ref w 0)))
                                (let ((bs (if (and (int= b 177) (not (null? bs)) (int= (first bs) 233)) (rest bs) bs))
                                      (in-d (or in-d (int= b 132)))
                                      (in-r (or in-r (int= b 143))))
                                  (match
                                    ((List includes? b (list 208 209))
                                      (self bs (put w (if (int= tempa 0) out (pair 32 out))) in-q in-d in-r 0))
                                    ((or (int< lead 65) (int< 90 lead))
                                      (self bs (put w out) in-q in-d in-r 0))
                                    (#t
                                      (self bs (put w (if (int= tempa 0) out (pair 32 out))) in-q in-d in-r
                                            (if (Str8 ends? "(" w) 0 255)))))))))))))))
        (go bytes () #f #f #f 0)))))

; A number as FRQINT takes one, -32768 to 65535, as the 16 bits of a
; word: a single or a double from 32768 to below 65536 has 65536 taken
; from it, in single precision, before CINT; ?OV past the range
(def %gw-frqint
  (fn (_ v)
    (int& 65535
      (m86-integer
        (m86-cint
          (if (or (int= (first v) 2)
                  (int< (m86-cmp v (m86->single (m86-int 32768))) 0)
                  (not (int< (m86-cmp v (m86->single (m86-int 65536))) 0)))
            v
            (m86-sub (m86->single v) (m86->single (m86-int 65536)))))))))

(def %gw-numbers
  (Dict from-plist
    (list
      (lit zero) (m86-int 0)
      (lit int) m86-int
      (lit zero?) m86-zero?
      (lit neg) m86-neg
      (lit abs) m86-abs
      (lit sign) (fn (_ v) (m86-integer (m86-sgn v)))
      (lit cmp) m86-cmp
      (lit add) m86-add
      (lit sub) m86-sub
      (lit mul) m86-mul
      (lit div) m86-div
      (lit idiv) m86-idiv
      (lit mod) m86-mod
      (lit floor) m86-floor
      ; an integer by CINT, ?OV outside a word
      (lit integer) (fn (_ v) (m86-integer (m86-cint v)))
      (lit power) m86-power
      (lit ->str) m86->str
      ; PRINT USING's numeric field (PUFOUT): the bytes
      (lit using) m86-using
      (lit read) m86-read
      ; FRE's count, a single (m86->single floats an integer of any size)
      (lit fre) (fn (_ n) (m86->single (m86-int n)))
      ; a value as a variable of TYPE holds it: CINT, CSNG or CDBL
      (lit fit)
        (fn (_ type v)
          (match ((int= type 2) (m86-cint v)) ((int= type 8) (m86->double v)) (#t (m86->single v))))
      (lit ->bytes) (fn (_ type v) (m86->bytes v))
      (lit from-bytes) m86-from-bytes
      (lit math)
        (Dict from-plist
          (list "SQR" m86-sqr "LOG" m86-log "EXP" m86-exp "SIN" m86-sin "COS" m86-cos
                "TAN" m86-tan "ATN" m86-atn))
      (lit rnd) m86-rnd
      (lit rnd-seed) m86-rnd-seed
      ; CLEAR and RUN put RNDCOP back in RNDX
      (lit rnd-clear) #t
      (lit randomize) m86-randomize
      ; ERL, a line number as an unsigned single (INEG2)
      (lit line-value) (fn (_ n) (m86->single (m86-int n)))
      ; HEX$ and OCT$'s word (FRQINT)
      (lit word-bits) %gw-frqint)))

; A variable is VALTYP, the name's first two characters (the second 0 when
; there is none), the count of those past them and each of those with its
; top bit set, then VALTYP bytes of value.  A function's is the same with
; the first character's top bit set (GETFNM), the first word of its value
; where its DEF's formula is.  An array's header is the same, then the
; length of what follows it, the count of its dimensions and each one's
; size, low byte first.
(def %gw-header
  (fn (_ base type top)
    (let ((n (Str8 length base)))
      (pair type
        (pair (int| (str-byte-ref base 0) top)
          (pair (if (int< 1 n) (str-byte-ref base 1) 0)
            (pair (if (int< 2 n) (int- n 2) 0)
              (List map (fn (_ i) (int| (str-byte-ref base i) 128)) (List range 2 n)))))))))

(def %gw-layout
  (Dict from-plist
    (list
      (lit var-header) (fn (_ base type) (%gw-header base type 0))
      (lit fn-header) (fn (_ base type) (%gw-header base type 128))
      (lit value-size) (fn (_ type) type)
      (lit element-size) (fn (_ type) type)
      (lit header-length) (fn (_ peek a) (int+ 4 (peek (int+ a 3))))
      (lit entry-type) (fn (_ peek a) (peek a))
      (lit array-field) (fn (_ total hl) (int- total (int+ hl 2)))
      (lit array-total) (fn (_ field hl) (int+ field (int+ hl 2)))
      (lit dim-bytes) (fn (_ w) (list (int& w 255) (int>> w 8))))))

; ERRTAB: each error's number, the code the machine raises it by (nil for
; one it does not raise) and its message; a "?" entry prints as an
; unprintable error.  The disk errors start at 50.
(def %gw-errors
  (list
    (list 1 "NF" "NEXT without FOR") (list 2 "SN" "Syntax error") (list 3 "RG" "RETURN without GOSUB")
    (list 4 "OD" "Out of DATA") (list 5 "FC" "Illegal function call") (list 6 "OV" "Overflow")
    (list 7 "OM" "Out of memory") (list 8 "US" "Undefined line number")
    (list 9 "BS" "Subscript out of range") (list 10 "DD" "Duplicate Definition")
    (list 11 "/0" "Division by zero") (list 12 "ID" "Illegal direct") (list 13 "TM" "Type mismatch")
    (list 14 "OS" "Out of string space") (list 15 "LS" "String too long")
    (list 16 "ST" "String formula too complex") (list 17 "CN" "Can't continue")
    (list 18 "UF" "Undefined user function") (list 19 "NR" "No RESUME")
    (list 20 "RW" "RESUME without error") (list 21 "UE" "Unprintable error")
    (list 22 "MO" "Missing operand") (list 23 "BO" "Line buffer overflow")
    (list 24 "DT" "Device Timeout") (list 25 "DF" "Device Fault") (list 26 "FN" "FOR Without NEXT")
    (list 27 "OP" "Out of Paper") (list 29 "WH" "WHILE without WEND") (list 30 "WE" "WEND without WHILE")
    (list 50 "FO" "FIELD overflow") (list 51 () "Internal error") (list 52 "BN" "Bad file number")
    (list 53 "FF" "File not found") (list 54 "BM" "Bad file mode") (list 55 "AO" "File already open")
    (list 57 () "Device I/O Error") (list 58 "FE" "File already exists") (list 61 () "Disk full")
    (list 62 "EF" "Input past end") (list 63 "RN" "Bad record number") (list 64 "NM" "Bad file name")
    (list 66 "FD" "Direct statement in file") (list 67 "FL" "Too many files")
    (list 68 () "Device Unavailable") (list 69 () "Communication buffer overflow")
    (list 70 () "Disk write protected") (list 71 () "Disk not Ready") (list 72 () "Disk media error")
    (list 73 () "Advanced Feature") (list 74 () "Rename across disks")))

(def %gw-error-texts
  (let ((d (Dict make)))
    (List for-each (fn (_ e) (d set! (first e) (List third e))) %gw-errors)
    d))

(def %gw-error-numbers
  (let ((d (Dict make)))
    (List for-each (fn (_ e) (unless (null? (List second e)) (d set! (List second e) (first e)))) %gw-errors)
    d))

(def %gw-error-codes
  (let ((d (Dict make)))
    (List for-each (fn (_ e) (unless (null? (List second e)) (d set! (first e) (List second e)))) %gw-errors)
    d))

; The number of the error raised as CODE: its entry's, or, for ERROR of a
; number with no code, the number CODE spells
(def %gw-error-number
  (fn (_ code)
    (let ((n (%gw-error-numbers get-or () code)))
      (if (not (null? n)) n
        (List fold (fn (_ k b) (int+ (int* k 10) (int- b 48))) 0
          (List map (fn (_ i) (str-byte-ref code i)) (List range 0 (Str8 length code))))))))

; --- protected programs ---------------------------------------------------

; A protected SAVE's cipher (PENCOD) and its inverse (PDECOD), over the
; program's bytes.  Two counters run down together, the first from 11
; through $EXPCN's bytes and the second from 13 through $LOGP's, each
; starting again at its top past 1.  PENCOD takes off the second, XORs
; with the two bytes and adds the first; PDECOD undoes those steps in
; turn.
(def %gw-n1 11)
(def %gw-n2 13)

(def %gw-xor (fn (_ a b) (int- (int| a b) (int& a b))))

(def %gw-cipher
  (fn (_ step bytes)
    (let ((expcn (m86-expcn-bytes)) (logp (m86-logp-bytes)))
      (let ((go (fn (self bs c1 c2 acc)
                  (if (null? bs) (List reverse acc)
                    (self (rest bs) (if (int= c1 1) %gw-n1 (int- c1 1)) (if (int= c2 1) %gw-n2 (int- c2 1))
                      (pair (step (first bs) c1 c2 (List ref c1 expcn) (List ref c2 logp)) acc))))))
        (go bytes %gw-n1 %gw-n2 ())))))

(def %gw-pencod
  (fn (_ bytes)
    (%gw-cipher
      (fn (_ b c1 c2 e l) (int& (int+ (%gw-xor (%gw-xor (int& (int- b c2) 255) e) l) c1) 255))
      bytes)))

(def %gw-pdecod
  (fn (_ bytes)
    (%gw-cipher
      (fn (_ b c1 c2 e l) (int& (int+ (%gw-xor (%gw-xor (int& (int- b c1) 255) l) e) c2) 255))
      bytes)))

(def gwbasic-dialect
  (Dict from-plist
    (list
      (lit name) "gw"
      (lit title) "Microsoft's GW-BASIC, from the 8086 source"
      (lit words) (List map first %gw-words)
      (lit tokens) (List map rest %gw-words)
      (lit aliases) (list (pair "?" "PRINT"))
      ; a word is taken where a name could not go on; FN and USR need
      ; nothing after them, and a word ending "(" ends there
      (lit crunch) (lit name-start)
      (lit prefix-words) (list "FN" "USR")
      ; GO and blanks before TO or SUB, as CRUNCH's GOSTEX check reads them
      (lit go-words) #t
      ; DEF FN takes parameters, none or more, and FN keeps their values in
      ; a block of PRMSIZ bytes (GWDATA.ASM), not in the variables
      (lit fn-block) 100
      ; RND with no argument is RND(1); ERR and ERL take none
      (lit bare-calls) (list "RND" "ERR" "ERL" "CSRLIN" "INKEY$")
      ; RETURN takes a line to go to
      (lit return-line) #t
      ; CRUNCH puts a colon before ELSE and a + after WHILE, stores a number
      ; as a constant, and one after a word of LINRES as a line number
      (lit colon-before) (list "ELSE")
      (lit plus-after) (list "WHILE")
      (lit constant) %gw-constant
      (lit line-number) %gw-linget
      (lit line-words) %gw-line-words
      ; LIST spells a line from its crunched bytes
      (lit list-text) %gw-buflin
      (lit line-cut) %gw-line-cut
      ; a statement that ends where a value starts is Missing operand (EVAL)
      (lit no-operand) "MO"
      ; a syntax error's line put back to be corrected after Ok (ERREDT),
      ; and EDIT
      (lit erredt) #t
      ; MID$ on the left of an equals sign (LHSMID)
      (lit mid-statement) #t
      ; sequential files: OPEN, CLOSE, PRINT #, WRITE #, INPUT #, LINE
      ; INPUT # and EOF
      (lit files) #t
      ; SAVE ,P and LOAD of what it writes: the program's bytes encoded
      ; and decoded
      (lit protect) (pair %gw-pencod %gw-pdecod)
      ; RENUM's line number constants changed in a line's bytes
      (lit renumber-refs) %gw-renumber-refs
      ; FIN reads a constant from the text as typed
      (lit number-text) (lit raw)
      (lit numbers) %gw-numbers
      (lit layout) %gw-layout
      (lit name-length) 40
      (lit name-limit) 40
      (lit suffixes) "$%!#"
      (lit default-type) 4
      (lit line-max) 65529
      (lit for-integer) #t
      ; words this machine runs for the KIM, which mean another thing here
      (lit todo-words) (list "WAIT")
      (lit ready) "Ok"
      (lit zone) 14
      (lit width) 80
      ; PRINT fits each item to the line (GIO86.ASM: MODCOM, LINCHK)
      (lit print-fit) #t
      ; a text screen of 25 lines, its cells kept (basic/crt), the
      ; function key line off
      (lit screen) #t
      (lit screen-rows) 25
      ; the attribute the screen starts in: white on black (PC-BASIC's
      ; COLOR, text mode)
      (lit screen-attr) 7
      ; the function keys, their texts as PC-BASIC has them (keyboard.py):
      ; the source leaves them to the OEM (GWRAM.ASM, STRTAB)
      (lit keys) (list "LIST " "RUN\r" "LOAD\"" "SAVE\"" "CONT\r" ",\"LPT1:\"\r" "TRON\r" "TROFF\r" "KEY " "SCREEN 0,0,0\r")
      ; the keys KEY(N) traps, 14 (TRPKTB): the function keys, then the
      ; cursor's.  Each key that sends no byte, as the terminal names it, its
      ; number there and the byte INKEY$ gives after a zero byte, which the
      ; source leaves to the OEM (INKMAP): IBM's, as PC-BASIC documents them.
      (lit key-traps) 14
      (lit key-codes)
        (list (list (lit f1) 1 59) (list (lit f2) 2 60) (list (lit f3) 3 61) (list (lit f4) 4 62) (list (lit f5) 5 63)
              (list (lit f6) 6 64) (list (lit f7) 7 65) (list (lit f8) 8 66) (list (lit f9) 9 67) (list (lit f10) 10 68)
              (list (lit up) 11 72) (list (lit left) 12 75) (list (lit right) 13 77) (list (lit down) 14 80)
              (list (lit home) () 71) (list (lit end) () 79) (list (lit page-up) () 73) (list (lit page-down) () 81)
              (list (lit delete) () 83))
      ; BEEP and SOUND, their notes kept (DONOTE)
      (lit sound) #t
      ; SCREEN 1 and 2 and their pixels kept (basic/pixels), as IBM's are
      ; documented (PC-BASIC's SCREEN)
      (lit graphics) (list (list 1 320 200 3 40) (list 2 640 200 1 80))
      (lit array-size) 11
      (lit fold-case) #t
      (lit error-text) (fn (_ code) (%gw-error-texts get-or "Unprintable error" (%gw-error-number code)))
      ; ERR's number for a code, and ERROR's code for a number
      (lit error-number) %gw-error-number
      (lit error-code) (fn (_ n) (%gw-error-codes get-or (Str8 str n) n))
      (lit todo-text) (fn (_ word) (Str8 append word " is not in x-basic yet"))
      (lit in-text) " in "
      (lit break-text) "Break"
      ; ctrl-c in a line typed ends it with no Break (CNTCCN)
      (lit direct-break) #f
      (lit redo-text) "?Redo from start"
      ; RANDOMIZE with no formula asks for the seed (RANMES)
      (lit seed-text) "Random number seed (-32768 to 32767)"
      ; items past the variables are a reason to ask again
      (lit extra-text) ()
      (lit free-text) " Bytes free"
      ; LINPRT starts past the sign's blank; CRDONZ begins a line only when
      ; the column is not 0
      (lit linprt) (lit bare)
      (lit fresh-line) (lit crdonz)
      ; HEDING's line, $DATE nine blanks, then INITSA's bytes free:
      ; MEMSIZ - TXTTAB - 2
      (lit banner-first) #t
      (lit banner) (list "" "(C) Copyright Microsoft 1982         ")
      (lit free-less) 2
      (lit txttab) 4096
      (lit ram-top) 65024)))

(provide basic/gwbasic gwbasic-dialect)
