;; Exact lexicographic canonicalization of indexed conjunctions.
;; For a fixed prefix length, a larger normalized prefix cannot win under
;; any suffix. Keep all minimum-prefix ties, including different ways of
;; sharing variables with later clauses. Normalize prefix and tail together
;; so equivalent states coalesce in MORK without losing shared identities.
((fd-canonical-batch u100)
  (, (kc start $s $q $t))
  (O (+ (exec (fd u100 $s) $q $t))))

;; A duplicate clause cannot become distinct under further specialization.
(kc start d001
  (, (fd-canonicalize $id $p))
  (O (- (fd-canonicalize $id $p))
     (pure (kc-input $id $p $distinct) $distinct (unique-atom (' $p)))))
(kc start d002
  (, (kc-input $id $p $p))
  (O (+ (kc-state $id (() $p)))))
(kc start d003
  (, (kc-input $id $p $u))
  (O (- (kc-input $id $p $u))))
(kc start d004
  (, (kc step $s $q $t))
  (O (+ (exec (fd u100 $s) $q $t))))

(kc step d010
  (, (kc-state $id ($prefix ())))
  (O (- (kc-state $id ($prefix ()))) (+ (fd-canonical $id $prefix))))
(kc step d011
  (, (kc-state $id ($prefix $xs)))
  (O (- (kc-state $id ($prefix $xs)))
     (+ (kc-scan ($id $prefix $xs) $xs))))
(kc step d012
  (, (kc scan $s $q $t))
  (O (+ (exec (fd u100 $s) $q $t))))
(kc scan d013
  (, (kc-scan $key ()))
  (O (- (kc-scan $key ()))))
(kc scan d014
  (, (kc-scan $key $xs))
  (O (- (kc-scan $key $xs))
     (pure (kc-pick $key $a) $a (car-atom (' $xs)))
     (pure (kc-scan $key $rest) $rest (cdr-atom (' $xs)))
     (+ (exec (fd u100 d012) (, (kc scan $s $q $t))
          (O (+ (exec (fd u100 $s) $q $t)))))))

(kc step d020
  (, (kc-pick ($id $prefix $xs) $a))
  (O (- (kc-pick ($id $prefix $xs) $a))
     (pure (kc-head ($id $prefix $xs $a) $head) $head
       (append (' ($prefix ($a)))))
     (pure (kc-tail ($id $prefix $xs $a) $tail) $tail
       (exclude-item (' $a) (' $xs)))))
(kc step d021
  (, (kc-head ($id $p $xs $a) $head) (kc-tail ($id $p $xs $a) $tail))
  (O (- (kc-head ($id $p $xs $a) $head)) (- (kc-tail ($id $p $xs $a) $tail))
     (pure (kc-raw $id $raw) $raw (indices_to_vars (' ($head $tail))))))
(kc step d022
  (, (kc-raw $id $raw))
  (O (- (kc-raw $id $raw))
     (pure (kc-candidate $id $state) $state (vars_to_indices (' $raw)))))
(kc step d023
  (, (kc-candidate $id ($head $tail)))
  (O (+ (kc-prefix $id $head))))
(kc step d024
  (, (kc-prefix $id $a) (kc-prefix $id $b))
  (O (pure (kc-order $id $pair) $pair (sort-atom (' ($a $b))))))
(kc step d025
  (, (kc-order $id ($a $a)))
  (O (- (kc-order $id ($a $a)))))
(kc step d026
  (, (kc-order $id ($a $b)))
  (O (- (kc-order $id ($a $b))) (- (kc-prefix $id $b))))
(kc step d027
  (, (kc-prefix $id $a) (kc-candidate $id ($a $tail)))
  (O (+ (kc-state $id ($a $tail)))))
(kc step d028
  (, (kc-prefix $id $a))
  (O (- (kc-prefix $id $a))))
(kc step d028
  (, (kc-candidate $id $state))
  (O (- (kc-candidate $id $state))))
(kc step d029
  (, (kc-state $id $state))
  (O (+ (exec (fd u100 d004) (, (kc step $s $q $t))
          (O (+ (exec (fd u100 $s) $q $t)))))))
