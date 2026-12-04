From Stdlib Require Import List.

Definition sum_left (xs : list nat) : nat :=
  fold_left Nat.add xs 0.

Definition sum_right (xs : list nat) : nat :=
  fold_right Nat.add 0 xs.

Definition reverse_list (xs : list nat) : list nat := rev xs.
Definition join_lists (xs : list (list nat)) : list nat := concat xs.
Definition increment_all (xs : list nat) : list nat := map S xs.

Lemma sum_left_empty : sum_left nil = 0.
Proof. reflexivity. Qed.
