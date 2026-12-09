import CynaOwnershipKernel.Theory.Relation

namespace Cyna.Theory

theorem runtime_unavailable {state : Static} {runtime : Runtime} (related : Related state runtime)
    (place : Place) (unavailable : state.slots place = .unavailable) : runtime.slots place = .unavailable := by
  have described := related.slots place
  rw [unavailable] at described
  cases value : runtime.slots place <;> simp_all [status]

theorem runtime_full {state : Static} {runtime : Runtime} (related : Related state runtime)
    (place : Place) (full : state.slots place = .full) :
    ∃ allocation, runtime.slots place = .full allocation := by
  have described := related.slots place
  rw [full] at described
  cases value : runtime.slots place <;> simp_all [status]

theorem runtime_available {state : Static} {runtime : Runtime} (related : Related state runtime)
    (place : Place) (available : state.slots place ≠ .unavailable) :
    runtime.slots place ≠ .unavailable := by
  intro absent
  have described := related.slots place
  simp [absent, status] at described
  exact available described.symm

theorem no_loans_setStatus (state : Static) (place : Place) (value : Status) (other : Place) :
    NoLoans (setStatus state place value) other ↔ NoLoans state other := by
  simp [NoLoans, setStatus]

theorem no_loans_setStatus_left {state : Static} {place other : Place} {value : Status}
    (loans : NoLoans state other) : NoLoans (setStatus state place value) other :=
  (no_loans_setStatus state place value other).mpr loans

theorem no_views_setStatus (state : Static) (place : Place) (value : Status) (other : Place) :
    NoViews (setStatus state place value) other ↔ NoViews state other := by
  simp [NoViews, setStatus]

theorem no_views_of_no_loans {state : Static} {place : Place}
    (loans : NoLoans state place) : NoViews state place :=
  fun identity source view => loans.2 identity source view

/-- Clearing runtime views never affects slots, cells or carriers. -/
theorem invalidate_slots (runtime : Runtime) (place : Place) :
    (invalidate runtime place).slots = runtime.slots := rfl

theorem invalidate_cells (runtime : Runtime) (place : Place) :
    (invalidate runtime place).cells = runtime.cells := rfl

theorem invalidate_aliases (runtime : Runtime) (place : Place) :
    (invalidate runtime place).aliases = runtime.aliases := rfl

theorem invalidate_aliasPlaces (runtime : Runtime) (place : Place) :
    (invalidate runtime place).aliasPlaces = runtime.aliasPlaces := rfl

theorem invalidate_views_none (runtime : Runtime) (place : Place) (identity : AliasId)
    (absent : runtime.views identity = none) :
    (invalidate runtime place).views identity = none := by
  simp [invalidate, absent]

theorem invalidate_views_some (runtime : Runtime) (place : Place) (identity : AliasId)
    (source : Place) (present : runtime.views identity = some source)
    (disjoint : ¬ Overlaps place source) :
    (invalidate runtime place).views identity = some source := by
  simp [invalidate, present, disjoint]

/-- Invalidation leaves a related state unchanged when no live view overlaps
the mutated place. -/
theorem invalidate_related {state : Static} {runtime : Runtime} (related : Related state runtime)
    (place : Place) (loans : NoLoans state place) :
    Related state (invalidate runtime place) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro other; exact related.slots other
  · intro identity
    have described := related.aliases identity
    cases source : state.aliases identity with
    | none => simpa [invalidate, source] using described
    | some active => simpa [invalidate, source] using described
  · intro identity
    have described := related.aliasPlaces identity
    cases source : state.aliases identity with
    | none => simpa [invalidate, source] using described
    | some active => simpa [invalidate, source] using described
  · intro identity
    have described := related.views identity
    cases source : state.views identity with
    | none =>
        have absent := described
        rw [source] at absent
        exact invalidate_views_none runtime place identity absent
    | some active =>
        have present := described
        rw [source] at present
        exact invalidate_views_some runtime place identity active present
          (loans.2 identity active source)
  · exact related.live
  · exact related.unique
  · exact related.owned
  · exact related.bounded

/-- Recording a carrier place and allocation identity preserves the relation. -/
theorem carrier_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (identity : AliasId) (source : Place) (allocation : Allocation) (access : Access)
    (slot : runtime.slots source = .full allocation) :
    Related (setCarrier state identity source access)
      (setRuntimeCarrier runtime identity source allocation) := by
  refine ⟨?_, ?_, ?_, ?_, related.live, related.unique, related.owned, related.bounded⟩
  · exact related.slots
  · intro other
    by_cases same : other = identity
    · subst other
      simp only [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
        setAliasPlace]
      exact ⟨allocation, slot, by simp⟩
    · have described := related.aliases other
      cases source' : state.aliases other with
      | none => simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
          setAliasPlace, same, source'] using described
      | some active =>
          simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
            setAliasPlace, same, source'] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simp [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
        setAliasPlace]
    · have described := related.aliasPlaces other
      cases source' : state.aliases other with
      | none => simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
          setAliasPlace, same, source'] using described
      | some active =>
          simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
            setAliasPlace, same, source'] using described
  · intro other
    by_cases same : other = identity
    · subst other
      have described := related.views identity
      cases view : state.views identity with
      | none => simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
          setAliasPlace, view] using described
      | some active =>
          simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
            setAliasPlace, view] using described
    · have described := related.views other
      cases view : state.views other with
      | none => simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
          setAliasPlace, same, view] using described
      | some active =>
          simpa [setCarrier, setRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
            setAliasPlace, same, view] using described

abbrev borrow_related := carrier_related

/-- Retiring a carrier removes both its allocation and its place record. -/
theorem retire_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (identity : AliasId) :
    Related (retireCarrier state identity) (retireRuntimeCarrier runtime identity) := by
  refine ⟨related.slots, ?_, ?_, ?_, related.live, related.unique, related.owned, related.bounded⟩
  · intro other
    by_cases same : other = identity
    · subst other
      simp [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
        setAliasPlace]
    · have described := related.aliases other
      cases source : state.aliases other with
      | none => simpa [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias,
          setSource, setAliasPlace, same, source] using described
      | some active =>
          simpa [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias,
            setSource, setAliasPlace, same, source] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simp [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias, setSource,
        setAliasPlace]
    · have described := related.aliasPlaces other
      cases source : state.aliases other with
      | none => simpa [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias,
          setSource, setAliasPlace, same, source] using described
      | some active =>
          simpa [retireCarrier, retireRuntimeCarrier, setRuntimeAliasPlace, setAlias,
            setSource, setAliasPlace, same, source] using described
  · exact related.views

/-- Creating a view records the concrete full place it observes. -/
theorem view_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (identity : AliasId) (source : Place) (fresh : state.views identity = none) :
    Related (setView state identity source) (setRuntimeView runtime identity (some source)) := by
  refine ⟨related.slots, ?_, ?_, ?_, related.live, related.unique, related.owned, related.bounded⟩
  · intro other
    by_cases same : other = identity
    · subst other
      simpa [setView, setRuntimeView] using related.aliases identity
    · have described := related.aliases other
      cases carrier : state.aliases other with
      | none => simpa [setView, setRuntimeView, same, carrier] using described
      | some active =>
          simpa [setView, setRuntimeView, same, carrier] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simpa [setView, setRuntimeView] using related.aliasPlaces identity
    · have described := related.aliasPlaces other
      cases carrier : state.aliases other with
      | none => simpa [setView, setRuntimeView, same, carrier] using described
      | some active =>
          simpa [setView, setRuntimeView, same, carrier] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simp [setView, setRuntimeView]
    · have described := related.views other
      cases view : state.views other with
      | none => simpa [setView, setRuntimeView, same, view] using described
      | some active =>
          simpa [setView, setRuntimeView, same, view] using described

/-- Retiring a view removes its provenance record. -/
theorem retire_view_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (identity : AliasId) :
    Related (retireView state identity) (setRuntimeView runtime identity none) := by
  refine ⟨related.slots, ?_, ?_, ?_, related.live, related.unique, related.owned, related.bounded⟩
  · intro other
    by_cases same : other = identity
    · subst other
      simpa [retireView, setRuntimeView] using related.aliases identity
    · have described := related.aliases other
      cases carrier : state.aliases other with
      | none => simpa [retireView, setRuntimeView, same, carrier] using described
      | some active =>
          simpa [retireView, setRuntimeView, same, carrier] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simpa [retireView, setRuntimeView] using related.aliasPlaces identity
    · have described := related.aliasPlaces other
      cases carrier : state.aliases other with
      | none => simpa [retireView, setRuntimeView, same, carrier] using described
      | some active =>
          simpa [retireView, setRuntimeView, same, carrier] using described
  · intro other
    by_cases same : other = identity
    · subst other
      simp [retireView, setRuntimeView]
    · have described := related.views other
      cases view : state.views other with
      | none => simpa [retireView, setRuntimeView, same, view] using described
      | some active =>
          simpa [retireView, setRuntimeView, same, view] using described

/-- Emptying a vacant place preserves the relation once overlapping views are
excluded by its static admission rule. -/
theorem empty_related_update (state : Static) (runtime : Runtime) (related : Related state runtime)
    (destination : Place) (unavailable : state.slots destination = .unavailable)
    (loans : NoLoans state destination) :
    Related (setStatus state destination .empty) (put runtime destination .empty) := by
  have vacant := runtime_unavailable related destination unavailable
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro place
    by_cases same : place = destination
    · simp [setStatus, put, same, status]
    · simpa [setStatus, put, same] using related.slots place
  · intro identity
    have described := related.aliases identity
    cases source : state.aliases identity with
    | none => simpa [setStatus, put, source] using described
    | some place =>
        simp only [setStatus, source]
        rw [source] at described
        obtain ⟨allocation, slot, carrier⟩ := described
        have distinct : place ≠ destination := by
          intro same
          subst place
          exact no_loans_forbids_same_source state destination loans identity source
        exact ⟨allocation, by simpa [put, distinct] using slot, carrier⟩
  · intro identity
    have described := related.aliasPlaces identity
    cases source : state.aliases identity with
    | none => simpa [setStatus, put, source] using described
    | some place => simpa [setStatus, put, source] using described
  · exact related.views
  · intro place allocation slot
    by_cases same : place = destination
    · simp [put, same] at slot
    · exact related.live place allocation (by simpa [put, same] using slot)
  · intro first second allocation left right
    have firstDistinct : first ≠ destination := by intro same; simp [put, same] at left
    have secondDistinct : second ≠ destination := by intro same; simp [put, same] at right
    exact related.unique first second allocation
      (by simpa [put, firstDistinct] using left) (by simpa [put, secondDistinct] using right)
  · intro allocation payload cell
    obtain ⟨place, slot⟩ := related.owned allocation payload cell
    have distinct : place ≠ destination := by
      intro same; subst place; rw [vacant] at slot; cases slot
    exact ⟨place, by simpa [put, distinct] using slot⟩
  · exact related.bounded

/-- Writing cell contents through a live alias leaves every slot, carrier and
view record intact; view validity only depends on those records. -/
theorem write_related_views {state : Static} {runtime : Runtime} (related : Related state runtime)
    (allocation : Allocation) (payload previous : Nat) (place : Place)
    (live : runtime.cells allocation = some previous) (views : NoViews state place) :
    Related state (invalidate (writeCell runtime allocation payload) place) := by
  refine ⟨related.slots, related.aliases, related.aliasPlaces, ?_, ?_, ?_, ?_, ?_⟩
  · intro identity
    have described := related.views identity
    cases view : state.views identity with
    | none =>
        have absent : runtime.views identity = none := by simpa [view] using described
        exact invalidate_views_none _ _ _ absent
    | some source =>
        have present : runtime.views identity = some source := by
          simpa [view] using described
        exact invalidate_views_some _ _ _ _ present (views identity source view)
  · intro place' other slot
    by_cases same : other = allocation
    · subst other
      exact ⟨payload, by simp [invalidate, writeCell]⟩
    · obtain ⟨value, cell⟩ := related.live place' other slot
      exact ⟨value, by simpa [invalidate, writeCell, same] using cell⟩
  · exact related.unique
  · intro other value cell
    by_cases same : other = allocation
    · subst other
      exact related.owned allocation previous live
    · exact related.owned other value (by simpa [invalidate, writeCell, same] using cell)
  · intro other value cell
    by_cases same : other = allocation
    · subst other
      exact related.bounded allocation previous live
    · exact related.bounded other value (by simpa [invalidate, writeCell, same] using cell)

def transport (runtime : Runtime) (source destination : Place) (cleared : Slot) : Runtime :=
  put (put runtime source cleared) destination (runtime.slots source)

theorem transport_full (runtime : Runtime) (source destination place : Place)
    (allocation : Allocation) (cleared : Slot) (notFull : ∀ other, cleared ≠ .full other)
    (distinct : source ≠ destination) :
    (transport runtime source destination cleared).slots place = .full allocation ↔
      (place = destination ∧ runtime.slots source = .full allocation) ∨
      (place ≠ destination ∧ place ≠ source ∧ runtime.slots place = .full allocation) := by
  by_cases atDestination : place = destination
  · simp [transport, put, atDestination]
  · by_cases atSource : place = source
    · simp [transport, put, atSource, distinct, notFull allocation]
    · simp [transport, put, atDestination, atSource]

theorem transport_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (source destination : Place) (cleared : Slot) (notFull : ∀ other, cleared ≠ .full other)
    (distinct : source ≠ destination) (vacant : state.slots destination = .unavailable)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination) :
    Related (setStatus (setStatus state source (status cleared)) destination (state.slots source))
      (transport runtime source destination cleared) := by
  have vacantRuntime := runtime_unavailable related destination vacant
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro place
    by_cases atDestination : place = destination
    · simpa [transport, put, setStatus, atDestination] using related.slots source
    · by_cases atSource : place = source
      · simp [transport, put, setStatus, atSource, distinct]
      · simpa [transport, put, setStatus, atDestination, atSource] using related.slots place
  · intro identity
    have described := related.aliases identity
    cases carrier : state.aliases identity with
    | none => simpa [setStatus, transport, put, carrier] using described
    | some place =>
        simp only [setStatus, carrier]
        rw [carrier] at described
        obtain ⟨allocation, slot, alias⟩ := described
        have notSource : place ≠ source := by
          intro same; subst place
          exact no_loans_forbids_same_source state source sourceLoans identity carrier
        have notDestination : place ≠ destination := by
          intro same; subst place
          exact no_loans_forbids_same_source state destination destinationLoans identity carrier
        exact ⟨allocation, by simpa [transport, put, notSource, notDestination] using slot, alias⟩
  · intro identity
    have described := related.aliasPlaces identity
    cases carrier : state.aliases identity with
    | none => simpa [setStatus, transport, put, carrier] using described
    | some place => simpa [setStatus, transport, put, carrier] using described
  · exact related.views
  · intro place allocation slot
    rcases (transport_full runtime source destination place allocation cleared notFull distinct).mp slot with
      ⟨atDestination, old⟩ | ⟨notDestination, notSource, old⟩
    · exact related.live source allocation old
    · exact related.live place allocation old
  · intro first second allocation left right
    have leftCases := (transport_full runtime source destination first allocation cleared notFull distinct).mp left
    have rightCases := (transport_full runtime source destination second allocation cleared notFull distinct).mp right
    rcases leftCases with ⟨firstDestination, sourceSlot⟩ | ⟨firstNotDestination, firstNotSource, firstSlot⟩
    · rcases rightCases with ⟨secondDestination, sourceSlot⟩ | ⟨secondNotDestination, secondNotSource, secondSlot⟩
      · exact firstDestination.trans secondDestination.symm
      · exact False.elim (secondNotSource (related.unique second source allocation secondSlot sourceSlot))
    · rcases rightCases with ⟨secondDestination, sourceSlot⟩ | ⟨secondNotDestination, secondNotSource, secondSlot⟩
      · exact False.elim (firstNotSource (related.unique first source allocation firstSlot sourceSlot))
      · exact related.unique first second allocation firstSlot secondSlot
  · intro allocation payload cell
    obtain ⟨place, slot⟩ := related.owned allocation payload cell
    by_cases atSource : place = source
    · subst place
      exact ⟨destination, (transport_full runtime source destination destination allocation cleared notFull distinct).mpr
        (Or.inl ⟨rfl, slot⟩)⟩
    · have notDestination : place ≠ destination := by
        intro same; subst place; rw [vacantRuntime] at slot; cases slot
      exact ⟨place, (transport_full runtime source destination place allocation cleared notFull distinct).mpr
        (Or.inr ⟨notDestination, atSource, slot⟩)⟩
  · exact related.bounded

def allocateRuntime (runtime : Runtime) (destination : Place) (payload : Nat) : Runtime :=
  put { runtime with
    cells := fun allocation => if allocation = runtime.next then some payload else runtime.cells allocation
    next := runtime.next + 1 } destination (.full runtime.next)

theorem allocation_core_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (destination : Place) (payload : Nat) (available : state.slots destination = .unavailable ∨ state.slots destination = .empty) :
    Related (setStatus state destination .full) (allocateRuntime runtime destination payload) := by
  have vacantRuntime : ∀ other, runtime.slots destination ≠ .full other := by
    intro other
    cases available with
    | inl vacant =>
        rw [runtime_unavailable related destination vacant]
        simp
    | inr empty =>
        have described := related.slots destination
        rw [empty] at described
        cases value : runtime.slots destination <;> simp_all [status]
  have fresh : runtime.cells runtime.next = none := by
    cases cell : runtime.cells runtime.next with
    | none => rfl
    | some value => exact False.elim (Nat.lt_irrefl _ (related.bounded _ _ cell))
  have noOldOwner : ∀ place, runtime.slots place ≠ .full runtime.next := by
    intro place claim
    obtain ⟨value, cell⟩ := related.live place runtime.next claim
    simp [fresh] at cell
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro place
    by_cases same : place = destination
    · simp [allocateRuntime, put, setStatus, same, status]
    · simpa [allocateRuntime, put, setStatus, same] using related.slots place
  · intro identity
    have described := related.aliases identity
    cases carrier : state.aliases identity with
    | none => simpa [allocateRuntime, put, setStatus, carrier] using described
    | some place =>
        simp only [setStatus, carrier]
        rw [carrier] at described
        obtain ⟨allocation, slot, alias⟩ := described
        have distinct : place ≠ destination := by
          intro same; subst place; exact vacantRuntime allocation slot
        exact ⟨allocation, by simpa [allocateRuntime, put, distinct] using slot, alias⟩
  · intro identity
    have described := related.aliasPlaces identity
    cases carrier : state.aliases identity with
    | none => simpa [allocateRuntime, put, setStatus, carrier] using described
    | some place => simpa [allocateRuntime, put, setStatus, carrier] using described
  · exact related.views
  · intro place allocation slot
    by_cases same : place = destination
    · have equal : runtime.next = allocation := by simpa [allocateRuntime, put, same] using slot
      subst allocation
      exact ⟨payload, by simp [allocateRuntime, put]⟩
    · have old : runtime.slots place = .full allocation := by simpa [allocateRuntime, put, same] using slot
      have distinct : allocation ≠ runtime.next := by intro equal; subst allocation; exact noOldOwner place old
      obtain ⟨value, cell⟩ := related.live place allocation old
      exact ⟨value, by simpa [allocateRuntime, put, distinct] using cell⟩
  · intro first second allocation left right
    by_cases leftDestination : first = destination
    · have equal : runtime.next = allocation := by simpa [allocateRuntime, put, leftDestination] using left
      subst allocation
      by_cases rightDestination : second = destination
      · exact leftDestination.trans rightDestination.symm
      · exact False.elim (noOldOwner second (by simpa [allocateRuntime, put, rightDestination] using right))
    · have leftOld : runtime.slots first = .full allocation := by simpa [allocateRuntime, put, leftDestination] using left
      by_cases rightDestination : second = destination
      · have equal : runtime.next = allocation := by simpa [allocateRuntime, put, rightDestination] using right
        subst allocation
        exact False.elim (noOldOwner first leftOld)
      · exact related.unique first second allocation leftOld
          (by simpa [allocateRuntime, put, rightDestination] using right)
  · intro allocation value cell
    by_cases same : allocation = runtime.next
    · subst allocation
      exact ⟨destination, by simp [allocateRuntime, put]⟩
    · have old : runtime.cells allocation = some value := by simpa [allocateRuntime, put, same] using cell
      obtain ⟨place, slot⟩ := related.owned allocation value old
      have distinct : place ≠ destination := by
        intro equal
        subst place
        exact vacantRuntime allocation slot
      exact ⟨place, by simpa [allocateRuntime, put, distinct] using slot⟩
  · intro allocation value cell
    by_cases same : allocation = runtime.next
    · subst allocation
      exact Nat.lt_succ_self _
    · have old : runtime.cells allocation = some value := by simpa [allocateRuntime, put, same] using cell
      exact Nat.lt_trans (related.bounded allocation value old) (Nat.lt_succ_self _)

theorem allocation_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (destination : Place) (payload : Nat) (vacant : state.slots destination = .unavailable)
    (loans : NoLoans state destination) :
    Related (setStatus state destination .full)
      (invalidate (allocateRuntime runtime destination payload) destination) :=
  invalidate_related (allocation_core_related state runtime related destination payload (Or.inl vacant))
    destination loans

theorem allocation_related_empty (state : Static) (runtime : Runtime) (related : Related state runtime)
    (destination : Place) (payload : Nat)
    (available : state.slots destination = .unavailable ∨ state.slots destination = .empty)
    (loans : NoLoans state destination) :
    Related (setStatus state destination .full)
      (invalidate (allocateRuntime runtime destination payload) destination) := by
  cases available with
  | inl vacant => exact allocation_related state runtime related destination payload vacant loans
  | inr empty =>
      exact invalidate_related
        (allocation_core_related state runtime related destination payload (Or.inr empty))
        destination loans

theorem clear_nonfull_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (source : Place) (nonfull : ∀ allocation, runtime.slots source ≠ .full allocation)
    (loans : NoLoans state source) :
    Related (setStatus state source .unavailable) (put runtime source .unavailable) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro place
    by_cases same : place = source
    · simp [put, setStatus, same, status]
    · simpa [put, setStatus, same] using related.slots place
  · intro identity
    have described := related.aliases identity
    cases carrier : state.aliases identity with
    | none => simpa [put, setStatus, carrier] using described
    | some place =>
        simp only [setStatus, carrier]
        rw [carrier] at described
        obtain ⟨allocation, slot, alias⟩ := described
        have distinct : place ≠ source := by
          intro same; subst place
          exact no_loans_forbids_same_source state source loans identity carrier
        exact ⟨allocation, by simpa [put, distinct] using slot, alias⟩
  · intro identity
    have described := related.aliasPlaces identity
    cases carrier : state.aliases identity with
    | none => simpa [put, setStatus, carrier] using described
    | some place => simpa [put, setStatus, carrier] using described
  · exact related.views
  · intro place allocation slot
    by_cases same : place = source
    · simp [put, same] at slot
    · exact related.live place allocation (by simpa [put, same] using slot)
  · intro first second allocation left right
    have firstDistinct : first ≠ source := by intro same; simp [put, same] at left
    have secondDistinct : second ≠ source := by intro same; simp [put, same] at right
    exact related.unique first second allocation
      (by simpa [put, firstDistinct] using left) (by simpa [put, secondDistinct] using right)
  · intro allocation payload cell
    obtain ⟨place, slot⟩ := related.owned allocation payload cell
    have distinct : place ≠ source := by intro same; subst place; exact nonfull allocation slot
    exact ⟨place, by simpa [put, distinct] using slot⟩
  · exact related.bounded

def releaseRuntime (runtime : Runtime) (source : Place) (allocation : Allocation) : Runtime :=
  put { runtime with cells := fun other => if other = allocation then none else runtime.cells other }
    source .unavailable

def writeRuntime (runtime : Runtime) (allocation : Allocation) (payload : Nat) : Runtime :=
  writeCell runtime allocation payload

theorem release_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (source : Place) (allocation : Allocation) (sourceSlot : runtime.slots source = .full allocation)
    (loans : NoLoans state source) :
    Related (setStatus state source .unavailable) (releaseRuntime runtime source allocation) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro place
    by_cases same : place = source
    · simp [releaseRuntime, put, setStatus, same, status]
    · simpa [releaseRuntime, put, setStatus, same] using related.slots place
  · intro identity
    have described := related.aliases identity
    cases carrier : state.aliases identity with
    | none => simpa [releaseRuntime, put, setStatus, carrier] using described
    | some place =>
        simp only [setStatus, carrier]
        rw [carrier] at described
        obtain ⟨other, slot, alias⟩ := described
        have distinct : place ≠ source := by
          intro same; subst place
          exact no_loans_forbids_same_source state source loans identity carrier
        exact ⟨other, by simpa [releaseRuntime, put, distinct] using slot, alias⟩
  · intro identity
    have described := related.aliasPlaces identity
    cases carrier : state.aliases identity with
    | none => simpa [releaseRuntime, put, setStatus, carrier] using described
    | some place => simpa [releaseRuntime, put, setStatus, carrier] using described
  · exact related.views
  · intro place other slot
    have distinctPlace : place ≠ source := by intro same; simp [releaseRuntime, put, same] at slot
    have old : runtime.slots place = .full other := by simpa [releaseRuntime, put, distinctPlace] using slot
    have distinctAllocation : other ≠ allocation := by
      intro same; subst other
      exact distinctPlace (related.unique place source allocation old sourceSlot)
    obtain ⟨payload, cell⟩ := related.live place other old
    exact ⟨payload, by simpa [releaseRuntime, put, distinctAllocation] using cell⟩
  · intro first second other left right
    have firstDistinct : first ≠ source := by intro same; simp [releaseRuntime, put, same] at left
    have secondDistinct : second ≠ source := by intro same; simp [releaseRuntime, put, same] at right
    exact related.unique first second other
      (by simpa [releaseRuntime, put, firstDistinct] using left)
      (by simpa [releaseRuntime, put, secondDistinct] using right)
  · intro other payload cell
    have distinct : other ≠ allocation := by intro same; simp [releaseRuntime, put, same] at cell
    have old : runtime.cells other = some payload := by simpa [releaseRuntime, put, distinct] using cell
    obtain ⟨place, slot⟩ := related.owned other payload old
    have differentPlace : place ≠ source := by
      intro same; subst place
      have equal : allocation = other := Slot.full.inj (sourceSlot.symm.trans slot)
      exact distinct equal.symm
    exact ⟨place, by simpa [releaseRuntime, put, differentPlace] using slot⟩
  · intro other payload cell
    have distinct : other ≠ allocation := by intro same; simp [releaseRuntime, put, same] at cell
    exact related.bounded other payload (by simpa [releaseRuntime, put, distinct] using cell)

/-- Releasing a full place also clears overlapping runtime views; static
admission guarantees no live view overlaps. -/
theorem released_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (source : Place) (allocation : Allocation) (sourceSlot : runtime.slots source = .full allocation)
    (loans : NoLoans state source) :
    Related (setStatus state source .unavailable)
      (invalidate (releaseRuntime runtime source allocation) source) :=
  invalidate_related (release_related state runtime related source allocation sourceSlot loans)
    source loans

/-- Releasing a non-full place also clears overlapping runtime views. -/
theorem cleared_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (source : Place) (nonfull : ∀ allocation, runtime.slots source ≠ .full allocation)
    (loans : NoLoans state source) :
    Related (setStatus state source .unavailable)
      (invalidate (put runtime source .unavailable) source) :=
  invalidate_related (clear_nonfull_related state runtime related source nonfull loans) source loans

theorem writeCell_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (allocation : Allocation) (payload previous : Nat) (live : runtime.cells allocation = some previous) :
    Related state (writeCell runtime allocation payload) := by
  refine ⟨related.slots, related.aliases, related.aliasPlaces, related.views, ?_, ?_, ?_, ?_⟩
  · intro place other slot
    by_cases same : other = allocation
    · exact ⟨payload, by simp [writeCell, same]⟩
    · obtain ⟨value, cell⟩ := related.live place other slot
      exact ⟨value, by simpa [writeCell, same] using cell⟩
  · exact related.unique
  · intro other value cell
    by_cases same : other = allocation
    · subst other
      exact related.owned allocation previous live
    · exact related.owned other value (by simpa [writeCell, same] using cell)
  · intro other value cell
    by_cases same : other = allocation
    · subst other
      exact related.bounded allocation previous live
    · exact related.bounded other value (by simpa [writeCell, same] using cell)

theorem written_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (allocation : Allocation) (payload previous : Nat) (place : Place)
    (live : runtime.cells allocation = some previous) (loans : NoLoans state place) :
    Related state (invalidate (writeCell runtime allocation payload) place) :=
  invalidate_related (writeCell_related state runtime related allocation payload previous live)
    place loans

theorem write_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (allocation : Allocation) (payload previous : Nat) (place : Place)
    (live : runtime.cells allocation = some previous) (loans : NoLoans state place) :
    Related state (invalidate (writeRuntime runtime allocation payload) place) :=
  written_related state runtime related allocation payload previous place live loans

theorem borrow_cap_related (state : Static) (runtime : Runtime) (related : Related state runtime)
    (identity : AliasId) (source : Place) (allocation : Allocation) (access : Access)
    (slot : runtime.slots source = .full allocation) :
    Related (setBorrow state identity source access)
      (setRuntimeCarrier runtime identity source allocation) :=
  carrier_related state runtime related identity source allocation access slot

end Cyna.Theory
