import CynaOwnershipKernel.Theory.Views

namespace Cyna.Theory

/-- Static safety facts carried by an accepted program: capability narrowing
and live-view validity. -/
structure StaticSafety (context : Context) (state : Static) : Prop where
  capabilities : CapSafe context state
  views : ViewSafe state

theorem typed_static_safety {context : Context} {before after : Static} {instruction : Instruction}
    (typed : Typed context before instruction after) (safe : StaticSafety context before) :
    StaticSafety context after :=
  ⟨typed_cap_safe typed safe.capabilities, typed_view_safe typed safe.views⟩

theorem accepted_static_safety {context : Context} {before after : Static} {instructions : List Instruction}
    (accepted : Accepted context before instructions after) (safe : StaticSafety context before) :
    StaticSafety context after := by
  induction accepted with
  | done => exact safe
  | cons typed remainder hypothesis => exact hypothesis (typed_static_safety typed safe)

theorem empty_static_safety (context : Context) : StaticSafety context emptyStatic :=
  ⟨empty_cap_safe context, ViewSafe.empty context⟩

/-- Combined soundness of an accepted closed program: it runs to completion,
preserves the static/runtime relation, and keeps both capabilities and every
live view valid.  This is the core ownership safety statement. -/
theorem closed_safety {context : Context} {after : Static} {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) :
    ∃ final, run context instructions emptyRuntime = .ok final ∧
      Related after final ∧ StaticSafety context after := by
  obtain ⟨final, executed, related⟩ := closed_atomic_soundness accepted
  exact ⟨final, executed, related, accepted_static_safety accepted (empty_static_safety context)⟩

/-- Prefix form: every accepted prefix of a closed program runs without a fault
and preserves the full safety invariant at the represented state. -/
theorem closed_prefix_safety {context : Context} {after : Static} {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) (count : Nat) :
    ∃ state runtime, run context (instructions.take count) emptyRuntime = .ok runtime ∧
      Related state runtime ∧ StaticSafety context state := by
  obtain ⟨state, prefixAccepted⟩ := accepted_prefix accepted count
  obtain ⟨runtime, executed, related, safe⟩ := closed_safety prefixAccepted
  exact ⟨state, runtime, executed, related, safe⟩

/-- The control-flow form of the same guarantee, including live views. -/
theorem closed_flow_safety {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) :
    SafeResult after (evaluate context fuel flow emptyRuntime) (StaticSafety context) :=
  control_flow_invariant context (StaticSafety context)
    (fun typed safe => typed_static_safety typed safe)
    fuel flow [emptyStatic] after typed emptyRuntime
    ⟨emptyStatic, by simp, empty_related, empty_static_safety context⟩

theorem closed_flow_no_fault {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) (fault : Fault) :
    evaluate context fuel flow emptyRuntime ≠ .fault fault := by
  intro failed
  have safe := closed_flow_safety typed fuel
  simp [failed, SafeResult] at safe

end Cyna.Theory
