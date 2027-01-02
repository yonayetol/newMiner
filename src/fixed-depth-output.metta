;; Shared output filters. For K >= 4 fixed-depth-wide supplies the clause
;; vertices, connectivity decision and per-clause variable coverage.
;; Input: (fd-output-check ID INDEXED-CONJUNCTION SUPPORT K)
;; Invoke DEF fd-output-fn once after a batch of support-qualified candidates.
;; These rules only select outputs. They must never remove search states.
;; All scratch facts have head fdo and are cleared before the next search round.

(DEF fdo-intake-fn
  (, (fd-output-check $id $pattern $support $k))
  (O (- (fd-output-check $id $pattern $support $k))
     (+ (fdo ($id $pattern) candidate ($support $k)))))

(DEF fdo-one-fn
  (, (fdo ($id ($a)) candidate ($support 1)))
  (O (+ (fdo ($id ($a)) clause (0 $a)))
     (+ (fdo ($id ($a)) connected ()))))

(DEF fdo-two-fn
  (, (fdo ($id ($a $b)) candidate ($support 2)))
  (O (+ (fdo ($id ($a $b)) clause (0 $a)))
     (+ (fdo ($id ($a $b)) clause (1 $b)))))

(DEF fdo-three-fn
  (, (fdo ($id ($a $b $c)) candidate ($support 3)))
  (O (+ (fdo ($id ($a $b $c)) clause (0 $a)))
     (+ (fdo ($id ($a $b $c)) clause (1 $b)))
     (+ (fdo ($id ($a $b $c)) clause (2 $c)))))

(DEF fdo-shared-fn
  (, (fdo $key vars ($i $a)) (fdo $key vars ($j $b)))
  (O (pure (fdo $key shared ($i $j $shared)) $shared
       (intersection-atom (' ($a $b))))))

(DEF fdo-drop-self-shared-fn
  (, (fdo $key shared ($i $i $shared)))
  (O (- (fdo $key shared ($i $i $shared)))))

(DEF fdo-drop-empty-shared-fn
  (, (fdo $key shared ($i $j ())))
  (O (- (fdo $key shared ($i $j ())))))

(DEF fdo-linked-fn
  (, (fdo $key shared ($i $j $shared)))
  (O (+ (fdo $key linked $i))))

(DEF fdo-connected-two-fn
  (, (fdo $key candidate ($support 2))
     (fdo $key linked 0) (fdo $key linked 1))
  (O (+ (fdo $key connected ()))))

;; For at most three vertices, no isolated vertex means the graph is connected.
(DEF fdo-connected-three-fn
  (, (fdo $key candidate ($support 3))
     (fdo $key linked 0) (fdo $key linked 1) (fdo $key linked 2))
  (O (+ (fdo $key connected ()))))

(DEF fdo-clause-info-fn
  (, (fdo $key clause ($i $clause)))
  (O (pure (fdo $key vars ($i $vars)) $vars
       (indexed_vars_in_expr (' $clause)))
     (pure (fdo $key expression ($i $yes)) $yes
       (i8_to_string (is_exp (' $clause))))))

(DEF fdo-drop-ground-fn
  (, (fdo $key candidate $data) (fdo $key vars ($i ())))
  (O (- (fdo $key candidate $data))))

(DEF fdo-drop-symbol-fn
  (, (fdo $key candidate $data) (fdo $key expression ($i 0)))
  (O (- (fdo $key candidate $data))))

(DEF fdo-drop-placeholder-fn
  (, (fdo $key candidate $data) (fdo $key clause ($i (var $v))))
  (O (- (fdo $key candidate $data))))

(DEF fdo-drop-repeat-two-fn
  (, (fdo ($id ($a $a)) candidate $data))
  (O (- (fdo ($id ($a $a)) candidate $data))))

(DEF fdo-drop-repeat-01-fn
  (, (fdo ($id ($a $a $b)) candidate $data))
  (O (- (fdo ($id ($a $a $b)) candidate $data))))

(DEF fdo-drop-repeat-02-fn
  (, (fdo ($id ($a $b $a)) candidate $data))
  (O (- (fdo ($id ($a $b $a)) candidate $data))))

(DEF fdo-drop-repeat-12-fn
  (, (fdo ($id ($a $b $b)) candidate $data))
  (O (- (fdo ($id ($a $b $b)) candidate $data))))

(DEF fdo-accept-connected-fn
  (, (fdo $key candidate $data) (fdo $key connected ()))
  (O (+ (fdo $key eligible $data))))

;; Walk the actual term structure, including predicate positions and nesting.
;; The original clause is not recorded as its own proper subtree.
(DEF fdo-subtree-start-fn
  (, (fd-nested-data) (fdo $key eligible $data) (fdo $key clause ($i $clause)))
  (O (+ (fdo $key walk ($i $clause)))))

(DEF fdo-walk-var-fn
  (, (fdo $key walk ($i (var $v))))
  (O (- (fdo $key walk ($i (var $v))))))

(DEF fdo-walk-fn
  (, (fdo $key walk ($i $term)))
  (O (- (fdo $key walk ($i $term)))
     (pure (fdo $key walk-expression ($i $term $yes)) $yes
       (i8_to_string (is_exp (' $term))))))

(DEF fdo-walk-expression-fn
  (, (fdo $key walk-expression ($i $term 1)))
  (O (- (fdo $key walk-expression ($i $term 1)))
     (+ (fdo $key children ($i $term)))))

(DEF fdo-walk-empty-fn
  (, (fdo $key children ($i ())))
  (O (- (fdo $key children ($i ())))))

(DEF fdo-walk-children-fn
  (, (fdo $key children ($i $children))
     (DEF fdo-walk-var-fn $a $b)
     (DEF fdo-walk-fn $c $d)
     (DEF fdo-walk-expression-fn $e $f)
     (DEF fdo-walk-empty-fn $g $h)
     (DEF fdo-walk-children-fn $j $k))
  (O (- (fdo $key children ($i $children)))
     (pure (fdo $key subtree ($i $child)) $child (car-atom (' $children)))
     (pure (fdo $key walk ($i $child)) $child (car-atom (' $children)))
     (pure (fdo $key children ($i $tail)) $tail (cdr-atom (' $children)))
     (+ (exec (fd o101 walk-var) $a $b))
     (+ (exec (fd o102 walk) $c $d))
     (+ (exec (fd o103 walk-expression) $e $f))
     (+ (exec (fd o104 walk-empty) $g $h))
     (+ (exec (fd o105 walk-children) $j $k))))

(DEF fdo-drop-subtree-fn
  (, (fdo $key eligible $data)
     (fdo $key subtree ($i $term))
     (fdo $key clause ($j $term)))
  (O (- (fdo $key eligible $data))))

;; For each clause, all of its variables must occur in the other clauses
;; before it can be redundant. With K <= 2, distinct clauses cannot meet the
;; frozen-variable redundancy condition. The rule below handles K=3.
(DEF fdo-other-vars-fn
  (, (fdo $key eligible ($support 3))
     (fdo $key vars (0 $a))
     (fdo $key vars (1 $b))
     (fdo $key vars (2 $c)))
  (O (pure (fdo $key other-vars (0 $others)) $others
       (union-atom (' ($b $c))))
     (pure (fdo $key other-vars (1 $others)) $others
       (union-atom (' ($a $c))))
     (pure (fdo $key other-vars (2 $others)) $others
       (union-atom (' ($a $b))))))

(DEF fdo-abstract-coverage-fn
  (, (fdo $key vars ($i $vars)) (fdo $key other-vars ($i $others)))
  (O (pure (fdo $key missing ($i $missing)) $missing
       (subtraction-atom (' ($vars $others))))))

(DEF fdo-abstract-candidate-fn
  (, (fdo $key missing ($i ())))
  (O (+ (fdo $key abstract $i))))

;; Subsumed_by matches candidate variables only. Appending the same tuple of
;; shared markers to both operands freezes every shared variable: each must
;; bind to its identical rigid marker in the witness, including nested/head
;; occurrences and repetitions. Unshared candidate variables remain free.
(DEF fdo-witness-fn
  (, (fdo $key abstract $i)
     (fdo $key shared ($i $j $shared))
     (fdo $key clause ($i $candidate))
     (fdo $key clause ($j $witness)))
  (O (pure (fdo $key witness ($i $j $shared $yes)) $yes
       (i8_to_string
         (subsumed_by (' (($witness $shared) ($candidate $shared))))))))

(DEF fdo-incompatible-witness-fn
  (, (fdo $key abstract $i) (fdo $key witness ($i $j $shared 0)))
  (O (- (fdo $key abstract $i))))

(DEF fdo-drop-abstract-fn
  (, (fdo $key eligible $data) (fdo $key abstract $i))
  (O (- (fdo $key eligible $data))))

(DEF fdo-publish-fn
  (, (fdo ($id $pattern) eligible ($support $k)))
  (O (+ (expanded-conjunct $k $pattern $support))))

(DEF fdo-cleanup-fn
  (, (fdo $key $stage $data))
  (O (- (fdo $key $stage $data))))

(DEF fdo-later-workers-fn
  (, (DEF fdo-walk-var-fn $p0 $t0)
     (DEF fdo-walk-fn $p1 $t1)
     (DEF fdo-walk-expression-fn $p2 $t2)
     (DEF fdo-walk-empty-fn $p3 $t3)
     (DEF fdo-walk-children-fn $p4 $t4)
     (DEF fdo-drop-subtree-fn $p5 $t5)
     (DEF fdo-other-vars-fn $p6 $t6)
     (DEF fdo-abstract-coverage-fn $p7 $t7)
     (DEF fdo-abstract-candidate-fn $p8 $t8)
     (DEF fdo-witness-fn $p9 $t9)
     (DEF fdo-incompatible-witness-fn $p10 $t10)
     (DEF fdo-drop-abstract-fn $p11 $t11)
     (DEF fdo-publish-fn $p12 $t12)
     (DEF fdo-cleanup-fn $p13 $t13))
  (O (+ (exec (fd o101 walk-var) $p0 $t0))
     (+ (exec (fd o102 walk) $p1 $t1))
     (+ (exec (fd o103 walk-expression) $p2 $t2))
     (+ (exec (fd o104 walk-empty) $p3 $t3))
     (+ (exec (fd o105 walk-children) $p4 $t4))
     (+ (exec (fd o110 drop-subtree) $p5 $t5))
     (+ (exec (fd o190 other-vars) $p6 $t6))
     (+ (exec (fd o200 abstract-coverage) $p7 $t7))
     (+ (exec (fd o210 abstract-candidate) $p8 $t8))
     (+ (exec (fd o230 witness) $p9 $t9))
     (+ (exec (fd o250 incompatible-witness) $p10 $t10))
     (+ (exec (fd o260 drop-abstract) $p11 $t11))
     (+ (exec (fd o800 publish) $p12 $t12))
     (+ (exec (fd o900 cleanup) $p13 $t13))))

(DEF fd-output-fn
  (, (DEF fdo-intake-fn $p0 $t0)
     (DEF fdo-one-fn $p1 $t1)
     (DEF fdo-two-fn $p2 $t2)
     (DEF fdo-three-fn $p3 $t3)
     (DEF fdo-clause-info-fn $p4 $t4)
     (DEF fdo-shared-fn $p5 $t5)
     (DEF fdo-drop-self-shared-fn $p6 $t6)
     (DEF fdo-drop-empty-shared-fn $p7 $t7)
     (DEF fdo-linked-fn $p8 $t8)
     (DEF fdo-connected-two-fn $p9 $t9)
     (DEF fdo-connected-three-fn $p10 $t10)
     (DEF fdo-drop-ground-fn $p11 $t11)
     (DEF fdo-drop-symbol-fn $p12 $t12)
     (DEF fdo-drop-placeholder-fn $p13 $t13)
     (DEF fdo-drop-repeat-two-fn $p14 $t14)
     (DEF fdo-drop-repeat-01-fn $p15 $t15)
     (DEF fdo-drop-repeat-02-fn $p16 $t16)
     (DEF fdo-drop-repeat-12-fn $p17 $t17)
     (DEF fdo-accept-connected-fn $p18 $t18)
     (DEF fdo-subtree-start-fn $p19 $t19)
     (DEF fdo-later-workers-fn $extra-p $extra-t))
  (O (+ (exec (fd o010 intake) $p0 $t0))
     (+ (exec (fd o020 one) $p1 $t1))
     (+ (exec (fd o020 two) $p2 $t2))
     (+ (exec (fd o020 three) $p3 $t3))
     (+ (exec (fd o030 clause-info) $p4 $t4))
     (+ (exec (fd o031 shared) $p5 $t5))
     (+ (exec (fd o032 drop-self-shared) $p6 $t6))
     (+ (exec (fd o032 drop-empty-shared) $p7 $t7))
     (+ (exec (fd o033 linked) $p8 $t8))
     (+ (exec (fd o034 connected-two) $p9 $t9))
     (+ (exec (fd o034 connected-three) $p10 $t10))
     (+ (exec (fd o040 drop-ground) $p11 $t11))
     (+ (exec (fd o040 drop-symbol) $p12 $t12))
     (+ (exec (fd o040 drop-placeholder) $p13 $t13))
     (+ (exec (fd o040 drop-repeat-two) $p14 $t14))
     (+ (exec (fd o040 drop-repeat-01) $p15 $t15))
     (+ (exec (fd o040 drop-repeat-02) $p16 $t16))
     (+ (exec (fd o040 drop-repeat-12) $p17 $t17))
     (+ (exec (fd o050 accept-connected) $p18 $t18))
     (+ (exec (fd o100 subtree-start) $p19 $t19))
     (+ (exec (fd o000 remaining-output-workers) $extra-p $extra-t))))
