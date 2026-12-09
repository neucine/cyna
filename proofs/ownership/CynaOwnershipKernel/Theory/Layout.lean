import CynaOwnershipKernel.Theory.CapabilitySoundness

namespace Cyna.Theory

inductive Layout where
  | atom
  | record (fields : List (Nat × Layout))
  | optional (payload : Layout)
  | dense (length : Nat) (element : Layout)
  | sparse (capacity : Nat) (element : Layout)

def optionalEntries (entries : List (Path × Shape)) : List (Path × Shape) :=
  entries.map fun entry => (entry.1, if entry.1 = [] then .optional else entry.2)

def Layout.entries : Layout → List (Path × Shape)
  | .atom => [([], .owned)]
  | .record fields => ([], .owned) :: fields.flatMap (fun field =>
      field.2.entries.map (fun entry => (.field field.1 :: entry.1, entry.2)))
  | .optional payload => optionalEntries payload.entries
  | .dense length element => ([], .owned) :: (List.range length).flatMap (fun index =>
      element.entries.map (fun entry => (.index index :: entry.1, entry.2)))
  | .sparse capacity element => ([], .owned) :: (List.range capacity).flatMap (fun index =>
      (optionalEntries element.entries).map (fun entry => (.index index :: entry.1, entry.2)))
termination_by layout => sizeOf layout
decreasing_by
  all_goals simp_wf
  all_goals try omega
  have pairBound := List.sizeOf_lt_of_mem (by assumption : field ∈ fields)
  have componentBound : sizeOf field.2 < sizeOf field := by
    cases field
    simp
    omega
  omega

def Layout.WellFormed (layout : Layout) : Prop := (layout.entries.map Prod.fst).Nodup

def Layout.cleanupEntries : Layout → List (Path × Shape)
  | .atom => [([], .owned)]
  | .record fields => fields.flatMap (fun field =>
      field.2.cleanupEntries.map (fun entry => (.field field.1 :: entry.1, entry.2))) ++ [([], .owned)]
  | .optional payload => optionalEntries payload.cleanupEntries
  | .dense length element => (List.range length).flatMap (fun index =>
      element.cleanupEntries.map (fun entry => (.index index :: entry.1, entry.2))) ++ [([], .owned)]
  | .sparse capacity element => (List.range capacity).flatMap (fun index =>
      (optionalEntries element.cleanupEntries).map (fun entry => (.index index :: entry.1, entry.2))) ++ [([], .owned)]
termination_by layout => sizeOf layout
decreasing_by
  all_goals simp_wf
  all_goals try omega
  have pairBound := List.sizeOf_lt_of_mem (by assumption : field ∈ fields)
  have componentBound : sizeOf field.2 < sizeOf field := by cases field; simp; omega
  omega

theorem map_membership_equiv {α β : Type} (left right : List α)
    (same : ∀ entry, entry ∈ left ↔ entry ∈ right) (transform : α → β) (value : β) :
    value ∈ left.map transform ↔ value ∈ right.map transform := by
  simp only [List.mem_map]
  constructor
  · rintro ⟨entry, member, equal⟩; exact ⟨entry, (same entry).mp member, equal⟩
  · rintro ⟨entry, member, equal⟩; exact ⟨entry, (same entry).mpr member, equal⟩

theorem flatMap_membership_equiv {α β : Type} (items : List α) (left right : α → List β)
    (same : ∀ item ∈ items, ∀ value, value ∈ left item ↔ value ∈ right item) (value : β) :
    value ∈ items.flatMap left ↔ value ∈ items.flatMap right := by
  simp only [List.mem_flatMap]
  constructor
  · rintro ⟨item, member, inside⟩; exact ⟨item, member, (same item member value).mp inside⟩
  · rintro ⟨item, member, inside⟩; exact ⟨item, member, (same item member value).mpr inside⟩

theorem cleanup_entry_membership (layout : Layout) (entry : Path × Shape) :
    entry ∈ layout.cleanupEntries ↔ entry ∈ layout.entries := by
  cases layout with
  | atom => simp [Layout.cleanupEntries, Layout.entries]
  | record fields =>
      rw [Layout.cleanupEntries, Layout.entries]
      simp only [List.mem_append, List.mem_cons]
      have inside := flatMap_membership_equiv fields
        (fun field => field.2.cleanupEntries.map (fun value => (.field field.1 :: value.1, value.2)))
        (fun field => field.2.entries.map (fun value => (.field field.1 :: value.1, value.2)))
        (fun field member => map_membership_equiv _ _ (cleanup_entry_membership field.2)
          (fun value => (.field field.1 :: value.1, value.2))) entry
      rw [inside]
      simp only [List.not_mem_nil, or_false]
      exact or_comm
  | optional payload =>
      rw [Layout.cleanupEntries, Layout.entries]
      exact map_membership_equiv _ _ (cleanup_entry_membership payload) _ entry
  | dense length element =>
      rw [Layout.cleanupEntries, Layout.entries]
      simp only [List.mem_append, List.mem_cons]
      have inside := flatMap_membership_equiv (List.range length)
        (fun index => element.cleanupEntries.map (fun value => (.index index :: value.1, value.2)))
        (fun index => element.entries.map (fun value => (.index index :: value.1, value.2)))
        (fun index member => map_membership_equiv _ _ (cleanup_entry_membership element)
          (fun value => (.index index :: value.1, value.2))) entry
      rw [inside]
      simp only [List.not_mem_nil, or_false]
      exact or_comm
  | sparse capacity element =>
      rw [Layout.cleanupEntries, Layout.entries]
      simp only [List.mem_append, List.mem_cons]
      have optionalSame := map_membership_equiv _ _ (cleanup_entry_membership element)
        (fun value => (value.1, if value.1 = [] then Shape.optional else value.2))
      have inside := flatMap_membership_equiv (List.range capacity)
        (fun index => (optionalEntries element.cleanupEntries).map (fun value => (.index index :: value.1, value.2)))
        (fun index => (optionalEntries element.entries).map (fun value => (.index index :: value.1, value.2)))
        (fun index member => map_membership_equiv _ _ optionalSame
          (fun value => (.index index :: value.1, value.2))) entry
      rw [inside]
      simp only [List.not_mem_nil, or_false]
      exact or_comm
termination_by sizeOf layout
decreasing_by
  all_goals simp_wf
  all_goals try omega
  have pairBound := List.sizeOf_lt_of_mem (by assumption : field ∈ fields)
  have componentBound : sizeOf field.2 < sizeOf field := by cases field; simp; omega
  omega

def layoutContext (root : Root) (access : Access) (layout : Layout) : Context :=
  { shapes := fun place => if place.root = root then layout.entries.lookup place.path else none
    access := fun place => if place.root = root then access else .readOnly }

theorem layout_access_preserved (root : Root) (access : Access) (layout : Layout) (path : Path) :
    (layoutContext root access layout).access ⟨root, path⟩ = access := by simp [layoutContext]

theorem layout_projection_narrows (root : Root) (access : Access) (layout : Layout) (path : Path) :
    Narrows ((layoutContext root access layout).access ⟨root, []⟩)
      ((layoutContext root access layout).access ⟨root, path⟩) := by
  simp only [layout_access_preserved]
  cases access <;> simp [Narrows]

theorem absent_projection_rejected (context : Context) (state after : Static)
    (place : Place) (identity : AliasId) (access : Access) (absent : context place = none) :
    ¬ Typed context state (.borrow identity place access) after := by
  intro typed
  cases typed with
  | borrow shape full fresh permission => simp [absent] at shape

example : (layoutContext 0 .writable (.dense 2 .atom)) ⟨0, [.index 2]⟩ = none := by
  simp [layoutContext, Layout.entries, List.range_succ, List.lookup_cons]
  decide

example : (layoutContext 0 .writable (.dense 2 .atom)) ⟨0, [.index 1]⟩ = some .owned := by
  simp [layoutContext, Layout.entries, List.range_succ, List.lookup_cons]
  decide

example : (layoutContext 0 .writable (.sparse 2 .atom)) ⟨0, [.index 1]⟩ = some .optional := by
  simp [layoutContext, Layout.entries, optionalEntries, List.range_succ, List.lookup_cons]
  decide

end Cyna.Theory
