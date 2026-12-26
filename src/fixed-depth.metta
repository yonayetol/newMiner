;; Fixed-K, whole-conjunction specialization in MM2/MORK.
;; Required inputs: (INPUT MAX-SIZE K), (INPUT MIN-SUPPORT N), (INPUT DEPTH D),
;; (INPUT ALLOW-VARIABLE-PREDICATES true|false).
;; Data: (FACT ground-atom). Start with (run-fixed-depth) and fixed-depth-fn.
;; Load fixed-depth-terms and fixed-depth-output. For K <= 3 also load
;; fixed-depth-canonical and fixed-depth-support. For larger sizes use
;; fixed-depth-wide-canonical and fixed-depth-wide instead.
;; All search, support, specialization and stopping decisions execute as MM2 rules.

(fd-root 1 ((var 0)))
(fd-root 2 ((var 0) (var 1)))
(fd-root 3 ((var 0) (var 1) (var 2)))
(fd-boolean true)
(fd-boolean false)

(DEF fixed-depth-fn
  (, (run-fixed-depth)
     (DEF fd-validate-input-fn $validate-p $validate-t))
  (O (- (run-fixed-depth))
     (+ (fixed-depth-error invalid-or-missing-input))
     (+ (fd-input-ok))
     (+ (exec (fd a011 validate-input) $validate-p $validate-t))
     (+ (exec (fd a020 validate)
       (, (INPUT MAX-SIZE $k) (fd-root $k $root)
          (INPUT MIN-SUPPORT $support) (INPUT DEPTH $depth)
          (INPUT ALLOW-VARIABLE-PREDICATES $allow) (fd-boolean $allow))
       (O (pure (fd-valid $k $root $support $depth $allow $ok) $ok
            (and_bool (gt_i64 (i64_from_string $support) (i64_from_string 0))
                      (ge_i64 (i64_from_string $depth) (i64_from_string 0)))))))
     (+ (exec (fd a030 initialize)
       (, (fd-valid $k $root $support $depth $allow true)
          (fd-input-ok)
          (DEF fd-round-fn $p $t)
          (DEF fd-data-shapes-fn $sp $st))
       (O (- (fixed-depth-error invalid-or-missing-input))
          (+ (fd-config $k $support $depth))
          (+ (fd-predicate-mode $allow))
          (+ (fd-level 0))
          (+ (fd-work 0 $root))
          (+ (exec (fd a040 data-shapes) $sp $st))
          (+ (exec (fd b000 round) $p $t)))))))

;; A whole-clause variable can match every source fact. Grounding it would
;; ground a complete clause and is already forbidden by value generation.
;; Discover its expression options once, rather than retaining every full
;; fact separately for every parent and slot. These schemas are data-derived;
;; nested occurrences of the same variable still contribute their own domains.
(DEF fd-data-shapes-fn
  (,)
  (O
    (+ (exec (fd a041 shape-needed)
      (, (fd-config $k $support $depth))
      (O (pure (fd-data-shapes-needed $yes) $yes
           (gt_i64 (i64_from_string $depth) (i64_from_string 0))))))
    (+ (exec (fd a042 shape-types)
      (, (fd-data-shapes-needed true) (FACT $fact))
      (O (pure (fd-data-type $fact $type) $type
           (i8_to_string (is_exp (' $fact)))))))
    (+ (exec (fd a043 variable-shapes)
      (, (fd-predicate-mode true) (fd-data-type $fact 1))
      (O (pure (fd-data-arity $arity) $arity (size-atom (' $fact))))))
    (+ (exec (fd a043 ground-empty)
      (, (fd-predicate-mode false) (fd-data-type () 1))
      (O (- (fd-data-type () 1)))))
    ;; Project to distinct (head arity) pairs before computing argument
    ;; counts. A compound predicate stays intact as the first list item.
    (+ (exec (fd a044 ground-shapes)
      (, (fd-predicate-mode false) (fd-data-type $fact 1))
      (O (pure (fd-data-signature $sig) $sig
           (cons (car-atom (' $fact)) (cons (size-atom (' $fact)) (' ())))))))
    (+ (exec (fd a045 ground-options)
      (, (fd-data-signature ($head $arity)))
      (O (- (fd-data-signature ($head $arity)))
         (pure (fd-data-ground-shape $head $args) $args
           (i64_to_string (sub_i64
             (i64_from_string $arity) (i64_from_string 1)))))))
    ;; Classify each fact once for both the small and wide generators.
    ;; After extracting schemas, consume the common arities directly. Check
    ;; the predicate too: a compound head makes the input nested.
    (+ (exec (fd a046 unary)
      (, (fd-data-type ($h $x) 1))
      (O (- (fd-data-type ($h $x) 1))
         (pure (fd-nested $a) $a (i8_to_string (is_exp (' $h))))
         (pure (fd-nested $b) $b (i8_to_string (is_exp (' $x)))))))
    (+ (exec (fd a046 binary)
      (, (fd-data-type ($h $x $y) 1))
      (O (- (fd-data-type ($h $x $y) 1))
         (pure (fd-nested $a) $a (i8_to_string (is_exp (' $h))))
         (pure (fd-nested $b) $b (i8_to_string (is_exp (' $x))))
         (pure (fd-nested $c) $c (i8_to_string (is_exp (' $y)))))))
    (+ (exec (fd a047 flat-default)
      (, (fd-data-shapes-needed true))
      (O (+ (fd-flat-data true)))))
    ;; The component table only covers K=1..3. Require at least one
    ;; concrete relation and revoke this shortcut for any other arity.
    (+ (exec (fd a047 small-default)
      (, (fd-predicate-mode false) (fd-config $k $min $cap)
         (fdgb-component-count $k 0 $k) (fd-data-ground-shape $h $arity))
      (O (+ (fd-flat-small)))))
    (+ (exec (fd a048 other-arity)
      (, (fd-data-type $fact 1))
      (O (- (fd-flat-small)) (+ (fd-flat-walk $fact)))))
    (+ (exec (fd a049 shape-cleanup)
      (, (fd-data-type $fact $type))
      (O (- (fd-data-type $fact $type)))))
    (+ (exec (fd a049 flat-walk-start)
      (, (DEF fd-flat-walk-fn $wp $wt))
      (O (+ (exec (fd a050 flat-walk) $wp $wt)))))
    (+ (exec (fd a053 flat-clear)
      (, (fd-nested 1))
      (O (- (fd-flat-data true)) (- (fd-flat-small)))))
    (+ (exec (fd a054 drop-type)
      (, (fd-nested $type))
      (O (- (fd-nested $type)))))))

;; Only the existence of a nested element matters. Retain two type flags
;; at most, independent of the number of distinct facts and suffixes.
(DEF fd-flat-walk-fn
  (, (fd-flat-walk $items))
  (O
    (+ (exec (fd a051 flat-empty)
      (, (fd-flat-walk ())) (O (- (fd-flat-walk ())))))
    (+ (exec (fd a052 flat-split)
      (, (fd-flat-walk $list) (DEF fd-flat-walk-fn $wp $wt))
      (O (- (fd-flat-walk $list))
         (pure (fd-nested $exp) $exp
           (i8_to_string (is_exp (car-atom (' $list)))))
         (pure (fd-flat-walk $rest) $rest (cdr-atom (' $list)))
         (+ (exec (fd a050 flat-walk-again) $wp $wt)))))))

;; The round consumes the entire frontier before advancing to its successor.
;; Seen records the shortest explored path. Generation may skip equivalent
;; orders but preserves a shortest path to each eligible output.
(DEF fd-round-fn
  (, (fd-level $depth)
     (DEF fd-count-fn $cp $ct))
  (O
    (+ (exec (fd c010 drop-seen)
      (, (fd-work $d $p) (fd-seen $old $p))
      (O (- (fd-work $d $p)))))
    (+ (exec (fd c020 remember)
      (, (fd-work $d $p))
      (O (+ (fd-seen $d $p)))))
    (+ (exec (fd c030 count) $cp $ct))
    (+ (exec (fd c100 threshold)
      (, (fd-support $d $p $n) (fd-config $k $threshold $cap))
      (O (- (fd-support $d $p $n))
         (pure (fd-frequent $d $p $n $pass) $pass
           (ge_i128 (i128_from_string $n) (i128_from_string $threshold))))))
    (+ (exec (fd c110 accept)
      (, (fd-frequent $d $p $n true) (fd-config $k $threshold $cap))
      (O (pure (fd-can-grow $d $p $go) $go
           (lt_i64 (i64_from_string $d) (i64_from_string $cap))))))
    ;; Disconnected candidates can still grow, but cannot be published.
    ;; Install output and generation workers only for nonempty batches.
    (+ (exec (fd c111 output-candidates)
      (, (fd-connected $d $p) (fd-frequent $d $p $n true) (fd-config $k $threshold $cap))
      (O (+ (fd-output-check ($d $p) $p $n $k)) (+ (fd-have-outputs)))))
    (+ (exec (fd c112 drop-connectivity)
      (, (fd-connected $d $p)) (O (- (fd-connected $d $p)))))
    (+ (exec (fd c113 growth-candidates)
      (, (fd-can-grow $d $p true)) (O (+ (fd-have-growth)))))
    (+ (exec (fd c114 prepare-outputs)
      (, (fd-have-outputs) (DEF fd-output-fn $op $ot))
      (O (- (fd-have-outputs)) (+ (exec (fd o000 outputs) $op $ot)))))
    (+ (exec (fd c114 prepare-growth)
      (, (fd-have-growth) (DEF fd-generate-fn $gp $gt))
      (O (- (fd-have-growth)) (+ (exec (fd s000 specialize) $gp $gt)))))
    (+ (exec (fd x000 cleanup)
      (, (fd-work $depth $p))
      (O (- (fd-work $depth $p)))))
    (+ (exec (fd x010 cleanup-pass)
      (, (fd-frequent $d $p $n $flag))
      (O (- (fd-frequent $d $p $n $flag)))))
    (+ (exec (fd x020 cleanup-grow)
      (, (fd-can-grow $d $p $flag))
      (O (- (fd-can-grow $d $p $flag)))))
    (+ (exec (fd z000 advance)
      (, (fd-level $d))
      (O (- (fd-level $d))
         (+ (fd-finish-pending))
         ;; Resolve the large round definition once per depth.
         (+ (exec (fd z005 next-depth)
           (, (fd-work $next $candidate))
           (O (+ (fd-next-level $next)))))
         (+ (exec (fd z010 continue)
           (, (fd-next-level $next) (DEF fd-round-fn $rp $rt))
           (O (- (fd-next-level $next)) (- (fd-finish-pending))
              (+ (fd-level $next))
              (+ (exec (fd b000 round) $rp $rt)))))
         (+ (exec (fd z020 complete)
           (, (fd-finish-pending))
           (O (- (fd-finish-pending)) (+ (fixed-depth-complete))))))))))

;; Exact support is provided by fixed-depth-support.metta.

;; A nonground expression must replace each whole-clause placeholder before
;; output, and each disconnected variable component needs a separate join.
;; Shapes introduce fresh variables inside one existing component; they cannot
;; join components. Identifying two whole clauses makes permanent duplicates.
;; Thus W placeholders plus C components require at least W+C-1 further steps.
;; This lower bound prunes generation only; current-state support and output
;; were already evaluated. Ground/atom clauses can only make it underestimate.
(fd-disconnected 2)
(fd-disconnected 3)
(fdgb-component-count 1 0 1)
(fdgb-component-count 2 0 2)
(fdgb-component-count 2 1 1)
(fdgb-component-count 3 0 3)
(fdgb-component-count 3 1 2)
(fdgb-component-count 3 2 1)
(fdgb-component-count 3 3 1)

(DEF fd-growth-budget-fn
  (,)
  (O
    (+ (exec (fd s016 connected-growth)
      (, (fd-flat-small) (DEF fd-connected-growth-fn $p $t))
      (O (+ (exec (fd s017 connected-growth) $p $t)))))
    (+ (exec (fd s020 budget-one)
      (, (fd-grow $d ($a)))
      (O (+ (fdgb $d ($a) size 1))
         (+ (fdgb $d ($a) clause (0 $a))))))
    (+ (exec (fd s020 budget-two)
      (, (fd-grow $d ($a $b)))
      (O (+ (fdgb $d ($a $b) size 2))
         (+ (fdgb $d ($a $b) clause (0 $a)))
         (+ (fdgb $d ($a $b) clause (1 $b))))))
    (+ (exec (fd s020 budget-three)
      (, (fd-grow $d ($a $b $c)))
      (O (+ (fdgb $d ($a $b $c) size 3))
         (+ (fdgb $d ($a $b $c) clause (0 $a)))
         (+ (fdgb $d ($a $b $c) clause (1 $b)))
         (+ (fdgb $d ($a $b $c) clause (2 $c))))))
    (+ (exec (fd s021 budget-vars)
      (, (fdgb $d $p clause ($i $clause)))
      (O (+ (fdgb $d $p whole ($i 0)))
         (pure (fdgb $d $p vars ($i $vars)) $vars
           (indexed_vars_in_expr (' $clause))))))
    (+ (exec (fd s022 budget-placeholders)
      (, (fdgb $d $p clause ($i (var $v))))
      (O (- (fdgb $d $p whole ($i 0)))
         (+ (fdgb $d $p whole ($i 1))))))
    (+ (exec (fd s023 budget-whole-one)
      (, (fdgb $d $p size 1) (fdgb $d $p whole (0 $a)))
      (O (+ (fdgb $d $p wholes $a)))))
    (+ (exec (fd s023 budget-whole-two)
      (, (fdgb $d $p size 2)
         (fdgb $d $p whole (0 $a)) (fdgb $d $p whole (1 $b)))
      (O (pure (fdgb $d $p wholes $n) $n
           (i64_to_string (sum_i64 (i64_from_string $a) (i64_from_string $b)))))))
    (+ (exec (fd s023 budget-whole-three)
      (, (fdgb $d $p size 3)
         (fdgb $d $p whole (0 $a)) (fdgb $d $p whole (1 $b))
         (fdgb $d $p whole (2 $c)))
      (O (pure (fdgb $d $p wholes $n) $n
           (i64_to_string (sum_i64
             (i64_from_string $a) (i64_from_string $b) (i64_from_string $c)))))))
    (+ (exec (fd s030 budget-ab)
      (, (fdgb $d $p vars (0 $a)) (fdgb $d $p vars (1 $b)))
      (O (pure (fdgb $d $p shared (0 1 $shared)) $shared
           (intersection-atom (' ($a $b)))))))
    (+ (exec (fd s030 budget-ac)
      (, (fdgb $d $p vars (0 $a)) (fdgb $d $p vars (2 $c)))
      (O (pure (fdgb $d $p shared (0 2 $shared)) $shared
           (intersection-atom (' ($a $c)))))))
    (+ (exec (fd s030 budget-bc)
      (, (fdgb $d $p vars (1 $b)) (fdgb $d $p vars (2 $c)))
      (O (pure (fdgb $d $p shared (1 2 $shared)) $shared
           (intersection-atom (' ($b $c)))))))
    (+ (exec (fd s031 budget-disjoint)
      (, (fdgb $d $p shared ($i $j ())))
      (O (- (fdgb $d $p shared ($i $j ())))
         (+ (fdgb $d $p edge ($i $j 0))))))
    (+ (exec (fd s032 budget-overlap)
      (, (fdgb $d $p shared ($i $j $shared)))
      (O (- (fdgb $d $p shared ($i $j $shared)))
         (+ (fdgb $d $p edge ($i $j 1))))))
    (+ (exec (fd s033 budget-edges-one)
      (, (fdgb $d $p size 1))
      (O (+ (fdgb $d $p edges 0)))))
    (+ (exec (fd s033 budget-edges-two)
      (, (fdgb $d $p size 2) (fdgb $d $p edge (0 1 $a)))
      (O (+ (fdgb $d $p edges $a)))))
    (+ (exec (fd s033 budget-edges-three)
      (, (fdgb $d $p size 3)
         (fdgb $d $p edge (0 1 $a)) (fdgb $d $p edge (0 2 $b))
         (fdgb $d $p edge (1 2 $c)))
      (O (pure (fdgb $d $p edges $n) $n
           (i64_to_string (sum_i64
             (i64_from_string $a) (i64_from_string $b) (i64_from_string $c)))))))
    (+ (exec (fd s040 budget-check)
      (, (fdgb $d $p size $k) (fdgb $d $p edges $edges)
         (fdgb $d $p wholes $whole) (fdgb-component-count $k $edges $components)
         (fd-config $k $support $cap))
      (O (pure (fdgb $d $p reachable $yes) $yes
           (ge_i64 (sub_i64 (i64_from_string $cap) (i64_from_string $d))
             (sum_i64 (i64_from_string $whole)
               (sub_i64 (i64_from_string $components) (i64_from_string 1)))))
         (pure (fdgb $d $p no-spare $tight) $tight
           (ge_i64
             (sum_i64 (i64_from_string $whole)
               (sub_i64 (i64_from_string $components) (i64_from_string 1)))
             (sub_i64 (i64_from_string $cap) (i64_from_string $d)))))))
    (+ (exec (fd s041 budget-prune)
      (, (fdgb $d $p reachable false))
      (O (- (fd-grow $d $p)))))
    (+ (exec (fd s042 budget-tight)
      (, (fd-grow $d $p) (fdgb $d $p no-spare true))
      (O (+ (fd-tight $d $p)))))
    (+ (exec (fd s119 budget-cleanup)
      (, (fdgb $d $p $stage $data))
      (O (- (fdgb $d $p $stage $data)))))))

;; Install these extra rules only for grounded, flat unary/binary input
;; with K <= 3. They reuse the small graph until its cleanup at s119.
(DEF fd-connected-growth-fn
  (,)
  (O
    ;; A constant on a shared variable can be introduced separately
    ;; at each position for exactly the same cost (m-1 merges plus one
    ;; binding versus m bindings). Keep the path with private bindings.
    (+ (exec (fd s031 shared-binding)
      (, (fdgb $d $p shared ($i $j ((var $v)))))
      (O (+ (fd-keep-variable $d $p $v)))))
    ;; On flat unary/binary relations, expose clauses and build a spanning
    ;; tree before specializing constants or adding redundant equalities.
    ;; Every connected answer has such an ordering at the same depth:
    ;; undoing a constant/equality can only increase support. Reuse the
    ;; tight-budget generator, which already emits just shapes and bridges.
    (+ (exec (fd s042 connect-first)
      (, (fd-grow $d $p) (fdgb $d $p size $k)
         (fdgb $d $p edges $edges) (fdgb-component-count $k $edges $c)
         (fd-disconnected $c))
      (O (+ (fd-tight $d $p)))))
    ;; With two remaining variables on flat data, every strict child
    ;; has at most one. Every eligible clause must retain that variable,
    ;; so its matching facts bound the entire child's support. Apply the
    ;; bound only to growth: the parent's join can exceed either count.
    (+ (exec (fd s111 last-variable-bound)
      (, (fdgb $d $p wholes 0) (fd-variable-list $d $p ($x $y))
         (fd-clause-vars $d $p $clause $vars)
         (fds-clause-support $clause $count) (fd-config $k $min $cap))
      (O (pure (fd-small-clause $d $p $low) $low
           (lt_i128 (i128_from_string $count) (i128_from_string $min))))))
    (+ (exec (fd s112 last-variable-prune)
      (, (fd-small-clause $d $p true) (fd-variable-list $d $p $vs))
      (O (- (fd-variable-list $d $p $vs)))))
    (+ (exec (fd s113 drop-bound)
      (, (fd-small-clause $d $p $low)) (O (- (fd-small-clause $d $p $low)))))
    ;; Leaves of a same-predicate star are interchangeable. K+1 distinct
    ;; variables excludes self loops. Bind only the first leaf: swapping
    ;; leaves gives the identical canonical child for every other choice.
    (+ (exec (fd s114 pair-subject)
      (, (fd-fresh $d (($r $x (var $a)) ($r $x (var $b))) 3))
      (O (+ (fd-keep-variable $d (($r $x (var $a)) ($r $x (var $b))) $b)))))
    (+ (exec (fd s114 pair-object)
      (, (fd-fresh $d (($r (var $a) $x) ($r (var $b) $x)) 3))
      (O (+ (fd-keep-variable $d (($r (var $a) $x) ($r (var $b) $x)) $b)))))
    (+ (exec (fd s114 triple-subject)
      (, (fd-fresh $d (($r $x (var $a)) ($r $x (var $b)) ($r $x (var $c))) 4))
      (O (+ (fd-keep-variable $d (($r $x (var $a)) ($r $x (var $b)) ($r $x (var $c))) $b))
         (+ (fd-keep-variable $d (($r $x (var $a)) ($r $x (var $b)) ($r $x (var $c))) $c)))))
    (+ (exec (fd s114 triple-object)
      (, (fd-fresh $d (($r (var $a) $x) ($r (var $b) $x) ($r (var $c) $x)) 4))
      (O (+ (fd-keep-variable $d (($r (var $a) $x) ($r (var $b) $x) ($r (var $c) $x)) $b))
         (+ (fd-keep-variable $d (($r (var $a) $x) ($r (var $b) $x) ($r (var $c) $x)) $c)))))
    ;; R(x,y), R(x,a), R(b,y): binding a or b leaves both witnesses
    ;; for the abstract middle clause. Skip these final bindings only.
    ;; Earlier levels may still merge x and y and change redundancy.
    (+ (exec (fd s114 disjoint-ends)
      (, (fdgb $d $p edge ($i $j 0)) (fd-fresh $d $p 4)
         (fd-config 3 $min $cap))
      (O (pure (fdgb $d $p terminal ($i $j $last)) $last
           (eq_i64 (sub_i64 (i64_from_string $cap) (i64_from_string $d))
             (i64_from_string 1))))))
    (+ (exec (fd s115 orient-ends)
      (, (fdgb $d $p terminal ($i $j true)))
      (O (+ (fdgb $d $p ends ($i $j))) (+ (fdgb $d $p ends ($j $i))))))
    (+ (exec (fd s116 abstract-middle)
      (, (fdgb $d $p ends ($i $j))
         (fdgb $d $p clause ($i ($r (var $x) (var $a))))
         (fdgb $d $p clause ($j ($r (var $b) (var $y))))
         (fdgb $d $p clause ($k ($r (var $x) (var $y)))))
      (O (+ (fd-keep-variable $d $p $a)) (+ (fd-keep-variable $d $p $b)))))
    (+ (exec (fd s174 private-only)
      (, (fd-keep-variable $d $p $v)
         (fd-occurrence $d $p $v $clause ((var $v))))
      (O (- (fd-occurrence $d $p $v $clause ((var $v)))))))
    (+ (exec (fd w000 drop-kept)
      (, (fd-keep-variable $d $p $v)) (O (- (fd-keep-variable $d $p $v)))))))

(DEF fd-generate-fn
  (, ((fd-canonical-batch u100) $canonical-p $canonical-t)
     (DEF fd-growth-budget-fn $budget-p $budget-t))
  (O
    ;; Install the generation workers once per frontier. Installing the same
    ;; rules for every candidate repeats setup writes without adding work.
    ;; The only entry to child construction is guarded by d < required depth.
    (+ (exec (fd s002 install-ord)
      (, (DEF fd-ordsym-fn $p $t))
      (O (+ (exec (fd s003 ord-workers) $p $t)))))
    (+ (exec (fd s010 collect-grow)
      (, (fd-can-grow $d $candidate true))
      (O (+ (fd-grow $d $candidate)))))
    (+ (exec (fd s015 budget) $budget-p $budget-t))
    ;; With at most three clauses every pair of distinct components
    ;; includes a singleton. Mark those clauses before dropping the graph.
    (+ (exec (fd s043 singleton-candidates)
      (, (fd-tight $d $p) (fdgb $d $p clause ($i $clause)))
      (O (+ (fdgb $d $p isolated $i)))))
    (+ (exec (fd s044 remove-linked)
      (, (fdgb $d $p edge ($i $j 1)))
      (O (- (fdgb $d $p isolated $i)) (- (fdgb $d $p isolated $j)))))
    (+ (exec (fd s045 singleton-components)
      (, (fdgb $d $p isolated $i) (fdgb $d $p clause ($i $clause)))
      (O (+ (fd-isolated $d $p $clause)))))
    ;; Reuse the budget graph before its s119 cleanup. Its clause index
    ;; links each clause to the variables already extracted at s021.
    (+ (exec (fd s050 reuse-clause-vars)
      (, (fd-grow $d $p) (fdgb $d $p clause ($i $c)) (fdgb $d $p vars ($i $vs)))
      (O (+ (fd-clause-vars $d $p $c $vs)))))
    (+ (exec (fd s100 variables)
      (, (fd-grow $cd $p))
      (O (pure (fd-variable-list $cd $p $vars) $vars
           (indexed_vars_in_expr (' $p))))))
    (+ (exec (fd s110 variable-count)
      (, (fd-variable-list $cd $p $vars))
      (O (pure (fd-fresh $cd $p $fresh) $fresh (size-atom (' $vars))))))
    (+ (exec (fd s120 unpack-vars)
      (, (DEF fd-unpack-vars-fn $p $t))
      (O (+ (exec (fd s125 unpack-vars) $p $t)))))
    ;; Derive domains from actual matches of clauses containing each variable.
    ;; Converting clause and selected marker together preserves native identity.
    ;; Taking the union across clauses is a safe superset of the joint domain;
    ;; exact support at the next level removes incompatible combinations.
    (+ (exec (fd s160 variable-occurrences)
      (, (fd-variable $cd $p $v) (fd-clause-vars $cd $p $clause $vars))
      (O (pure (fd-occurrence $cd $p $v $clause $shared) $shared
           (intersection-atom (' (((var $v)) $vars)))))))
    ;; At a tight depth, identifying variables must connect two components.
    ;; Exactly one endpoint occurs in an isolated clause. Orient both ways
    ;; so the same numeric tie breaker works as in the unrestricted path.
    (+ (exec (fd s161 bridge-pairs)
      (, (fd-isolated $cd $p $clause)
         (fd-occurrence $cd $p $v $clause ((var $v)))
         (fd-occurrence $cd $p $w $clause ()))
      (O (pure (fd-pair-cand $cd $p $v $w $less) $less
           (lt_i64 (i64_from_string $v) (i64_from_string $w)))
         (pure (fd-pair-cand $cd $p $w $v $less) $less
           (lt_i64 (i64_from_string $w) (i64_from_string $v))))))
    (+ (exec (fd s162 drop-isolated)
      (, (fd-isolated $cd $p $clause)) (O (- (fd-isolated $cd $p $clause)))))
    (+ (exec (fd s162 skip-unrestricted-pairs)
      (, (fd-tight $cd $p) (fd-variable $cd $p $v))
      (O (- (fd-variable $cd $p $v)))))
    (+ (exec (fd s162 whole-clause-shapes)
      (, (fd-occurrence $cd $p $v (var $v) ((var $v))))
      (O (- (fd-occurrence $cd $p $v (var $v) ((var $v))))
         (+ (fd-wc-cand $cd $p $v))
         (+ (fd-wc-saved $cd $p $v)))))
    (+ (exec (fd s173 whole-clause-arities)
      (, (fd-whole-clause $cd $p $v) (fd-data-arity $arity))
      (O (+ (fd-observed-arity $cd $p $v $arity)))))
    (+ (exec (fd s173 whole-clause-heads)
      (, (fd-whole-clause $cd $p $v) (fd-data-ground-shape $head $args))
      (O (+ (fd-ground-shape $cd $p $v $head $args)))))
    (+ (exec (fd s174 whole-clause-cleanup)
      (, (fd-whole-clause $cd $p $v))
      (O (- (fd-whole-clause $cd $p $v)))))
    ;; At the lower-bound ceiling every remaining step must expose a whole
    ;; clause or connect components. Ground values and non-whole shapes can do
    ;; neither, so querying their domains would only construct doomed children.
    ;; Whole-slot schemas already include every shape of a top-level FACT; a
    ;; nested-only extra shape cannot support that whole slot in the dataset.
    (+ (exec (fd s174 tight-domains)
      (, (fd-tight $cd $p) (fd-occurrence $cd $p $v $clause $shared))
      (O (- (fd-occurrence $cd $p $v $clause $shared)))))
    (+ (exec (fd s175 domain-template)
      (, (fd-occurrence $cd $p $v $clause ((var $v))))
      (O (pure (fd-domain-query $cd $p $v $q) $q
           (indices_to_vars (' ($clause (var $v))))))))
    (+ (exec (fd s180 domain-query)
      (, (fd-domain-query $cd $p $v ($clause $value)))
      (O (+ (exec (fd s185 observe-values)
           (, (FACT $clause)) (O (+ (fd-observed $cd $p $v $value))))))))
    (+ (exec (fd s200 value-options)
      (, (fd-observed $cd $p $v $value))
      (O (+ (fd-value-option $cd $p $v $value)))))
    (+ (exec (fd s210 avoid-ground-clause)
      (, (fd-value-option $cd $p $v $value) (fd-clause-vars $cd $p $clause ((var $v))))
      (O (- (fd-value-option $cd $p $v $value)))))
    (+ (exec (fd s220 value-replacements)
      (, (fd-value-option $cd $p $v $value))
      (O (- (fd-value-option $cd $p $v $value))
         (+ (fd-specialize ($cd $p $v $value) $p $v $value)))))
    (+ (exec (fd s225 expression-values)
      (, (fd-observed $cd $p $v $value))
      (O (pure (fd-observed-type $cd $p $v $value $exp) $exp
           (i8_to_string (is_exp (' $value)))))))
    (+ (exec (fd s226 observed-arities)
      (, (fd-predicate-mode true) (fd-observed-type $cd $p $v $value 1))
      (O (pure (fd-observed-arity $cd $p $v $arity) $arity
           (size-atom (' $value))))))
    (+ (exec (fd s230 request-shapes)
      (, (fd-predicate-mode true)
         (fd-fresh $cd $p $fresh) (fd-observed-arity $cd $p $v $arity))
      (O (+ (fd-shape ($fresh $arity) $fresh $arity)))))
    ;; Grounded mode exposes an observed head and fresh argument slots together.
    ;; Every expression position uses this path, including nested terms. A head
    ;; can itself be a ground expression; it is kept intact. Empty expressions
    ;; have no head and remain available through ordinary value binding.
    (+ (exec (fd s226 ground-head-sources)
      (, (fd-predicate-mode false) (fd-observed-type $cd $p $v $value 1))
      (O (+ (fd-head-source $cd $p $v $value)))))
    (+ (exec (fd s227 ground-head-empty)
      (, (fd-head-source $cd $p $v ()))
      (O (- (fd-head-source $cd $p $v ())))))
    (+ (exec (fd s228 ground-heads)
      (, (fd-head-source $cd $p $v $value))
      (O (- (fd-head-source $cd $p $v $value))
         (pure (fd-observed-head $cd $p $v $value $head) $head
           (car-atom (' $value)))
         (pure (fd-head-arity $cd $p $v $value $arity) $arity
           (size-atom (' $value))))))
    (+ (exec (fd s229 ground-shape-options)
      (, (fd-observed-head $cd $p $v $value $head)
         (fd-head-arity $cd $p $v $value $arity))
      (O (- (fd-observed-head $cd $p $v $value $head))
         (- (fd-head-arity $cd $p $v $value $arity))
         (pure (fd-ground-shape $cd $p $v $head $args) $args
           (i64_to_string (sub_i64
             (i64_from_string $arity) (i64_from_string 1)))))))
    (+ (exec (fd s230 request-ground-arguments)
      (, (fd-fresh $cd $p $fresh) (fd-ground-shape $cd $p $v $head $args))
      (O (+ (fd-shape ($fresh $args) $fresh $args)))))
    (+ (exec (fd s240 variable-pairs)
      (, (fd-variable $cd $p $v) (fd-variable $cd $p $w))
      (O (pure (fd-pair-cand $cd $p $v $w $less) $less
           (lt_i64 (i64_from_string $v) (i64_from_string $w))))))
    (+ (exec (fd s250 identify-variables)
      (, (fd-pair $cd $p $v $w true))
      (O (+ (fd-specialize ($cd $p $w (var $v)) $p $w (var $v))))))
    (+ (exec (fd s500 terms-start)
      (, (DEF fd-terms-fn $p $t))
      (O (+ (exec (fd s510 terms) $p $t)))))
    (+ (exec (fd u000 shape-replacements)
      (, (fd-predicate-mode true)
         (fd-observed-arity $cd $p $v $arity) (fd-fresh $cd $p $fresh)
         (fd-shaped ($fresh $arity) $shape))
      (O (+ (fd-specialize ($cd $p $v $shape) $p $v $shape)))))
    (+ (exec (fd u000 ground-shapes)
      (, (fd-ground-shape $cd $p $v $head $args) (fd-fresh $cd $p $fresh)
         (fd-shaped ($fresh $args) $tail))
      (O (pure (fd-ground-shaped $cd $p $v $shape) $shape
           (append (' (($head) $tail)))))))
    (+ (exec (fd u001 ground-shape-replacements)
      (, (fd-ground-shaped $cd $p $v $shape))
      (O (- (fd-ground-shaped $cd $p $v $shape))
         (+ (fd-specialize ($cd $p $v $shape) $p $v $shape)))))
    (+ (exec (fd u010 shape-terms)
      (, (DEF fd-terms-fn $p $t))
      (O (+ (exec (fd s510 terms) $p $t)))))
    ;; Equality is invariant under permutation and consistent renaming.
    ;; Reject duplicate clauses before generating canonical permutations.
    (+ (exec (fd u090 reject-duplicate-pair)
      (, (fd-replaced $id ($a $a))) (O (- (fd-replaced $id ($a $a))))))
    (+ (exec (fd u090 reject-duplicate-triple-ab)
      (, (fd-replaced $id ($a $a $b))) (O (- (fd-replaced $id ($a $a $b))))))
    (+ (exec (fd u090 reject-duplicate-triple-ac)
      (, (fd-replaced $id ($a $b $a))) (O (- (fd-replaced $id ($a $b $a))))))
    (+ (exec (fd u090 reject-duplicate-triple-bc)
      (, (fd-replaced $id ($a $b $b))) (O (- (fd-replaced $id ($a $b $b))))))
    (+ (exec (fd u100 a010)
      (, (fd-replaced ($cd $p $v $value) $child))
      (O (- (fd-replaced ($cd $p $v $value) $child))
         (+ (fd-canonicalize (child $cd $child) $child)))))
    (+ (exec (fd u100 a020) $canonical-p $canonical-t))
    ;; Specialization returns indices in first-occurrence order. The
    ;; identity permutation already has its normalized representation.
    (+ (exec (fd u100 c025)
      (, (fdc-order (child $cd $child) 0 $child))
      (O (- (fdc-order (child $cd $child) 0 $child))
         (+ (fdc-normalized (child $cd $child) 0 $child)))))
    (+ (exec (fd u100 z000)
      (, (fd-canonical (child $cd $child) $canonical))
      (O (- (fd-canonical (child $cd $child) $canonical))
         (+ (fd-child $cd $canonical)))))
    (+ (exec (fd u120 schedule-children)
      (, (fd-child $cd $child))
      (O (- (fd-child $cd $child))
         (pure (fd-work $next $child) $next
           (i64_to_string (sum_i64 (i64_from_string $cd) (i64_from_string 1)))))))
    (+ (exec (fd w000 drop-generation)
      (, (fd-grow $cd $p)) (O (- (fd-grow $cd $p)))))
    (+ (exec (fd w005 drop-tight-budget)
      (, (fd-tight $cd $p)) (O (- (fd-tight $cd $p)))))
    (+ (exec (fd w010 drop-vars)
      (, (fd-variable $cd $p $v)) (O (- (fd-variable $cd $p $v)))))
    (+ (exec (fd w020 drop-fresh)
      (, (fd-fresh $cd $p $v)) (O (- (fd-fresh $cd $p $v)))))
    (+ (exec (fd w030 drop-clause-vars)
      (, (fd-clause-vars $cd $p $c $vs)) (O (- (fd-clause-vars $cd $p $c $vs)))))
    (+ (exec (fd w040 drop-pairs)
      (, (fd-pair $cd $p $v $w $flag)) (O (- (fd-pair $cd $p $v $w $flag)))))
    (+ (exec (fd w050 drop-observed)
      (, (fd-observed $cd $p $v $value)) (O (- (fd-observed $cd $p $v $value)))))
    (+ (exec (fd w060 drop-observed-types)
      (, (fd-observed-type $cd $p $v $value $exp)) (O (- (fd-observed-type $cd $p $v $value $exp)))))
    (+ (exec (fd w070 drop-observed-arities)
      (, (fd-observed-arity $cd $p $v $arity)) (O (- (fd-observed-arity $cd $p $v $arity)))))
    (+ (exec (fd w075 drop-ground-shapes)
      (, (fd-ground-shape $cd $p $v $head $args))
      (O (- (fd-ground-shape $cd $p $v $head $args)))))
    (+ (exec (fd w080 drop-occurrences)
      (, (fd-occurrence $cd $p $v $c $shared)) (O (- (fd-occurrence $cd $p $v $c $shared)))))
    (+ (exec (fd w090 drop-domain-queries)
      (, (fd-domain-query $cd $p $v $q)) (O (- (fd-domain-query $cd $p $v $q)))))))

(DEF fd-unpack-vars-fn
  (, (fd-variable-list $d $p $vars))
  (O
    (+ (exec (fd s126 vars-empty)
      (, (fd-variable-list $cd $cp ())) (O (- (fd-variable-list $cd $cp ())))))
    (+ (exec (fd s127 vars-split)
      (, (fd-variable-list $cd $cp $vs) (DEF fd-unpack-vars-fn $a $b))
      (O (- (fd-variable-list $cd $cp $vs))
         (pure (fd-variable-head $cd $cp $v) $v (car-atom (' $vs)))
         (pure (fd-variable-list $cd $cp $rest) $rest (cdr-atom (' $vs)))
         (+ (exec (fd s125 vars-again) $a $b)))))
    (+ (exec (fd s129 vars-record)
      (, (fd-variable-head $cd $cp (var $v)))
      (O (- (fd-variable-head $cd $cp (var $v))) (+ (fd-variable $cd $cp $v)))))))

;; Walk arbitrary-arity clause arguments to detect any bound constant argument.
(DEF fd-arg-walk-fn
  (, (fd-arg-list $cd $p $args))
  (O
    (+ (exec (fd s235 arg-empty)
      (, (fd-arg-list $d $q ())) (O (- (fd-arg-list $d $q ())))))
    ;; Avoid recursively splitting the common one- and two-argument tails.
    (+ (exec (fd s235 arg-one)
      (, (fd-arg-list $d $q ($x)))
      (O (- (fd-arg-list $d $q ($x))) (+ (fd-chk-arg $d $q $x)))))
    (+ (exec (fd s235 arg-two)
      (, (fd-arg-list $d $q ($x $y)))
      (O (- (fd-arg-list $d $q ($x $y)))
         (+ (fd-chk-arg $d $q $x)) (+ (fd-chk-arg $d $q $y)))))
    (+ (exec (fd s236 arg-split)
      (, (fd-arg-list $d $q $list) (DEF fd-arg-walk-fn $wp $wt))
      (O (- (fd-arg-list $d $q $list))
         (pure (fd-chk-arg $d $q $arg) $arg (car-atom (' $list)))
         (pure (fd-arg-list $d $q $rest) $rest (cdr-atom (' $list)))
         (+ (exec (fd s234 arg-again) $wp $wt)))))))

;; Canonical specialization ordering for flat datasets (fd-flat-data true):
;; 1) Expand only the single lowest-index unshared whole-clause placeholder first.
;; 2) After any clause has a bound constant argument (any arity), skip variable merges.
;; Non-flat datasets and standalone unit tests without fd-flat-data fall back cleanly.
(DEF fd-ordsym-fn
  (,)
  (O
    (+ (exec (fd s163 wc-default-all)
      (, (fd-wc-cand $cd $p $v))
      (O (+ (fd-wc-all $cd $p)))))
    (+ (exec (fd s163 wc-mark-shared)
      (, (fd-wc-cand $cd $p $v) (fd-occurrence $cd $p $v $clause ((var $v))))
      (O (+ (fd-wc-shared $cd $p)))))
    (+ (exec (fd s164 wc-clear-if-flat)
      (, (fd-flat-data true) (fd-wc-all $cd $p))
      (O (- (fd-wc-all $cd $p)))))
    (+ (exec (fd s165 wc-restore-shared)
      (, (fd-wc-shared $cd $p))
      (O (- (fd-wc-shared $cd $p)) (+ (fd-wc-all $cd $p)))))
    (+ (exec (fd s166 wc-promote-all)
      (, (fd-wc-all $cd $p) (fd-wc-cand $cd $p $v))
      (O (- (fd-wc-cand $cd $p $v)) (+ (fd-whole-clause $cd $p $v)))))
    (+ (exec (fd s166 wc-drop-all-flag)
      (, (fd-wc-all $cd $p))
      (O (- (fd-wc-all $cd $p)))))
    (+ (exec (fd s167 wc-not-first)
      (, (fd-wc-cand $cd $p $v) (fd-wc-cand $cd $p $w))
      (O (pure (fd-wc-gt $cd $p $w $gt) $gt
           (lt_i64 (i64_from_string $v) (i64_from_string $w))))))
    (+ (exec (fd s168 wc-drop-later)
      (, (fd-wc-cand $cd $p $w) (fd-wc-gt $cd $p $w true))
      (O (- (fd-wc-cand $cd $p $w)))))
    (+ (exec (fd s169 wc-keep-first)
      (, (fd-wc-cand $cd $p $v))
      (O (- (fd-wc-cand $cd $p $v))
         (+ (fd-whole-clause $cd $p $v))
         (+ (fd-has-wc $cd $p)))))
    ;; Restore whole-clause occurrences when canonical whole-clause ordering is
    ;; inactive (nested data, shared whole-clause var, or standalone tests) so
    ;; fixed-depth-wide's s171 bridge generation sees the exact same occurrences
    ;; as main before s172 removes them.
    (+ (exec (fd s16a wc-drop-saved)
      (, (fd-has-wc $cd $p) (fd-wc-saved $cd $p $v))
      (O (- (fd-wc-saved $cd $p $v)))))
    (+ (exec (fd s16b wc-restore-occ)
      (, (fd-wc-saved $cd $p $v))
      (O (- (fd-wc-saved $cd $p $v))
         (+ (fd-occurrence $cd $p $v (var $v) ((var $v)))))))
    (+ (exec (fd s170 wc-block-other)
      (, (fd-has-wc $cd $p) (fd-occurrence $cd $p $v $clause $shared))
      (O (- (fd-occurrence $cd $p $v $clause $shared)))))
    (+ (exec (fd s170 wc-block-pair)
      (, (fd-has-wc $cd $p) (fd-pair-cand $cd $p $v $w $flag))
      (O (- (fd-pair-cand $cd $p $v $w $flag)))))
    (+ (exec (fd s170 wc-block-vars)
      (, (fd-has-wc $cd $p) (fd-variable $cd $p $v))
      (O (- (fd-variable $cd $p $v)))))
    (+ (exec (fd s172 drop-wc-occ)
      (, (fd-occurrence $cd $p $v (var $v) ((var $v))))
      (O (- (fd-occurrence $cd $p $v (var $v) ((var $v)))))))
    (+ (exec (fd s231 arg-exp)
      (, (fd-flat-data true) (fd-clause-vars $cd $p $clause $vars))
      (O (pure (fd-arg-exp $cd $p $clause $e) $e
           (i8_to_string (is_exp (' $clause)))))))
    (+ (exec (fd s232 arg-drop-empty)
      (, (fd-arg-exp $cd $p () 1))
      (O (- (fd-arg-exp $cd $p () 1)))))
    (+ (exec (fd s233 arg-start)
      (, (fd-arg-exp $cd $p $clause 1) (DEF fd-arg-walk-fn $wp $wt))
      (O (- (fd-arg-exp $cd $p $clause 1))
         (pure (fd-arg-list $cd $p $rest) $rest (cdr-atom (' $clause)))
         (+ (exec (fd s234 arg-again) $wp $wt)))))
    (+ (exec (fd s237 drop-var-arg)
      (, (fd-chk-arg $cd $p (var $x)))
      (O (- (fd-chk-arg $cd $p (var $x))))))
    (+ (exec (fd s238 mark-bound-arg)
      (, (fd-chk-arg $cd $p $arg))
      (O (- (fd-chk-arg $cd $p $arg))
         (+ (fd-has-bound $cd $p)))))
    (+ (exec (fd s241 block-bound-pairs)
      (, (fd-has-bound $cd $p) (fd-pair-cand $cd $p $v $w $flag))
      (O (- (fd-pair-cand $cd $p $v $w $flag)))))
    (+ (exec (fd s242 promote-pairs)
      (, (fd-pair-cand $cd $p $v $w true))
      (O (+ (fd-pair $cd $p $v $w true)))))
    (+ (exec (fd w095 drop-wc-gt) (, (fd-wc-gt $a $b $c $d)) (O (- (fd-wc-gt $a $b $c $d)))))
    (+ (exec (fd w095 drop-wc-saved) (, (fd-wc-saved $a $b $c)) (O (- (fd-wc-saved $a $b $c)))))
    (+ (exec (fd w095 drop-has-wc) (, (fd-has-wc $a $b)) (O (- (fd-has-wc $a $b)))))
    (+ (exec (fd w095 drop-pair-cand) (, (fd-pair-cand $a $b $c $d $e)) (O (- (fd-pair-cand $a $b $c $d $e)))))
    (+ (exec (fd w095 drop-arg-exp) (, (fd-arg-exp $a $b $c $d)) (O (- (fd-arg-exp $a $b $c $d)))))
    (+ (exec (fd w095 drop-has-bound) (, (fd-has-bound $a $b)) (O (- (fd-has-bound $a $b)))))))
