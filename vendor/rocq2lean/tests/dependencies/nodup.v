From Stdlib Require Import List.

(* NoDup is an imported inductive, not a local declaration. *)
Definition unique (xs : list nat) : Prop := NoDup xs.
