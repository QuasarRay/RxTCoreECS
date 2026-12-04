Definition order_prop (a b : nat) : Prop := le a b.

Definition order_refl (a : nat) : order_prop a a :=
  le_n a.
