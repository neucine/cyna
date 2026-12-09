import CynaOwnershipKernel.Theory.Safety
import CynaOwnershipKernel.Theory.Aliases
import CynaOwnershipKernel.Theory.Projection
import CynaOwnershipKernel.Theory.Witness
import CynaOwnershipKernel.Theory.Guarantees
import CynaOwnershipKernel.Theory.StructuredSafety
import CynaOwnershipKernel.Theory.CleanupExactness
import CynaOwnershipKernel.Theory.Ordering
import CynaOwnershipKernel.Theory.Examples
import CynaOwnershipKernel.Theory.IntermediateValidity

/-!
# Cyna ownership core theory

This module is the checked entry point for the independent ownership theory.
It covers the core syntax, concrete runtime, static acceptance rules, the
static/runtime relation, single-step and whole-execution preservation, control
flow, capability narrowing, aggregate cleanup with an exact one-time postorder
schedule, whole-region transport and optional-region take, nested
initialization and construction, projected reads, and live-view and alias
validity.

Compilation of this module is evidence that the proofs check. It is not a
compiler-conformance statement.
-/
