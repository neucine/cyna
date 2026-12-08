import CynaOwnershipKernel.Theory.Static

namespace Cyna.Theory

def status : Slot → Status
  | .unavailable => .unavailable
  | .empty => .empty
  | .full _ => .full

structure Related (state : Static) (runtime : Runtime) : Prop where
  slots : ∀ place, status (runtime.slots place) = state.slots place
  aliases : ∀ identity, match state.aliases identity with
    | none => runtime.aliases identity = none
    | some source => ∃ allocation, runtime.slots source = .full allocation ∧
        runtime.aliases identity = some allocation
  aliasPlaces : ∀ identity, match state.aliases identity with
    | none => runtime.aliasPlaces identity = none
    | some source => runtime.aliasPlaces identity = some source
  views : ∀ identity, match state.views identity with
    | none => runtime.views identity = none
    | some source => runtime.views identity = some source
  live : ∀ place allocation, runtime.slots place = .full allocation →
    ∃ payload, runtime.cells allocation = some payload
  unique : ∀ first second allocation, runtime.slots first = .full allocation →
    runtime.slots second = .full allocation → first = second
  owned : ∀ allocation payload, runtime.cells allocation = some payload →
    ∃ place, runtime.slots place = .full allocation
  bounded : ∀ allocation payload, runtime.cells allocation = some payload → allocation < runtime.next

theorem empty_related : Related emptyStatic emptyRuntime := by
  constructor
  · intro place; rfl
  · intro identity; rfl
  · intro identity; rfl
  · intro identity; rfl
  · intro place allocation claim; cases claim
  · intro first second allocation claim; cases claim
  · intro allocation payload claim; cases claim
  · intro allocation payload claim; cases claim

theorem alias_read_progress (context : Context) (state : Static) (runtime : Runtime)
    (identity : AliasId) (source : Place) (related : Related state runtime)
    (accepted : state.aliases identity = some source) :
    step context (.read identity) runtime = .ok runtime := by
  have described := related.aliases identity
  rw [accepted] at described
  obtain ⟨allocation, sourceSlot, carrier⟩ := described
  obtain ⟨payload, live⟩ := related.live source allocation sourceSlot
  simp [step, carrier, live]

theorem no_loans_forbids_same_source (state : Static) (place : Place)
    (noLoans : NoLoans state place) (identity : AliasId) :
    state.aliases identity ≠ some place := by
  intro claim
  exact noLoans.1 identity place claim ⟨rfl, Or.inl (Prefix.refl place.path)⟩

theorem no_loans_forbids_same_view (state : Static) (place : Place)
    (noLoans : NoLoans state place) (identity : AliasId) :
    state.views identity ≠ some place := by
  intro claim
  exact noLoans.2 identity place claim ⟨rfl, Or.inl (Prefix.refl place.path)⟩

theorem borrowed_drop_rejected (context : Context) (state next : Static)
    (place : Place) (identity : AliasId) (borrowed : state.aliases identity = some place) :
    ¬ Typed context state (.drop place) next := by
  intro accepted
  cases accepted with
  | drop shape leaf available noLoans =>
      exact no_loans_forbids_same_source state place noLoans identity borrowed

/-- A surviving alias carrier whose cell was released makes reads fault: static
acceptance is not smuggled into the runtime. -/
example : step ownedContext (.read 0)
    { emptyRuntime with aliases := fun identity => if identity = 0 then some 0 else none } =
    .error .dangling := by
  simp [step, emptyRuntime]

end Cyna.Theory
