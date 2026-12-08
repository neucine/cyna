import CynaOwnershipKernel.Theory.StructuredSafety
open List

namespace Cyna.Theory

def optionalEntry (entry : Path × Shape) : Path × Shape :=
  (entry.1, if entry.1 = [] then .optional else entry.2)

theorem optionalEntries_map (entries : List (Path × Shape)) :
    optionalEntries entries = entries.map optionalEntry := by
  rfl

theorem flatMap_map_perm {α β : Type} (items : List α) (left right : α → List β)
    (same : ∀ item ∈ items, (left item).Perm (right item)) :
    (items.flatMap left).Perm (items.flatMap right) := by
  induction items with
  | nil => exact .refl _
  | cons item rest hypothesis =>
      exact (same item (by simp)).append
        (hypothesis (fun other member => same other (by simp [member])))

theorem cleanupEntries_perm (layout : Layout) :
    layout.cleanupEntries.Perm layout.entries := by
  cases layout with
  | atom => simp [Layout.cleanupEntries, Layout.entries]
  | record fields =>
      rw [Layout.cleanupEntries, Layout.entries]
      have fieldPerms : ∀ field ∈ fields,
          (field.2.cleanupEntries.map (fun entry => (.field field.1 :: entry.1, entry.2))).Perm
          (field.2.entries.map (fun entry => (.field field.1 :: entry.1, entry.2))) := by
        intro field member
        exact (cleanupEntries_perm field.2).map _
      have flat := flatMap_map_perm fields
        (fun field => field.2.cleanupEntries.map (fun entry => (.field field.1 :: entry.1, entry.2)))
        (fun field => field.2.entries.map (fun entry => (.field field.1 :: entry.1, entry.2)))
        fieldPerms
      exact (flat.append_right [([], .owned)]).trans (List.perm_append_comm (l₁ := fields.flatMap
        (fun field => field.2.entries.map (fun entry => (.field field.1 :: entry.1, entry.2))))
        (l₂ := [([], .owned)]))
  | optional payload =>
      rw [Layout.cleanupEntries, Layout.entries, optionalEntries_map]
      exact (cleanupEntries_perm payload).map optionalEntry
  | dense length element =>
      rw [Layout.cleanupEntries, Layout.entries]
      have indexPerms : ∀ index ∈ List.range length,
          (element.cleanupEntries.map (fun entry => (.index index :: entry.1, entry.2))).Perm
          (element.entries.map (fun entry => (.index index :: entry.1, entry.2))) := by
        intro index member
        exact (cleanupEntries_perm element).map _
      have flat := flatMap_map_perm (List.range length)
        (fun index => element.cleanupEntries.map (fun entry => (.index index :: entry.1, entry.2)))
        (fun index => element.entries.map (fun entry => (.index index :: entry.1, entry.2)))
        indexPerms
      exact (flat.append_right [([], .owned)]).trans (List.perm_append_comm (l₁ := (List.range length).flatMap
        (fun index => element.entries.map (fun entry => (.index index :: entry.1, entry.2))))
        (l₂ := [([], .owned)]))
  | sparse capacity element =>
      rw [Layout.cleanupEntries, Layout.entries]
      have indexPerms : ∀ index ∈ List.range capacity,
          ((optionalEntries element.cleanupEntries).map (fun entry => (.index index :: entry.1, entry.2))).Perm
          ((optionalEntries element.entries).map (fun entry => (.index index :: entry.1, entry.2))) := by
        intro index member
        exact ((cleanupEntries_perm element).map optionalEntry).map _
      have flat := flatMap_map_perm (List.range capacity)
        (fun index => (optionalEntries element.cleanupEntries).map (fun entry => (.index index :: entry.1, entry.2)))
        (fun index => (optionalEntries element.entries).map (fun entry => (.index index :: entry.1, entry.2)))
        indexPerms
      exact (flat.append_right [([], .owned)]).trans (List.perm_append_comm (l₁ := (List.range capacity).flatMap
        (fun index => (optionalEntries element.entries).map (fun entry => (.index index :: entry.1, entry.2))))
        (l₂ := [([], .owned)]))
termination_by sizeOf layout
decreasing_by
  all_goals simp_wf
  all_goals try omega
  have pairBound := List.sizeOf_lt_of_mem (by assumption : field ∈ fields)
  have componentBound : sizeOf field.2 < sizeOf field := by cases field; simp; omega
  omega


theorem layoutPlaces_mem {root : Root} {layout : Layout} {path : Path} :
    (⟨root, path⟩ ∈ layoutPlaces root layout) ↔
      path ∈ (layout.entries.map Prod.fst) := by
  constructor
  · intro member
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    exact List.mem_map.mpr ⟨entry, (cleanup_entry_membership layout entry).mp present,
      by cases same; rfl⟩
  · intro member
    obtain ⟨entry, declared, same⟩ := List.mem_map.mp member
    refine List.mem_map.mpr ⟨entry, (cleanup_entry_membership layout entry).mpr declared, ?_⟩
    simp [same]

theorem layoutPlaces_nodup {root : Root} {layout : Layout}
    (wellFormed : layout.WellFormed) : (layoutPlaces root layout).Nodup := by
  have mapped : ((layout.entries.map Prod.fst).map fun path =>
      (⟨root, path⟩ : Place)).Nodup :=
    List.Pairwise.map (fun path => (⟨root, path⟩ : Place))
      (fun first second different same => different (congrArg Place.path same)) wellFormed
  have perm : (((layout.cleanupEntries.map Prod.fst).map fun path =>
      (⟨root, path⟩ : Place))).Perm
      (((layout.entries.map Prod.fst).map fun path =>
        (⟨root, path⟩ : Place))) :=
    (cleanupEntries_perm layout).map Prod.fst |>.map (fun path => (⟨root, path⟩ : Place))
  have same : layoutPlaces root layout =
      ((layout.cleanupEntries.map Prod.fst).map fun path => (⟨root, path⟩ : Place)) := by
    simp [layoutPlaces, List.map_map]
  rw [same]
  exact mapped.perm perm.symm

structure ExactCleanupSchedule (root : Root) (layout : Layout) : Prop where
  nodup : (layoutPlaces root layout).Nodup
  complete : ∀ entry ∈ layout.entries, ⟨root, entry.1⟩ ∈ layoutPlaces root layout
  sound : ∀ place ∈ layoutPlaces root layout,
    ∃ entry ∈ layout.entries, place = ⟨root, entry.1⟩
  countOne : ∀ entry ∈ layout.entries, (layoutPlaces root layout).count ⟨root, entry.1⟩ = 1

theorem exactCleanupSchedule (root : Root) (layout : Layout)
    (wellFormed : layout.WellFormed) : ExactCleanupSchedule root layout where
  nodup := layoutPlaces_nodup wellFormed
  complete := fun entry member => by
    exact List.mem_map.mpr ⟨entry,
      (cleanup_entry_membership layout entry).mpr member, rfl⟩
  sound := fun place member => by
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    exact ⟨entry, (cleanup_entry_membership layout entry).mp present, same.symm⟩
  countOne := fun entry member => List.Nodup.count_of_mem
    (layoutPlaces_nodup (root := root) wellFormed)
    (List.mem_map.mpr ⟨entry, (cleanup_entry_membership layout entry).mpr member, rfl⟩)

/-- Every declared place occurs exactly once in the generated cleanup order. -/
theorem layoutPlaces_count {root : Root} {layout : Layout}
    (wellFormed : layout.WellFormed) {entry : Path × Shape}
    (member : entry ∈ layout.entries) :
    (layoutPlaces root layout).count ⟨root, entry.1⟩ = 1 :=
  List.Nodup.count_of_mem (layoutPlaces_nodup (root := root) wellFormed)
    ((exactCleanupSchedule root layout wellFormed).complete entry member)

theorem aggregate_cleanup_exact (context : Context) (root : Root) (layout : Layout)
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
      ExactCleanupSchedule root layout ∧
      (∀ entry ∈ layout.entries, (layoutPlaces root layout).count ⟨root, entry.1⟩ = 1) := by
  obtain ⟨final, executed, finalRelated, finalCap, cleared⟩ :=
    aggregate_drop_sound context root layout state runtime declared available loans related
      capabilities
  have known : ∀ place ∈ layoutPlaces root layout, ∃ shape, context place = some shape := by
    intro place member
    obtain ⟨entry, present, same⟩ := List.mem_map.mp member
    subst place
    exact ⟨entry.2, declared entry.1 entry.2 ((cleanup_entry_membership layout entry).mp present)⟩
  have accepted := cleanup_accepted context (layoutPlaces root layout) state known
    (root_no_loans_covers_layout state root layout loans)
  have finalViews := accepted_view_safe accepted views
  have finalAliases := accepted_alias_safety accepted aliases
  refine ⟨final, executed,
    ownership_guarantees finalRelated finalCap finalViews finalAliases,
    ⟨finalCap, finalViews⟩,
    aggregate_cleanup_initialized state root layout, cleared, ?_, ?_⟩
  · intro entry member
    exact cleared ⟨root, entry.1⟩
      (List.mem_map.mpr ⟨entry, (cleanup_entry_membership layout entry).mpr member, rfl⟩)
  · exact ⟨exactCleanupSchedule root layout wellFormed,
      fun entry member => layoutPlaces_count wellFormed member⟩

end Cyna.Theory
