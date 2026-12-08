import CynaOwnershipKernel.Theory.Relation

namespace Cyna.Theory

/-- Every live alias points at a full static place. -/
def AliasesFull (state : Static) : Prop :=
  ∀ identity source, state.aliases identity = some source → state.slots source = .full

/-- Every live alias records the place it borrows from. -/
def AliasAnchored (state : Static) : Prop :=
  ∀ identity source, state.aliases identity = some source →
    state.aliasPlaces identity = some source

/-- One identity is either an alias carrier or a view carrier, never both. -/
def AliasViewsDisjoint (state : Static) : Prop :=
  ∀ identity source, state.aliases identity = some source → state.views identity = none

structure AliasSafety (state : Static) : Prop where
  full : AliasesFull state
  anchored : AliasAnchored state
  disjoint : AliasViewsDisjoint state

theorem empty_aliases_full : AliasesFull emptyStatic := by
  intro identity source active
  simp [emptyStatic] at active

theorem empty_alias_anchored : AliasAnchored emptyStatic := by
  intro identity source active
  simp [emptyStatic] at active

theorem empty_alias_views_disjoint : AliasViewsDisjoint emptyStatic := by
  intro identity source active
  simp [emptyStatic] at active

theorem empty_alias_safety : AliasSafety emptyStatic :=
  ⟨empty_aliases_full, empty_alias_anchored, empty_alias_views_disjoint⟩

theorem alias_anchor_change_slots {state next : Static}
    (safe : AliasAnchored state) (aliases : next.aliases = state.aliases)
    (places : next.aliasPlaces = state.aliasPlaces) : AliasAnchored next := by
  intro identity source active
  have active' : state.aliases identity = some source := by
    rw [aliases] at active
    exact active
  have old := safe identity source active'
  rw [places]
  exact old

theorem alias_views_disjoint_change_slots {state next : Static}
    (safe : AliasViewsDisjoint state) (aliases : next.aliases = state.aliases)
    (views : next.views = state.views) : AliasViewsDisjoint next := by
  intro identity source active
  have active' : state.aliases identity = some source := by
    rw [aliases] at active
    exact active
  have old := safe identity source active'
  rw [views, old]

theorem alias_safety_unchanged {state next : Static}
    (safe : AliasSafety state) (aliases : next.aliases = state.aliases)
    (places : next.aliasPlaces = state.aliasPlaces) (views : next.views = state.views)
    (full : ∀ identity source, next.aliases identity = some source → next.slots source = .full) :
    AliasSafety next :=
  ⟨full, alias_anchor_change_slots safe.anchored aliases places,
    alias_views_disjoint_change_slots safe.disjoint aliases views⟩

theorem aliases_full_setStatus {state : Static} {place : Place}
    (safe : AliasesFull state) (loans : NoLoans state place) (status : Status) :
    AliasesFull (setStatus state place status) := by
  intro identity source active
  have active' : state.aliases identity = some source := by
    simpa [setStatus] using active
  by_cases same : source = place
  · subst source
    exact False.elim (no_loans_forbids_same_source state place loans identity active')
  · have old := safe identity source active'
    simpa [setStatus, same] using old

theorem aliases_full_transferred {state : Static} {source destination : Place}
    {sourceStatus status : Status} (safe : AliasesFull state)
    (sourceLoans : NoLoans state source) (destinationLoans : NoLoans state destination)
    (_distinct : source ≠ destination) :
    AliasesFull (setStatus (setStatus state source sourceStatus) destination status) := by
  intro identity place active
  by_cases atDestination : place = destination
  · subst place
    have active' : state.aliases identity = some destination := by
      simpa [setStatus] using active
    exact False.elim (no_loans_forbids_same_source state destination destinationLoans
      identity active')
  · by_cases atSource : place = source
    · exfalso
      have active' : state.aliases identity = some source := by
        have equal : place = source := atSource
        simpa [setStatus, equal] using active
      exact no_loans_forbids_same_source state source sourceLoans identity active'
    · have active' : state.aliases identity = some place := by
        simpa [setStatus] using active
      have old := safe identity place active'
      simpa [setStatus, atDestination, atSource] using old

theorem aliases_full_clear {state : Static} {source : Place}
    (safe : AliasesFull state) (loans : NoLoans state source) :
    AliasesFull (setStatus state source .unavailable) := by
  intro identity place active
  have active' : state.aliases identity = some place := by
    simpa [setStatus] using active
  by_cases same : place = source
  · subst place
    exact False.elim (no_loans_forbids_same_source state source loans identity active')
  · have old := safe identity place active'
    simpa [setStatus, same] using old

theorem aliases_full_borrow {state : Static} {identity : AliasId} {source : Place}
    {access : Access} (full : state.slots source = .full) (safe : AliasesFull state) :
    AliasesFull (setCarrier state identity source access) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have equal : source = place := by
      simpa [setCarrier, setAliasPlace, setSource] using active
    subst place
    exact full
  · have old : state.aliases other = some place := by
      simpa [setCarrier, setAliasPlace, setSource, same] using active
    simpa [setCarrier, setAliasPlace, setSource, same] using safe other place old

theorem alias_anchor_borrow {state : Static} {identity : AliasId} {source : Place}
    {access : Access} (safe : AliasAnchored state) :
    AliasAnchored (setCarrier state identity source access) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have equal : source = place := by
      simpa [setCarrier, setAliasPlace, setSource] using active
    subst place
    simp [setCarrier, setAliasPlace, setSource]
  · have old : state.aliases other = some place := by
      simpa [setCarrier, setAliasPlace, setSource, same] using active
    simpa [setCarrier, setAliasPlace, setSource, same] using safe other place old

theorem alias_views_disjoint_borrow {state : Static} {identity : AliasId}
    {source : Place} {access : Access} (fresh : state.views identity = none)
    (safe : AliasViewsDisjoint state) :
    AliasViewsDisjoint (setCarrier state identity source access) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    simpa [setCarrier, setSource, setAliasPlace] using fresh
  · have old : state.aliases other = some place := by
      simpa [setCarrier, setAliasPlace, setSource, same] using active
    simpa [setCarrier, setAliasPlace, setSource, same] using safe other place old

theorem aliases_full_retire {state : Static} {identity : AliasId}
    (safe : AliasesFull state) : AliasesFull (retireCarrier state identity) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have impossible : (retireCarrier state identity).aliases identity = none := by
      simp [retireCarrier, setAliasPlace, setSource]
    rw [impossible] at active
    cases active
  · have old : state.aliases other = some place := by
      simpa [retireCarrier, setAliasPlace, setSource, same] using active
    simpa [retireCarrier, setAliasPlace, setSource, same] using safe other place old

theorem alias_anchor_retire {state : Static} {identity : AliasId}
    (safe : AliasAnchored state) : AliasAnchored (retireCarrier state identity) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have impossible : (retireCarrier state identity).aliases identity = none := by
      simp [retireCarrier, setAliasPlace, setSource]
    rw [impossible] at active
    cases active
  · have old : state.aliases other = some place := by
      simpa [retireCarrier, setAliasPlace, setSource, same] using active
    simpa [retireCarrier, setAliasPlace, setSource, same] using safe other place old

theorem alias_views_disjoint_retire {state : Static} {identity : AliasId}
    (safe : AliasViewsDisjoint state) :
    AliasViewsDisjoint (retireCarrier state identity) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have impossible : (retireCarrier state identity).aliases identity = none := by
      simp [retireCarrier, setAliasPlace, setSource]
    rw [impossible] at active
    cases active
  · have old : state.aliases other = some place := by
      simpa [retireCarrier, setAliasPlace, setSource, same] using active
    simpa [retireCarrier, setAliasPlace, setSource, same] using safe other place old

theorem aliases_full_setView {state : Static} {identity : AliasId} {source : Place}
    (safe : AliasesFull state) : AliasesFull (setView state identity source) := by
  intro other place active
  have old : state.aliases other = some place := by
    simpa [setView] using active
  simpa [setView] using safe other place old

theorem alias_anchor_setView {state : Static} {identity : AliasId} {source : Place}
    (safe : AliasAnchored state) : AliasAnchored (setView state identity source) := by
  intro other place active
  have old : state.aliases other = some place := by
    simpa [setView] using active
  simpa [setView] using safe other place old

theorem alias_views_disjoint_setView {state : Static} {identity : AliasId}
    {source : Place} (carrier : state.aliases identity = none)
    (safe : AliasViewsDisjoint state) :
    AliasViewsDisjoint (setView state identity source) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    have impossible : state.aliases identity = some place := by
      simpa [setView] using active
    rw [carrier] at impossible
    cases impossible
  · have old : state.aliases other = some place := by
      simpa [setView, same] using active
    simpa [setView, same] using safe other place old

theorem aliases_full_retireView {state : Static} {identity : AliasId}
    (safe : AliasesFull state) : AliasesFull (retireView state identity) := by
  intro other place active
  have old : state.aliases other = some place := by
    simpa [retireView] using active
  simpa [retireView] using safe other place old

theorem alias_anchor_retireView {state : Static} {identity : AliasId}
    (safe : AliasAnchored state) : AliasAnchored (retireView state identity) := by
  intro other place active
  have old : state.aliases other = some place := by
    simpa [retireView] using active
  simpa [retireView] using safe other place old

theorem alias_views_disjoint_retireView {state : Static} {identity : AliasId}
    (safe : AliasViewsDisjoint state) :
    AliasViewsDisjoint (retireView state identity) := by
  intro other place active
  by_cases same : other = identity
  · subst other
    simp [retireView]
  · have old : state.aliases other = some place := by
      simpa [retireView, same] using active
    simpa [retireView, same] using safe other place old

/--
Static acceptance preserves the full-place alias invariant.  The proof uses
only `Typed`, `NoLoans`, and the slot facts in each rule; it never uses a
runtime state or `Related`.
-/
theorem typing_alias_safe {context : Context} {before after : Static}
    {instruction : Instruction} (typed : Typed context before instruction after)
    (safe : AliasesFull before) : AliasesFull after := by
  cases typed with
  | allocate shape vacant loans =>
      exact aliases_full_setStatus safe loans .full
  | empty shape vacant loans =>
      exact aliases_full_setStatus safe loans .empty
  | fill shape available loans =>
      exact aliases_full_setStatus safe loans .full
  | @move destination source shape sourceShape destinationShape root leaf available vacant
      distinct sourceLoans destinationLoans =>
      exact aliases_full_transferred safe sourceLoans destinationLoans
        distinct
  | @take destination source sourceShape destinationShape leaf available vacant distinct
      sourceLoans destinationLoans writable =>
      exact aliases_full_transferred (state := before) (source := source)
        (destination := destination) (sourceStatus := .empty)
        (status := before.slots source) safe sourceLoans destinationLoans distinct
  | @componentMove destination source shape sourceShape destinationShape vacant distinct
      sourceLoans destinationLoans =>
      exact aliases_full_transferred safe sourceLoans destinationLoans
        distinct
  | @drop source shape sourceShape leaf available loans =>
      exact aliases_full_clear safe loans
  | @cleanupComponent source shape sourceShape loans =>
      exact aliases_full_clear safe loans
  | borrow shape full fresh placeFresh viewFresh permission =>
      exact aliases_full_borrow full safe
  | @reborrow source destination place access active fresh placeFresh viewFresh permission =>
      exact aliases_full_borrow (safe source place active) safe
  | write active writable loans => exact safe
  | retire active => exact aliases_full_retire safe
  | read active => exact safe
  | view fresh carrier shape full => exact aliases_full_setView safe
  | readView view full => exact safe
  | retireView view => exact aliases_full_retireView safe
  | readPlace shape full => exact safe
  | writePlace shape writable full loans => exact safe

/--
Static acceptance preserves the alias anchor: each live alias keeps the place
record naming its borrowed storage.
-/
theorem typing_alias_anchor {context : Context} {before after : Static}
    {instruction : Instruction} (typed : Typed context before instruction after)
    (safe : AliasAnchored before) : AliasAnchored after := by
  cases typed with
  | allocate shape vacant loans =>
      exact alias_anchor_change_slots safe rfl rfl
  | empty shape vacant loans =>
      exact alias_anchor_change_slots safe rfl rfl
  | fill shape available loans =>
      exact alias_anchor_change_slots safe rfl rfl
  | @move destination source shape sourceShape destinationShape root leaf available vacant
      distinct sourceLoans destinationLoans =>
      exact alias_anchor_change_slots safe rfl rfl
  | @take destination source sourceShape destinationShape leaf available vacant distinct
      sourceLoans destinationLoans writable =>
      exact alias_anchor_change_slots safe rfl rfl
  | @componentMove destination source shape sourceShape destinationShape vacant distinct
      sourceLoans destinationLoans =>
      exact alias_anchor_change_slots safe rfl rfl
  | @drop source shape sourceShape leaf available loans =>
      exact alias_anchor_change_slots safe rfl rfl
  | @cleanupComponent source shape sourceShape loans =>
      exact alias_anchor_change_slots safe rfl rfl
  | borrow shape full fresh placeFresh viewFresh permission =>
      exact alias_anchor_borrow safe
  | @reborrow source destination place access active fresh placeFresh viewFresh permission =>
      exact alias_anchor_borrow safe
  | write active writable loans => exact safe
  | retire active => exact alias_anchor_retire safe
  | read active => exact safe
  | view fresh carrier shape full => exact alias_anchor_setView safe
  | readView view full => exact safe
  | retireView view => exact alias_anchor_retireView safe
  | readPlace shape full => exact safe
  | writePlace shape writable full loans => exact safe

/-- Static acceptance keeps alias and view identities disjoint. -/
theorem typing_alias_views_disjoint {context : Context} {before after : Static}
    {instruction : Instruction} (typed : Typed context before instruction after)
    (safe : AliasViewsDisjoint before) : AliasViewsDisjoint after := by
  cases typed with
  | allocate shape vacant loans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | empty shape vacant loans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | fill shape available loans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | @move destination source shape sourceShape destinationShape root leaf available vacant
      distinct sourceLoans destinationLoans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | @take destination source sourceShape destinationShape leaf available vacant distinct
      sourceLoans destinationLoans writable =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | @componentMove destination source shape sourceShape destinationShape vacant distinct
      sourceLoans destinationLoans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | @drop source shape sourceShape leaf available loans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | @cleanupComponent source shape sourceShape loans =>
      exact alias_views_disjoint_change_slots safe rfl rfl
  | borrow shape full fresh placeFresh viewFresh permission =>
      exact alias_views_disjoint_borrow viewFresh safe
  | @reborrow source destination place access active fresh placeFresh viewFresh permission =>
      exact alias_views_disjoint_borrow viewFresh safe
  | write active writable loans => exact safe
  | retire active => exact alias_views_disjoint_retire safe
  | read active => exact safe
  | view fresh carrier shape full => exact alias_views_disjoint_setView carrier safe
  | readView view full => exact safe
  | retireView view => exact alias_views_disjoint_retireView safe
  | readPlace shape full => exact safe
  | writePlace shape writable full loans => exact safe

theorem typing_alias_safety {context : Context} {before after : Static}
    {instruction : Instruction} (typed : Typed context before instruction after)
    (safe : AliasSafety before) : AliasSafety after :=
  ⟨typing_alias_safe typed safe.full, typing_alias_anchor typed safe.anchored,
    typing_alias_views_disjoint typed safe.disjoint⟩

theorem accepted_alias_safe {context : Context} {before after : Static}
    {instructions : List Instruction} (accepted : Accepted context before instructions after)
    (safe : AliasesFull before) : AliasesFull after := by
  induction accepted with
  | done => exact safe
  | cons typed rest hypothesis => exact hypothesis (typing_alias_safe typed safe)

theorem accepted_alias_safety {context : Context} {before after : Static}
    {instructions : List Instruction} (accepted : Accepted context before instructions after)
    (safe : AliasSafety before) : AliasSafety after := by
  induction accepted with
  | done => exact safe
  | cons typed rest hypothesis => exact hypothesis (typing_alias_safety typed safe)

end Cyna.Theory
