% Runs the original MeTTa filter through PeTTa. No filtering is reimplemented.
% Usage (from workspace): swipl -q -s newminer/scripts/audit-petta-filters.pl -- INPUT OUTPUT.jsonl LIMIT --silent
% LIMIT=0 means all records. Uses first result: exhaustive backtracking through
% the old base-case/recursive definitions does not terminate in this runtime.
:- prolog_load_context(directory, Here),
   directory_file_path(Here, '../../PeTTa/src/metta.pl', Runtime),
   ensure_loaded(Runtime),
   directory_file_path(Here, '../../old_pattern_miner_which_we_are_now_porting/hyperon-miner/experiments/utils', Sources),
   assertz(audit_sources(Sources)).
:- use_module(library(time)).
:- use_module(library(http/json)).
:- use_module(library(assoc)).

load_filters :-
    audit_sources(Base),
    forall(member(Rel, ['common-utils.metta', 'index_to_var.metta',
                       'surp-utils/blk-abstractness.metta', 'remove_useless_clauses.metta']),
           (directory_file_path(Base, Rel, Path), load_metta_file(Path, _))).

% Input adapter only: (var N) becomes one shared PeTTa variable per N.
native_vars([var, N], A0, A, V) :- integer(N), !,
    (get_assoc(N, A0, V) -> A=A0 ; put_assoc(N, A0, V, A)).
native_vars([], A, A, []) :- !.
native_vars([H|T], A0, A, [RH|RT]) :- !,
    native_vars(H, A0, A1, RH), native_vars(T, A1, A, RT).
native_vars(X, A, A, X).

% Serialize returned variables without relying on Prolog's variable names.
indexed_vars('$VAR'(N), [var, N]) :- !.
indexed_vars([], []) :- !.
indexed_vars([H|T], [RH|RT]) :- !, indexed_vars(H, RH), indexed_vars(T, RT).
indexed_vars(X, X).

filter_one(P, Status, Out, Mutated) :-
    copy_term(P, Before),
    catch((call_with_time_limit(10, once(remove_useless_clauses(P, R)))
           -> (P =@= Before -> Mutated=false ; Mutated=true),
              (is_list(R) -> length(P, N), length(R, M),
                  (R =@= Before -> Status=kept
                   ; M < N -> Status=reduced
                   ; Status=changed_same_or_larger_size),
                  copy_term(R, Copy), numbervars(Copy, 0, _),
                  indexed_vars(Copy, Indexed), swrite(Indexed, Out)
               ; Status=invalid_result, term_string(R, Out))
           ; Status=no_result, Out="", Mutated=false),
          E, (Status=error, term_string(E, Out), Mutated=false)).

run_lines(In, Out, Limit, N) :-
    (Limit > 0, N >= Limit -> true
     ; read_line_to_string(In, Line),
       (Line == end_of_file -> true
        ; sread(Line, Parsed), Parsed=['expanded-conjunct', K, Indexed, Support],
          empty_assoc(A), native_vars(Indexed, A, _, P),
          filter_one(P, Status, Result, Mutated),
          I is N+1,
          json_write_dict(Out, _{line:I, size:K, support:Support,
              status:Status, input_mutated:Mutated, result:Result}, [width(0)]), nl(Out),
          (0 is I mod 1000 -> format('processed ~d~n', [I]), flush_output, flush_output(Out) ; true),
          run_lines(In, Out, Limit, I))).

main :-
    current_prolog_flag(argv, [Input, Output, LimitAtom|_]),
    atom_number(LimitAtom, Limit), load_filters,
    get_time(Start),
    setup_call_cleanup(open(Input, read, In),
      setup_call_cleanup(open(Output, write, Out), run_lines(In, Out, Limit, 0), close(Out)), close(In)),
    get_time(End), Seconds is End-Start, format('elapsed_seconds ~3f~n', [Seconds]), halt.
:- initialization(main, main).
