; # x-basic -- BASIC on x-lang
;
; ## lib/basic/pixels.x -- a graphics screen's pixels
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; COLS by ROWS pixels, each an attribute from 0, kept a row at a time;
; what MAPXYC, SETC and READC do to a screen's memory, OEM code that is
; not in the GW-BASIC source.

(module basic/pixels)
(import x/type/list)
(import x/type/dict)
(import x/type/vector)
(import x/core/doors int< int=)

(def pixels-make
  (fn (_ cols rows)
    (let ((p (Dict make)))
      (p set! (lit cols) cols)
      (p set! (lit rows) rows)
      (p set! (lit lines) (Vector make rows ()))
      (pixels-clear! p)
      p)))

(def pixels-cols (fn (_ p) (p get (lit cols))))
(def pixels-rows (fn (_ p) (p get (lit rows))))

; Every pixel attribute 0
(def pixels-clear!
  (fn (_ p)
    (let ((lines (p get (lit lines))))
      (List for-each (fn (_ r) (Vector set! r (Vector make (p get (lit cols)) 0) lines))
        (List range 0 (p get (lit rows)))))))

; Whether X, Y is on the screen (SCALXY)
(def pixels-in?
  (fn (_ p x y)
    (and (not (int< x 0)) (int< x (p get (lit cols))) (not (int< y 0)) (int< y (p get (lit rows))))))

(def pixels-at (fn (_ p x y) (Vector ref x (Vector ref y (p get (lit lines))))))
(def pixels-set! (fn (_ p x y attr) (Vector set! x attr (Vector ref y (p get (lit lines))))))

(provide basic/pixels pixels-make pixels-cols pixels-rows pixels-clear! pixels-in? pixels-at pixels-set!)
