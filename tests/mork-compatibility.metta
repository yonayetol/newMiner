;; Fresh helper outputs and quoted outputs have different variable bases.
;; These expected facts also guard the updated buffered sink ordering.
(EXPECTED-COMPAT fresh ((R $a $b) (R $a $b)))
(EXPECTED-COMPAT context $a $b ((R $c $d) (R $c $d)) $e)
(EXPECTED-COMPAT quoted (R ($a $a)))
(EXPECTED-COMPAT quoted-context $a $b (T ($c $c)))
(EXPECTED-COMPAT quotes (a b))
(EXPECTED-COMPAT quoted-list ((x y) z))
(EXPECTED-COMPAT buffered-first alice)
(EXPECTED-COMPAT buffered-after-immediate alice)

(exec 0 (,)
  (O (pure (compat-result fresh $r) $r
       (indices_to_vars (' ((R (var 7) (var 2)) (R (var 7) (var 2))))))))
(exec 1 (,)
  (O (pure (compat-result context $x $y $r $z) $r
       (indices_to_vars (' ((R (var 7) (var 2)) (R (var 7) (var 2))))))))
(exec 2 (,)
  (O (pure (compat-result quoted $r) $r (tuple R (' ($a $a))))))
(exec 3 (,)
  (O (pure (compat-result quoted-context $x $y $r) $r
       (tuple T (' ($a $a))))))
(exec 4 (,)
  (O (pure (compat-result quotes $r) $r (tuple (' a) (' b)))))
(exec 5 (,)
  (O (pure (compat-result quoted-list $r) $r (tuple (' (x y)) (' z)))))
(compat-input alice)
(exec 6 (, (compat-input $x))
  (O (- (compat-result buffered-first $x))
     (+ (compat-result buffered-first $x))
     (+ (compat-result buffered-last $x))
     (- (compat-result buffered-last $x))
     (+ (compat-result buffered-after-immediate $x))
     (-I (compat-result buffered-after-immediate $x))))
