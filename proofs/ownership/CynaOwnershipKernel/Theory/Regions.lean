import CynaOwnershipKernel.Theory.Aggregate

namespace Cyna.Theory

noncomputable section

def under (base : Place) (path : Path) : Place := ⟨base.root, base.path ++ path⟩

/-- The immediate parent place.  A root place has itself as parent. -/
def parentPlace (place : Place) : Place := ⟨place.root, place.path.dropLast⟩

theorem parentPlace_nil (root : Root) : parentPlace ⟨root, []⟩ = ⟨root, []⟩ := by
  simp [parentPlace]

theorem parentPlace_cons (root : Root) (step : Step) (rest : Path) :
    parentPlace ⟨root, step :: rest⟩ = ⟨root, (step :: rest).dropLast⟩ := by
  rfl

theorem under_injective (base : Place) {first second : Path}
    (same : under base first = under base second) : first = second := by
  have paths := congrArg Place.path same
  exact List.append_cancel_left paths

theorem under_distinct_roots (source destination : Place) (first second : Path)
    (distinct : source.root ≠ destination.root) : under source first ≠ under destination second := by
  intro same
  have roots : (under source first).root = (under destination second).root := congrArg Place.root same
  exact distinct roots

theorem under_nil (base : Place) : under base [] = base := by
  cases base
  simp [under]

theorem under_root_ne_self {base : Place} {path : Path} (nonempty : path ≠ []) :
    under base path ≠ base := by
  intro same
  apply nonempty
  have paths := congrArg Place.path same
  simpa [under] using paths

theorem prefix_append (path suffix : Path) : Prefix path (path ++ suffix) := by
  induction path with
  | nil => exact .nil suffix
  | cons first rest hypothesis => exact .cons first hypothesis

theorem comparable_prefixes {first second target : Path}
    (left : Prefix first target) (right : Prefix second target) : Prefix first second ∨ Prefix second first := by
  induction left generalizing second with
  | nil target => exact Or.inl (.nil second)
  | cons step previous hypothesis =>
      cases right with
      | nil => exact Or.inr (.nil _)
      | cons step remaining =>
          rcases hypothesis remaining with forward | backward
          · exact Or.inl (.cons step forward)
          · exact Or.inr (.cons step backward)

theorem overlap_ancestor (base descendant other : Place)
    (roots : base.root = descendant.root) (path : Prefix base.path descendant.path)
    (overlap : Overlaps descendant other) : Overlaps base other := by
  refine ⟨roots.trans overlap.1, ?_⟩
  rcases overlap.2 with forward | backward
  · exact Or.inl (Prefix.trans path forward)
  · exact comparable_prefixes path backward

theorem no_loans_under (state : Static) (base : Place) (path : Path)
    (loans : NoLoans state base) : NoLoans state (under base path) := by
  constructor
  · intro identity source active overlap
    exact loans.1 identity source active (overlap_ancestor base (under base path) source rfl
      (prefix_append base.path path) overlap)
  · intro identity source active overlap
    exact loans.2 identity source active (overlap_ancestor base (under base path) source rfl
      (prefix_append base.path path) overlap)

def regionCode (source destination : Place) (entries : List (Path × Shape)) : List Instruction :=
  entries.map fun entry => .componentMove (under destination entry.1) (under source entry.1)

def regionStatic (source destination : Place) : List (Path × Shape) → Static → Static
  | [], state => state
  | entry :: rest, state => regionStatic source destination rest
      (setStatus (setStatus state (under source entry.1) .unavailable)
        (under destination entry.1) (state.slots (under source entry.1)))

def DeclaredAt (context : Context) (base : Place) (entries : List (Path × Shape)) : Prop :=
  ∀ entry ∈ entries, context (under base entry.1) = some entry.2

theorem region_transport_accepted (context : Context) (source destination : Place)
    (entries : List (Path × Shape)) (state : Static)
    (distinct : source.root ≠ destination.root) (unique : (entries.map Prod.fst).Nodup)
    (sourceDeclared : DeclaredAt context source entries)
    (destinationDeclared : DeclaredAt context destination entries)
    (vacant : ∀ entry ∈ entries, state.slots (under destination entry.1) = .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination) :
    Accepted context state (regionCode source destination entries)
      (regionStatic source destination entries state) := by
  induction entries generalizing state with
  | nil => exact .done state
  | cons first rest hypothesis =>
      have parts := List.nodup_cons.mp unique
      have nextVacant : ∀ entry ∈ rest,
          (setStatus (setStatus state (under source first.1) .unavailable)
            (under destination first.1) (state.slots (under source first.1))).slots
              (under destination entry.1) = .unavailable := by
        intro entry member
        have differentPath : entry.1 ≠ first.1 := by
          intro same
          exact parts.1 (List.mem_map.mpr ⟨entry, member, same⟩)
        have notDestination : under destination entry.1 ≠ under destination first.1 := by
          intro same
          exact differentPath (under_injective destination same)
        have notSource := under_distinct_roots destination source entry.1 first.1 (Ne.symm distinct)
        simpa [setStatus, notDestination, notSource] using vacant entry (by simp [member])
      refine .cons (.componentMove (sourceDeclared first (by simp)) (destinationDeclared first (by simp))
        (vacant first (by simp)) (under_distinct_roots source destination first.1 first.1 distinct)
        (no_loans_under state source first.1 sourceLoans)
        (no_loans_under state destination first.1 destinationLoans)) ?_
      exact hypothesis _ parts.2
        (fun entry member => sourceDeclared entry (by simp [member]))
        (fun entry member => destinationDeclared entry (by simp [member]))
        nextVacant sourceLoans destinationLoans

def moveAggregate (context : Context) (source destination : Place)
    (layout : Layout) (runtime : Runtime) : Except Fault Runtime :=
  match runtime.slots source with
  | .unavailable => .error .unavailable
  | _ => run context (regionCode source destination layout.entries) runtime

theorem aggregate_move_sound (context : Context) (source destination : Place)
    (layout : Layout) (state : Static) (runtime : Runtime)
    (distinct : source.root ≠ destination.root) (wellFormed : layout.WellFormed)
    (sourceDeclared : DeclaredAt context source layout.entries)
    (destinationDeclared : DeclaredAt context destination layout.entries)
    (vacant : ∀ entry ∈ layout.entries, state.slots (under destination entry.1) = .unavailable)
    (available : state.slots source ≠ .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination)
    (related : Related state runtime) (capabilities : CapSafe context state) :
    ∃ final, moveAggregate context source destination layout runtime = .ok final ∧
      Related (regionStatic source destination layout.entries state) final ∧
      CapSafe context (regionStatic source destination layout.entries state) := by
  have accepted := region_transport_accepted context source destination layout.entries state distinct wellFormed
    sourceDeclared destinationDeclared vacant sourceLoans destinationLoans
  obtain ⟨final, executed, preserved⟩ := accepted_sound accepted runtime related
  have runtimeAvailable : runtime.slots source ≠ .unavailable := by
    intro impossible
    have described := related.slots source
    simp [impossible, status] at described
    exact available described.symm
  refine ⟨final, ?_, preserved, accepted_cap_safe accepted capabilities⟩
  cases value : runtime.slots source <;> simp_all [moveAggregate]

theorem region_untouched (source destination : Place) (entries : List (Path × Shape))
    (state : Static) (place : Place)
    (outside : ∀ entry ∈ entries, place ≠ under source entry.1 ∧ place ≠ under destination entry.1) :
    (regionStatic source destination entries state).slots place = state.slots place := by
  induction entries generalizing state with
  | nil => rfl
  | cons first rest hypothesis =>
      rw [regionStatic, hypothesis _ (fun entry member => outside entry (by simp [member]))]
      simp [setStatus, (outside first (by simp)).1, (outside first (by simp)).2]

theorem region_statuses (source destination : Place) (entries : List (Path × Shape))
    (state : Static) (distinct : source.root ≠ destination.root)
    (unique : (entries.map Prod.fst).Nodup) (entry : Path × Shape) (member : entry ∈ entries) :
    (regionStatic source destination entries state).slots (under source entry.1) = .unavailable ∧
    (regionStatic source destination entries state).slots (under destination entry.1) =
      state.slots (under source entry.1) := by
  induction entries generalizing state with
  | nil => simp at member
  | cons first rest hypothesis =>
      have parts := List.nodup_cons.mp unique
      have differentPath : ∀ other ∈ rest, other.1 ≠ first.1 := by
        intro other present equal
        exact parts.1 (List.mem_map.mpr ⟨other, present, equal⟩)
      rcases List.mem_cons.mp member with same | later
      · subst entry
        have sourceOutside : ∀ other ∈ rest,
            under source first.1 ≠ under source other.1 ∧ under source first.1 ≠ under destination other.1 := by
          intro other present
          exact ⟨fun equal => differentPath other present (under_injective source equal).symm,
            under_distinct_roots source destination first.1 other.1 distinct⟩
        have destinationOutside : ∀ other ∈ rest,
            under destination first.1 ≠ under source other.1 ∧ under destination first.1 ≠ under destination other.1 := by
          intro other present
          exact ⟨under_distinct_roots destination source first.1 other.1 (Ne.symm distinct),
            fun equal => differentPath other present (under_injective destination equal).symm⟩
        constructor
        · rw [regionStatic, region_untouched source destination rest _ _ sourceOutside]
          simp [setStatus, under_distinct_roots source destination first.1 first.1 distinct]
        · rw [regionStatic, region_untouched source destination rest _ _ destinationOutside]
          simp [setStatus]
      · have result := hypothesis
          (setStatus (setStatus state (under source first.1) .unavailable)
            (under destination first.1) (state.slots (under source first.1)))
          parts.2 later
        have notFirst : under source entry.1 ≠ under source first.1 := by
          intro equal
          exact differentPath entry later (under_injective source equal)
        have notDestination := under_distinct_roots source destination entry.1 first.1 distinct
        constructor
        · exact result.1
        · rw [regionStatic, result.2]
          simp [setStatus, notFirst, notDestination]

theorem region_aliases (source destination : Place) (entries : List (Path × Shape))
    (state : Static) :
    (regionStatic source destination entries state).aliases = state.aliases := by
  induction entries generalizing state with
  | nil => rfl
  | cons first rest hypothesis =>
      rw [regionStatic, hypothesis]
      simp [setStatus]

theorem region_access (source destination : Place) (entries : List (Path × Shape))
    (state : Static) :
    (regionStatic source destination entries state).access = state.access := by
  induction entries generalizing state with
  | nil => rfl
  | cons first rest hypothesis =>
      rw [regionStatic, hypothesis]
      simp [setStatus]

theorem region_views (source destination : Place) (entries : List (Path × Shape))
    (state : Static) :
    (regionStatic source destination entries state).views = state.views := by
  induction entries generalizing state with
  | nil => rfl
  | cons first rest hypothesis =>
      rw [regionStatic, hypothesis]
      simp [setStatus]

theorem region_no_loans (source destination : Place) (entries : List (Path × Shape))
    (state : Static) (place : Place) :
    NoLoans (regionStatic source destination entries state) place ↔ NoLoans state place := by
  constructor
  · intro loans
    exact ⟨fun identity carrier active overlap =>
        loans.1 identity carrier (by simpa [region_aliases] using active) overlap,
      fun identity carrier active overlap =>
        loans.2 identity carrier (by simpa [region_views] using active) overlap⟩
  · intro loans
    exact ⟨fun identity carrier active overlap =>
        loans.1 identity carrier (by simpa [region_aliases] using active) overlap,
      fun identity carrier active overlap =>
        loans.2 identity carrier (by simpa [region_views] using active) overlap⟩

def optionalRegionTakeStatic (source destination : Place) (entries : List (Path × Shape))
    (state : Static) : Static :=
  setStatus (regionStatic source destination entries state) source .empty

def optionalRegionTakeCode (source destination : Place) (entries : List (Path × Shape)) :
    List Instruction :=
  regionCode source destination entries ++ [.empty source]

theorem optional_region_take_accepted (context : Context) (source destination : Place)
    (entries : List (Path × Shape)) (state : Static)
    (distinct : source.root ≠ destination.root) (unique : (entries.map Prod.fst).Nodup)
    (rootOptional : ([], .optional) ∈ entries)
    (sourceOptional : context source = some .optional)
    (sourceDeclared : DeclaredAt context source entries)
    (destinationDeclared : DeclaredAt context destination entries)
    (vacant : ∀ entry ∈ entries, state.slots (under destination entry.1) = .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination) :
    Accepted context state (optionalRegionTakeCode source destination entries)
      (optionalRegionTakeStatic source destination entries state) := by
  have transported := region_transport_accepted context source destination entries state distinct
    unique sourceDeclared destinationDeclared vacant sourceLoans destinationLoans
  have sourceCleared : (regionStatic source destination entries state).slots source = .unavailable := by
    have described := (region_statuses source destination entries state distinct unique
      ([], .optional) rootOptional).1
    simpa [under] using described
  have clearedLoans : NoLoans (regionStatic source destination entries state) source :=
    (region_no_loans source destination entries state source).mpr sourceLoans
  exact accepted_append transported
    (.cons (.empty sourceOptional sourceCleared clearedLoans) (.done _))

theorem optional_region_take_sound (context : Context) (source destination : Place)
    (entries : List (Path × Shape)) (state : Static) (runtime : Runtime)
    (distinct : source.root ≠ destination.root) (unique : (entries.map Prod.fst).Nodup)
    (rootOptional : ([], .optional) ∈ entries)
    (sourceOptional : context source = some .optional)
    (sourceDeclared : DeclaredAt context source entries)
    (destinationDeclared : DeclaredAt context destination entries)
    (vacant : ∀ entry ∈ entries, state.slots (under destination entry.1) = .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination)
    (related : Related state runtime) (capabilities : CapSafe context state) :
    ∃ final, run context (optionalRegionTakeCode source destination entries) runtime = .ok final ∧
      Related (optionalRegionTakeStatic source destination entries state) final ∧
      CapSafe context (optionalRegionTakeStatic source destination entries state) := by
  have accepted := optional_region_take_accepted context source destination entries state distinct
    unique rootOptional sourceOptional sourceDeclared destinationDeclared vacant sourceLoans
    destinationLoans
  obtain ⟨final, executed, preserved⟩ := accepted_sound accepted runtime related
  exact ⟨final, executed, preserved,
    accepted_cap_safe accepted capabilities⟩

theorem optional_region_take_source (source destination : Place)
    (entries : List (Path × Shape)) (state : Static) :
    (optionalRegionTakeStatic source destination entries state).slots source = .empty := by
  simp [optionalRegionTakeStatic, setStatus]

theorem optional_region_take_descendant (source destination : Place)
    (entries : List (Path × Shape)) (state : Static) (entry : Path × Shape)
    (distinct : source.root ≠ destination.root) (unique : (entries.map Prod.fst).Nodup)
    (member : entry ∈ entries) (nonempty : entry.1 ≠ []) :
    (optionalRegionTakeStatic source destination entries state).slots
      (under source entry.1) = .unavailable := by
  have statuses := region_statuses source destination entries state distinct unique entry member
  have different : under source entry.1 ≠ source := under_root_ne_self nonempty
  simp [optionalRegionTakeStatic, setStatus, different, statuses.1]

theorem optional_region_take_destination (source destination : Place)
    (entries : List (Path × Shape)) (state : Static) (entry : Path × Shape)
    (distinct : source.root ≠ destination.root) (unique : (entries.map Prod.fst).Nodup)
    (member : entry ∈ entries) :
    (optionalRegionTakeStatic source destination entries state).slots
      (under destination entry.1) = state.slots (under source entry.1) := by
  have statuses := region_statuses source destination entries state distinct unique entry member
  have different : under destination entry.1 ≠ source := by
    simpa [under_nil] using
      under_distinct_roots destination source entry.1 [] (Ne.symm distinct)
  simp [optionalRegionTakeStatic, setStatus, different, statuses.2]

end

end Cyna.Theory
