From Stdlib Require Import List.

Record unicode_world := mkWorld { σ : nat; entries : list nat }.

Definition replace_store (w : unicode_world) (v : nat) : unicode_world :=
  mkWorld v (entries w).

Definition read_store (w : unicode_world) : nat := σ w.

Lemma replace_store_correct (w : unicode_world) (v : nat) :
  read_store (replace_store w v) = v.
Proof. reflexivity. Qed.
