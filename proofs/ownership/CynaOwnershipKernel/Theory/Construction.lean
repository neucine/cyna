import CynaOwnershipKernel.Theory.Initialization

namespace Cyna.Theory

noncomputable section

/-- Install every declared entry of a layout as a full slot.  This models a
freshly constructed aggregate in which every optional payload is present. -/
def installLayout (state : Static) (base : Place) (entries : List (Path × Shape)) : Static :=
  { state with slots := fun place =>
      if ∃ entry ∈ entries, under base entry.1 = place then .full else state.slots place }

theorem installLayout_member (state : Static) (base : Place)
    (entries : List (Path × Shape)) (entry : Path × Shape) (member : entry ∈ entries) :
    (installLayout state base entries).slots (under base entry.1) = .full := by
  have present : ∃ found ∈ entries, under base found.1 = under base entry.1 :=
    ⟨entry, member, rfl⟩
  simp [installLayout, present]

theorem installLayout_outside (state : Static) (base : Place)
    (entries : List (Path × Shape)) (place : Place)
    (outside : ∀ entry ∈ entries, under base entry.1 ≠ place) :
    (installLayout state base entries).slots place = state.slots place := by
  have absent : ¬ ∃ entry ∈ entries, under base entry.1 = place := by
    rintro ⟨entry, member, equal⟩
    exact outside entry member equal
  simp [installLayout, absent]

/-- A full installation of a prefix-closed layout satisfies the initialized
invariant.  Optional entries are present, which is one legal initial state. -/
theorem installLayout_initialized (state : Static) (base : Place) (layout : Layout)
    (rootEntry : RootEntry layout) (closed : PrefixClosed layout) :
    LayoutInitialized (installLayout state base layout.entries) base layout := by
  obtain ⟨rootShape, rootMember⟩ := rootEntry.present
  have rootFull : (installLayout state base layout.entries).slots base = .full := by
    simpa [under] using installLayout_member state base layout.entries ([], rootShape) rootMember
  refine ⟨Or.inr (Or.inr rootFull), ?_, ?_, ?_, ?_⟩
  · intro entry member owned present
    exact installLayout_member state base layout.entries _ member
  · intro entry member optional present
    exact Or.inr (installLayout_member state base layout.entries _ member)
  · intro entry member present head tail decomposition proper
    have tailNonempty : tail ≠ [] := by
      intro empty
      apply proper
      rw [decomposition, empty, List.append_nil]
    obtain ⟨shape, headMember⟩ :=
      closed.closed entry member head tail decomposition tailNonempty
    exact installLayout_member state base layout.entries (head, shape) headMember
  · intro rootEmpty
    rw [rootFull] at rootEmpty
    cases rootEmpty

/-- Every concrete layout has a declared root. -/
def layoutRootEntry (layout : Layout) : RootEntry layout :=
  ⟨Layout.entries_root layout⟩

end

end Cyna.Theory

namespace Cyna.Theory

noncomputable section

/-- Nonempty proper prefixes of entries are declared.  The empty prefix is
handled separately by the enclosing root. -/
def PrefixClosedNonempty (entries : List (Path × Shape)) : Prop :=
  ∀ entry ∈ entries, ∀ head tail, entry.1 = head ++ tail → head ≠ [] →
    ∃ shape, (head, shape) ∈ entries

theorem prefixes_nil : PrefixClosedNonempty [] := by
  intro entry member
  simp at member

theorem prefixes_root_cons {shape : Shape} {rest : List (Path × Shape)}
    (closed : PrefixClosedNonempty rest) :
    PrefixClosedNonempty (([], shape) :: rest) := by
  intro entry member head tail decomposition nonempty
  rcases List.mem_cons.mp member with root | later
  · subst entry
    cases head with
    | nil => exact False.elim (nonempty rfl)
    | cons step restPath =>
        have impossible : step :: (restPath ++ tail) = [] := by
          simpa using decomposition.symm
        cases impossible
  · obtain ⟨prefixShape, prefixMember⟩ :=
      closed entry later head tail decomposition nonempty
    exact ⟨prefixShape, List.mem_cons_of_mem _ prefixMember⟩

/-- Prefixing every entry by a step preserves nonempty-prefix closure when the
original table also declares its empty root. -/
theorem prefixes_map_cons (step : Step) {entries : List (Path × Shape)}
    (closed : PrefixClosedNonempty entries)
    (root : ∃ shape, ([], shape) ∈ entries) :
    PrefixClosedNonempty (entries.map fun entry => (step :: entry.1, entry.2)) := by
  intro entry member head tail decomposition nonempty
  obtain ⟨original, originalMember, same⟩ := List.mem_map.mp member
  obtain ⟨rootShape, rootMember⟩ := root
  cases head with
  | nil => exact False.elim (nonempty rfl)
  | cons first restHead =>
      have entryPath : entry.1 = first :: (restHead ++ tail) := decomposition
      have samePath : step :: original.1 = first :: (restHead ++ tail) := by
        calc step :: original.1 = ((step :: original.1, original.2) : Path × Shape).1 := rfl
        _ = entry.1 := congrArg Prod.fst same
        _ = first :: (restHead ++ tail) := entryPath
      have equal : step = first := (List.cons.inj samePath).1
      subst equal
      have inner : original.1 = restHead ++ tail := (List.cons.inj samePath).2
      by_cases headEmpty : restHead = []
      · subst restHead
        refine ⟨rootShape, List.mem_map.mpr ⟨([], rootShape), rootMember, rfl⟩⟩
      · obtain ⟨prefixShape, prefixMember⟩ :=
          closed original originalMember restHead tail inner headEmpty
        exact ⟨prefixShape, List.mem_map.mpr ⟨(restHead, prefixShape), prefixMember, rfl⟩⟩

theorem prefixes_flatMap {α : Type} (items : List α) (pieces : α → List (Path × Shape))
    (closed : ∀ item ∈ items, PrefixClosedNonempty (pieces item)) :
    PrefixClosedNonempty (items.flatMap pieces) := by
  intro entry member head tail decomposition nonempty
  obtain ⟨item, itemMember, inside⟩ := List.mem_flatMap.mp member
  obtain ⟨shape, prefixMember⟩ :=
    closed item itemMember entry inside head tail decomposition nonempty
  exact ⟨shape, List.mem_flatMap.mpr ⟨item, itemMember, prefixMember⟩⟩

theorem prefixes_optionalEntries {entries : List (Path × Shape)}
    (closed : PrefixClosedNonempty entries) :
    PrefixClosedNonempty (optionalEntries entries) := by
  intro entry member head tail decomposition nonempty
  obtain ⟨original, originalMember, same⟩ := List.mem_map.mp member
  obtain ⟨pathSame, _⟩ := Prod.mk.inj same
  obtain ⟨headShape, headMember⟩ :=
    closed original originalMember head tail (by rw [pathSame]; exact decomposition) nonempty
  refine ⟨if head = [] then .optional else headShape, ?_⟩
  exact List.mem_map.mpr ⟨(head, headShape), headMember, by simp [optionalEntries]⟩

/-- Every layout declares every nonempty proper prefix of its entries. -/
theorem layout_prefixes (layout : Layout) : PrefixClosedNonempty layout.entries := by
  match layout with
  | .atom => rw [Layout.entries]; exact prefixes_root_cons prefixes_nil
  | .record fields =>
      rw [Layout.entries]
      apply prefixes_root_cons
      apply prefixes_flatMap
      intro field fieldMember
      exact prefixes_map_cons (.field field.1) (layout_prefixes field.2)
        (Layout.entries_root field.2)
  | .optional payload =>
      rw [Layout.entries]
      exact prefixes_optionalEntries (layout_prefixes payload)
  | .dense length element =>
      rw [Layout.entries]
      apply prefixes_root_cons
      apply prefixes_flatMap
      intro index indexMember
      exact prefixes_map_cons (.index index) (layout_prefixes element)
        (Layout.entries_root element)
  | .sparse capacity element =>
      rw [Layout.entries]
      apply prefixes_root_cons
      apply prefixes_flatMap
      intro index indexMember
      exact prefixes_map_cons (.index index)
        (prefixes_optionalEntries (layout_prefixes element))
        (by
          obtain ⟨shape, member⟩ := Layout.entries_root element
          exact ⟨.optional, List.mem_map.mpr ⟨([], shape), member, by simp [optionalEntries]⟩⟩)
termination_by sizeOf layout
decreasing_by
  all_goals simp_wf
  any_goals omega
  have pairBound := List.sizeOf_lt_of_mem (by assumption : (_, _) ∈ _)
  have componentBound : sizeOf field.snd < sizeOf (field.fst, field.snd) := by
    simp
    omega
  omega

/-- Every layout declares all proper prefixes of its entries. -/
theorem layout_prefixClosed (layout : Layout) : PrefixClosed layout := by
  constructor
  intro entry member head tail decomposition nonempty
  by_cases root : head = []
  · subst head
    exact Layout.entries_root layout
  · exact layout_prefixes layout entry member head tail decomposition root

end

end Cyna.Theory
