Section PairEqualityDecision.
  Context (Entity Comp : Type).
  Context (Entity_eq_dec : forall (x y : Entity), {x = y} + {x <> y}).
  Context (Comp_eq_dec : forall (x y : Comp), {x = y} + {x <> y}).

  Definition Cell : Type := (Entity * Comp)%type.

  Definition cell_eq_dec : forall (x y : Cell), {x = y} + {x <> y}.
  Proof.
    intros [e1 c1] [e2 c2].
    destruct (Entity_eq_dec e1 e2) as [He|Hne].
    - subst. destruct (Comp_eq_dec c1 c2) as [Hc|Hnc].
      + subst. left; reflexivity.
      + right; intros H; inversion H; auto.
    - right; intros H; inversion H; auto.
  Defined.
End PairEqualityDecision.
