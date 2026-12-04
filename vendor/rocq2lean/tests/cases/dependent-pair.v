From Stdlib Require Import List.

Definition pair_self_eq (A B : Type) (p : A * B) : p = p :=
  match p as q return q = q with
  | (a, b) => eq_refl
  end.

Definition pair_elim_left (A B : Type) (p : A * B) : A :=
  match p with
  | (a, _) => a
  end.

Lemma pair_elim_left_ok (A B : Type) (a : A) (b : B) :
  pair_elim_left A B (a,b) = a.
Proof. reflexivity. Qed.
