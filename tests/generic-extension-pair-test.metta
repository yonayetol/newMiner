;; Equal operands must remain an ordered pair; union-atom drops one of them.
(extension-pair ((R (var 0) (var 1))) ((R (var 0) (var 1))))
(exec 0 (, (extension-pair $left $right))
  (O (pure (bound-extensions $out) $out
       (connected_indexed_extensions (' ($left $right))))))
(exec 1 (,)
  (O (pure (literal-extensions $out) $out
       (connected_indexed_extensions
         (' (((R (var 0) (var 1))) ((R (var 0) (var 1)))))))))
