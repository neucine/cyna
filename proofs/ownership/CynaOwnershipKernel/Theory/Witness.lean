import CynaOwnershipKernel.Theory.Safety

namespace Cyna.Theory

/-- A nested record layout with two fields, the second being an optional. -/
def sampleLayout : Layout :=
  .record [(0, .atom), (1, .optional .atom)]

theorem sampleLayout_rootEntry : RootEntry sampleLayout :=
  ⟨Layout.entries_root sampleLayout⟩

theorem sampleLayout_prefixClosed : PrefixClosed sampleLayout :=
  layout_prefixClosed sampleLayout

/-- A concrete non-vacuous initialized state: installing the sample layout makes
every declared place full. -/
def sampleState : Static := installLayout emptyStatic ⟨7, []⟩ sampleLayout.entries

theorem sampleState_initialized : LayoutInitialized sampleState ⟨7, []⟩ sampleLayout :=
  installLayout_initialized emptyStatic ⟨7, []⟩ sampleLayout sampleLayout_rootEntry
    sampleLayout_prefixClosed

/-- The sample state really has a present, initialized projected place. -/
example : sampleState.slots (under ⟨7, []⟩ [.field 0]) = .full := by
  have member : ([.field 0], .owned) ∈ sampleLayout.entries := by
    simp [sampleLayout, Layout.entries]
  exact installLayout_member emptyStatic ⟨7, []⟩ sampleLayout.entries ([.field 0], .owned) member

/-- The sample state's root is occupied; the invariant is not vacuous. -/
example : sampleState.slots ⟨7, []⟩ = .full := by
  have member : ([], .owned) ∈ sampleLayout.entries := by
    simp [sampleLayout, Layout.entries]
  simpa [sampleState, under] using
    installLayout_member emptyStatic ⟨7, []⟩ sampleLayout.entries ([], .owned) member

end Cyna.Theory
