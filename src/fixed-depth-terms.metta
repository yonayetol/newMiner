;; Generic structural operations for the MM2 fixed-depth miner.
;; All control flow and traversal live in these MM2 rules. Indexed markers
;; remain data, so one replacement affects every occurrence at any depth.
;;
;; Requests:
;;   (fd-replace ID PATTERN VARIABLE-ID VALUE)
;;   (fd-shape ID FIRST-FRESH-ID ARITY)
;; Results:
;;   (fd-replaced ID PATTERN)
;;   (fd-shaped ID SHAPE)
;; Schedule DEF fd-terms-fn before (fd u000 ...).

;; Validate the source before allocating the search root. Indexed markers are
;; reserved miner syntax: accepting one as an ordinary fact would confuse it
;; with a search variable. Native MM2 variables are detected by first turning
;; them into the same marker form. Traversal covers every nested position.
(DEF fd-validate-input-fn
  (,)
  (O
    (+ (exec (fd a012 input-index)
      (, (FACT $fact))
      (O (pure (fdi-indexed $indexed) $indexed
           (vars_to_indices (' $fact))))))
    (+ (exec (fd a013 input-variables)
      (, (fdi-indexed $indexed))
      (O (- (fdi-indexed $indexed))
         (pure (fdi-variables $variables) $variables
           (indexed_vars_in_expr (' $indexed))))))
    (+ (exec (fd a014 input-ground)
      (, (fdi-variables ()))
      (O (- (fdi-variables ())))))
    (+ (exec (fd a015 input-reject)
      (, (fdi-variables $variables))
      (O (- (fd-input-ok))
         (- (fdi-variables $variables))
         (+ (fixed-depth-error non-ground-or-reserved-variable-fact)))))))

;; Search-only substitution: MM2 unification applies the same replacement at
;; every occurrence, then restores indexed data. This also renumbers variables;
;; the search canonicalizes the complete conjunction afterward. Unlike the
;; label-preserving structural utility below, the search supplies an acyclic
;; replacement (a ground value, fresh shape, or distinct existing variable).
(DEF fdt-specialize-start-fn
  (, (fd-specialize $id $pattern $variable $value))
  (O (- (fd-specialize $id $pattern $variable $value))
     (pure (fdt-specialize-raw $id $template) $template
       (indices_to_vars (' ((var $variable) $value $pattern))))))

(DEF fdt-specialize-apply-fn
  (, (fdt-specialize-raw $id ($same $same $result)))
  (O (pure (fd-replaced $id $indexed) $indexed
       (vars_to_indices (' $result)))))

(DEF fdt-specialize-clean-fn
  (, (fdt-specialize-raw $id $template))
  (O (- (fdt-specialize-raw $id $template))))

(DEF fdt-replace-start-fn
  (, (fd-replace $id $pattern $variable $value)
     (DEF fdt-node-fn $np $nt))
  (O (- (fd-replace $id $pattern $variable $value))
     (+ (fdt-root $id))
     (+ (fdt-node ($id root) $pattern (var $variable) $value))
     (+ (exec (fd t100 node) $np $nt))))

(DEF fdt-node-fn
  (, (fdt-node $key $node $target $value)
     (DEF fdt-leaf-fn $lp $lt)
     (DEF fdt-empty-fn $ep $et)
     (DEF fdt-list-fn $sp $st))
  (O (- (fdt-node $key $node $target $value))
     (pure (fdt-class $key $node $target $value $expression) $expression
       (i8_to_string (is_exp (' $node))))
     (+ (exec (fd t110 leaf) $lp $lt))
     (+ (exec (fd t111 empty) $ep $et))
     (+ (exec (fd t112 list) $sp $st))))

;; is_exp deliberately treats indexed variable markers as atomic. Testing
;; exact identity also supports compound labels such as (var (source slot)).
(DEF fdt-leaf-fn
  (, (DEF fdt-leaf-replace-fn $rp $rt)
     (DEF fdt-leaf-keep-fn $kp $kt))
  (O (+ (exec (fd t120 replace) $rp $rt))
     (+ (exec (fd t121 keep) $kp $kt))))

(DEF fdt-leaf-replace-fn
  (, (fdt-class $key $target $target $value 0)
     (DEF fdt-join-fn $jp $jt)
     (DEF fdt-finish-fn $fp $ft))
  (O (- (fdt-class $key $target $target $value 0))
     (+ (fdt-result $key $value))
     (+ (exec (fd t200 join) $jp $jt))
     (+ (exec (fd t300 finish) $fp $ft))))

(DEF fdt-leaf-keep-fn
  (, (fdt-class $key $node $target $value 0)
     (DEF fdt-join-fn $jp $jt)
     (DEF fdt-finish-fn $fp $ft))
  (O (- (fdt-class $key $node $target $value 0))
     (+ (fdt-result $key $node))
     (+ (exec (fd t200 join) $jp $jt))
     (+ (exec (fd t300 finish) $fp $ft))))

;; Empty tuples are complete values and must be removed before car/cdr.
(DEF fdt-empty-fn
  (, (fdt-class $key () $target $value 1)
     (DEF fdt-join-fn $jp $jt)
     (DEF fdt-finish-fn $fp $ft))
  (O (- (fdt-class $key () $target $value 1))
     (+ (fdt-result $key ()))
     (+ (exec (fd t200 join) $jp $jt))
     (+ (exec (fd t300 finish) $fp $ft))))

(DEF fdt-list-fn
  (, (fdt-class $key $node $target $value 1)
     (DEF fdt-branch-fn $bp $bt))
  (O (- (fdt-class $key $node $target $value 1))
     (pure (fdt-head $key $target $value $head) $head
       (car-atom (' $node)))
     (pure (fdt-tail $key $tail) $tail (cdr-atom (' $node)))
     (+ (exec (fd t130 branch) $bp $bt))))

(DEF fdt-branch-fn
  (, (fdt-head $key $target $value $head)
     (fdt-tail $key $tail)
     (DEF fdt-node-fn $np $nt))
  (O (- (fdt-head $key $target $value $head))
     (- (fdt-tail $key $tail))
     (+ (fdt-parent $key))
     (+ (fdt-node ($key head) $head $target $value))
     (+ (fdt-node ($key tail) $tail $target $value))
     (+ (exec (fd t100 node) $np $nt))))

(DEF fdt-join-fn
  (, (fdt-parent $key)
     (fdt-result ($key head) $head)
     (fdt-result ($key tail) $tail)
     (DEF fdt-join-fn $jp $jt)
     (DEF fdt-finish-fn $fp $ft))
  (O (- (fdt-parent $key))
     (- (fdt-result ($key head) $head))
     (- (fdt-result ($key tail) $tail))
     (pure (fdt-result $key $result) $result (append (' (($head) $tail))))
     (+ (exec (fd t200 join) $jp $jt))
     (+ (exec (fd t300 finish) $fp $ft))))

(DEF fdt-finish-fn
  (, (fdt-root $id) (fdt-result ($id root) $result))
  (O (- (fdt-root $id))
     (- (fdt-result ($id root) $result))
     (+ (fd-replaced $id $result))))

;; Construct a list of fresh independent variables of the requested length.
;; The search uses it for the whole expression in variable-predicate mode, or
;; just the argument slots before prepending an observed head in grounded mode.
(DEF fdt-shape-start-fn
  (, (fd-shape $id $fresh $arity)
     (DEF fdt-shape-done-fn $dp $dt)
     (DEF fdt-shape-step-fn $sp $st))
  (O (- (fd-shape $id $fresh $arity))
     (+ (fdt-shape-walk $id $fresh $arity ()))
     (+ (exec (fd t050 shape-done) $dp $dt))
     (+ (exec (fd t051 shape-step) $sp $st))))

(DEF fdt-shape-done-fn
  (, (fdt-shape-walk $id $fresh 0 $shape))
  (O (- (fdt-shape-walk $id $fresh 0 $shape))
     (+ (fd-shaped $id $shape))))

(DEF fdt-shape-step-fn
  (, (fdt-shape-walk $id $fresh $remaining $shape)
     (DEF fdt-shape-continue-fn $cp $ct))
  (O (- (fdt-shape-walk $id $fresh $remaining $shape))
     (pure (fdt-shape-fresh $id $next-fresh) $next-fresh
       (i64_to_string (sum_i64 (i64_from_string $fresh) (i64_from_string 1))))
     (pure (fdt-shape-remaining $id $next-remaining) $next-remaining
       (i64_to_string (sub_i64 (i64_from_string $remaining) (i64_from_string 1))))
     (pure (fdt-shape-acc $id $next-shape) $next-shape
       (append (' ($shape ((var $fresh))))))
     (+ (exec (fd t052 shape-continue) $cp $ct))))

(DEF fdt-shape-continue-fn
  (, (fdt-shape-fresh $id $fresh)
     (fdt-shape-remaining $id $remaining)
     (fdt-shape-acc $id $shape)
     (DEF fdt-shape-done-fn $dp $dt)
     (DEF fdt-shape-step-fn $sp $st))
  (O (- (fdt-shape-fresh $id $fresh))
     (- (fdt-shape-remaining $id $remaining))
     (- (fdt-shape-acc $id $shape))
     (+ (fdt-shape-walk $id $fresh $remaining $shape))
     (+ (exec (fd t050 shape-done) $dp $dt))
     (+ (exec (fd t051 shape-step) $sp $st))))

(DEF fd-terms-fn
  (, (DEF fdt-replace-start-fn $rp $rt)
     (DEF fdt-shape-start-fn $sp $st)
     (DEF fdt-specialize-start-fn $ap $at)
     (DEF fdt-specialize-apply-fn $bp $bt)
     (DEF fdt-specialize-clean-fn $cp $ct))
  (O (+ (exec (fd t000 replace-start) $rp $rt))
     (+ (exec (fd t001 shape-start) $sp $st))
     (+ (exec (fd t002 specialize-start) $ap $at))
     (+ (exec (fd t003 specialize-apply) $bp $bt))
     (+ (exec (fd t004 specialize-clean) $cp $ct))))
