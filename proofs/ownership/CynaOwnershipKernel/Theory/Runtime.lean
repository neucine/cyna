import CynaOwnershipKernel.Places

namespace Cyna.Theory

open Classical

noncomputable section

inductive Shape where
  | owned
  | optional
deriving DecidableEq

inductive Access where
  | readOnly
  | writable
deriving DecidableEq

def Narrows (source destination : Access) : Prop := destination = .readOnly ∨ source = .writable

structure Context where
  shapes : Place → Option Shape
  access : Place → Access

instance : CoeFun Context (fun _ => Place → Option Shape) := ⟨Context.shapes⟩

def ownedContext : Context := ⟨fun _ => some .owned, fun _ => .writable⟩
abbrev AliasId := Nat
abbrev Allocation := Nat

inductive Slot where
  | unavailable
  | empty
  | full (allocation : Allocation)
deriving DecidableEq

structure Runtime where
  slots : Place → Slot
  cells : Allocation → Option Nat
  aliases : AliasId → Option Allocation
  aliasPlaces : AliasId → Option Place
  views : AliasId → Option Place
  next : Allocation

inductive Instruction where
  | allocate (destination : Place) (payload : Nat)
  | empty (destination : Place)
  | fill (destination : Place) (payload : Nat)
  | move (destination source : Place)
  | componentMove (destination source : Place)
  | take (destination source : Place)
  | drop (source : Place)
  | cleanupComponent (source : Place)
  | borrow (identity : AliasId) (source : Place) (access : Access)
  | reborrow (destination source : AliasId) (access : Access)
  | write (identity : AliasId) (payload : Nat)
  | retire (identity : AliasId)
  | read (identity : AliasId)
  | view (identity : AliasId) (source : Place)
  | readView (identity : AliasId)
  | retireView (identity : AliasId)
  | readPlace (source : Place)
  | writePlace (source : Place) (payload : Nat)

inductive Fault where
  | unavailable
  | dangling
  | invalidTake
deriving DecidableEq

def put (runtime : Runtime) (place : Place) (value : Slot) : Runtime :=
  { runtime with slots := fun other => if other = place then value else runtime.slots other }

def setAlias (runtime : Runtime) (identity : AliasId) (allocation : Option Allocation) : Runtime :=
  { runtime with aliases := fun other => if other = identity then allocation else runtime.aliases other }

def setRuntimeAliasPlace (runtime : Runtime) (identity : AliasId) (place : Option Place) : Runtime :=
  { runtime with aliasPlaces := fun other =>
    if other = identity then place else runtime.aliasPlaces other }

def setRuntimeView (runtime : Runtime) (identity : AliasId) (place : Option Place) : Runtime :=
  { runtime with views := fun other => if other = identity then place else runtime.views other }

def setRuntimeCarrier (runtime : Runtime) (identity : AliasId) (place : Place)
    (allocation : Allocation) : Runtime :=
  setRuntimeAliasPlace (setAlias runtime identity (some allocation)) identity (some place)

def retireRuntimeCarrier (runtime : Runtime) (identity : AliasId) : Runtime :=
  setRuntimeAliasPlace (setAlias runtime identity none) identity none

/-- A storage mutation invalidates every live view of an overlapping place. -/
def invalidate (runtime : Runtime) (place : Place) : Runtime :=
  { runtime with views := fun identity =>
    match runtime.views identity with
    | none => none
    | some source => if Overlaps place source then none else some source }

def writeCell (runtime : Runtime) (allocation : Allocation) (payload : Nat) : Runtime :=
  { runtime with cells := fun other =>
    if other = allocation then some payload else runtime.cells other }

def step (context : Context) (instruction : Instruction) (runtime : Runtime) : Except Fault Runtime :=
  match instruction with
  | .allocate destination payload =>
      .ok (invalidate (put { runtime with
        cells := fun allocation => if allocation = runtime.next then some payload else runtime.cells allocation
        next := runtime.next + 1 } destination (.full runtime.next)) destination)
  | .empty destination => .ok (invalidate (put runtime destination .empty) destination)
  | .fill destination payload =>
      .ok (invalidate (put { runtime with
        cells := fun allocation => if allocation = runtime.next then some payload else runtime.cells allocation
        next := runtime.next + 1 } destination (.full runtime.next)) destination)
  | .move destination source =>
      match runtime.slots source with
      | .unavailable => .error .unavailable
      | value => .ok (invalidate (invalidate
          (put (put runtime source .unavailable) destination value) source) destination)
  | .componentMove destination source =>
      .ok (invalidate (invalidate
        (put (put runtime source .unavailable) destination (runtime.slots source)) source) destination)
  | .take destination source =>
      if context source = some .optional then
        match runtime.slots source with
        | .unavailable => .error .unavailable
        | value => .ok (invalidate (invalidate
            (put (put runtime source .empty) destination value) source) destination)
      else .error .invalidTake
  | .drop source =>
      match runtime.slots source with
      | .unavailable => .error .unavailable
      | .empty => .ok (put runtime source .unavailable)
      | .full allocation =>
          .ok (invalidate (put { runtime with cells := fun other =>
            if other = allocation then none else runtime.cells other } source .unavailable) source)
  | .cleanupComponent source =>
      match runtime.slots source with
      | .full allocation =>
          .ok (invalidate (put { runtime with cells := fun other =>
            if other = allocation then none else runtime.cells other } source .unavailable) source)
      | _ => .ok (invalidate (put runtime source .unavailable) source)
  | .borrow identity source _ =>
      match runtime.slots source with
      | .full allocation => .ok (setRuntimeCarrier runtime identity source allocation)
      | _ => .error .unavailable
  | .reborrow destination source _ =>
      match runtime.aliases source, runtime.aliasPlaces source with
      | none, _ => .error .unavailable
      | some _, none => .error .unavailable
      | some allocation, some place => .ok (setRuntimeCarrier runtime destination place allocation)
  | .write identity payload =>
      match runtime.aliases identity, runtime.aliasPlaces identity with
      | none, _ => .error .unavailable
      | some _, none => .error .unavailable
      | some allocation, some place => match runtime.cells allocation with
          | none => .error .dangling
          | some _ => .ok (invalidate (writeCell runtime allocation payload) place)
  | .retire identity => .ok (retireRuntimeCarrier runtime identity)
  | .read identity =>
      match runtime.aliases identity with
      | none => .error .unavailable
      | some allocation =>
          match runtime.cells allocation with
          | none => .error .dangling
          | some _ => .ok runtime
  | .view identity source =>
      match runtime.slots source with
      | .full _ => .ok (setRuntimeView runtime identity (some source))
      | _ => .error .unavailable
  | .readView identity =>
      match runtime.views identity with
      | none => .error .unavailable
      | some source => match runtime.slots source with
          | .full allocation => match runtime.cells allocation with
              | none => .error .dangling
              | some _ => .ok runtime
          | _ => .error .dangling
  | .retireView identity => .ok (setRuntimeView runtime identity none)
  | .readPlace source =>
      match runtime.slots source with
      | .full allocation => match runtime.cells allocation with
          | none => .error .dangling
          | some _ => .ok runtime
      | _ => .error .unavailable
  | .writePlace source payload =>
      match runtime.slots source with
      | .full allocation => match runtime.cells allocation with
          | none => .error .dangling
          | some _ => .ok (invalidate (writeCell runtime allocation payload) source)
      | _ => .error .unavailable

def run (context : Context) : List Instruction → Runtime → Except Fault Runtime
  | [], runtime => .ok runtime
  | instruction :: rest, runtime =>
      match step context instruction runtime with
      | .error fault => .error fault
      | .ok next => run context rest next

def emptyRuntime : Runtime :=
  { slots := fun _ => .unavailable, cells := fun _ => none,
    aliases := fun _ => none, aliasPlaces := fun _ => none,
    views := fun _ => none, next := 0 }

example : step ownedContext (.drop ⟨0, []⟩) emptyRuntime = .error .unavailable := by rfl

end

end Cyna.Theory
