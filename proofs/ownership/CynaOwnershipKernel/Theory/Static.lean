import CynaOwnershipKernel.Theory.Runtime

namespace Cyna.Theory

inductive Status where
  | unavailable
  | empty
  | full
deriving DecidableEq

structure Static where
  slots : Place → Status
  aliases : AliasId → Option Place
  aliasPlaces : AliasId → Option Place := fun _ => none
  views : AliasId → Option Place := fun _ => none
  access : AliasId → Access := fun _ => .readOnly

def setStatus (state : Static) (place : Place) (status : Status) : Static :=
  { state with slots := fun other => if other = place then status else state.slots other }

def setSource (state : Static) (identity : AliasId) (source : Option Place) : Static :=
  { state with aliases := fun other => if other = identity then source else state.aliases other }

def setAliasPlace (state : Static) (identity : AliasId) (place : Option Place) : Static :=
  { state with aliasPlaces := fun other =>
    if other = identity then place else state.aliasPlaces other }

def setCarrier (state : Static) (identity : AliasId) (source : Place) (access : Access) : Static :=
  { setAliasPlace (setSource state identity (some source)) identity (some source) with
    access := fun other => if other = identity then access else state.access other }

abbrev setBorrow (state : Static) (identity : AliasId) (source : Place) (access : Access) : Static :=
  setCarrier state identity source access

def retireCarrier (state : Static) (identity : AliasId) : Static :=
  setAliasPlace (setSource state identity none) identity none

def setView (state : Static) (identity : AliasId) (source : Place) : Static :=
  { state with views := fun other => if other = identity then some source else state.views other }

def retireView (state : Static) (identity : AliasId) : Static :=
  { state with views := fun other => if other = identity then none else state.views other }

def NoLoans (state : Static) (place : Place) : Prop :=
  (∀ identity source, state.aliases identity = some source → ¬ Overlaps place source) ∧
  (∀ identity source, state.views identity = some source → ¬ Overlaps place source)

/-- A write through an alias carrier may keep aliases live, including the
carrier itself and overlapping aliases, but it must not invalidate a view.
Views observe storage, so an alias-carrier write only needs to exclude
overlapping views. -/
def NoViews (state : Static) (place : Place) : Prop :=
  ∀ identity source, state.views identity = some source → ¬ Overlaps place source


/-- `Leaf` says the context declares no deeper projection below the place. -/
def Leaf (context : Context) (place : Place) : Prop :=
  ∀ path, path ≠ [] → context ⟨place.root, place.path ++ path⟩ = none

inductive Typed (context : Context) : Static → Instruction → Static → Prop where
  | allocate {state destination payload shape} : context destination = some shape →
      state.slots destination = .unavailable → NoLoans state destination →
      Typed context state (.allocate destination payload) (setStatus state destination .full)
  | empty {state destination} : context destination = some .optional →
      state.slots destination = .unavailable → NoLoans state destination →
      Typed context state (.empty destination) (setStatus state destination .empty)
  | fill {state destination payload} : context destination = some .optional →
      state.slots destination = .unavailable ∨ state.slots destination = .empty →
      NoLoans state destination →
      Typed context state (.fill destination payload) (setStatus state destination .full)
  | move {state destination source shape} : context source = some shape → context destination = some shape →
      source.path = [] → Leaf context source → state.slots source ≠ .unavailable →
      state.slots destination = .unavailable → source ≠ destination →
      NoLoans state source → NoLoans state destination →
      Typed context state (.move destination source)
        (setStatus (setStatus state source .unavailable) destination (state.slots source))
  | take {state destination source} : context source = some .optional → context destination = some .optional →
      Leaf context source → state.slots source ≠ .unavailable →
      state.slots destination = .unavailable → source ≠ destination →
      NoLoans state source → NoLoans state destination →
      context.access source = .writable →
      Typed context state (.take destination source)
        (setStatus (setStatus state source .empty) destination (state.slots source))
  | componentMove {state destination source shape} : context source = some shape → context destination = some shape →
      state.slots destination = .unavailable → source ≠ destination →
      NoLoans state source → NoLoans state destination →
      Typed context state (.componentMove destination source)
        (setStatus (setStatus state source .unavailable) destination (state.slots source))
  | drop {state source shape} : context source = some shape → Leaf context source →
      state.slots source ≠ .unavailable →
      NoLoans state source → Typed context state (.drop source) (setStatus state source .unavailable)
  | borrow {state source identity shape access} : context source = some shape → state.slots source = .full →
      state.aliases identity = none → state.aliasPlaces identity = none →
      state.views identity = none →
      Narrows (context.access source) access →
      Typed context state (.borrow identity source access) (setCarrier state identity source access)
  | cleanupComponent {state source shape} : context source = some shape → NoLoans state source →
      Typed context state (.cleanupComponent source) (setStatus state source .unavailable)
  | reborrow {state source destination place access} : state.aliases source = some place →
      state.aliases destination = none → state.aliasPlaces destination = none →
      state.views destination = none →
      Narrows (state.access source) access →
      Typed context state (.reborrow destination source access)
        (setCarrier state destination place access)
  | write {state identity source payload} : state.aliases identity = some source →
      state.access identity = .writable → NoViews state source →
      Typed context state (.write identity payload) state
  | retire {state identity source} : state.aliases identity = some source →
      Typed context state (.retire identity) (retireCarrier state identity)
  | read {state identity source} : state.aliases identity = some source →
      Typed context state (.read identity) state
  | view {state identity source shape} : state.views identity = none →
      state.aliases identity = none → context source = some shape → state.slots source = .full →
      Typed context state (.view identity source) (setView state identity source)
  | readView {state identity source} : state.views identity = some source →
      state.slots source = .full → Typed context state (.readView identity) state
  | retireView {state identity source} : state.views identity = some source →
      Typed context state (.retireView identity) (retireView state identity)
  | readPlace {state source shape} : context source = some shape →
      state.slots source = .full → Typed context state (.readPlace source) state
  | writePlace {state source payload shape} : context source = some shape →
      context.access source = .writable → state.slots source = .full →
      NoLoans state source → Typed context state (.writePlace source payload) state

inductive Accepted (context : Context) : Static → List Instruction → Static → Prop where
  | done (state) : Accepted context state [] state
  | cons {before middle after instruction rest} : Typed context before instruction middle →
      Accepted context middle rest after → Accepted context before (instruction :: rest) after

def emptyStatic : Static :=
  { slots := fun _ => .unavailable, aliases := fun _ => none,
    aliasPlaces := fun _ => none, views := fun _ => none }

end Cyna.Theory
