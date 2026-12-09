import CynaOwnershipKernel.Theory.Layout

namespace Cyna.Theory

noncomputable section

def cleanupCode (places : List Place) : List Instruction := places.map Instruction.cleanupComponent

def cleanupStatic : List Place → Static → Static
  | [], state => state
  | place :: rest, state => cleanupStatic rest (setStatus state place .unavailable)

theorem cleanup_accepted (context : Context) (places : List Place) (state : Static)
    (declared : ∀ place ∈ places, ∃ shape, context place = some shape)
    (loans : ∀ place ∈ places, NoLoans state place) :
    Accepted context state (cleanupCode places) (cleanupStatic places state) := by
  induction places generalizing state with
  | nil => exact .done state
  | cons place rest hypothesis =>
      obtain ⟨shape, declaration⟩ := declared place (by simp)
      exact .cons (.cleanupComponent declaration (loans place (by simp)))
        (hypothesis (setStatus state place .unavailable)
          (fun other member => declared other (by simp [member]))
          (fun other member => loans other (by simp [member])))

theorem cleanup_status (places : List Place) (state : Static) (place : Place) :
    (cleanupStatic places state).slots place =
      if place ∈ places then .unavailable else state.slots place := by
  induction places generalizing state with
  | nil => rfl
  | cons first rest hypothesis =>
      rw [cleanupStatic, hypothesis]
      by_cases member : place ∈ rest <;> by_cases same : place = first <;>
        simp [setStatus, member, same]

def layoutPlaces (root : Root) (layout : Layout) : List Place :=
  layout.cleanupEntries.map fun entry => ⟨root, entry.1⟩

def Declares (context : Context) (root : Root) (layout : Layout) : Prop :=
  ∀ path shape, (path, shape) ∈ layout.entries → context ⟨root, path⟩ = some shape

theorem root_no_loans_covers_layout (state : Static) (root : Root) (layout : Layout)
    (loans : NoLoans state ⟨root, []⟩) :
    ∀ place ∈ layoutPlaces root layout, NoLoans state place := by
  intro place member
  obtain ⟨entry, present, same⟩ := List.mem_map.mp member
  subst place
  constructor
  · intro identity source carrier overlap
    have roots : root = source.root := overlap.1
    exact loans.1 identity source carrier ⟨roots, Or.inl (.nil source.path)⟩
  · intro identity source carrier overlap
    have roots : root = source.root := overlap.1
    exact loans.2 identity source carrier ⟨roots, Or.inl (.nil source.path)⟩

def dropAggregate (context : Context) (root : Root) (layout : Layout) (runtime : Runtime) : Except Fault Runtime :=
  match runtime.slots ⟨root, []⟩ with
  | .unavailable => .error .unavailable
  | _ => run context (cleanupCode (layoutPlaces root layout)) runtime

theorem aggregate_drop_sound (context : Context) (root : Root) (layout : Layout)
    (state : Static) (runtime : Runtime) (declared : Declares context root layout)
    (available : state.slots ⟨root, []⟩ ≠ .unavailable) (loans : NoLoans state ⟨root, []⟩)
    (related : Related state runtime) (capabilities : CapSafe context state) :
    ∃ final, dropAggregate context root layout runtime = .ok final ∧
      Related (cleanupStatic (layoutPlaces root layout) state) final ∧
      CapSafe context (cleanupStatic (layoutPlaces root layout) state) ∧
      (∀ place ∈ layoutPlaces root layout, status (final.slots place) = .unavailable) := by
  have known : ∀ place ∈ layoutPlaces root layout, ∃ shape, context place = some shape := by
    intro place member
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    subst place
    exact ⟨entry.2, declared entry.1 entry.2 ((cleanup_entry_membership layout entry).mp present)⟩
  have accepted := cleanup_accepted context (layoutPlaces root layout) state known
    (root_no_loans_covers_layout state root layout loans)
  obtain ⟨final, executed, finalRelated⟩ := accepted_sound accepted runtime related
  have runtimeAvailable : runtime.slots ⟨root, []⟩ ≠ .unavailable := by
    intro unavailable
    have described := related.slots ⟨root, []⟩
    simp [unavailable, status] at described
    exact available described.symm
  refine ⟨final, ?_, finalRelated, accepted_cap_safe accepted capabilities, ?_⟩
  · cases value : runtime.slots ⟨root, []⟩ <;>
      simp_all [dropAggregate]
  · intro place member
    rw [finalRelated.slots place, cleanup_status]
    simp [member]

end

end Cyna.Theory
