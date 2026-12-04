From Stdlib Require Import List.

Definition is_member (A : Type) (x : A) (xs : list A) : Prop :=
  In x xs.

Definition member_head (A : Type) (x : A) (xs : list A) :
  is_member A x (x :: xs).
Proof. simpl. left. reflexivity. Defined.
