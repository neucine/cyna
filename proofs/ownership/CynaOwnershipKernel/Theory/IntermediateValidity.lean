import CynaOwnershipKernel.Theory.Ordering

/-!
# Intermediate validity of the generated cleanup schedule

`structured_cleanup_safety` shows that every prefix of the cleanup program keeps
the runtime relation and the capability and view invariants. This module adds
the nested-layout invariant: every intermediate static state of the same
schedule still satisfies `LayoutInitialized`.

The proof uses the schedule order rather than only acceptance. Postorder visits
a declared place before any declared ancestor, so a prefix of the schedule can
never clear an ancestor while one of its declared descendants is still present.
`Precedes.take_mem` turns that fact into the membership statement needed to keep
a surviving declared place, and its ancestors, at their initialized status.
-/

namespace Cyna.Theory

/-- The paths of the cleanup order are the paths of the declaration list, so
well-formedness carries over. -/
theorem cleanupEntries_nodup {layout : Layout} (wellFormed : layout.WellFormed) :
    (layout.cleanupEntries.map Prod.fst).Nodup := by
  have permuted : (layout.entries.map Prod.fst).Perm (layout.cleanupEntries.map Prod.fst) :=
    ((cleanupEntries_perm layout).map Prod.fst).symm
  exact permuted.nodup wellFormed

/-- If a declaration of `first` occurs before a declaration of `second` in a
clean entry list, any prefix that still contains `second` also still contains
`first`. In cleanup order this is the descendant-before-ancestor property
pushed through `List.take`. -/
theorem Precedes.take_mem {first second : Path} {entries : List (Path × Shape)}
    (nodup : (entries.map Prod.fst).Nodup) (precedes : Precedes first second entries)
    {count : Nat} (member : second ∈ (entries.take count).map Prod.fst) :
    first ∈ (entries.take count).map Prod.fst := by
  induction precedes generalizing count with
  | @head shape rest _ =>
      cases count with
      | zero => simp at member
      | succ count =>
          rw [List.take_succ_cons, List.map_cons]
          exact List.mem_cons_self ..
  | @tail entry rest previous hypothesis =>
      cases count with
      | zero => simp at member
      | succ count =>
          have nodupRest : (rest.map Prod.fst).Nodup := (List.nodup_cons.mp nodup).2
          have inRest : second ∈ rest.map Prod.fst := previous.mem_head.2
          have notHead : second ≠ entry.1 := by
            intro same
            exact (List.nodup_cons.mp nodup).1 (same ▸ inRest)
          rw [List.take_succ_cons, List.map_cons] at member
          rcases List.mem_cons.mp member with head | later
          · exact False.elim (notHead head)
          · rw [List.take_succ_cons, List.map_cons]
            exact List.mem_cons_of_mem _ (hypothesis nodupRest later)

/-- Membership in a prefix of `layoutPlaces` matches membership of the path in
the matching prefix of the cleanup entry list. -/
theorem mem_layoutPlaces_take {root : Root} {layout : Layout} {count : Nat} {path : Path} :
    (⟨root, path⟩ : Place) ∈ (layoutPlaces root layout).take count ↔
      path ∈ (layout.cleanupEntries.take count).map Prod.fst := by
  rw [layoutPlaces, ← List.map_take]
  constructor
  · intro member
    rw [List.mem_map] at member
    obtain ⟨entry, entryMember, same⟩ := member
    exact List.mem_map.mpr ⟨entry, entryMember, ((Place.mk.injEq _ _ _ _).mp same).2⟩
  · intro member
    obtain ⟨entry, entryMember, same⟩ := List.mem_map.mp member
    exact List.mem_map.mpr ⟨entry, entryMember, by rw [same]⟩

/-- Postorder closure at the place level: if a cleanup prefix has visited a
declared ancestor place, then it has visited the declared descendant too. -/
theorem visited_ancestor_implies_descendant (root : Root) (layout : Layout)
    (wellFormed : layout.WellFormed) (count : Nat)
    {entry : Path × Shape} (member : entry ∈ layout.entries)
    {head tail : Path} (decomposition : entry.1 = head ++ tail) (proper : head ≠ entry.1) :
    (⟨root, head⟩ : Place) ∈ (layoutPlaces root layout).take count →
      (⟨root, entry.1⟩ : Place) ∈ (layoutPlaces root layout).take count := by
  intro ancestor
  have nonempty : tail ≠ [] := by
    intro empty
    apply proper
    rw [empty, List.append_nil] at decomposition
    exact decomposition.symm
  rw [mem_layoutPlaces_take] at ancestor ⊢
  obtain ⟨step, rest, tailEq⟩ := List.exists_cons_of_ne_nil nonempty
  have memberDecomposition : entry.1 = head ++ (step :: rest) := by
    rw [tailEq] at decomposition
    exact decomposition
  have precedes : Precedes entry.1 head layout.cleanupEntries :=
    cleanupEntries_child_before_parent layout entry head step rest member memberDecomposition
  exact Precedes.take_mem (cleanupEntries_nodup wellFormed) precedes ancestor

/-- Every intermediate state of the generated cleanup order still satisfies the
nested layout invariant. -/
theorem cleanup_prefix_initialized (root : Root) (layout : Layout) (state : Static)
    (wellFormed : layout.WellFormed) (initialized : LayoutInitialized state ⟨root, []⟩ layout)
    (count : Nat) :
    LayoutInitialized (cleanupStatic ((layoutPlaces root layout).take count) state)
      (⟨root, []⟩ : Place) layout := by
  let visited : List Place := (layoutPlaces root layout).take count
  let middle : Static := cleanupStatic visited state
  have slot : ∀ place : Place,
      middle.slots place = if place ∈ visited then .unavailable else state.slots place :=
    fun place => cleanup_status visited state place
  have absent_slot : ∀ place : Place, place ∉ visited →
      middle.slots place = state.slots place := by
    intro place absent
    rw [slot place, if_neg absent]
  have present_slot : ∀ place : Place, place ∈ visited →
      middle.slots place = .unavailable := by
    intro place present
    rw [slot place, if_pos present]
  show LayoutInitialized middle (⟨root, []⟩ : Place) layout
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · by_cases member : (⟨root, []⟩ : Place) ∈ visited
    · exact Or.inl (present_slot _ member)
    · rw [absent_slot _ member]
      rcases initialized.rootDefined with absent | empty | full
      · exact Or.inl absent
      · exact Or.inr (Or.inl empty)
      · exact Or.inr (Or.inr full)
  · intro entry member owned present
    have placeAbsent : (under ⟨root, []⟩ entry.1) ∉ visited := by
      intro visitedEntry
      rw [present_slot _ visitedEntry] at present
      exact present rfl
    rw [absent_slot _ placeAbsent]
    have statePresent : state.slots (under ⟨root, []⟩ entry.1) ≠ .unavailable := by
      rw [← absent_slot _ placeAbsent]; exact present
    exact initialized.ownedPresent entry member owned statePresent
  · intro entry member optional present
    have placeAbsent : (under ⟨root, []⟩ entry.1) ∉ visited := by
      intro visitedEntry
      rw [present_slot _ visitedEntry] at present
      exact present rfl
    rw [absent_slot _ placeAbsent]
    have statePresent : state.slots (under ⟨root, []⟩ entry.1) ≠ .unavailable := by
      rw [← absent_slot _ placeAbsent]; exact present
    exact initialized.optionalPresent entry member optional statePresent
  · intro entry member present head tail decomposition proper
    have placeAbsent : (under ⟨root, []⟩ entry.1) ∉ visited := by
      intro visitedEntry
      rw [present_slot _ visitedEntry] at present
      exact present rfl
    have statePresent : state.slots (under ⟨root, []⟩ entry.1) ≠ .unavailable := by
      rw [← absent_slot _ placeAbsent]; exact present
    have ancestorAbsent : (under ⟨root, []⟩ head) ∉ visited := by
      intro visitedAncestor
      have same : (⟨root, head⟩ : Place) = under ⟨root, []⟩ head := by simp [under]
      have visitedAncestor' : (⟨root, head⟩ : Place) ∈ (layoutPlaces root layout).take count := by
        rw [same]; exact visitedAncestor
      have visitedEntry := visited_ancestor_implies_descendant root layout wellFormed count
        member decomposition proper visitedAncestor'
      have entryAbsent : (under ⟨root, []⟩ entry.1) ∉ visited := placeAbsent
      exact entryAbsent (by simpa [under] using visitedEntry)
    rw [absent_slot _ ancestorAbsent]
    exact initialized.ancestorsFull entry member statePresent head tail decomposition proper
  · intro rootEmpty entry member nonempty
    have sameEntry : under ⟨root, []⟩ entry.1 = (⟨root, entry.1⟩ : Place) := by simp [under]
    by_cases visitedEntry : (⟨root, entry.1⟩ : Place) ∈ visited
    · rw [sameEntry]
      exact present_slot _ visitedEntry
    · have rootAbsent : (⟨root, []⟩ : Place) ∉ visited := by
        intro rootVisited
        rw [present_slot _ rootVisited] at rootEmpty
        exact (Status.noConfusion rootEmpty)
      have stateRootEmpty : state.slots ⟨root, []⟩ = .empty := by
        rw [← absent_slot _ rootAbsent]; exact rootEmpty
      rw [sameEntry, absent_slot _ visitedEntry]
      exact initialized.emptyAbsent stateRootEmpty entry member nonempty

/-- Every prefix of the generated cleanup program is safe *and* keeps the
nested layout invariant.  This strengthens `cleanup_prefix_safety` by adding
`LayoutInitialized` to each intermediate static state. -/
theorem cleanup_prefix_valid (context : Context) (root : Root) (layout : Layout)
    (state : Static) (declared : Declares context root layout)
    (rootLoans : NoLoans state ⟨root, []⟩) (runtime : Runtime)
    (related : Related state runtime) (capabilities : CapSafe context state)
    (views : ViewSafe state) (wellFormed : layout.WellFormed)
    (initialized : LayoutInitialized state ⟨root, []⟩ layout) (count : Nat) :
    ∃ middle next,
      run context ((cleanupCode (layoutPlaces root layout)).take count) runtime = .ok next ∧
        Related middle next ∧ CapSafe context middle ∧ ViewSafe middle ∧
        LayoutInitialized middle (⟨root, []⟩ : Place) layout ∧
        (∀ place ∈ (layoutPlaces root layout).take count,
          middle.slots place = .unavailable) := by
  have known : ∀ place ∈ layoutPlaces root layout, ∃ shape, context place = some shape := by
    intro place member
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    subst place
    exact ⟨entry.2, declared entry.1 entry.2 ((cleanup_entry_membership layout entry).mp present)⟩
  have accepted := cleanup_accepted context (layoutPlaces root layout) state known
    (root_no_loans_covers_layout state root layout rootLoans)
  obtain ⟨middle, prefixAccepted⟩ := accepted_prefix accepted count
  obtain ⟨next, executed, nextRelated⟩ := accepted_sound prefixAccepted runtime related
  have identical : middle = cleanupStatic ((layoutPlaces root layout).take count) state :=
    cleanup_accepted_prefix_state context (layoutPlaces root layout) state middle count
      prefixAccepted
  refine ⟨middle, next, executed, nextRelated, accepted_cap_safe prefixAccepted capabilities,
    accepted_view_safe prefixAccepted views, ?_, ?_⟩
  · rw [identical]
    exact cleanup_prefix_initialized root layout state wellFormed initialized count
  · intro place member
    rw [identical, cleanup_status, if_pos member]

end Cyna.Theory
