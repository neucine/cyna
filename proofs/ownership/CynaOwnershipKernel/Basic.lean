/-!
# A small Cyna ownership kernel

This file is an exploratory Lean model of the ownership core described in
`docs/SEMANTICS.md`. It deliberately covers a tiny language fragment:

* concrete places made from a root and a projection path
* dense, sparse, and optional slots
* `take`, which empties one detachable place
* `drop`, which empties one owned subtree
* unique owner claims and whole-place handoff
* the lifetime premise used to accept or reject escaping borrows

The model is not a conformance statement for the Zig compiler. It exists to
test whether the semantic center is small enough to state and prove directly.
-/

namespace Cyna

noncomputable section

open Classical

/-- An abstract root identity. A real index may use binding identifiers here. -/
abbrev Root := Nat

/-- An abstract field, index, or payload identity. -/
abbrev StepName := Nat

/-- One projection step from a root to a subplace. -/
inductive Step where
  | field (name : StepName)
  | index (slot : Nat)
deriving DecidableEq, Repr

/-- A path from a root to a storage place. The empty path is the root itself. -/
abbrev Path := List Step

/-- A place is a root plus a projection path, exactly as in the semantic model. -/
structure Place where
  root : Root
  path : Path
deriving DecidableEq, Repr

/-- `Prefix xs ys` means `xs` is an initial segment of `ys`. -/
inductive Prefix : Path → Path → Prop where
  | nil (ys : Path) : Prefix [] ys
  | cons (step : Step) {xs ys : Path} : Prefix xs ys → Prefix (step :: xs) (step :: ys)

namespace Prefix

/-- Prefix is reflexive. -/
theorem refl (xs : Path) : Prefix xs xs := by
  induction xs with
  | nil => exact .nil []
  | cons x xs ih => exact .cons x ih

/-- Prefix is transitive. -/
theorem trans {xs ys zs : Path} :
    Prefix xs ys → Prefix ys zs → Prefix xs zs := by
  intro hxy
  induction hxy generalizing zs with
  | nil zs => intro _; exact .nil zs
  | cons step _ ih =>
      intro hyz
      cases hyz with
      | cons _ hyz => exact .cons step (ih hyz)

/-- Different first steps cannot start a common non-empty prefix relation. -/
theorem cons_ne {a b : Step} {xs ys : Path} (h : a ≠ b) :
    ¬ Prefix (a :: xs) (b :: ys) := by
  intro hp
  cases hp with
  | cons _ _ => exact h rfl

end Prefix

/-- Two places overlap when they share a root and one path is a prefix of the
other. This is the exact-place core of Cyna's conservative overlap rule. -/
def Overlaps (p q : Place) : Prop :=
  p.root = q.root ∧ (Prefix p.path q.path ∨ Prefix q.path p.path)

/-- A place is inside an owned subtree when it lies at or below that subtree. -/
def InSubtree (owner place : Place) : Prop :=
  owner.root = place.root ∧ Prefix owner.path place.path

/-- Projection can never silently detach ownership: reading a projected place
through an explicit borrow leaves the owner and path untouched. -/
inductive ValueForm where
  | plain
  | shared
  | owned
  | borrowedProjection
deriving DecidableEq, Repr

/-- Storage mechanisms whose empty state is part of the language contract. -/
inductive Kind where
  | dense
  | sparse
  | optional
deriving DecidableEq, Repr

/-- Only optional-shaped storage supports explicit projected detach. -/
def Detachable (kind : Kind) : Prop :=
  kind = .sparse ∨ kind = .optional

/-- A concrete storage slot. The `value` is abstract; only occupancy matters. -/
structure Slot where
  kind : Kind
  occupied : Bool
  value : Option Nat
deriving DecidableEq, Repr

/-- The occupancy and value fields agree. -/
def Slot.WellFormed (slot : Slot) : Prop :=
  slot.occupied ↔ slot.value.isSome

/-- A store maps every place to a slot. Total maps keep the core proof small. -/
abbrev Store := Place → Slot

/-- Every slot in the store satisfies its occupancy invariant. -/
def Store.WellFormed (store : Store) : Prop :=
  ∀ place, (store place).WellFormed

/-- The empty state for a slot of a given kind. -/
def Slot.empty (kind : Kind) : Slot where
  kind := kind
  occupied := false
  value := none

theorem Slot.empty_wellFormed (kind : Kind) : (Slot.empty kind).WellFormed := by
  simp [Slot.WellFormed, Slot.empty]

/-- Empty one exact place while preserving its storage kind. -/
def Store.clearAt (store : Store) (place : Place) : Store :=
  fun other => if other = place then Slot.empty (store place).kind else store other

theorem Store.clearAt_wf {store : Store} (h : store.WellFormed) (place : Place) :
    (store.clearAt place).WellFormed := by
  intro other
  by_cases same : other = place
  · subst other
    simp [Store.clearAt, Slot.empty_wellFormed]
  · simp [Store.clearAt, same, h other]

theorem Store.clearAt_self (store : Store) (place : Place) :
    (store.clearAt place place).value = none := by
  simp [Store.clearAt, Slot.empty]

theorem Store.clearAt_other {store : Store} {place other : Place} (h : other ≠ place) :
    store.clearAt place other = store other := by
  simp [Store.clearAt, h]

/-- `take?` succeeds only for a detachable, occupied place. It returns the
former value and the store with that exact place left empty. -/
def Store.take? (store : Store) (place : Place) : Option (Nat × Store) :=
  if _ : Detachable (store place).kind then
    match (store place).value with
    | none => none
    | some value => some (value, store.clearAt place)
  else
    none

/-- A successful take leaves the source place empty. -/
theorem Store.take?_source_empty {store : Store} {place : Place}
    {value : Nat} {next : Store}
    (h : store.take? place = some (value, next)) :
    (next place).value = none := by
  unfold Store.take? at h
  split at h
  · split at h
    · contradiction
    · rename_i former
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      exact Store.clearAt_self store place
  · contradiction

/-- A successful take preserves the occupancy invariant of every slot. -/
theorem Store.take?_wf {store : Store} {place : Place}
    {value : Nat} {next : Store}
    (hwf : store.WellFormed)
    (h : store.take? place = some (value, next)) :
    next.WellFormed := by
  unfold Store.take? at h
  split at h
  · split at h
    · contradiction
    · rename_i former
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      exact Store.clearAt_wf hwf place
  · contradiction

/-- A take changes only its source place. -/
theorem Store.take?_other_unchanged {store : Store} {place other : Place}
    {value : Nat} {next : Store}
    (hne : other ≠ place)
    (h : store.take? place = some (value, next)) :
    next other = store other := by
  unfold Store.take? at h
  split at h
  · split at h
    · contradiction
    · rename_i former
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, rfl⟩
      exact Store.clearAt_other hne
  · contradiction

/-- `drop` ends the storage lifetime of a whole owned subtree. Places outside
that subtree are untouched. -/
def Store.drop (store : Store) (owner : Place) : Store :=
  fun place => if InSubtree owner place then Slot.empty (store place).kind else store place

theorem Store.drop_wf {store : Store} (h : store.WellFormed) (owner : Place) :
    (store.drop owner).WellFormed := by
  intro place
  by_cases inSubtree : InSubtree owner place
  · simp [Store.drop, inSubtree, Slot.empty_wellFormed]
  · simp [Store.drop, inSubtree, h place]

theorem Store.drop_ancestor_unchanged {store : Store} {owner ancestor : Place}
    (hroot : owner.root = ancestor.root)
    (hpath : ¬ Prefix owner.path ancestor.path) :
    store.drop owner ancestor = store ancestor := by
  unfold Store.drop InSubtree
  simp [hroot, hpath]

/-- Dense indexing names an initialized element place and has no empty state. -/
theorem dense_not_detachable : ¬ Detachable .dense := by
  simp [Detachable]

/-- Sparse indexing has optional-slot semantics and supports take. -/
theorem sparse_detachable : Detachable .sparse := by
  simp [Detachable]

/-- Optional places support take. -/
theorem optional_detachable : Detachable .optional := by
  simp [Detachable]

/-! ## Unique ownership and handoff -/

/-- An owner is an abstract identity such as a binding or allocation. -/
abbrev OwnerId := Nat

/-- An ownership state maps each owner to at most one place. A function forces
"at most one place per owner"; `PlaceUnique` forbids two owners at one place. -/
abbrev Ownership := OwnerId → Option Place

/-- No place has two distinct owners. -/
def PlaceUnique (own : Ownership) : Prop :=
  ∀ first second place,
    own first = some place →
    own second = some place →
    first = second

/-- Move owner `owner` from place `src` to place `dst`. Any stale claim at `src`
is removed as well, although uniqueness makes that impossible. -/
def handoff (own : Ownership) (owner : OwnerId) (_src dst : Place) : Ownership :=
  fun candidate => if candidate = owner then some dst else own candidate

theorem handoff_at_owner (own : Ownership) (owner : OwnerId) (src dst : Place) :
    handoff own owner src dst owner = some dst := by
  simp [handoff]

theorem Store.take?_dense_rejected (store : Store) (place : Place)
    (hdense : (store place).kind = .dense) :
    store.take? place = none := by
  unfold Store.take?
  have : ¬ Detachable (store place).kind := by
    simp [Detachable, hdense]
  simp [this]

/-- The source place has no owner after a successful handoff to a different
place. -/
theorem handoff_source_unowned {own : Ownership} {owner : OwnerId} {src dst : Place}
    (hunique : PlaceUnique own)
    (howner : own owner = some src)
    (hne : dst ≠ src) :
    ∀ candidate, handoff own owner src dst candidate ≠ some src := by
  intro candidate
  unfold handoff
  by_cases hcandidate : candidate = owner
  · subst candidate
    simp [hne]
  · simp [hcandidate]
    intro hclaim
    have same : candidate = owner := hunique candidate owner src hclaim howner
    exact False.elim (hcandidate same)

/-- Handoff moves an owner without creating two owners at one place, provided
the destination was unowned. -/
theorem handoff_place_unique {own : Ownership} {owner : OwnerId} {src dst : Place}
    (hunique : PlaceUnique own)
    (howner : own owner = some src)
    (hdst : ∀ candidate, own candidate ≠ some dst) :
    PlaceUnique (handoff own owner src dst) := by
  intro first second place hfirst hsecond
  unfold handoff at hfirst hsecond
  by_cases hf : first = owner
  · subst first
    simp only [ite_true, Option.some.injEq] at hfirst
    subst place
    by_cases hs : second = owner
    · subst hs
      rfl
    · simp [hs] at hsecond
      exact False.elim (hdst second hsecond)
  · simp [hf] at hfirst
    by_cases hs : second = owner
    · subst second
      simp only [ite_true, Option.some.injEq] at hsecond
      subst place
      exact False.elim (hdst first hfirst)
    · simp [hs] at hsecond
      exact hunique first second place hfirst hsecond

/-- An explicit projected borrow returns a borrowed value form and does not
change ownership claims. This is the formal core of "projection does not
silently detach ownership." -/
def projectedBorrow (own : Ownership) : ValueForm × Ownership :=
  (.borrowedProjection, own)

theorem projectedBorrow_preserves_owner (own : Ownership) (owner : OwnerId) :
    (projectedBorrow own).2 owner = own owner := rfl

theorem projectedBorrow_is_borrowed (own : Ownership) :
    (projectedBorrow own).1 = .borrowedProjection := rfl

/-! ## Escape and lifetime -/

/-- Larger numbers mean longer-lived storage. -/
abbrev Lifetime := Nat

/-- The source storage outlives the destination context. -/
def Outlives (source destination : Lifetime) : Prop :=
  destination ≤ source

/-- A borrowed value may escape into a target only when its root outlives that
target. -/
def Escapes (source destination : Lifetime) : Prop :=
  Outlives source destination

/-- A return that would carry a shorter-lived borrow is rejected. -/
theorem short_lived_return_rejected {source destination : Lifetime}
    (htooShort : source < destination) :
    ¬ Escapes source destination := by
  intro accepted
  exact Nat.not_le_of_gt htooShort accepted

/-- A return whose destination is no longer-lived than its source is accepted. -/
theorem return_within_source_accepted {source destination : Lifetime}
    (h : destination ≤ source) :
    Escapes source destination := h

end

end Cyna
