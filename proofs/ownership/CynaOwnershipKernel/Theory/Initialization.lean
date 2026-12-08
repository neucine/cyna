import CynaOwnershipKernel.Theory.Regions

namespace Cyna.Theory

/-- `RootEntry layout` records that the declared entry list contains the base. -/
structure RootEntry (layout : Layout) : Prop where
  present : ∃ shape, ([], shape) ∈ layout.entries

/-- Every layout declares its root. -/
theorem Layout.entries_root (layout : Layout) : ∃ shape, ([], shape) ∈ layout.entries := by
  cases layout with
  | atom => exact ⟨.owned, by simp [Layout.entries]⟩
  | record fields => exact ⟨.owned, by simp [Layout.entries]⟩
  | optional payload =>
      obtain ⟨shape, member⟩ := Layout.entries_root payload
      refine ⟨.optional, ?_⟩
      rw [Layout.entries]
      refine List.mem_map.mpr ⟨([], shape), member, ?_⟩
      simp [optionalEntries]
  | dense length element => exact ⟨.owned, by simp [Layout.entries]⟩
  | sparse capacity element => exact ⟨.owned, by simp [Layout.entries]⟩

/-- Every proper prefix of a declared path is declared. -/
structure PrefixClosed (layout : Layout) : Prop where
  closed : ∀ (entry : Path × Shape), entry ∈ layout.entries →
    ∀ (head tail : Path), entry.1 = head ++ tail → tail ≠ [] →
      ∃ shape, (head, shape) ∈ layout.entries

/-- Every proper prefix of `path`, including the base itself, is full. -/
def AncestorsFull (state : Static) (base : Place) (path : Path) : Prop :=
  ∀ (head tail : Path), path = head ++ tail → head ≠ path →
    state.slots (under base head) = .full

theorem AncestorsFull.first {state : Static} {base : Place} {step : Step} {rest : Path}
    (ancestors : AncestorsFull state base (step :: rest)) :
    state.slots base = .full := by
  have result := ancestors [] (step :: rest) (by simp) (by simp)
  simpa [under] using result

theorem AncestorsFull.tail {state : Static} {base : Place} {step : Step} {rest : Path}
    (ancestors : AncestorsFull state base (step :: rest)) :
    AncestorsFull state (under base [step]) rest := by
  intro head tail decomposition proper
  have extended : step :: rest = (step :: head) ++ tail := by simp [decomposition]
  have proper' : step :: head ≠ step :: rest := by
    intro equal
    apply proper
    exact List.cons.inj equal |>.2
  have result := ancestors (step :: head) tail extended proper'
  simpa [under] using result

/-- A finite layout is physically initialized at `base` when each declared
place that is still present has the status its declaration promises and all of
its ancestors are full.  A place may become unavailable (for example by a legal
leaf drop); the obligations are only about places that remain present. -/
structure LayoutInitialized (state : Static) (base : Place) (layout : Layout) : Prop where
  rootDefined : state.slots base = .unavailable ∨
    state.slots base = .empty ∨ state.slots base = .full
  ownedPresent : ∀ (entry : Path × Shape), entry ∈ layout.entries → entry.2 = .owned →
    state.slots (under base entry.1) ≠ .unavailable →
    state.slots (under base entry.1) = .full
  optionalPresent : ∀ (entry : Path × Shape), entry ∈ layout.entries → entry.2 = .optional →
    state.slots (under base entry.1) ≠ .unavailable →
    state.slots (under base entry.1) = .empty ∨
    state.slots (under base entry.1) = .full
  ancestorsFull : ∀ (entry : Path × Shape), entry ∈ layout.entries →
    state.slots (under base entry.1) ≠ .unavailable →
      AncestorsFull state base entry.1
  emptyAbsent : state.slots base = .empty →
    ∀ (entry : Path × Shape), entry ∈ layout.entries → entry.1 ≠ [] →
      state.slots (under base entry.1) = .unavailable

theorem LayoutInitialized.owned_projection {state : Static} {base : Place} {layout : Layout}
    (initialized : LayoutInitialized state base layout) (entry : Path × Shape)
    (member : entry ∈ layout.entries) (owned : entry.2 = .owned)
    (present : state.slots (under base entry.1) ≠ .unavailable) :
    state.slots (under base entry.1) = .full :=
  initialized.ownedPresent entry member owned present

theorem LayoutInitialized.optional_projection {state : Static} {base : Place} {layout : Layout}
    (initialized : LayoutInitialized state base layout) (entry : Path × Shape)
    (member : entry ∈ layout.entries) (optional : entry.2 = .optional)
    (present : state.slots (under base entry.1) ≠ .unavailable) :
    state.slots (under base entry.1) = .empty ∨
      state.slots (under base entry.1) = .full :=
  initialized.optionalPresent entry member optional present

theorem LayoutInitialized.present_ancestors {state : Static} {base : Place} {layout : Layout}
    (initialized : LayoutInitialized state base layout) (entry : Path × Shape)
    (member : entry ∈ layout.entries) (head tail : Path) (decomposition : entry.1 = head ++ tail)
    (nonempty : tail ≠ []) (present : state.slots (under base entry.1) ≠ .unavailable) :
    state.slots (under base head) = .full :=
  initialized.ancestorsFull entry member present head tail decomposition
    (by
      intro same
      apply nonempty
      rw [same] at decomposition
      exact List.append_right_eq_self.mp decomposition.symm)

/-- Every declared entry below an unavailable root is unavailable. -/
theorem LayoutInitialized.rootAbsent {state : Static} {base : Place} {layout : Layout}
    (initialized : LayoutInitialized state base layout)
    (absent : state.slots base = .unavailable) :
    ∀ entry ∈ layout.entries, state.slots (under base entry.1) = .unavailable := by
  intro entry member
  by_cases root : entry.1 = []
  · simpa [under, root] using absent
  · cases value : state.slots (under base entry.1) with
    | unavailable => rfl
    | empty =>
        have nonempty : entry.1 ≠ [] := root
        have decomposed : entry.1 = [] ++ entry.1 := by simp
        have ancestors := initialized.ancestorsFull entry member (by rw [value]; simp)
        have baseFull : state.slots base = .full := by
          have result := ancestors [] entry.1 decomposed (by simpa using nonempty)
          simpa [under] using result
        rw [absent] at baseFull
        cases baseFull
    | full =>
        have nonempty : entry.1 ≠ [] := root
        have decomposed : entry.1 = [] ++ entry.1 := by simp
        have ancestors := initialized.ancestorsFull entry member (by rw [value]; simp)
        have baseFull : state.slots base = .full := by
          have result := ancestors [] entry.1 decomposed (by simpa using nonempty)
          simpa [under] using result
        rw [absent] at baseFull
        cases baseFull

/-- The side condition for dropping a leaf: the cleared place is not the root
and not a proper ancestor of any declared entry. -/
structure LeafDropSafe (base : Place) (layout : Layout) (place : Place) : Prop where
  rootDifferent : place ≠ base
  notAncestor : ∀ entry ∈ layout.entries, ∀ head tail,
    entry.1 = head ++ tail → head ≠ entry.1 → under base head ≠ place

/-- Clearing a leaf preserves nested initialization. -/
theorem LayoutInitialized.clearLeaf {state : Static} {base : Place} {layout : Layout}
    (initialized : LayoutInitialized state base layout) (place : Place)
    (safe : LeafDropSafe base layout place) :
    LayoutInitialized (setStatus state place .unavailable) base layout := by
  have rootSame : (setStatus state place .unavailable).slots base = state.slots base := by
    simp [setStatus, Ne.symm safe.rootDifferent]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rcases initialized.rootDefined with absent | empty | full
    · exact Or.inl (by rw [rootSame, absent])
    · exact Or.inr (Or.inl (by rw [rootSame, empty]))
    · exact Or.inr (Or.inr (by rw [rootSame, full]))
  · intro entry member owned present
    by_cases same : under base entry.1 = place
    · exfalso
      apply present
      simp [setStatus, same]
    · have unchanged : (setStatus state place .unavailable).slots (under base entry.1) =
          state.slots (under base entry.1) := by simp [setStatus, same]
      rw [unchanged]
      exact initialized.ownedPresent entry member owned (by
        intro absent; apply present; rw [unchanged, absent])
  · intro entry member optional present
    by_cases same : under base entry.1 = place
    · exfalso
      apply present
      simp [setStatus, same]
    · have unchanged : (setStatus state place .unavailable).slots (under base entry.1) =
          state.slots (under base entry.1) := by simp [setStatus, same]
      rw [unchanged]
      exact initialized.optionalPresent entry member optional (by
        intro absent; apply present; rw [unchanged, absent])
  · intro entry member present
    intro head tail decomposition proper
    have headDifferent : under base head ≠ place :=
      safe.notAncestor entry member head tail decomposition proper
    have unchanged : (setStatus state place .unavailable).slots (under base head) =
        state.slots (under base head) := by simp [setStatus, headDifferent]
    rw [unchanged]
    exact initialized.ancestorsFull entry member (by
      by_cases entrySame : under base entry.1 = place
      · exfalso; apply present; simp [setStatus, entrySame]
      · intro absent
        apply present
        simp [setStatus, entrySame]
        exact absent) head tail decomposition proper
  · intro rootEmpty entry member nonempty
    by_cases same : under base entry.1 = place
    · simp [setStatus, same]
    · simp [setStatus, same]
      exact initialized.emptyAbsent (by simpa [rootSame] using rootEmpty) entry member nonempty

/-- A whole-region move preserves nested initialization at the destination and
leaves the source root unavailable, so every source entry is cleared. -/
theorem region_transport_initialized (state : Static) (source destination : Place)
    (layout : Layout) (distinct : source.root ≠ destination.root)
    (unique : (layout.entries.map Prod.fst).Nodup)
    (rootEntry : RootEntry layout) (closed : PrefixClosed layout)
    (initialized : LayoutInitialized state source layout)
    (vacant : ∀ entry ∈ layout.entries, state.slots (under destination entry.1) = .unavailable) :
    LayoutInitialized (regionStatic source destination layout.entries state) destination layout ∧
    (regionStatic source destination layout.entries state).slots source = .unavailable ∧
    (∀ entry ∈ layout.entries,
      (regionStatic source destination layout.entries state).slots
        (under source entry.1) = .unavailable) := by
  have mirror : ∀ entry ∈ layout.entries,
      (regionStatic source destination layout.entries state).slots (under destination entry.1) =
        state.slots (under source entry.1) := fun entry member =>
    (region_statuses source destination layout.entries state distinct unique entry member).2
  have cleared : ∀ entry ∈ layout.entries,
      (regionStatic source destination layout.entries state).slots (under source entry.1) =
        .unavailable := fun entry member =>
    (region_statuses source destination layout.entries state distinct unique entry member).1
  obtain ⟨_, rootMember⟩ := rootEntry.present
  have rootEquals : (regionStatic source destination layout.entries state).slots destination =
      state.slots source := by
    simpa [under] using mirror ([], _) rootMember
  have sourceRoot : (regionStatic source destination layout.entries state).slots source =
      .unavailable := by
    simpa [under] using cleared ([], _) rootMember
  refine ⟨?_, sourceRoot, cleared⟩
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rcases initialized.rootDefined with absent | empty | full
    · exact Or.inl (by rw [rootEquals, absent])
    · exact Or.inr (Or.inl (by rw [rootEquals, empty]))
    · exact Or.inr (Or.inr (by rw [rootEquals, full]))
  · intro entry member owned present
    have sourcePresent : state.slots (under source entry.1) ≠ .unavailable := by
      intro absent; apply present; rw [mirror entry member, absent]
    rw [mirror entry member]
    exact initialized.ownedPresent entry member owned sourcePresent
  · intro entry member optional present
    have sourcePresent : state.slots (under source entry.1) ≠ .unavailable := by
      intro absent; apply present; rw [mirror entry member, absent]
    rw [mirror entry member]
    exact initialized.optionalPresent entry member optional sourcePresent
  · intro entry member present
    have sourcePresent : state.slots (under source entry.1) ≠ .unavailable := by
      intro absent; apply present; rw [mirror entry member, absent]
    have sourceAncestors := initialized.ancestorsFull entry member sourcePresent
    intro head tail decomposition proper
    obtain ⟨headShape, headMember⟩ :=
      closed.closed entry member head tail decomposition
        (by intro empty; apply proper; rw [decomposition, empty, List.append_nil])
    rw [mirror (head, headShape) headMember]
    exact sourceAncestors head tail decomposition proper
  · intro destinationEmpty entry member nonempty
    have sourceEmpty : state.slots source = .empty := by
      rw [← rootEquals]; exact destinationEmpty
    rw [mirror entry member]
    exact initialized.emptyAbsent sourceEmpty entry member nonempty

theorem setStatus_ne (state : Static) (written place : Place) (status : Status)
    (different : place ≠ written) :
    (setStatus state written status).slots place = state.slots place := by
  simp [setStatus, different]

/-- Optional-region take preserves nested initialization at both endpoints. -/
theorem optional_region_take_initialized (state : Static) (source destination : Place)
    (layout : Layout) (distinct : source.root ≠ destination.root)
    (unique : (layout.entries.map Prod.fst).Nodup)
    (rootEntry : RootEntry layout) (closed : PrefixClosed layout)
    (initialized : LayoutInitialized state source layout)
    (rootOptionalShape : ∀ entry ∈ layout.entries, entry.1 = [] → entry.2 = .optional)
    (rootPresent : state.slots source = .empty ∨ state.slots source = .full)
    (vacant : ∀ entry ∈ layout.entries, state.slots (under destination entry.1) = .unavailable) :
    LayoutInitialized (optionalRegionTakeStatic source destination layout.entries state)
        destination layout ∧
    LayoutInitialized (optionalRegionTakeStatic source destination layout.entries state)
        source layout := by
  obtain ⟨destinationInitialized, _, _⟩ :=
    region_transport_initialized state source destination layout distinct unique rootEntry closed
      initialized vacant
  have destinationUntouched : ∀ place, place ≠ source →
      (optionalRegionTakeStatic source destination layout.entries state).slots place =
        (regionStatic source destination layout.entries state).slots place := by
    intro place different; exact setStatus_ne _ _ _ _ different
  have destinationDifferent : ∀ entry ∈ layout.entries, under destination entry.1 ≠ source := by
    intro entry member
    simpa [under_nil] using under_distinct_roots destination source entry.1 [] (Ne.symm distinct)
  have rootDifferent : destination ≠ source := by
    intro same; exact distinct (congrArg Place.root same).symm
  refine ⟨?_, ?_⟩
  · have rootSame : (optionalRegionTakeStatic source destination layout.entries state).slots
        destination =
        (regionStatic source destination layout.entries state).slots destination :=
      destinationUntouched destination rootDifferent
    refine ⟨?_, ?_, ?_, ?_, ?_⟩
    · rw [rootSame]; exact destinationInitialized.rootDefined
    · intro entry member owned present
      have untouched := destinationUntouched (under destination entry.1)
        (destinationDifferent entry member)
      have transportedPresent : (regionStatic source destination layout.entries state).slots
          (under destination entry.1) ≠ .unavailable := by
        intro absent; apply present; rw [untouched, absent]
      rw [untouched]
      exact destinationInitialized.ownedPresent entry member owned transportedPresent
    · intro entry member optional present
      have untouched := destinationUntouched (under destination entry.1)
        (destinationDifferent entry member)
      have transportedPresent : (regionStatic source destination layout.entries state).slots
          (under destination entry.1) ≠ .unavailable := by
        intro absent; apply present; rw [untouched, absent]
      rw [untouched]
      exact destinationInitialized.optionalPresent entry member optional transportedPresent
    · intro entry member present
      have untouched := destinationUntouched (under destination entry.1)
        (destinationDifferent entry member)
      have transportedPresent : (regionStatic source destination layout.entries state).slots
          (under destination entry.1) ≠ .unavailable := by
        intro absent; apply present; rw [untouched, absent]
      intro head tail decomposition proper
      have headDifferent : under destination head ≠ source := by
        intro same; exact distinct (congrArg Place.root same).symm
      rw [destinationUntouched _ headDifferent]
      exact destinationInitialized.ancestorsFull entry member transportedPresent
        head tail decomposition proper
    · intro destinationEmpty entry member nonempty
      have untouched := destinationUntouched (under destination entry.1)
        (destinationDifferent entry member)
      have transportedEmpty : (regionStatic source destination layout.entries state).slots
          destination = .empty := by
        rw [← destinationUntouched destination rootDifferent]
        exact destinationEmpty
      rw [untouched]
      exact destinationInitialized.emptyAbsent transportedEmpty entry member nonempty
  · have sourceEmpty : (optionalRegionTakeStatic source destination layout.entries state).slots
        source = .empty := optional_region_take_source _ _ _ _
    have sourceEntriesAbsent : ∀ entry ∈ layout.entries, entry.1 ≠ [] →
        (optionalRegionTakeStatic source destination layout.entries state).slots
          (under source entry.1) = .unavailable := by
      intro entry member nonempty
      exact optional_region_take_descendant source destination layout.entries state entry
        distinct unique member nonempty
    refine ⟨Or.inr (Or.inl sourceEmpty), ?_, ?_, ?_, ?_⟩
    · intro entry member owned present
      by_cases root : entry.1 = []
      · have optional := rootOptionalShape entry member root
        rw [optional] at owned
        cases owned
      · exact False.elim (present (sourceEntriesAbsent entry member root))
    · intro entry member optional present
      by_cases root : entry.1 = []
      · have rootSlot : under source entry.1 = source := by simp [under, root]
        exact Or.inl (by rw [rootSlot]; exact sourceEmpty)
      · exact False.elim (present (sourceEntriesAbsent entry member root))
    · intro entry member present
      by_cases root : entry.1 = []
      · intro head tail decomposition proper
        cases head with
        | nil => exact False.elim (proper (by simp [root]))
        | cons step rest => simp [root] at decomposition
      · exact False.elim (present (sourceEntriesAbsent entry member root))
    · intro rootEmpty entry member nonempty
      exact sourceEntriesAbsent entry member nonempty

/-- Whole optional-region take with runtime and nested-layout guarantees. -/
theorem optional_region_take_initialized_sound (context : Context) (source destination : Place)
    (layout : Layout) (state : Static) (runtime : Runtime)
    (distinct : source.root ≠ destination.root)
    (unique : (layout.entries.map Prod.fst).Nodup)
    (rootEntry : RootEntry layout) (closed : PrefixClosed layout)
    (rootOptional : ([], .optional) ∈ layout.entries)
    (rootOptionalShape : ∀ entry ∈ layout.entries, entry.1 = [] → entry.2 = .optional)
    (sourceOptional : context source = some .optional)
    (sourceDeclared : DeclaredAt context source layout.entries)
    (destinationDeclared : DeclaredAt context destination layout.entries)
    (initialized : LayoutInitialized state source layout)
    (rootPresent : state.slots source = .empty ∨ state.slots source = .full)
    (vacant : ∀ entry ∈ layout.entries, state.slots (under destination entry.1) = .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination)
    (related : Related state runtime) (capabilities : CapSafe context state) :
    ∃ final, run context (optionalRegionTakeCode source destination layout.entries) runtime = .ok final ∧
      Related (optionalRegionTakeStatic source destination layout.entries state) final ∧
      CapSafe context (optionalRegionTakeStatic source destination layout.entries state) ∧
      LayoutInitialized (optionalRegionTakeStatic source destination layout.entries state)
        destination layout ∧
      LayoutInitialized (optionalRegionTakeStatic source destination layout.entries state)
        source layout := by
  obtain ⟨final, executed, preserved, safe⟩ :=
    optional_region_take_sound context source destination layout.entries state runtime distinct
      unique rootOptional sourceOptional sourceDeclared destinationDeclared vacant sourceLoans
      destinationLoans related capabilities
  obtain ⟨destinationInitialized, sourceInitialized⟩ :=
    optional_region_take_initialized state source destination layout distinct unique rootEntry
      closed initialized rootOptionalShape rootPresent vacant
  exact ⟨final, executed, preserved, safe, destinationInitialized, sourceInitialized⟩

end Cyna.Theory

namespace Cyna.Theory

/-- Once every declared entry has been cleared, nested initialization holds
vacuously.  This is the post-state of ordered aggregate cleanup. -/
theorem cleanup_initialized {state : Static} {base : Place} {layout : Layout}
    (rootEntry : RootEntry layout)
    (cleared : ∀ entry ∈ layout.entries, state.slots (under base entry.1) = .unavailable) :
    LayoutInitialized state base layout := by
  obtain ⟨shape, member⟩ := rootEntry.present
  have rootAbsent : state.slots base = .unavailable := by
    simpa [under] using cleared ([], shape) member
  refine ⟨Or.inl rootAbsent, ?_, ?_, ?_, ?_⟩
  · intro entry member owned present
    exact False.elim (present (cleared entry member))
  · intro entry member optional present
    exact False.elim (present (cleared entry member))
  · intro entry member present
    exact False.elim (present (cleared entry member))
  · intro rootEmpty entry member nonempty
    exact cleared entry member

/-- Aggregate cleanup re-establishes nested initialization, independent of the
initial status of optional entries. -/
theorem aggregate_cleanup_initialized (state : Static) (root : Root) (layout : Layout) :
    LayoutInitialized (cleanupStatic (layoutPlaces root layout) state) ⟨root, []⟩ layout := by
  apply cleanup_initialized (rootEntry := ⟨Layout.entries_root layout⟩)
  intro entry member
  rw [cleanup_status]
  have present : ⟨root, entry.1⟩ ∈ layoutPlaces root layout :=
    List.mem_map.mpr ⟨entry, (cleanup_entry_membership layout entry).mpr member, rfl⟩
  simp [under, present]

end Cyna.Theory
