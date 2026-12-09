import CynaOwnershipKernel.Theory.Guarantees

namespace Cyna.Theory

/-- A prefix of the generated cleanup program has the same static result as
applying cleanup to the corresponding prefix of the place list. -/
theorem cleanup_accepted_prefix_state (context : Context) (places : List Place)
    (state middle : Static) (count : Nat)
    (accepted : Accepted context state ((cleanupCode places).take count) middle) :
    middle = cleanupStatic (places.take count) state := by
  induction places generalizing state middle count with
  | nil =>
      cases count with
      | zero =>
          cases accepted
          rfl
      | succ count =>
          simp [cleanupCode, cleanupStatic] at accepted
          cases accepted
          rfl
  | cons place rest hypothesis =>
      cases count with
      | zero =>
          cases accepted
          rfl
      | succ count =>
          simp only [cleanupCode, List.map_cons, List.take_cons, List.take_succ_cons] at accepted
          cases accepted with
          | cons typed remainder =>
              cases typed with
              | cleanupComponent shape loans =>
                  rw [hypothesis _ _ count remainder]
                  simp [cleanupStatic]

/-- Every prefix of the structured cleanup code is accepted and leaves exactly
the components visited so far unavailable.  The runtime runs that prefix
without a fault and keeps the ownership relation and static safety invariants. -/
theorem cleanup_prefix_safety (context : Context) (places : List Place)
    (state : Static) (declared : ∀ place ∈ places, ∃ shape, context place = some shape)
    (loans : ∀ place ∈ places, NoLoans state place) (runtime : Runtime)
    (related : Related state runtime) (capabilities : CapSafe context state)
    (views : ViewSafe state) (count : Nat) :
    ∃ middle next,
      run context ((cleanupCode places).take count) runtime = .ok next ∧
        Related middle next ∧ CapSafe context middle ∧ ViewSafe middle ∧
        (∀ place ∈ places.take count, middle.slots place = .unavailable) := by
  have accepted := cleanup_accepted context places state declared loans
  obtain ⟨middle, prefixAccepted⟩ := accepted_prefix accepted count
  have prefixAccepted' : Accepted context state ((cleanupCode places).take count) middle :=
    prefixAccepted
  obtain ⟨next, executed, nextRelated⟩ := accepted_sound prefixAccepted' runtime related
  refine ⟨middle, next, executed, nextRelated, accepted_cap_safe prefixAccepted' capabilities,
    accepted_view_safe prefixAccepted' views, ?_⟩
  have stateResult := cleanup_accepted_prefix_state context places state middle count prefixAccepted'
  intro place member
  rw [stateResult, cleanup_status]
  simp [member]

/-- The structured layout cleanup path, stated with the named ownership facts:
it succeeds, preserves the relation and invariant, makes every declared
component unavailable, and is safe at every intermediate prefix. -/
theorem structured_cleanup_safety (context : Context) (root : Root) (layout : Layout)
    (state : Static) (declared : Declares context root layout)
    (available : state.slots ⟨root, []⟩ ≠ .unavailable)
    (rootLoans : NoLoans state ⟨root, []⟩) (runtime : Runtime)
    (related : Related state runtime) (capabilities : CapSafe context state)
    (views : ViewSafe state) (aliases : AliasSafety state) :
    (∃ final, dropAggregate context root layout runtime = .ok final ∧
      OwnershipGuarantees context (cleanupStatic (layoutPlaces root layout) state) final ∧
      StaticSafety context (cleanupStatic (layoutPlaces root layout) state) ∧
      (∀ place ∈ layoutPlaces root layout, status (final.slots place) = .unavailable)) ∧
    (∀ count, ∃ middle next,
      run context ((cleanupCode (layoutPlaces root layout)).take count) runtime = .ok next ∧
        Related middle next ∧ CapSafe context middle ∧ ViewSafe middle ∧
        (∀ place ∈ (layoutPlaces root layout).take count,
          middle.slots place = .unavailable)) := by
  have known : ∀ place ∈ layoutPlaces root layout, ∃ shape, context place = some shape := by
    intro place member
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    subst place
    exact ⟨entry.2, declared entry.1 entry.2 ((cleanup_entry_membership layout entry).mp present)⟩
  have operations := root_no_loans_covers_layout state root layout rootLoans
  obtain ⟨final, executed, finalRelated, finalCap, cleared⟩ :=
    aggregate_drop_sound context root layout state runtime declared available rootLoans related
      capabilities
  have accepted := cleanup_accepted context (layoutPlaces root layout) state known operations
  have finalViews := accepted_view_safe accepted views
  have finalAliases := accepted_alias_safety accepted aliases
  refine ⟨⟨final, executed, ownership_guarantees finalRelated finalCap finalViews finalAliases,
    ⟨finalCap, finalViews⟩, cleared⟩, ?_⟩
  intro count
  exact cleanup_prefix_safety context (layoutPlaces root layout) state known operations runtime
    related capabilities views count

/-- Whole optional-region take: the destination receives the source layout,
the source ends empty, both endpoints retain nested initialization, and the
runtime relation plus capability and view safety are preserved. -/
theorem structured_take_safety (context : Context) (source destination : Place)
    (layout : Layout) (state : Static) (runtime : Runtime)
    (distinct : source.root ≠ destination.root)
    (unique : Layout.WellFormed layout)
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
    (related : Related state runtime) (capabilities : CapSafe context state)
    (views : ViewSafe state) (aliases : AliasSafety state) :
    ∃ final, run context (optionalRegionTakeCode source destination layout.entries) runtime = .ok final ∧
      OwnershipGuarantees context
        (optionalRegionTakeStatic source destination layout.entries state) final ∧
      StaticSafety context
        (optionalRegionTakeStatic source destination layout.entries state) ∧
      (optionalRegionTakeStatic source destination layout.entries state).slots source = .empty ∧
      LayoutInitialized
        (optionalRegionTakeStatic source destination layout.entries state)
        destination layout ∧
      LayoutInitialized
        (optionalRegionTakeStatic source destination layout.entries state)
        source layout := by
  obtain ⟨final, executed, preserved, safe, destinationInitialized, sourceInitialized⟩ :=
    optional_region_take_initialized_sound context source destination layout state runtime distinct
      unique rootEntry closed rootOptional rootOptionalShape sourceOptional
      sourceDeclared destinationDeclared initialized rootPresent vacant sourceLoans destinationLoans
      related capabilities
  have accepted := optional_region_take_accepted context source destination layout.entries state
    distinct unique rootOptional sourceOptional sourceDeclared
    destinationDeclared vacant sourceLoans destinationLoans
  have finalViews := accepted_view_safe accepted views
  have finalAliases := accepted_alias_safety accepted aliases
  have safeBundle : StaticSafety context (optionalRegionTakeStatic source destination layout.entries state) :=
    ⟨safe, finalViews⟩
  refine ⟨final, executed, ownership_guarantees preserved safe finalViews finalAliases, safeBundle,
    optional_region_take_source source destination layout.entries state,
    destinationInitialized, sourceInitialized⟩

end Cyna.Theory
