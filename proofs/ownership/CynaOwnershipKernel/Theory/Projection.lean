import CynaOwnershipKernel.Theory.Witness

namespace Cyna.Theory

/-- A full static place has a concrete allocation with a live payload. -/
theorem full_live {state : Static} {runtime : Runtime} (related : Related state runtime)
    (place : Place) (full : state.slots place = .full) :
    ∃ allocation payload, runtime.slots place = .full allocation ∧
      runtime.cells allocation = some payload := by
  obtain ⟨allocation, slot⟩ := runtime_full related place full
  obtain ⟨payload, cell⟩ := related.live place allocation slot
  exact ⟨allocation, payload, slot, cell⟩

/-- A present, initialized owned projection is backed by a live allocation in
the concrete runtime.  This connects nested initialization to executable state. -/
theorem initialized_projection_live {state : Static} {runtime : Runtime} {base : Place}
    {layout : Layout} (initialized : LayoutInitialized state base layout)
    (related : Related state runtime) (entry : Path × Shape) (member : entry ∈ layout.entries)
    (owned : entry.2 = .owned) (present : state.slots (under base entry.1) ≠ .unavailable) :
    ∃ allocation payload, runtime.slots (under base entry.1) = .full allocation ∧
      runtime.cells allocation = some payload :=
  full_live related _ (initialized.owned_projection entry member owned present)

/-- The same for an occupied optional projection. -/
theorem initialized_optional_live {state : Static} {runtime : Runtime} {base : Place}
    {layout : Layout} (initialized : LayoutInitialized state base layout)
    (related : Related state runtime) (entry : Path × Shape) (member : entry ∈ layout.entries)
    (optional : entry.2 = .optional) (present : state.slots (under base entry.1) ≠ .unavailable)
    (occupied : state.slots (under base entry.1) = .full) :
    ∃ allocation payload, runtime.slots (under base entry.1) = .full allocation ∧
      runtime.cells allocation = some payload :=
  full_live related _ occupied

/-- Projected reads through an initialized owned place execute successfully. -/
theorem initialized_read_progress {context : Context} {state : Static} {runtime : Runtime}
    {base : Place} {layout : Layout} (initialized : LayoutInitialized state base layout)
    (related : Related state runtime) (entry : Path × Shape) (member : entry ∈ layout.entries)
    (owned : entry.2 = .owned) (present : state.slots (under base entry.1) ≠ .unavailable) :
    ∃ next, step context (.readPlace (under base entry.1)) runtime = .ok next := by
  obtain ⟨allocation, payload, slot, cell⟩ :=
    initialized_projection_live initialized related entry member owned present
  exact ⟨runtime, by simp [step, slot, cell]⟩

/-- Projected reads through an occupied optional place also execute. -/
theorem initialized_optional_read_progress {context : Context} {state : Static} {runtime : Runtime}
    {base : Place} {layout : Layout} (related : Related state runtime) (entry : Path × Shape)
    (occupied : state.slots (under base entry.1) = .full) :
    ∃ next, step context (.readPlace (under base entry.1)) runtime = .ok next := by
  obtain ⟨allocation, payload, slot, cell⟩ := full_live related _ occupied
  exact ⟨runtime, by simp [step, slot, cell]⟩

end Cyna.Theory
