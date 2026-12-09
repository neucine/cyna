import CynaOwnershipKernel.Theory.Guarantees

/-!
# A concrete accepted program

This module shows that the abstract preconditions in the core theory are
satisfied by a real program.  It checks acceptance for allocation, a writable
borrow, an alias-carrier write, retiring the alias, a direct place write, and a
leaf drop.  It then instantiates `closed_ownership_safety` at that program and
recovers the concrete final runtime.  Nothing here is assumed: every premise is
discharged by `rfl`, `simp`, or a previously checked theorem.

This is evidence that acceptance is not vacuous.  It is still not a statement
about the Cyna compiler.
-/

namespace Cyna.Theory


abbrev rootPlace : Cyna.Place := Cyna.Place.mk 0 []

def rootContext : Context :=
  ⟨fun place => if place.path = [] then some .owned else none, fun _ => .writable⟩

theorem rootContext_full : rootContext rootPlace = some .owned := rfl
theorem rootContext_writable : rootContext.access rootPlace = .writable := rfl
theorem rootContext_leaf : Leaf rootContext rootPlace := by simp [rootContext, Leaf]

theorem empty_noLoans (place : Cyna.Place) : NoLoans emptyStatic place := by
  constructor <;> intro identity source alias <;> simp [emptyStatic] at alias

def initialState : Static := setStatus emptyStatic rootPlace .full

theorem initialState_slots : initialState.slots rootPlace = .full := by simp [initialState, setStatus]

def borrowedState : Static := setCarrier initialState 0 rootPlace .writable

theorem initialState_aliases : initialState.aliases = fun _ => none := rfl
theorem initialState_views : initialState.views = fun _ => none := rfl
theorem initialState_places : initialState.aliasPlaces = fun _ => none := rfl
theorem borrowed_aliases : borrowedState.aliases = fun other => if other = 0 then some rootPlace else none := by
  simp [borrowedState, setCarrier, setAliasPlace, setSource, initialState_aliases]

theorem borrowed_views : borrowedState.views = fun _ => none := by
  simp [borrowedState, setCarrier, setAliasPlace, setSource, initialState_views]

theorem borrowed_carrier : borrowedState.aliases 0 = some rootPlace := by
  rw [borrowed_aliases]; simp

theorem borrowed_access : borrowedState.access 0 = .writable := by
  simp [borrowedState, setCarrier, setAliasPlace, setSource]

theorem borrowed_noViews : NoViews borrowedState rootPlace := by
  intro identity source view
  rw [borrowed_views] at view
  cases view

def retiredState : Static := retireCarrier borrowedState 0

theorem retired_aliases : retiredState.aliases = fun _ => none := by
  simp only [retiredState, retireCarrier, setAliasPlace, setSource]
  rw [borrowed_aliases]
  funext other
  by_cases same : other = 0 <;> simp [same]

theorem retired_slots : retiredState.slots rootPlace = .full := by
  simp [retiredState, retireCarrier, setAliasPlace, setSource, borrowedState, setCarrier,
    initialState, setStatus]

theorem retired_views : retiredState.views = fun _ => none := by
  simp [retiredState, retireCarrier, setAliasPlace, setSource, borrowed_views]

theorem retired_noLoans : NoLoans retiredState rootPlace := by
  constructor
  · intro identity source alias
    rw [retired_aliases] at alias
    cases alias
  · intro identity source view
    rw [retired_views] at view
    cases view

def droppedState : Static := setStatus retiredState rootPlace .unavailable

/-- Allocation, then borrow, write, retire, direct write, and drop is accepted. -/
theorem accepted_program : Accepted rootContext emptyStatic
    [.allocate rootPlace 42, .borrow 0 rootPlace .writable, .write 0 7,
     .retire 0, .writePlace rootPlace 9, .drop rootPlace] droppedState := by
  have alloc : Accepted rootContext emptyStatic [.allocate rootPlace 42] initialState :=
    Accepted.cons (Typed.allocate (destination := rootPlace) (payload := 42) (shape := .owned)
      rootContext_full (by simp [emptyStatic]) (empty_noLoans rootPlace))
      (Accepted.done initialState)
  have borrow : Accepted rootContext initialState [.borrow 0 rootPlace .writable] borrowedState :=
    Accepted.cons (Typed.borrow (identity := 0) (source := rootPlace) (access := .writable)
      (shape := .owned) rootContext_full initialState_slots
      (by simp [initialState, setStatus, emptyStatic]) (by simp [initialState, setStatus, emptyStatic])
      (by simp [initialState, setStatus, emptyStatic]) (Or.inr rootContext_writable))
      (Accepted.done borrowedState)
  have write : Accepted rootContext borrowedState [.write 0 7] borrowedState :=
    Accepted.cons (Typed.write (identity := 0) (source := rootPlace) (payload := 7)
      borrowed_carrier borrowed_access borrowed_noViews) (Accepted.done borrowedState)
  have retire : Accepted rootContext borrowedState [.retire 0] retiredState :=
    Accepted.cons (Typed.retire (identity := 0) (source := rootPlace) borrowed_carrier)
      (Accepted.done retiredState)
  have writePlace : Accepted rootContext retiredState [.writePlace rootPlace 9] retiredState :=
    Accepted.cons (Typed.writePlace (source := rootPlace) (payload := 9) (shape := .owned)
      rootContext_full rootContext_writable retired_slots retired_noLoans) (Accepted.done retiredState)
  have drop : Accepted rootContext retiredState [.drop rootPlace] droppedState :=
    Accepted.cons (Typed.drop (source := rootPlace) (shape := .owned) rootContext_full rootContext_leaf
      (by simp [retired_slots]) retired_noLoans) (Accepted.done droppedState)
  exact accepted_append alloc (accepted_append borrow (accepted_append write
    (accepted_append retire (accepted_append writePlace drop))))

theorem program_runs : ∃ final, run rootContext
    [.allocate rootPlace 42, .borrow 0 rootPlace .writable, .write 0 7,
     .retire 0, .writePlace rootPlace 9, .drop rootPlace] emptyRuntime = .ok final ∧
    final.slots rootPlace = .unavailable := by
  obtain ⟨final, executed, guarantees, _safe⟩ := closed_ownership_safety accepted_program
  refine ⟨final, executed, ?_⟩
  have slot := guarantees.related.slots rootPlace
  rw [show droppedState.slots rootPlace = .unavailable from by simp [droppedState, setStatus]] at slot
  cases value : final.slots rootPlace with
  | unavailable => rfl
  | empty => simp [value, status] at slot
  | full allocation => simp [value, status] at slot

end Cyna.Theory
