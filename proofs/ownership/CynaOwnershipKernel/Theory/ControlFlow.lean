import CynaOwnershipKernel.Theory.Soundness

namespace Cyna.Theory

noncomputable section

inductive Flow where
  | skip
  | atom (instruction : Instruction)
  | sequence (first second : Flow)
  | branch (identity : AliasId) (yes no : Flow)
  | loop (identity : AliasId) (body : Flow)

def guard (runtime : Runtime) (identity : AliasId) : Except Fault Bool :=
  match runtime.aliases identity with
  | none => .error .unavailable
  | some allocation => match runtime.cells allocation with
      | none => .error .dangling
      | some value => .ok (value != 0)

inductive Evaluation where
  | finished (runtime : Runtime)
  | fault (fault : Fault)
  | exhausted

def evaluate (context : Context) : Nat → Flow → Runtime → Evaluation
  | 0, _, _ => .exhausted
  | fuel + 1, flow, runtime => match flow with
    | .skip => .finished runtime
    | .atom instruction => match step context instruction runtime with
        | .ok next => .finished next
        | .error fault => .fault fault
    | .sequence first second => match evaluate context fuel first runtime with
        | .finished middle => evaluate context fuel second middle
        | outcome => outcome
    | .branch identity yes no => match guard runtime identity with
        | .error fault => .fault fault
        | .ok condition => evaluate context fuel (if condition then yes else no) runtime
    | .loop identity body => match guard runtime identity with
        | .error fault => .fault fault
        | .ok false => .finished runtime
        | .ok true => match evaluate context fuel body runtime with
            | .finished middle => evaluate context fuel (.loop identity body) middle
            | outcome => outcome

abbrev States := List Static

def Guarded (states : States) (identity : AliasId) : Prop :=
  ∀ state ∈ states, ∃ source, state.aliases identity = some source

inductive FlowTyped (context : Context) : States → Flow → States → Prop where
  | skip (states) : FlowTyped context states .skip states
  | atom {before after instruction} :
      (∀ state ∈ before, ∃ next ∈ after, Typed context state instruction next) →
      FlowTyped context before (.atom instruction) after
  | sequence {before middle after first second} :
      FlowTyped context before first middle → FlowTyped context middle second after →
      FlowTyped context before (.sequence first second) after
  | branch {before left right identity yes no} : Guarded before identity →
      FlowTyped context before yes left → FlowTyped context before no right →
      FlowTyped context before (.branch identity yes no) (left ++ right)
  | loop {invariant identity body} : Guarded invariant identity →
      FlowTyped context invariant body invariant → FlowTyped context invariant (.loop identity body) invariant

def Represents (states : States) (runtime : Runtime) (property : Static → Prop := fun _ => True) : Prop :=
  ∃ state ∈ states, Related state runtime ∧ property state

def SafeResult (states : States) (outcome : Evaluation) (property : Static → Prop := fun _ => True) : Prop :=
  match outcome with
  | .finished runtime => Represents states runtime property
  | .fault _ => False
  | .exhausted => True

theorem guard_progress {property : Static → Prop} (states : States) (identity : AliasId) (runtime : Runtime)
    (guarded : Guarded states identity) (represented : Represents states runtime property) :
    ∃ condition, guard runtime identity = .ok condition := by
  obtain ⟨state, member, related, stateProperty⟩ := represented
  obtain ⟨source, active⟩ := guarded state member
  have described := related.aliases identity
  rw [active] at described
  obtain ⟨allocation, slot, carrier⟩ := described
  obtain ⟨value, cell⟩ := related.live source allocation slot
  exact ⟨value != 0, by simp [guard, carrier, cell]⟩

theorem represents_append_left {property : Static → Prop} (left right : States) (runtime : Runtime)
    (represented : Represents left runtime property) : Represents (left ++ right) runtime property := by
  obtain ⟨state, member, related⟩ := represented
  exact ⟨state, List.mem_append_left right member, related⟩

theorem represents_append_right {property : Static → Prop} (left right : States) (runtime : Runtime)
    (represented : Represents right runtime property) : Represents (left ++ right) runtime property := by
  obtain ⟨state, member, related⟩ := represented
  exact ⟨state, List.mem_append_right left member, related⟩

theorem control_flow_invariant (context : Context) (property : Static → Prop)
    (preserved : ∀ {before after instruction}, Typed context before instruction after → property before → property after)
    (fuel : Nat) (flow : Flow)
    (before after : States) (typed : FlowTyped context before flow after)
    (runtime : Runtime) (represented : Represents before runtime property) :
    SafeResult after (evaluate context fuel flow runtime) property := by
  induction fuel generalizing flow before after runtime with
  | zero => trivial
  | succ fuel hypothesis =>
      cases typed with
      | skip => exact represented
      | atom checked =>
          obtain ⟨state, member, related, stateProperty⟩ := represented
          obtain ⟨next, nextMember, accepted⟩ := checked state member
          obtain ⟨result, stepped, resultRelated⟩ := step_sound accepted runtime related
          simpa [evaluate, stepped, SafeResult] using
            (show Represents _ result property from ⟨next, nextMember, resultRelated, preserved accepted stateProperty⟩)
      | @sequence beforeStates middle afterStates first second firstTyped secondTyped =>
          have firstSafe := hypothesis _ _ _ firstTyped runtime represented
          cases firstResult : evaluate context fuel first runtime with
          | exhausted => simp [evaluate, firstResult, SafeResult]
          | fault fault => simp [firstResult, SafeResult] at firstSafe
          | finished middle =>
              simp only [firstResult, SafeResult] at firstSafe
              simpa [evaluate, firstResult] using hypothesis _ _ _ secondTyped middle firstSafe
      | @branch beforeStates left right identity yes no guarded yesTyped noTyped =>
          obtain ⟨condition, tested⟩ := guard_progress _ _ runtime guarded represented
          cases condition with
          | false =>
              have safe := hypothesis _ _ _ noTyped runtime represented
              cases result : evaluate context fuel no runtime with
              | exhausted => simp [evaluate, tested, result, SafeResult]
              | fault fault => simp [result, SafeResult] at safe
              | finished final =>
                  simp only [result, SafeResult] at safe
                  simpa [evaluate, tested, result, SafeResult] using represents_append_right _ _ final safe
          | true =>
              have safe := hypothesis _ _ _ yesTyped runtime represented
              cases result : evaluate context fuel yes runtime with
              | exhausted => simp [evaluate, tested, result, SafeResult]
              | fault fault => simp [result, SafeResult] at safe
              | finished final =>
                  simp only [result, SafeResult] at safe
                  simpa [evaluate, tested, result, SafeResult] using represents_append_left _ _ final safe
      | @loop invariant identity body guarded bodyTyped =>
          obtain ⟨condition, tested⟩ := guard_progress _ _ runtime guarded represented
          cases condition with
          | false => simpa [evaluate, tested, SafeResult] using represented
          | true =>
              have safe := hypothesis _ _ _ bodyTyped runtime represented
              cases result : evaluate context fuel body runtime with
              | exhausted => simp [evaluate, tested, result, SafeResult]
              | fault fault => simp [result, SafeResult] at safe
              | finished middle =>
                  simp only [result, SafeResult] at safe
                  simpa [evaluate, tested, result] using
                    hypothesis _ _ _ (.loop guarded bodyTyped) middle safe

theorem control_flow_sound (context : Context) (fuel : Nat) (flow : Flow)
    (before after : States) (typed : FlowTyped context before flow after)
    (runtime : Runtime) (represented : Represents before runtime) :
    SafeResult after (evaluate context fuel flow runtime) :=
  control_flow_invariant context (fun _ => True) (by intros; trivial) fuel flow before after typed runtime represented

theorem disjunctive_join (left right : States) (runtime : Runtime) :
    Represents (left ++ right) runtime ↔ Represents left runtime ∨ Represents right runtime := by
  constructor
  · rintro ⟨state, member, related⟩
    rcases List.mem_append.mp member with leftMember | rightMember
    · exact Or.inl ⟨state, leftMember, related⟩
    · exact Or.inr ⟨state, rightMember, related⟩
  · intro represented
    exact represented.elim (represents_append_left left right runtime)
      (represents_append_right left right runtime)

theorem closed_control_flow_sound {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) :
    SafeResult after (evaluate context fuel flow emptyRuntime) :=
  control_flow_sound context fuel flow [emptyStatic] after typed emptyRuntime
    ⟨emptyStatic, by simp, empty_related, trivial⟩

theorem closed_control_flow_no_fault {context : Context} {flow : Flow} {after : States}
    (typed : FlowTyped context [emptyStatic] flow after) (fuel : Nat) (fault : Fault) :
    evaluate context fuel flow emptyRuntime ≠ .fault fault := by
  intro failed
  have safe := closed_control_flow_sound typed fuel
  simp [failed, SafeResult] at safe

end

end Cyna.Theory
