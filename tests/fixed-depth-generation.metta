;; Exercise one generation frontier directly. The first parent shares a
;; variable between a whole clause and a nested position. Removing the whole
;; clause scan must preserve the nested occurrence's additional shapes.
;; Leave ample budget so this isolates generation from depth-budget pruning.
(fd-config 3 1 99)
(fd-can-grow 0 ((var 0) (Wrap (var 0))) true)
(fd-can-grow 0 ((var 0) (var 1) (R (var 2) (var 3))) true)

(exec (fd a040 data-shapes)
  (, (DEF fd-data-shapes-fn $p $t))
  (O (+ (exec (fd a041 data-shapes) $p $t))))
(exec (fd s000 generate)
  (, (DEF fd-generate-fn $p $t))
  (O (+ (exec (fd s001 generate) $p $t))))

;; Inspect actual emitted domain requests before their execution and cleanup.
;; Normalize native variables so that ($x $x) has a stable test representation.
(exec (fd s177 inspect-domains)
  (, (fd-domain-query $d $p $v $q))
  (O (pure (generation-domain $d $p $v $indexed) $indexed
       (vars_to_indices (' $q)))))

;; Values from Wrap still need to be observed, including the arity-5 term.
(exec (fd s190 inspect-observations)
  (, (fd-observed $d $p $v $value))
  (O (+ (generation-observation $d $p $v $value))))
