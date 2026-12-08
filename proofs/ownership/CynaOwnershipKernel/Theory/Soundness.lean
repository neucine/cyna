import CynaOwnershipKernel.Theory.Preservation

namespace Cyna.Theory

theorem step_sound {context : Context} {before after : Static} {instruction : Instruction}
    (typed : Typed context before instruction after) (runtime : Runtime)
    (related : Related before runtime) :
    ∃ next, step context instruction runtime = .ok next ∧ Related after next := by
  cases typed with
  | allocate shape vacant loans =>
      exact ⟨_, rfl, allocation_related _ _ related _ _ vacant loans⟩
  | empty shape vacant loans =>
      exact ⟨_, rfl, invalidate_related (empty_related_update _ _ related _ vacant loans)
        _ loans⟩
  | fill shape vacant loans =>
      exact ⟨_, rfl, allocation_related_empty _ _ related _ _ vacant loans⟩
  | @move destination source shape sourceShape destinationShape root leaf available vacant distinct sourceLoans destinationLoans =>
      have notUnavailable : runtime.slots source ≠ .unavailable := by
        intro impossible
        have described := related.slots source
        simp [impossible, status] at described
        exact available described.symm
      refine ⟨invalidate (invalidate
        (transport runtime source destination .unavailable) source) destination, ?_, ?_⟩
      · cases value : runtime.slots source <;> simp_all [step, transport]
      · exact invalidate_related
          (invalidate_related
            (transport_related before runtime related source destination .unavailable
              (by intro other; simp) distinct vacant sourceLoans destinationLoans)
            source sourceLoans)
          destination destinationLoans
  | @take destination source sourceShape destinationShape leaf available vacant distinct sourceLoans destinationLoans writable =>
      have notUnavailable : runtime.slots source ≠ .unavailable := by
        intro impossible
        have described := related.slots source
        simp [impossible, status] at described
        exact available described.symm
      refine ⟨invalidate (invalidate
        (transport runtime source destination .empty) source) destination, ?_, ?_⟩
      · cases value : runtime.slots source <;> simp_all [step, transport]
      · exact invalidate_related
          (invalidate_related
            (transport_related before runtime related source destination .empty
              (by intro other; simp) distinct vacant sourceLoans destinationLoans)
            source sourceLoans)
          destination destinationLoans
  | componentMove sourceShape destinationShape vacant distinct sourceLoans destinationLoans =>
      exact ⟨_, rfl,
        invalidate_related
          (invalidate_related
            (transport_related _ _ related _ _ .unavailable (by intro other; simp)
              distinct vacant sourceLoans destinationLoans)
            _ sourceLoans)
          _ destinationLoans⟩
  | @drop source shape sourceShape leaf available loans =>
      cases value : runtime.slots source with
      | unavailable =>
          have described := related.slots source
          simp [value, status] at described
          exact False.elim (available described.symm)
      | empty =>
          exact ⟨_, by simp [step, value],
            clear_nonfull_related _ _ related _ (by intro other; simp [value]) loans⟩
      | full allocation =>
          exact ⟨_, by simp [step, value, releaseRuntime], released_related _ _ related _ _ value loans⟩
  | borrow shape full fresh permission =>
      obtain ⟨allocation, slot⟩ := runtime_full related _ full
      exact ⟨_, by simp [step, slot], borrow_cap_related _ _ related _ _ allocation _ slot⟩
  | @cleanupComponent source shape sourceShape loans =>
      cases value : runtime.slots source with
      | unavailable =>
          exact ⟨_, by simp [step, value],
            cleared_related _ _ related _ (by intro other; simp [value]) loans⟩
      | empty =>
          exact ⟨_, by simp [step, value],
            cleared_related _ _ related _ (by intro other; simp [value]) loans⟩
      | full allocation =>
          exact ⟨_, by simp [step, value, releaseRuntime], released_related _ _ related _ _ value loans⟩
  | @reborrow source destination place access active fresh permission =>
      have described := related.aliases source
      rw [active] at described
      obtain ⟨allocation, slot, carrier⟩ := described
      have recorded := related.aliasPlaces source
      rw [active] at recorded
      exact ⟨_, by simp [step, carrier, recorded],
        borrow_cap_related _ _ related destination place allocation access slot⟩
  | @write identity source payload active writable loans =>
      have described := related.aliases identity
      rw [active] at described
      obtain ⟨allocation, slot, carrier⟩ := described
      obtain ⟨previous, cell⟩ := related.live source allocation slot
      have recorded := related.aliasPlaces identity
      rw [active] at recorded
      exact ⟨_, by simp [step, carrier, recorded, cell, writeRuntime],
        write_related_views (state := before) (runtime := runtime) related allocation payload previous source cell loans⟩
  | retire active => exact ⟨_, rfl, retire_related _ _ related _⟩
  | read active => exact ⟨runtime, alias_read_progress _ _ _ _ _ related active, related⟩
  | view fresh carrier shape full =>
      obtain ⟨allocation, slot⟩ := runtime_full related ‹Place› full
      exact ⟨_, by simp [step, slot], view_related _ _ related _ _ fresh⟩
  | @readView identity source view full =>
      obtain ⟨allocation, slot⟩ := runtime_full related source full
      obtain ⟨payload, cell⟩ := related.live source allocation slot
      have recorded := related.views identity
      rw [view] at recorded
      exact ⟨runtime, by simp [step, recorded, slot, cell], related⟩
  | retireView view =>
      exact ⟨_, by simp [step], retire_view_related _ _ related _⟩
  | @readPlace source shape witness full =>
      obtain ⟨allocation, slot⟩ := runtime_full related source full
      obtain ⟨payload, cell⟩ := related.live source allocation slot
      exact ⟨runtime, by simp [step, slot, cell], related⟩
  | @writePlace source payload shape writable witness full loans =>
      obtain ⟨allocation, slot⟩ := runtime_full related source full
      obtain ⟨previous, cell⟩ := related.live source allocation slot
      exact ⟨_, by simp [step, slot, cell, writeCell, writeRuntime],
        write_related (state := before) (runtime := runtime) related allocation payload previous source cell loans⟩

theorem accepted_sound {context : Context} {before after : Static} {instructions : List Instruction}
    (accepted : Accepted context before instructions after) (runtime : Runtime)
    (related : Related before runtime) :
    ∃ final, run context instructions runtime = .ok final ∧ Related after final := by
  induction accepted generalizing runtime with
  | done => exact ⟨runtime, rfl, related⟩
  | cons typed remainder hypothesis =>
      obtain ⟨middle, stepped, preserved⟩ := step_sound typed runtime related
      obtain ⟨final, executed, finalRelated⟩ := hypothesis middle preserved
      exact ⟨final, by simp [run, stepped, executed], finalRelated⟩

theorem accepted_prefix {context : Context} {before after : Static} {instructions : List Instruction}
    (accepted : Accepted context before instructions after) (count : Nat) :
    ∃ middle, Accepted context before (instructions.take count) middle := by
  induction accepted generalizing count with
  | done => exact ⟨_, by simpa using Accepted.done (context := context) _⟩
  | cons typed remainder hypothesis =>
      cases count with
      | zero => exact ⟨_, .done _⟩
      | succ count =>
          obtain ⟨middle, prefixAccepted⟩ := hypothesis count
          exact ⟨middle, .cons typed prefixAccepted⟩

theorem accepted_append {context : Context} {before middle after : Static}
    {first second : List Instruction}
    (firstAccepted : Accepted context before first middle)
    (secondAccepted : Accepted context middle second after) :
    Accepted context before (first ++ second) after := by
  induction firstAccepted generalizing after with
  | done => exact secondAccepted
  | cons typed rest hypothesis =>
      exact .cons typed (hypothesis secondAccepted)

theorem closed_atomic_soundness {context : Context} {after : Static} {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) :
    ∃ final, run context instructions emptyRuntime = .ok final ∧ Related after final :=
  accepted_sound accepted emptyRuntime empty_related

theorem closed_atomic_prefix_safety {context : Context} {after : Static} {instructions : List Instruction}
    (accepted : Accepted context emptyStatic instructions after) (count : Nat) :
    ∃ state runtime, run context (instructions.take count) emptyRuntime = .ok runtime ∧ Related state runtime := by
  obtain ⟨state, prefixAccepted⟩ := accepted_prefix accepted count
  obtain ⟨runtime, executed, related⟩ := closed_atomic_soundness prefixAccepted
  exact ⟨state, runtime, executed, related⟩

example : step ownedContext (.allocate ⟨0, []⟩ 42) emptyRuntime =
    .ok (invalidate (allocateRuntime emptyRuntime ⟨0, []⟩ 42) ⟨0, []⟩) := by
  rfl

end Cyna.Theory
