; # x-basic -- BASIC on x-lang
;
; ## lib/basic/crt.x -- the screen's characters, a cell a byte
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The text screen as GW-BASIC's screen driver keeps it, which is OEM code
; and not in the source: ROWS lines of COLS cells, each a byte, and the
; cursor, the cell the next byte goes in (CSRY, CSRX).  What the machine
; writes to the screen is written here as well as to the terminal: a byte
; from 32 goes in the cursor's cell and moves it on, a line feed moves it
; to the start of the next line and a carriage return to the start of its
; own, a backspace back a cell, and other control bytes leave it.  The
; cursor stays past the last column until the next byte, which goes at
; the start of the next line.  Past the last line the lines move up a
; line and the last is blanked.

(module basic/crt)
(import x/type/list)
(import x/type/vector)
(import x/type/dict)
(import x/core/doors int+ int- int< int= str-byte-ref str-byte-len)

; A blank line of COLS cells
(def %crt-blank (fn (_ cols) (Vector make cols 32)))

; A screen of ROWS lines of COLS blank cells, the cursor at its top left
(def crt-make
  (fn (_ rows cols)
    (let ((c (Dict make)))
      (c set! (lit rows) rows)
      (c set! (lit cols) cols)
      (c set! (lit lines) (Vector make rows ()))
      (crt-clear! c)
      c)))

; Every cell of C blank, the cursor at the top left
(def crt-clear!
  (fn (_ c)
    (List for-each (fn (_ r) (Vector set! r (%crt-blank (c get (lit cols))) (c get (lit lines))))
      (List range 0 (c get (lit rows))))
    (crt-locate! c 0 0)))

; The cursor of C at ROW and COL, each from 0
(def crt-locate!
  (fn (_ c row col)
    (c set! (lit row) row)
    (c set! (lit col) col)))

(def crt-rows (fn (_ c) (c get (lit rows))))
(def crt-cols (fn (_ c) (c get (lit cols))))
(def crt-row (fn (_ c) (c get (lit row))))
(def crt-col (fn (_ c) (c get (lit col))))

; The byte in the cell at ROW and COL
(def crt-at (fn (_ c row col) (Vector ref col (Vector ref row (c get (lit lines))))))

; The cursor at the start of the next line, the lines moved up a line
; past the last
(def %crt-line-feed!
  (fn (_ c)
    (c set! (lit col) 0)
    (if (int< (int+ (c get (lit row)) 1) (c get (lit rows)))
      (c set! (lit row) (int+ (c get (lit row)) 1))
      (let ((lines (c get (lit lines))) (last (int- (c get (lit rows)) 1)))
        (List for-each (fn (_ r) (Vector set! r (Vector ref (int+ r 1) lines) lines)) (List range 0 last))
        (Vector set! last (%crt-blank (c get (lit cols))) lines)))))

; Byte B written at the cursor
(def %crt-byte!
  (fn (_ c b)
    (match
      ((int= b 10) (%crt-line-feed! c))
      ((int= b 13) (c set! (lit col) 0))
      ((int= b 8) (unless (int= (c get (lit col)) 0) (c set! (lit col) (int- (c get (lit col)) 1))))
      ((int< b 32) ())
      (#t (do (unless (int< (c get (lit col)) (c get (lit cols))) (%crt-line-feed! c))
              (Vector set! (c get (lit col)) b (Vector ref (c get (lit row)) (c get (lit lines))))
              (c set! (lit col) (int+ (c get (lit col)) 1)))))))

; TEXT's bytes written at the cursor
(def crt-write!
  (fn (_ c text)
    (List for-each (fn (_ i) (%crt-byte! c (str-byte-ref text i))) (List range 0 (str-byte-len text)))))

; Line ROW's bytes
(def crt-line-bytes (fn (_ c row) (Vector ->list (Vector ref row (c get (lit lines))))))

(provide basic/crt crt-make crt-clear! crt-locate! crt-rows crt-cols crt-row crt-col crt-at crt-write!
  crt-line-bytes)
