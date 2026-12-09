import CynaOwnershipKernel.Theory.CleanupExactness

namespace Cyna.Theory

/-- `Precedes first second entries` says that some declaration of `first`
occurs before some declaration of `second` in a list of layout entries. -/
inductive Precedes (first second : Path) : List (Path × Shape) → Prop where
  | head {shape rest} : second ∈ rest.map Prod.fst →
      Precedes first second ((first, shape) :: rest)
  | tail {entry rest} : Precedes first second rest →
      Precedes first second (entry :: rest)

theorem Precedes.prepend {first second : Path} {leading entries : List (Path × Shape)}
    (precedes : Precedes first second entries) :
    Precedes first second (leading ++ entries) := by
  induction leading with
  | nil => simpa using precedes
  | cons entry rest hypothesis => exact .tail hypothesis

theorem Precedes.append {first second : Path} {entries suffix : List (Path × Shape)}
    (precedes : Precedes first second entries) :
    Precedes first second (entries ++ suffix) := by
  induction precedes with
  | @head shape rest member =>
      change Precedes first second (((first, shape) :: rest) ++ suffix)
      rw [List.cons_append]
      apply Precedes.head
      rw [List.map_append]
      exact List.mem_append.mpr (Or.inl member)
  | @tail entry rest previous hypothesis => exact .tail hypothesis

theorem Precedes.of_cons_mem {first second : Path} {shape : Shape}
    {rest : List (Path × Shape)} (member : second ∈ rest.map Prod.fst) :
    Precedes first second ((first, shape) :: rest) :=
  .head member

theorem Precedes.mem_head {first second : Path} {entries : List (Path × Shape)}
    (precedes : Precedes first second entries) :
    first ∈ entries.map Prod.fst ∧ second ∈ entries.map Prod.fst := by
  induction precedes with
  | @head shape rest member =>
      exact ⟨by simp, by simp [member]⟩
  | @tail entry rest previous hypothesis =>
      exact ⟨by simp [hypothesis.1], by simp [hypothesis.2]⟩

theorem Precedes.map_path {first second : Path} {entries : List (Path × Shape)}
    {transform : Path × Shape → Path × Shape}
    (path : ∀ entry, (transform entry).1 = entry.1)
    (precedes : Precedes first second entries) :
    Precedes first second (entries.map transform) := by
  induction precedes with
  | @head shape rest member =>
      have mapped : second ∈ ((rest.map transform).map Prod.fst) := by
        rw [List.map_map]
        simpa [Function.comp_def, path] using member
      cases equal : transform (first, shape) with
      | mk transformedPath transformedShape =>
          have samePath : transformedPath = first := by
            simpa [equal] using path (first, shape)
          simp only [List.map_cons, equal]
          subst samePath
          exact .head mapped
  | @tail entry rest previous hypothesis =>
      cases equal : transform entry with
      | mk transformedPath transformedShape =>
          rw [List.map_cons, equal]
          exact .tail hypothesis

theorem Precedes.map_prefix (leading : Path) {first second : Path}
    {entries : List (Path × Shape)} (precedes : Precedes first second entries) :
    Precedes (leading ++ first) (leading ++ second)
      (entries.map fun entry => (leading ++ entry.1, entry.2)) := by
  induction precedes with
  | @head shape rest member =>
      have mapped : leading ++ second ∈
          (rest.map fun entry => (leading ++ entry.1, entry.2)).map Prod.fst := by
        obtain ⟨entry, entryMember, path⟩ := List.mem_map.mp member
        refine List.mem_map.mpr ⟨(leading ++ entry.1, entry.2), ?_, ?_⟩
        · exact List.mem_map.mpr ⟨entry, entryMember, rfl⟩
        · simp [path]
      exact Precedes.head mapped
  | @tail entry rest previous hypothesis =>
      exact .tail hypothesis

theorem Precedes.flatMap_of_mem {α : Type} {first second : Path}
    {items : List α} {pieces : α → List (Path × Shape)} {item : α}
    (member : item ∈ items) (precedes : Precedes first second (pieces item)) :
    Precedes first second (items.flatMap pieces) := by
  induction items with
  | nil => cases member
  | cons head tail hypothesis =>
      rw [List.flatMap_cons]
      rcases List.mem_cons.mp member with same | later
      · subst same
        exact Precedes.append precedes
      · exact Precedes.prepend (hypothesis later)

theorem Precedes.before_singleton {first second : Path} {shape : Shape}
    {entries : List (Path × Shape)} (member : first ∈ entries.map Prod.fst) :
    Precedes first second (entries ++ [(second, shape)]) := by
  obtain ⟨⟨foundPath, foundShape⟩, foundMember, same⟩ := List.mem_map.mp member
  have foundPathEq : foundPath = first := same
  obtain ⟨leading, trailing, split⟩ := List.append_of_mem foundMember
  have target : entries ++ [(second, shape)] =
      leading ++ (first, foundShape) :: (trailing ++ [(second, shape)]) := by
    rw [split]
    simp only [List.cons_append, List.append_assoc]
    rw [foundPathEq]
  rw [target]
  exact Precedes.prepend (Precedes.of_cons_mem (by simp))

theorem Precedes.before_own_root {entries : List (Path × Shape)} {path : Path}
    (member : path ∈ entries.map Prod.fst) :
    Precedes path [] (entries ++ [([], .owned)]) :=
  Precedes.before_singleton member

theorem Precedes.lift_step {child : Layout} {first second : Path}
    (precedes : Precedes first second child.cleanupEntries) (step : Step) :
    Precedes (step :: first) (step :: second)
      (child.cleanupEntries.map fun entry => (step :: entry.1, entry.2)) := by
  simpa using Precedes.map_prefix [step] precedes

/-- Every proper declared descendant is scheduled before every declared
ancestor in the generated cleanup order. -/
theorem cleanupEntries_child_before_parent (layout : Layout) :
    ∀ (member : Path × Shape) (parent : Path) (step : Step) (tail : Path),
      member ∈ layout.entries → member.1 = parent ++ (step :: tail) →
        Precedes member.1 parent layout.cleanupEntries := by
  match layout with
  | .atom =>
      intro member parent step tail memberPath decomposition
      simp [Layout.entries] at memberPath
      have empty : member.1 = [] := by rw [memberPath]
      rw [empty] at decomposition
      have lengths := congrArg List.length decomposition
      simp at lengths
  | .record fields =>
      intro member parent step tail memberPath decomposition
      rw [Layout.entries, List.mem_cons] at memberPath
      rcases memberPath with root | nested
      · have empty : member.1 = [] := by rw [root]
        rw [empty] at decomposition
        have lengths := congrArg List.length decomposition
        simp at lengths
      · obtain ⟨field, fieldMember, childMember⟩ := List.mem_flatMap.mp nested
        obtain ⟨entry, entryMember, same⟩ := List.mem_map.mp childMember
        have memberEq : member = (.field field.1 :: entry.1, entry.2) := by
          rw [← same]
        subst member
        cases parent with
        | nil =>
            have inside : (.field field.1 :: entry.1) ∈
                (fields.flatMap fun field => field.2.cleanupEntries.map
                  (fun entry => (.field field.1 :: entry.1, entry.2))).map Prod.fst := by
              refine List.mem_map.mpr ⟨(.field field.1 :: entry.1, entry.2), ?_, rfl⟩
              exact List.mem_flatMap.mpr ⟨field, fieldMember,
                List.mem_map.mpr ⟨entry,
                  (cleanup_entry_membership field.2 entry).mpr entryMember, rfl⟩⟩
            rw [Layout.cleanupEntries]
            exact Precedes.before_own_root inside
        | cons parentStep rest =>
            rw [List.cons_append] at decomposition
            have heads := (List.cons.inj decomposition).1
            have tails := (List.cons.inj decomposition).2
            cases parentStep with
            | field name =>
                cases heads
                have childBefore := cleanupEntries_child_before_parent field.2
                  (entry.1, entry.2) rest step tail entryMember (by simpa using tails)
                have lifted := Precedes.lift_step childBefore (.field field.1)
                have inside : Precedes (.field field.1 :: entry.1) (.field field.1 :: rest)
                    (fields.flatMap fun field => field.2.cleanupEntries.map
                      (fun entry => (.field field.1 :: entry.1, entry.2))) :=
                  Precedes.flatMap_of_mem fieldMember lifted
                rw [Layout.cleanupEntries]
                exact Precedes.append inside
            | index index =>
                cases heads
  | .optional payload =>
      intro member parent step tail memberPath decomposition
      rw [Layout.entries, optionalEntries] at memberPath
      obtain ⟨entry, entryMember, same⟩ := List.mem_map.mp memberPath
      have memberEq : member = (entry.1, if entry.1 = [] then .optional else entry.2) := by
        rw [← same]
      subst member
      have childBefore := cleanupEntries_child_before_parent payload entry parent step tail
        entryMember decomposition
      rw [Layout.cleanupEntries, optionalEntries]
      exact Precedes.map_path (fun value => by simp) childBefore
  | .dense length element =>
      intro member parent step tail memberPath decomposition
      rw [Layout.entries, List.mem_cons] at memberPath
      rcases memberPath with root | nested
      · have empty : member.1 = [] := by rw [root]
        rw [empty] at decomposition
        have lengths := congrArg List.length decomposition
        simp at lengths
      · obtain ⟨index, indexMember, childMember⟩ := List.mem_flatMap.mp nested
        obtain ⟨entry, entryMember, same⟩ := List.mem_map.mp childMember
        have memberEq : member = (.index index :: entry.1, entry.2) := by
          rw [← same]
        subst member
        cases parent with
        | nil =>
            have inside : (.index index :: entry.1) ∈
                ((List.range length).flatMap fun index => element.cleanupEntries.map
                  (fun entry => (.index index :: entry.1, entry.2))).map Prod.fst := by
              refine List.mem_map.mpr ⟨(.index index :: entry.1, entry.2), ?_, rfl⟩
              exact List.mem_flatMap.mpr ⟨index, indexMember,
                List.mem_map.mpr ⟨entry,
                  (cleanup_entry_membership element entry).mpr entryMember, rfl⟩⟩
            rw [Layout.cleanupEntries]
            exact Precedes.before_own_root inside
        | cons parentStep rest =>
            rw [List.cons_append] at decomposition
            have heads := (List.cons.inj decomposition).1
            have tails := (List.cons.inj decomposition).2
            cases parentStep with
            | index parentIndex =>
                cases heads
                have childBefore := cleanupEntries_child_before_parent element
                  (entry.1, entry.2) rest step tail entryMember (by simpa using tails)
                have lifted := Precedes.lift_step childBefore (.index index)
                have inside : Precedes (.index index :: entry.1) (.index index :: rest)
                    ((List.range length).flatMap fun index => element.cleanupEntries.map
                      (fun entry => (.index index :: entry.1, entry.2))) :=
                  Precedes.flatMap_of_mem indexMember lifted
                rw [Layout.cleanupEntries]
                exact Precedes.append inside
            | field name =>
                cases heads
  | .sparse capacity element =>
      intro member parent step tail memberPath decomposition
      rw [Layout.entries, List.mem_cons] at memberPath
      rcases memberPath with root | nested
      · have empty : member.1 = [] := by rw [root]
        rw [empty] at decomposition
        have lengths := congrArg List.length decomposition
        simp at lengths
      · obtain ⟨index, indexMember, childMember⟩ := List.mem_flatMap.mp nested
        obtain ⟨entry, entryMember, same⟩ := List.mem_map.mp childMember
        rw [optionalEntries] at entryMember
        obtain ⟨original, originalMember, originalSame⟩ := List.mem_map.mp entryMember
        have entryPath : entry.1 = original.1 := by
          exact (congrArg Prod.fst originalSame).symm
        have memberPathSame : member.1 = .index index :: original.1 := by
          rw [← congrArg Prod.fst same]
          simp [entryPath]
        cases parent with
        | nil =>
            have optionalMember : optionalEntry original ∈ optionalEntries element.cleanupEntries :=
              List.mem_map.mpr ⟨original,
                (cleanup_entry_membership element original).mpr originalMember, rfl⟩
            have inside : member.1 ∈
                ((List.range capacity).flatMap fun index =>
                  (optionalEntries element.cleanupEntries).map
                    (fun entry => (.index index :: entry.1, entry.2))).map Prod.fst := by
              refine List.mem_map.mpr ⟨(member.1, (optionalEntry original).2), ?_, rfl⟩
              rw [memberPathSame]
              exact List.mem_flatMap.mpr ⟨index, indexMember,
                List.mem_map.mpr ⟨optionalEntry original, optionalMember, rfl⟩⟩
            rw [Layout.cleanupEntries]
            have before := Precedes.before_own_root inside
            simpa [memberPathSame] using before
        | cons parentStep rest =>
            rw [memberPathSame, List.cons_append] at decomposition
            have heads := (List.cons.inj decomposition).1
            have tails := (List.cons.inj decomposition).2
            cases parentStep with
            | index parentIndex =>
                cases heads
                have tailDecomposition : original.1 = rest ++ step :: tail := by
                  simpa using (List.cons.inj decomposition).2
                have childBefore := cleanupEntries_child_before_parent element original rest step tail
                  originalMember tailDecomposition
                have liftedOptional := Precedes.map_path
                  (transform := optionalEntry) (fun value => by simp [optionalEntry]) childBefore
                have lifted : Precedes (.index index :: original.1) (.index index :: rest)
                    ((optionalEntries element.cleanupEntries).map
                      (fun entry => (.index index :: entry.1, entry.2))) := by
                  change Precedes (.index index :: original.1) (.index index :: rest)
                    ((element.cleanupEntries.map optionalEntry).map
                      (fun entry => (.index index :: entry.1, entry.2)))
                  rw [List.map_map]
                  simpa using Precedes.map_prefix [.index index] liftedOptional
                have inside : Precedes member.1 (.index index :: rest)
                    ((List.range capacity).flatMap fun index =>
                      (optionalEntries element.cleanupEntries).map
                        (fun entry => (.index index :: entry.1, entry.2))) := by
                  rw [memberPathSame]
                  exact Precedes.flatMap_of_mem indexMember lifted
                rw [Layout.cleanupEntries]
                exact Precedes.append inside
            | field name =>
                cases heads
  termination_by sizeOf layout
  decreasing_by
    all_goals simp_wf
    have pairBound := List.sizeOf_lt_of_mem (by assumption : field ∈ fields)
    have componentBound : sizeOf field.2 < sizeOf field := by cases field; simp; omega
    all_goals omega

/-- The layout cleanup schedule is exact and postorder: every declared place
appears once, and every proper descendant appears before every declared
ancestor. -/
structure OrderedCleanupSchedule (root : Root) (layout : Layout) : Prop extends
    ExactCleanupSchedule root layout where
  ordered : ∀ (member : Path × Shape) (parent : Path) (step : Step) (tail : Path),
    member ∈ layout.entries → member.1 = parent ++ (step :: tail) →
      Precedes member.1 parent layout.cleanupEntries

theorem orderedCleanupSchedule (root : Root) (layout : Layout)
    (wellFormed : layout.WellFormed) : OrderedCleanupSchedule root layout where
  toExactCleanupSchedule := exactCleanupSchedule root layout wellFormed
  ordered := cleanupEntries_child_before_parent layout

/-- The checked aggregate cleanup endpoint with both exact coverage and
child-before-parent scheduling. -/
theorem aggregate_cleanup_ordered (context : Context) (root : Root) (layout : Layout)
    (state : Static) (runtime : Runtime) (wellFormed : layout.WellFormed)
    (declared : Declares context root layout)
    (available : state.slots ⟨root, []⟩ ≠ .unavailable)
    (loans : NoLoans state ⟨root, []⟩) (related : Related state runtime)
    (capabilities : CapSafe context state) (views : ViewSafe state)
    (aliases : AliasSafety state) :
    ∃ final, dropAggregate context root layout runtime = .ok final ∧
      OwnershipGuarantees context (cleanupStatic (layoutPlaces root layout) state) final ∧
      StaticSafety context (cleanupStatic (layoutPlaces root layout) state) ∧
      LayoutInitialized (cleanupStatic (layoutPlaces root layout) state) ⟨root, []⟩ layout ∧
      (∀ place ∈ layoutPlaces root layout, status (final.slots place) = .unavailable) ∧
      (∀ entry ∈ layout.entries, status (final.slots ⟨root, entry.1⟩) = .unavailable) ∧
      OrderedCleanupSchedule root layout ∧
      (∀ entry ∈ layout.entries, (layoutPlaces root layout).count ⟨root, entry.1⟩ = 1) := by
  obtain ⟨final, executed, guarantees, safety, initialized, cleared, entriesCleared,
    exact, count⟩ :=
    aggregate_cleanup_exact context root layout state runtime wellFormed declared available
      loans related capabilities views aliases
  exact ⟨final, executed, guarantees, safety, initialized, cleared, entriesCleared,
    orderedCleanupSchedule root layout wellFormed, count⟩

end Cyna.Theory
