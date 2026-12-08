# Ownership core proof

This Lean project checks the core ownership rules described in
[the public proof summary](../../docs/OWNERSHIP_PROOF.md). It models the rules
and a separate runtime. It does not check the compiler.

Install [Lean through elan](https://lean-lang.org/install/), then run from this
directory:

```sh
lake build
```

`lean-toolchain` pins Lean 4.36.0. The checked entry point is
`CynaOwnershipKernel.lean`, which imports `Theory.All` and its dependencies.
The earlier experiments and detailed proof record remain in daydream.
