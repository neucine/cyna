# Cyna 0.6.1 release notes

Cyna 0.6.1 fixes native C callbacks that receive struct values on targets where
the C ABI passes a struct in a different LLVM shape than Cyna uses internally.
Affected callback adapters could fail to compile with a type mismatch in the
generated LLVM IR. The fix covers generated C callback adapters, including
two-word struct arguments on AArch64 Darwin.

No source changes are needed for Cyna programs. Rebuild affected native
programs with Cyna 0.6.1.

See [0.6.0 release notes](release-0.6.0.md) for the previous release.
