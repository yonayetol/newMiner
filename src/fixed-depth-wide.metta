;; Construct the initial tuple in MM2 so direct MORK callers and the launcher
;; use the same root. The query head occupies one of MORK's 63 slots.
(exec (fd a016 wide)
  (, (INPUT MAX-SIZE $k))
  (O (pure (wide-size $k $valid) $valid
       (and_bool (ge_i64 (i64_from_string $k) (i64_from_string 4))
                 (lt_i64 (i64_from_string $k) (i64_from_string 63))))))
(exec (fd a017 wide)
  (, (wide-size $k true))
  (O (+ (wide-build $k 0 ()))))
(exec (fd a018 wide)
  (, (kw root $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw root a018
  (, (wide-build $k $k $root))
  (O (- (wide-build $k $k $root)) (+ (fd-root $k $root))))
(kw root a019
  (, (wide-build $k $i $slots))
  (O (- (wide-build $k $i $slots))
     (pure (wide-index $next) $next
       (i64_to_string (sum_i64 (i64_from_string $i) (i64_from_string 1))))
     (pure (wide-slots $more) $more (append (' ($slots ((var $i))))))
     (+ (exec (fd a019 join) (, (wide-index $j) (wide-slots $xs))
          (O (- (wide-index $j)) (- (wide-slots $xs)) (+ (wide-build $k $j $xs))
             (+ (exec (fd a018 wide) (, (kw root $s $q $t))
                  (O (+ (exec (fd $s wide) $q $t))))))))))

;; Test once whether expressions can occur inside facts. On flat data a
;; whole-clause slot unified with an argument can never later become an
;; expression. Conservatively disable this shortcut for all nested datasets.
(exec (fd a043 flat)
  (, (fd-data-type $fact 1))
  (O (+ (wide-scan $fact))))
(exec (fd a047 flat)
  (, (fd-data-shapes-needed true))
  (O (+ (wide-flat))
     (+ (exec (fd a048 scan) (, (kw flat $s $q $t))
          (O (+ (exec (fd $s scan) $q $t)))))))
(kw flat a049
  (, (wide-scan ()))
  (O (- (wide-scan ()))))
(kw flat a050
  (, (wide-scan $xs))
  (O (- (wide-scan $xs))
     (pure (wide-type $v) $v (i8_to_string (is_exp (car-atom (' $xs)))))
     (pure (wide-scan $rest) $rest (cdr-atom (' $xs)))
     (+ (exec (fd a048 scan) (, (kw flat $s $q $t))
          (O (+ (exec (fd $s scan) $q $t)))))))
(exec (fd a051 flat)
  (, (wide-type 1)) (O (- (wide-flat))))

;; Generic fixed-depth path, loaded in place of the small canonical and
;; support modules. Each kw record is a worker template. Install a batch
;; once, independent of how many patterns are on the frontier.
(DEF fd-count-fn
  (, (kw round $stage $p $t))
  (O (+ (exec (fd $stage wide) $p $t))))

;; Build one graph per distinct frontier pattern. Every clause is a vertex.
;; Duplicate clauses are rejected before enqueueing a child.
(kw round c031
  (, (fd-work $d $p))
  (O (+ (wg $p tail $p))))
(kw round c032
  (, (kw unpack $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw unpack c033
  (, (wg $p tail ()))
  (O (- (wg $p tail ()))))
(kw unpack c034
  (, (wg $p tail $xs))
  (O (- (wg $p tail $xs))
     (pure (wg $p node $a) $a (car-atom (' $xs)))
     (pure (wg $p tail $rest) $rest (cdr-atom (' $xs)))
     (+ (exec (fd c032 wide) (, (kw unpack $s $q $t))
          (O (+ (exec (fd $s wide) $q $t)))))))
(kw round c035
  (, (wg $p node $a))
  (O (+ (wg $p path ($a $a))) (+ (wg $p root $a))
     (pure (wg $p vars ($a $vs)) $vs (indexed_vars_in_expr (' $a)))))
(kw round c036
  (, (wg $p vars ($a $x)) (wg $p vars ($b $y)))
  (O (pure (wg $p shared ($a $b $z)) $z (intersection-atom (' ($x $y))))))
(kw round c037
  (, (wg $p shared ($a $b ())))
  (O (- (wg $p shared ($a $b ())))))
(kw round c038
  (, (wg $p shared ($a $b $z)))
  (O (+ (wg $p path ($a $b)))))

;; Repeated squaring to a fixed point. Only previously unknown paths
;; trigger another pass. This distinguishes a chain from two disjoint pairs.
(kw round c039
  (, (kw closure $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw closure c040
  (, (wg $p path ($a $b)) (wg $p path ($b $c)))
  (O (+ (wg $p new ($a $c)))))
(kw closure c041
  (, (wg $p new $pair) (wg $p path $pair))
  (O (- (wg $p new $pair))))
(kw closure c042
  (, (wg $p new $pair))
  (O (- (wg $p new $pair)) (+ (wg $p path $pair))
     (+ (exec (fd c039 wide) (, (kw closure $s $q $t))
          (O (+ (exec (fd $s wide) $q $t)))))))

;; Keep the least clause of each component as its representative.
(kw round c043
  (, (wg $p path ($a $b)))
  (O (pure (wg $p sorted $pair) $pair (sort-atom (' ($a $b))))))
(kw round c044
  (, (wg $p sorted ($a $a)))
  (O (- (wg $p sorted ($a $a)))))
(kw round c045
  (, (wg $p sorted ($a $b)))
  (O (- (wg $p root $b))))
(kw round c046
  (, (wg $p root $a))
  (O (+ (wg $p cost (component $a)))
     (+ (wg $p query ($a (,))))))
(kw round c046
  (, (wg $p node (var $v)))
  (O (+ (wg $p cost (whole $v)))))
(kw round c047
  (, (fd-work $d $p))
  (O (+ (wg $p walk $p))
     (+ (exec (fd c048 cost) (, (wg $p cost $tag))
          (O (count-fast (wg $p budget $n) $n))))
     (+ (exec (fd c048 components) (, (wg $p root $a))
          (O (count-fast (wg $p components $n) $n))))))
(kw round c049
  (, (wg $p components 1) (fd-work $d $p))
  (O (+ (fd-connected $d $p))))

;; Build one indexed query per component, preserving the canonical order
;; inside each. Disjoint components must never materialize a Cartesian join.
(kw round c050
  (, (kw gather $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw gather c051
  (, (wg $p walk ()))
  (O (- (wg $p walk ()))))
(kw gather c052
  (, (wg $p walk $xs))
  (O (- (wg $p walk $xs))
     (pure (wg $p item $a) $a (car-atom (' $xs)))
     (pure (wg $p walk $ys) $ys (cdr-atom (' $xs)))))
(kw gather c053
  (, (wg $p item $a) (wg $p path ($a $r)) (wg $p query ($r $q)))
  (O (- (wg $p query ($r $q)))
     (pure (wg $p query ($r $next)) $next (append (' ($q ((FACT $a))))))))
(kw gather c054
  (, (wg $p item $a))
  (O (- (wg $p item $a))
     (+ (exec (fd c050 wide) (, (kw gather $s $q $t))
          (O (+ (exec (fd $s wide) $q $t)))))))
;; Cache single-clause cardinalities under the same keys as singleton
;; components. Query each distinct missing key only once per batch.
(kw round c050
  (, (wg $p node $a))
  (O (+ (wide-single (, (FACT $a))))))
(kw round c051
  (, (wide-single $q) (wide-cache $q $n))
  (O (- (wide-single $q))))
(kw round c052
  (, (wide-single $q))
  (O (- (wide-single $q))
     (pure (wide-single-query $q $expr) $expr (indices_to_vars (' $q)))))
(kw round c053
  (, (wide-single-query $q $expr))
  (O (- (wide-single-query $q $expr))
     (+ (exec (fd c054 single) $expr (O (count-factorized (wide-cache $q $n) $n))))))
(kw round c055
  (, (wg $p query ($r $q)))
  (O (+ (wide-need $q))))
(kw round c056
  (, (wide-need $q) (wide-cache $q $n))
  (O (- (wide-need $q))))

;; Build one plan per uncached component, independent of how many frontier
;; states need it. Use the original query as the cache key throughout.
(kw round c057
  (, (kw plan $s $q $t))
  (O (+ (exec (fd c057 $s) $q $t))))
(kw plan p010
  (, (wide-need $q) (wg $p query ($r $q)) (wg $p path ($r $a)))
  (O (+ (wp $q todo $a))))
(kw plan p020
  (, (wp $q todo $a) (wide-cache (, (FACT $a)) 0))
  (O (- (wide-need $q)) (+ (wide-cache $q 0))))
(kw plan p030
  (, (wide-need $q) (wp $q todo $a))
  (O (+ (wp $q front $a)) (+ (wp $q order (,)))))
(kw plan p031
  (, (wide-need $q) (wg $p query ($r $q)) (wg $p path ($r $a)) (wg $p shared ($a $b $vs)))
  (O (+ (wp $q edge ($a $b)))))
(kw plan p040
  (, (kw choose $s $q $t))
  (O (+ (exec (fd c057 $s) $q $t))))
;; Among all adjacent remaining clauses, eliminate every clause with a
;; strictly cheaper alternative. Break ties using the encoded clause order.
(kw choose p041
  (, (wp $q front $a) (wide-cache (, (FACT $a)) $n))
  (O (+ (wp $q score ($a $n)))))
(kw choose p042
  (, (wp $q score ($a $na)) (wp $q score ($b $nb)))
  (O (pure (wp $q beaten ($b $yes)) $yes
       (lt_i128 (i128_from_string $na) (i128_from_string $nb)))))
(kw choose p042
  (, (wp $q score ($a $n)) (wp $q score ($b $n)))
  (O (pure (wp $q tie $sorted) $sorted (sort-atom (' ($a $b))))))
(kw choose p043
  (, (wp $q tie ($a $a)))
  (O (- (wp $q tie ($a $a)))))
(kw choose p043
  (, (wp $q score $v)) (O (- (wp $q score $v))))
(kw choose p043
  (, (wp $q beaten ($a false))) (O (- (wp $q beaten ($a false)))))
(kw choose p044
  (, (wp $q tie ($a $b)))
  (O (- (wp $q tie ($a $b))) (- (wp $q front $b))))
(kw choose p044
  (, (wp $q beaten ($a true)))
  (O (- (wp $q beaten ($a true))) (- (wp $q front $a))))
(kw choose p045
  (, (wp $q front $a) (wp $q order $order))
  (O (- (wp $q front $a)) (- (wp $q todo $a)) (- (wp $q order $order))
     (+ (wp $q chosen $a))
     (pure (wp $q order $next) $next (append (' ($order ((FACT $a))))))))
(kw choose p046
  (, (wp $q chosen $a) (wp $q edge ($a $b)) (wp $q todo $b))
  (O (+ (wp $q front $b))
     (+ (exec (fd c057 p040) (, (kw choose $s $x $t))
          (O (+ (exec (fd c057 $s) $x $t)))))))
(kw plan p050
  (, (wide-need $q) (wp $q todo $a))
  (O (+ (fixed-depth-error incomplete-join-plan))))
(kw plan p051
  (, (wide-need $q) (wp $q order $order))
  (O (- (wide-need $q))
     (pure (wide-ready $q $expr) $expr (indices_to_vars (' $order)))))
(kw plan p060
  (, (wp $q $tag $data))
  (O (- (wp $q $tag $data))))
(kw round c058
  (, (wide-ready $q $expr))
  (O (- (wide-ready $q $expr))
     (+ (exec (fd c059 count) $expr (O (count-factorized (wide-cache $q $n) $n))))))
(kw round c060
  (, (wg $p query ($r $q)) (wide-cache $q $n))
  (O (+ (wg $p count ($r $n)))))
(kw round c061
  (, (fd-work $d $p))
  (O (+ (wg $p walk $p)) (+ (wg $p product 1))))
(kw round c062
  (, (kw multiply $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw multiply c063
  (, (wg $p walk ()))
  (O (- (wg $p walk ()))))
(kw multiply c064
  (, (wg $p walk $xs))
  (O (- (wg $p walk $xs))
     (pure (wg $p item $a) $a (car-atom (' $xs)))
     (pure (wg $p walk $ys) $ys (cdr-atom (' $xs)))))
(kw multiply c065
  (, (wg $p item $a) (wg $p root $a) (wg $p product $old))
  (O (- (wg $p product $old)) (+ (wg $p pending ($a $old)))))
(kw multiply c066
  (, (wg $p pending ($a $old)) (wg $p count ($a $n)))
  (O (- (wg $p pending ($a $old)))
     (pure (wg $p product $next) $next
       (i128_to_string (product_i128 (i128_from_string $old) (i128_from_string $n))))))
;; Disconnected products are only tested against a signed i64 threshold.
;; Bound intermediate products before multiplying by another usize. A
;; subsequent zero still wins. Connected supports are always published exact.
(kw multiply c067
  (, (wg $p product $n) (wg $p components $c))
  (O (pure (wg $p limit ($n $large)) $large
       (and_bool (gt_i64 (i64_from_string $c) (i64_from_string 1))
         (gt_i128 (i128_from_string $n) (i128_from_string 9223372036854775807))))))
(kw multiply c068
  (, (wg $p limit ($n true)))
  (O (- (wg $p limit ($n true))) (- (wg $p product $n))
     (+ (wg $p product 9223372036854775807))))
(kw multiply c069
  (, (wg $p item $a))
  (O (- (wg $p item $a))
     (+ (exec (fd c062 wide) (, (kw multiply $s $q $t))
          (O (+ (exec (fd $s wide) $q $t)))))))
(kw round c070
  (, (fd-work $d $p) (wg $p product $n))
  (O (+ (fd-support $d $p $n))))
(kw round c071
  (, (wg $p pending $data))
  (O (+ (fixed-depth-error missing-component-count))))
(kw round x030
  (, (wg $p $tag $data))
  (O (- (wg $p $tag $data))))

;; The narrow output rules still handle subtree and witness checks. A
;; clause itself is a unique vertex ID. Only connected patterns reach intake.
(kw round o020
  (, (fdo ($id $p) candidate $data) (wg $p node $a))
  (O (+ (fdo ($id $p) clause ($a $a))) (+ (fdo ($id $p) connected ()))))
;; Aggregate the variables shared with all other clauses. Self-edges were
;; removed by o032. The common output workers test coverage and subsumption.
(kw round o180
  (, (fdo ($id $p) eligible $data) (wg $p node $a))
  (O (+ (fdo ($id $p) other-vars ($a ()))) (+ (fdo ($id $p) scan $p))))
(kw round o181
  (, (kw cover $s $q $t))
  (O (+ (exec (fd $s wide) $q $t))))
(kw cover o182
  (, (fdo $key scan ()))
  (O (- (fdo $key scan ()))))
(kw cover o183
  (, (fdo $key scan $xs))
  (O (- (fdo $key scan $xs))
     (pure (fdo $key current $a) $a (car-atom (' $xs)))
     (pure (fdo $key scan $tail) $tail (cdr-atom (' $xs)))))
(kw cover o184
  (, (fdo $key current $a) (fdo $key shared ($b $a $shared))
     (fdo $key other-vars ($b $acc)))
  (O (- (fdo $key other-vars ($b $acc)))
     (pure (fdo $key other-vars ($b $next)) $next (union-atom (' ($acc $shared))))))
(kw cover o185
  (, (fdo $key current $a))
  (O (- (fdo $key current $a))
     (+ (exec (fd o181 wide) (, (kw cover $s $q $t))
          (O (+ (exec (fd $s wide) $q $t)))))))

;; The bound is W + C - 1. Compare remaining depth to that value directly
;; to avoid overflow at the maximum accepted depth.
(kw round s038
  (, (fd-grow $d $p) (wg $p budget $n) (fd-config $k $min $cap))
  (O (pure (wg $p short $yes) $yes
       (lt_i64 (sub_i64 (i64_from_string $cap) (i64_from_string $d))
               (sub_i64 (i64_from_string $n) (i64_from_string 1))))
     (pure (wg $p spare $yes) $yes
       (ge_i64 (sub_i64 (i64_from_string $cap) (i64_from_string $d))
               (i64_from_string $n)))))
(kw round s039
  (, (fd-grow $d $p) (wg $p short true))
  (O (- (fd-grow $d $p))))
(kw round s040
  (, (fd-grow $d $p) (wg $p spare false))
  (O (+ (fd-tight $d $p))))
(kw round s050
  (, (fd-grow $d $p) (wg $p vars ($a $vs)))
  (O (+ (fd-clause-vars $d $p $a $vs))))
;; Unlike the K<=3 shortcut, test all component boundaries, including
;; boundaries between two components that both have multiple vertices.
(kw round s158
  (, (fd-tight $d $p))
  (O (+ (wg $p allow-joins ()))))
;; When every remaining step is essential and input is flat, exposing
;; independent slots commutes with joining the already exposed clauses.
;; Expose one interchangeable slot at a time, then enumerate bridges.
(kw round s159
  (, (wide-flat) (fd-tight $d $p) (wg $p cost (whole $v)))
  (O (- (wg $p allow-joins ()))))
(kw round s160
  (, (wg $p allow-joins ()) (wg $p node $a) (wg $p node $b))
  (O (+ (wg $p apart ($a $b)))))
(kw round s161
  (, (wg $p apart $pair) (wg $p path $pair))
  (O (- (wg $p apart $pair))))
(kw round s171
  (, (wg $p apart ($a $b)) (fd-tight $d $p)
     (fd-occurrence $d $p $v $a ((var $v))) (fd-occurrence $d $p $w $b ((var $w))))
  (O (pure (fd-pair-cand $d $p $v $w $less) $less
       (lt_i64 (i64_from_string $v) (i64_from_string $w)))))
(kw round s160
  (, (wide-flat) (fd-tight $d $p) (wg $p cost (whole $a)) (wg $p cost (whole $b)))
  (O (pure (wg $p later ($b $yes)) $yes
       (lt_i64 (i64_from_string $a) (i64_from_string $b)))))
(kw round s171
  (, (fd-tight $d $p) (wg $p later ($v true)))
  (O (- (fd-occurrence $d $p $v (var $v) ((var $v))))))

;; Substitution temporarily holds the original variables plus all fresh
;; shape variables. Reject an unrepresentable frontier before encoding it.
(kw round s231
  (, (fd-shape $id $fresh $arity))
  (O (pure (wide-overflow $id $fresh $arity $yes) $yes
       (gt_i64 (sum_i64 (i64_from_string $fresh) (i64_from_string $arity))
               (i64_from_string 64)))))
(kw round s232
  (, (wide-overflow $id $fresh $arity true))
  (O (- (fd-shape $id $fresh $arity))
     (+ (fixed-depth-error variable-limit))))
(kw round s233
  (, (wide-overflow $id $fresh $arity $flag))
  (O (- (wide-overflow $id $fresh $arity $flag))))
