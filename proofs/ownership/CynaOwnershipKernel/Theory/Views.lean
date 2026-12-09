import CynaOwnershipKernel.Theory.Construction

namespace Cyna.Theory

/-- Every recorded view points at a full static place. -/
def ViewSafe (state : Static) : Prop :=
  ∀ identity source, state.views identity = some source → state.slots source = .full

theorem ViewSafe.empty (context : Context) : ViewSafe emptyStatic := by
  intro identity source live
  simp [emptyStatic] at live

theorem invalidate_keeps_recorded {state : Static} {runtime : Runtime}
    (related : Related state runtime) (place : Place) (loans : NoLoans state place)
    (identity : AliasId) (source : Place) (view : state.views identity = some source) :
    (invalidate runtime place).views identity = some source := by
  have recorded := related.views identity
  rw [view] at recorded
  exact invalidate_views_some runtime place identity source recorded
    (loans.2 identity source view)

theorem view_safe_setView {state : Static} (safe : ViewSafe state) (identity : AliasId)
    (source : Place) (full : state.slots source = .full) :
    ViewSafe (setView state identity source) := by
  intro other viewSource live
  by_cases same : other = identity
  · subst other
    have applied : some source = some viewSource := by
      simpa [setView] using live
    have equal := Option.some.inj applied
    rw [← equal]
    exact full
  · have old : state.views other = some viewSource := by
      simpa [setView, same] using live
    have slot := safe other viewSource old
    simpa [setView, same] using slot

theorem view_safe_retireView (state : Static) (identity : AliasId) (safe : ViewSafe state) :
    ViewSafe (retireView state identity) := by
  intro other viewSource live
  by_cases same : other = identity
  · subst other
    have applied : (retireView state identity).views identity = none := by simp [retireView]
    rw [applied] at live
    cases live
  · have old : state.views other = some viewSource := by
      simpa [retireView, same] using live
    have slot := safe other viewSource old
    simpa [retireView, same] using slot

/-- Static admission excludes every recorded view from overlapping the mutated
place. -/
theorem view_disjoint {state : Static} (place : Place) (loans : NoLoans state place)
    (identity : AliasId) (source : Place) (view : state.views identity = some source) :
    ¬ Overlaps source place := by
  intro overlap
  exact loans.2 identity source view ⟨overlap.1.symm, overlap.2.symm⟩

theorem view_safe_slot_change {state : Static} (safe : ViewSafe state) (place : Place)
    (value : Status) (loans : NoLoans state place) :
    ViewSafe (setStatus state place value) := by
  intro identity source live
  have slot := safe identity source live
  have different : source ≠ place := by
    intro same
    subst same
    exact loans.2 identity source live ⟨rfl, Or.inl (Prefix.refl source.path)⟩
  simp [setStatus, different]
  exact slot

/-- Accepted transitions preserve live-view validity. -/
theorem typed_view_safe {context : Context} {before after : Static} {instruction : Instruction}
    (typed : Typed context before instruction after) (safe : ViewSafe before) :
    ViewSafe after := by
  cases typed with
  | allocate shape vacant loans =>
      exact view_safe_slot_change safe _ _ loans
  | empty shape vacant loans =>
      exact view_safe_slot_change safe _ _ loans
  | fill shape vacant loans =>
      exact view_safe_slot_change safe _ _ loans
  | move sourceShape destinationShape root leaf available vacant distinct sourceLoans destinationLoans =>
      exact view_safe_slot_change (view_safe_slot_change safe _ _ sourceLoans) _ _ destinationLoans
  | take sourceShape destinationShape leaf available vacant distinct sourceLoans destinationLoans writable =>
      exact view_safe_slot_change (view_safe_slot_change safe _ _ sourceLoans) _ _ destinationLoans
  | componentMove sourceShape destinationShape vacant distinct sourceLoans destinationLoans =>
      exact view_safe_slot_change (view_safe_slot_change safe _ _ sourceLoans) _ _ destinationLoans
  | drop shape leaf available loans => exact view_safe_slot_change safe _ _ loans
  | cleanupComponent shape loans => exact view_safe_slot_change safe _ _ loans
  | borrow shape full fresh placeFresh permission => exact safe
  | reborrow active fresh placeFresh permission => exact safe
  | write active writable loans => exact safe
  | retire active => exact safe
  | read active => exact safe
  | view fresh carrier shape full => exact view_safe_setView safe _ _ full
  | readView active full => exact safe
  | retireView active => exact view_safe_retireView _ _ safe
  | readPlace shape full => exact safe
  | writePlace shape writable full loans => exact safe

theorem accepted_view_safe {context : Context} {before after : Static} {instructions : List Instruction}
    (accepted : Accepted context before instructions after) (safe : ViewSafe before) :
    ViewSafe after := by
  induction accepted with
  | done => exact safe
  | cons typed remainder hypothesis => exact hypothesis (typed_view_safe typed safe)

end Cyna.Theory
