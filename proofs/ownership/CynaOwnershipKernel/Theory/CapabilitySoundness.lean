import CynaOwnershipKernel.Theory.ControlFlow

namespace Cyna.Theory

def CapSafe (context : Context) (state : Static) : Prop :=
  ∀ identity source, state.aliases identity = some source →
    Narrows (context.access source) (state.access identity)

theorem narrows_trans {source middle destination : Access}
    (first : Narrows source middle) (second : Narrows middle destination) : Narrows source destination := by
  cases source <;> cases middle <;> cases destination <;> simp_all [Narrows]

theorem borrow_cap_safe (context : Context) (state : Static) (identity : AliasId)
    (source : Place) (access : Access) (safe : CapSafe context state)
    (permitted : Narrows (context.access source) access) :
    CapSafe context (setCarrier state identity source access) := by
  intro other place claim
  by_cases same : other = identity
  · subst other
    have equal : source = place := by
      simpa [setCarrier, setAliasPlace, setSource] using claim
    subst place
    simpa [setCarrier] using permitted
  · have original : state.aliases other = some place := by
      simpa [setCarrier, setAliasPlace, setSource, same] using claim
    simpa [setCarrier, setAliasPlace, setSource, same] using safe other place original

theorem retire_cap_safe (context : Context) (state : Static) (identity : AliasId)
    (safe : CapSafe context state) : CapSafe context (retireCarrier state identity) := by
  intro other place claim
  by_cases same : other = identity
  · have present : (retireCarrier state identity).aliases identity = some place := by
      simpa [same] using claim
    simp [retireCarrier, setAliasPlace, setSource] at present
  · exact safe other place (by simpa [retireCarrier, setAliasPlace, setSource, same] using claim)

theorem typed_cap_safe {context : Context} {before after : Static} {instruction : Instruction}
    (typed : Typed context before instruction after) (safe : CapSafe context before) : CapSafe context after := by
  cases typed with
  | allocate shape vacant loans => exact safe
  | empty shape vacant loans => exact safe
  | fill shape vacant loans => exact safe
  | move sourceShape destinationShape root available vacant distinct sourceLoans destinationLoans => exact safe
  | componentMove sourceShape destinationShape vacant distinct sourceLoans destinationLoans => exact safe
  | take sourceShape destinationShape available vacant distinct sourceLoans destinationLoans writable => exact safe
  | drop shape available loans => exact safe
  | cleanupComponent shape loans => exact safe
  | borrow shape full fresh placeFresh viewFresh permission => exact borrow_cap_safe _ _ _ _ _ safe permission
  | reborrow active fresh placeFresh viewFresh permission =>
      exact borrow_cap_safe _ _ _ _ _ safe (narrows_trans (safe _ _ active) permission)
  | write active writable loans => exact safe
  | retire active => exact retire_cap_safe _ _ _ safe
  | read active => exact safe
  | view fresh carrier shape full => exact safe
  | readView view full => exact safe
  | retireView view => exact safe
  | readPlace shape full => exact safe
  | writePlace shape writable full loans => exact safe

theorem accepted_cap_safe {context : Context} {before after : Static} {instructions : List Instruction}
    (accepted : Accepted context before instructions after) (safe : CapSafe context before) : CapSafe context after := by
  induction accepted with
  | done => exact safe
  | cons typed remainder hypothesis => exact hypothesis (typed_cap_safe typed safe)

theorem empty_cap_safe (context : Context) : CapSafe context emptyStatic := by
  intro identity source claim
  simp [emptyStatic] at claim

theorem write_authorized {context : Context} {state after : Static} {identity : AliasId} {payload : Nat}
    (typed : Typed context state (.write identity payload) after) (safe : CapSafe context state) :
    ∃ source, state.aliases identity = some source ∧ context.access source = .writable := by
  cases typed with
  | write active writable loans =>
      have permission := safe _ _ active
      simp [Narrows, writable] at permission
      exact ⟨_, active, permission⟩

theorem writePlace_authorized {context : Context} {state after : Static} {source : Place} {payload : Nat}
    (typed : Typed context state (.writePlace source payload) after) :
    context.access source = .writable := by
  cases typed with
  | writePlace shape writable full loans => exact writable

theorem closed_capability_soundness {context : Context} {after : Static} {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) :
    ∃ runtime, run context instructions emptyRuntime = .ok runtime ∧ Related after runtime ∧ CapSafe context after := by
  obtain ⟨runtime, executed, related⟩ := closed_atomic_soundness accepted
  exact ⟨runtime, executed, related, accepted_cap_safe accepted (empty_cap_safe context)⟩

theorem readonly_write_rejected {context : Context} {state after : Static} {identity : AliasId} {payload : Nat}
    (readonly : state.access identity = .readOnly) : ¬ Typed context state (.write identity payload) after := by
  intro typed
  cases typed with
  | write active writable loans => simp [readonly] at writable

theorem readonly_writePlace_rejected {context : Context} {state after : Static}
    {source : Place} {payload : Nat} (readonly : context.access source = .readOnly) :
    ¬ Typed context state (.writePlace source payload) after := by
  intro typed
  cases typed with
  | writePlace shape writable full loans => simp [readonly] at writable

theorem closed_flow_capability_soundness {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) :
    SafeResult after (evaluate context fuel flow emptyRuntime) (CapSafe context) :=
  control_flow_invariant context (CapSafe context) (fun typed safe => typed_cap_safe typed safe)
    fuel flow [emptyStatic] after typed emptyRuntime
    ⟨emptyStatic, by simp, empty_related, empty_cap_safe context⟩

theorem readonly_source_denies_writable_borrow {context : Context} {state after : Static}
    {source : Place} {identity : AliasId} (readonly : context.access source = .readOnly) :
    ¬ Typed context state (.borrow identity source .writable) after := by
  intro typed
  cases typed with
  | borrow shape full fresh placeFresh viewFresh permission => simp [Narrows, readonly] at permission

theorem readonly_reborrow_cannot_widen {context : Context} {state after : Static}
    {source destination : AliasId} (readonly : state.access source = .readOnly) :
    ¬ Typed context state (.reborrow destination source .writable) after := by
  intro typed
  cases typed with
  | reborrow active fresh placeFresh viewFresh permission => simp [Narrows, readonly] at permission

end Cyna.Theory
