import CynaOwnershipKernel.Theory.Safety
import CynaOwnershipKernel.Theory.Aliases
import CynaOwnershipKernel.Theory.ControlFlow

namespace Cyna.Theory

/-- The concrete ownership facts promised by accepted execution.  They are all
derived from `Related`; no field is an additional assumption on the runtime. -/
structure OwnershipGuarantees (context : Context) (state : Static) (runtime : Runtime) : Prop where
  related : Related state runtime
  uniqueOwners : ∀ first second allocation,
    runtime.slots first = .full allocation → runtime.slots second = .full allocation →
      first = second
  initializedFull : ∀ place allocation, runtime.slots place = .full allocation →
    ∃ payload, runtime.cells allocation = some payload
  allPayloadsOwned : ∀ allocation payload, runtime.cells allocation = some payload →
    ∃ place, runtime.slots place = .full allocation
  boundedAllocations : ∀ allocation payload, runtime.cells allocation = some payload →
    allocation < runtime.next
  aliasesLive : ∀ identity source allocation,
    state.aliases identity = some source → runtime.slots source = .full allocation →
      ∃ payload, runtime.cells allocation = some payload
  viewsLive : ∀ identity source, state.views identity = some source →
    state.slots source = .full
  runtimeViewsLive : ∀ identity source allocation,
    runtime.views identity = some source → runtime.slots source = .full allocation →
      ∃ payload, runtime.cells allocation = some payload
  capabilities : CapSafe context state
  aliasesFull : AliasesFull state
  aliasesAnchored : AliasAnchored state
  aliasViewsDisjoint : AliasViewsDisjoint state

theorem ownership_guarantees {context : Context} {state : Static} {runtime : Runtime}
    (related : Related state runtime) (capabilities : CapSafe context state)
    (viewsSafe : ViewSafe state) (aliasesSafe : AliasSafety state) :
    OwnershipGuarantees context state runtime := by
  refine ⟨related, related.unique, related.live, related.owned, related.bounded, ?_, ?_, ?_,
    capabilities, aliasesSafe.full, aliasesSafe.anchored, aliasesSafe.disjoint⟩
  · intro identity source allocation active slot
    have described := related.aliases identity
    rw [active] at described
    obtain ⟨found, foundSlot, _⟩ := described
    obtain ⟨payload, cell⟩ := related.live source allocation slot
    exact ⟨payload, cell⟩
  · exact viewsSafe
  · intro identity source allocation view slot
    obtain ⟨payload, cell⟩ := related.live source allocation slot
    exact ⟨payload, cell⟩

/-- The static part of the control-flow invariant: capability, view, alias,
and whole-runtime ownership guarantees. -/
structure FlowOwnership (context : Context) (state : Static) : Prop where
  safety : StaticSafety context state
  aliases : AliasSafety state
  guarantees : ∀ runtime, Related state runtime → OwnershipGuarantees context state runtime

theorem empty_flow_ownership (context : Context) : FlowOwnership context emptyStatic where
  safety := empty_static_safety context
  aliases := empty_alias_safety
  guarantees := fun runtime related =>
    ownership_guarantees related (empty_cap_safe context) (ViewSafe.empty context)
      empty_alias_safety

theorem typed_flow_ownership {context : Context} {before after : Static}
    {instruction : Instruction} (typed : Typed context before instruction after)
    (safe : FlowOwnership context before) : FlowOwnership context after where
  safety := typed_static_safety typed safe.safety
  aliases := typing_alias_safety typed safe.aliases
  guarantees := fun runtime related =>
    ownership_guarantees related
      (typed_cap_safe typed safe.safety.capabilities)
      (typed_view_safe typed safe.safety.views)
      (typing_alias_safety typed safe.aliases)

/-- An accepted take consumes an optional source only after excluding every live
alias or view over it, leaves the source empty, and preserves execution safety. -/
theorem accepted_take_legal {context : Context} {before after : Static}
    {destination source : Place} (typed : Typed context before (.take destination source) after)
    (available : before.slots source ≠ .unavailable) :
    after.slots source = .empty ∧ NoLoans before source := by
  cases typed with
  | take sourceShape destinationShape leaf available' destinationVacant distinct loans destinationLoans writable =>
      refine ⟨?_, loans⟩
      simp [setStatus, distinct]

theorem take_step_shape (context : Context) (destination source : Place) (runtime : Runtime)
    (sourceShape : context source = some .optional)
    (sourceAvailable : runtime.slots source ≠ .unavailable) :
    ∃ next, step context (.take destination source) runtime = .ok next ∧
      next = invalidate (invalidate (transport runtime source destination .empty) source) destination := by
  cases sourceSlot : runtime.slots source with
  | unavailable => exact False.elim (sourceAvailable sourceSlot)
  | empty => exact ⟨_, by simp [step, sourceShape, sourceSlot, transport], rfl⟩
  | full allocation => exact ⟨_, by simp [step, sourceShape, sourceSlot, transport], rfl⟩

theorem take_source_empty (runtime : Runtime) {source destination : Place}
    (distinct : source ≠ destination) :
    (invalidate (invalidate (transport runtime source destination .empty) source) destination).slots source =
      .empty := by
  by_cases same : source = destination
  · exact False.elim (distinct same)
  · simp [invalidate, transport, put, same]

theorem take_destination_slot (runtime : Runtime) (source destination : Place) :
    (invalidate (invalidate (transport runtime source destination .empty) source) destination).slots destination =
      runtime.slots source := by
  simp [invalidate, transport, put]

/-- An accepted take succeeds in the concrete runtime, empties the source, and
installs the source's prior slot at the destination. -/
theorem accepted_take_runtime_legal {context : Context} {before after : Static}
    {destination source : Place} (typed : Typed context before (.take destination source) after)
    {runtime : Runtime} (related : Related before runtime)
    (available : before.slots source ≠ .unavailable) :
    ∃ next, step context (.take destination source) runtime = .ok next ∧
      next.slots source = .empty ∧
      next.slots destination = runtime.slots source ∧
      Related after next := by
  have accepted := typed
  cases typed with
  | @take destination source sourceShape destinationShape leaf sourceAvailable destinationVacant
      distinct sourceLoans destinationLoans writable =>
      have sourceRuntime := runtime_available related source available
      obtain ⟨actual, stepped, relatedActual⟩ := step_sound accepted runtime related
      obtain ⟨expected, expectedStep, same⟩ :=
        take_step_shape context destination source runtime sourceShape sourceRuntime
      have equal : (Except.ok actual : Except Fault Runtime) = Except.ok expected := by
        rw [← stepped, expectedStep]
      have actualEq : actual = expected := Except.ok.inj equal
      subst actual
      refine ⟨expected, expectedStep, ?_, ?_, by simpa [same] using relatedActual⟩
      · rw [same]
        exact take_source_empty runtime distinct
      · rw [same]
        exact take_destination_slot runtime source destination

/-- An accepted take is optional-shaped at the static endpoint and consumes
the whole source only after excluding live aliases and views over it. -/
theorem accepted_take_source_state {context : Context} {before after : Static}
    {destination source : Place} (typed : Typed context before (.take destination source) after) :
    after.slots source = .empty ∧ after.slots destination = before.slots source := by
  cases typed with
  | take sourceShape destinationShape leaf available vacant distinct sourceLoans
      destinationLoans writable =>
      constructor
      · simp [setStatus, distinct]
      · simp [setStatus]

/-- An accepted drop consumes a leaf only after excluding every live alias or
view over it, leaves the place unavailable, and does not touch a different
full owner's cell identity. -/
theorem accepted_drop_legal {context : Context} {before after : Static}
    {source : Place} (typed : Typed context before (.drop source) after) :
    after.slots source = .unavailable ∧ NoLoans before source := by
  cases typed with
  | drop shape leaf available loans => exact ⟨by simp [setStatus], loans⟩

/-- An accepted drop succeeds in the concrete runtime, makes the source
unavailable, releases its full allocation's payload, and preserves the
static/runtime relation. -/
theorem accepted_drop_runtime_legal {context : Context} {before after : Static}
    {source : Place} (typed : Typed context before (.drop source) after)
    {runtime : Runtime} (related : Related before runtime)
    (available : before.slots source ≠ .unavailable) :
    ∃ next, step context (.drop source) runtime = .ok next ∧
      next.slots source = .unavailable ∧
      (match runtime.slots source with
       | .full allocation => next.cells allocation = none
       | _ => True) ∧
      Related after next := by
  cases typed with
  | drop shape leaf available' loans =>
      obtain ⟨next, stepped, relatedNext⟩ := step_sound
        (Typed.drop shape leaf available' loans) runtime related
      cases sourceSlot : runtime.slots source with
      | unavailable =>
          have runtimeAvailable : runtime.slots source ≠ .unavailable :=
            runtime_available related source available
          exact False.elim (runtimeAvailable sourceSlot)
      | empty =>
          have nextEq : next = put runtime source .unavailable := by
            simpa [step, sourceSlot] using stepped.symm
          subst next
          exact ⟨put runtime source .unavailable,
            by simp [step, sourceSlot], by simp [put], by simp, relatedNext⟩
      | full allocation =>
          have nextEq : next = invalidate (releaseRuntime runtime source allocation) source := by
            simpa [step, sourceSlot, releaseRuntime] using stepped.symm
          subst next
          exact ⟨invalidate (releaseRuntime runtime source allocation) source,
            by simp [step, sourceSlot, releaseRuntime],
            by simp [invalidate, releaseRuntime, put],
            by simp [invalidate, releaseRuntime, put],
            relatedNext⟩

/-- A live borrow recorded by acceptance points at a full source and cannot
share its identity with a view. -/
theorem accepted_borrow_legal {context : Context} {before after : Static}
    {identity : AliasId} {source : Place} {access : Access}
    (typed : Typed context before (.borrow identity source access) after) :
    before.slots source = .full ∧ before.aliases identity = none ∧
      before.aliasPlaces identity = none ∧ before.views identity = none := by
  cases typed with
  | borrow shape full fresh placeFresh viewFresh permission =>
      exact ⟨full, fresh, placeFresh, viewFresh⟩

/-- The named safety theorem for a closed accepted instruction sequence. -/
theorem closed_ownership_safety {context : Context} {after : Static}
    {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) :
    ∃ final, run context instructions emptyRuntime = .ok final ∧
      OwnershipGuarantees context after final ∧ StaticSafety context after := by
  obtain ⟨final, executed, related⟩ := closed_atomic_soundness accepted
  have safe := accepted_static_safety accepted (empty_static_safety context)
  have capabilities := accepted_cap_safe accepted (empty_cap_safe context)
  have aliases := accepted_alias_safety accepted (empty_alias_safety)
  exact ⟨final, executed, ownership_guarantees related capabilities safe.views aliases, safe⟩

/-- Every accepted prefix has the same guarantees at the represented state. -/
theorem closed_prefix_ownership_safety {context : Context} {after : Static}
    {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) (count : Nat) :
    ∃ state final, run context (instructions.take count) emptyRuntime = .ok final ∧
      OwnershipGuarantees context state final ∧ StaticSafety context state := by
  obtain ⟨state, prefixAccepted⟩ := accepted_prefix accepted count
  obtain ⟨final, executed, guarantees, safe⟩ := closed_ownership_safety prefixAccepted
  exact ⟨state, final, executed, guarantees, safe⟩

/-- Control-flow form of the ownership guarantee.  If `FlowTyped` accepts a
closed flow, then every completed run has a represented static state, the
static/runtime relation, and the named ownership guarantees. -/
theorem closed_flow_ownership_safety {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) :
    SafeResult after (evaluate context fuel flow emptyRuntime) (FlowOwnership context) :=
  control_flow_invariant context (FlowOwnership context)
    (fun typed safe => typed_flow_ownership typed safe)
    fuel flow [emptyStatic] after typed emptyRuntime
    ⟨emptyStatic, by simp, empty_related, empty_flow_ownership context⟩

/-- Turning the control-flow endpoint into a concrete runtime statement: if a
typed flow finishes within the fuel bound, then the represented static endpoint
is related to the concrete runtime and carries both `OwnershipGuarantees` and
`StaticSafety`. -/
theorem closed_flow_ownership_guarantees {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) (runtime : Runtime)
    (finished : evaluate context fuel flow emptyRuntime = .finished runtime) :
    ∃ state ∈ after, Related state runtime ∧
      OwnershipGuarantees context state runtime ∧ StaticSafety context state := by
  have safe := closed_flow_ownership_safety typed fuel
  rw [finished, SafeResult] at safe
  obtain ⟨state, member, related, ownership⟩ := safe
  exact ⟨state, member, related, ownership.guarantees runtime related, ownership.safety⟩

end Cyna.Theory
