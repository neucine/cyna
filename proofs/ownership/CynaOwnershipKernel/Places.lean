import CynaOwnershipKernel.Basic

namespace Cyna

def prefixCheck : Path → Path → Bool
  | [], _ => true
  | _ :: _, [] => false
  | first :: rest, other :: remaining => first == other && prefixCheck rest remaining

theorem prefixCheck_complete {first second : Path} (evidence : Prefix first second) :
    prefixCheck first second = true := by
  induction evidence with
  | nil => rfl
  | cons step evidence hypothesis => simpa [prefixCheck] using hypothesis

def overlapCheck (first second : Place) : Bool :=
  first.root == second.root &&
    (prefixCheck first.path second.path || prefixCheck second.path first.path)

theorem overlapCheck_complete {first second : Place} (overlap : Overlaps first second) :
    overlapCheck first second = true := by
  rcases overlap with ⟨roots, forward | backward⟩
  · simp [overlapCheck, roots, prefixCheck_complete forward]
  · simp [overlapCheck, roots, prefixCheck_complete backward]

end Cyna
