# Crisp Testing Guide

## How to Run Tests


### E2E Spec Tests Only
```bash
# Runs E2E tests + co-located unit tests up to ci-stop.txt
sbcl --script tests/run-specs.lisp --log-level=off
```

#### Specs can be run individually
```bash
sbcl --script tests/run-specs.lisp  --filter=<spec-name>
```

#### Running Adversarial Tests
```bash
# Runs the adversarial test suite instead of the TDD spine
sbcl --script tests/run-specs.lisp --adversarial
```

#### Flags for run-specs.lisp

- `--filter=<spec-name>`
- `--keep-work`
- `--log-level=off`
- `--single-pass`
- `--debug`
- `--only-unit-tests`
- `--use-binary`
- `--differentiate`
- `--hoist-kernel=source` -- put every L0 hoist spec that RUNS its launcher through the compile API (see Compile API Tests)

The file `tests/ci-stop.txt` controls "how far" the spec runner goes. It lists the last directory (inclusive) to test.  Everything "after" is assumed to be future TDD planning.

### Infrastructure Unit Tests Only
```bash
# Traditional unit tests in tests/*.lisp
sbcl --script tests/run-ci.lisp --log-level=off
```


### Note About Logging: off recommended
The logging is EXTENSIVE.  It is highly recommended to use `--log-level=off` except when running individual spec tests.

### Single Test File
```bash
# E2E spec test
.\bin\crisp-compile.exe tests/spec/001-def-function/01-return_7.crisp --log-level=off 
# or
sbcl --script tests/run-specs.lisp  --filter=01-return_7
```

Running the compiler alone is very useful for debugging. But the spec runner can perform
additional validation like 
- verifying the LLVM-IR using llc.exe
- running a "validator" if a spec test requests one
- following test directives (like `;; TEST-WITH[--metadata]` or `;; TEST-HOIST[L0]`)


### Hoisting and Intermediate Files

Now that we have hoisting support, some of the spect tests generate a lot of intermediate files. .metacrisp, .cpp, .spv, .ll, .ptx and even .exe files.  The spec runner will clean these up after any successful test.  Failed tests leave their intermediate files behind.

If you WANT the intermediate files, use the `--keep-work` flag.

### Compile API Tests (Endeavour 190)

The compile API (`c-api/include/crisp.h`) is tested three ways.  All need the compiler built first;
`build/build.lisp` also builds the C library (`bin/crisp.dll` / `bin/libcrisp.so`) whenever a C
compiler (`$CC`, `gcc` or `clang`) is on PATH.

```bash
# 1. The Lisp core behind the API (compile-sources, the server protocol): the co-located unit spec
#    tests/spec/190-compile-api/compile-sources.unit.lisp, which runs with the spine's unit tests.
sbcl --script tests/run-specs.lisp --only-unit-tests

# 2. The C boundary, driven through ctypes (stdlib only, no GPU, ~6 s).  Also in run-all-tests.bat
#    and CI step 13.5.
python tests/api/test_crisp_api.py

# 3. On metal: every L0 hoist spec whose validator RUNS the launcher, with the launcher compiling
#    its kernel at run time through the API instead of loading the .spv -- same expectations.
#    Long (a full spine run); needs an Intel L0 GPU for the hoists to run at all.
sbcl --script tests/run-specs.lisp --skip-unit-tests --hoist-kernel=source
```

A single spec opts in with the directive `HOIST-KERNEL: source` (the `190-compile-api` metal specs
do: `--filter=190-compile-api` runs just those), or out of the pass with `HOIST-KERNEL: file`.  The
pass leaves alone specs whose L0 validator only inspects the generated `.cpp` text
(`validate-l0-strategy-content` and friends -- source mode rewrites argument indices to
`crisp_slot[N]`) and FFI specs (a launcher cannot embed a `.bc`).  A source-mode launcher prints `Kernel compiled at run time through the Crisp compile API`,
`Argument slots from the compile API: N of N` (every slot, scratch included, from the API), and
`Launch geometry from the compile API: groups X, local Y, scratch sizes checked: S` -- just before
the launch it feeds a launch object the values it actually passed and CHECKS the API's local size,
group counts and scratch byte sizes against its own; any `MISMATCH` fails the run.  (MMA specs
too: `validate-l0-mma-run`'s `--mma-test` re-hoist keeps source mode.)

On Windows a running launcher (or Python process) that has loaded `bin/crisp.dll` locks it, so a
rebuild during one of these runs can fail; rebuild after it ends.

### Code Coverage

You can generate a comprehensive code coverage report for the compiler using the master orchestrator script. This script natively executes all E2E and infrastructure unit tests to compile an aggregate view of which `src/` lines and branches have been exercised.

```bash
# This cleans the system, builds with instrumentation, runs tests, and strips instrumentation.
sbcl --non-interactive --script scripts/run-coverage.lisp
```

After completion, open `coverage-report/cover-index.html` in your browser. The report provides:
* **Expression Coverage**: % of Lisp forms evaluated.
* **Branch Coverage**: % of conditional branches (`if`, `cond`, `when`, etc.) taken.

Coverage is automatically run on CI, and the HTML output is published to [GitHub Pages](https://cperkinscperkins.github.io/crisp/coverage/).

### IMPORTANT NOTE
 The spec runner is nice because it validates the LLVM-iR using llc.exe and it will also run a "validator" if a spec test requests one (see below).
 BUT it probably should not be the first line tool for you when debugging.  Better results are had just invoking the compiler directly on a file.  So after a change  - build the compiler, then invoke it on some spec test (or some temporary .crisp if that suits you), and there is even a --log-level flag that can be used for the compiler.   Once THAT is working , then use the spec runner.

## Test System Architecture

### Hybrid Approach

Crisp uses a **hybrid test system** with two types of tests:

1. **Infrastructure Tests** (`tests/*.lisp`)
   - Cross-cutting concerns (build system, LLVM bindings, compiler infrastructure)
   - Traditional Parachute unit tests
   - Managed by `tests/all-tests.lisp` and `tests/run-ci.lisp`

2. **Feature Tests** (`tests/spec/**/*.crisp` and `tests/spec/**/*.unit.lisp`)
   - Feature-specific E2E and unit tests co-located with spec tests
   - Organized by feature dependency order (001-def-function, 002-type-conversion, etc.)
   - Managed by `tests/run-specs.lisp`

3. **Adversarial Tests** (`tests/adversarial/**/*.crisp`)
   - Complex tests that explore the full surface area and intersections of features
   - Managed by `tests/run-specs.lisp --adversarial`

### Test Discovery

#### E2E Tests
- **Pattern:** `tests/spec/**/*.crisp`
- **Stop Target:** Tests run up to directory specified in `tests/ci-stop.txt`

#### Unit Tests (Co-located)
- **Pattern:** `tests/spec/**/*.unit.lisp`
- **Naming:** `feature-name.unit.lisp`
- **Framework:** Parachute
- **Location:** Can appear in any spec directory

### The "Spine" System

The spec tree is organized in **dependency order** with numbered directories:

```
tests/spec/
  001-def-function/       # Functions first
    01-return_7.crisp
    signature-parsing.unit.lisp
  002-type-conversion/    # Then type conversions
  003-def-struct/         # Structs depend on types
  ...
  024-ptx/                # Latest features
```

**TDD Workflow:**
1. Add new feature tests to next numbered directory
2. Update `tests/ci-stop.txt` to point to previous directory
3. New tests fail (expected) but don't break CI
4. Implement feature until tests pass
5. Update `ci-stop.txt` to include new directory
6. CI now validates new feature

## Adversarial Testing

While the TDD spine tests in `tests/spec/` validate baseline functionality and prevent regressions, the **Adversarial Tests** in `tests/adversarial/` are designed to explore the full surface area and intersections of features. These tests are deliberately complex and are often where edge cases and novel bugs are discovered.

### Thematic Organization
Unlike the numbered directories of the TDD spine, adversarial tests are organized by "theme" or "stress point" (e.g., `nested-let-conversions`, `control-flow-gradients`). This prevents a combinatorial explosion and removes the artificial gating that the TDD spine requires.

### Running Adversarial Tests
```bash
# Runs the adversarial test suite instead of the TDD spine
sbcl --script tests/run-specs.lisp --adversarial
```

### Tracking Known Issues: `KNOWN-ISSUE` Directive

Because adversarial tests actively probe for bugs, they will inevitably uncover them. To track these bugs without breaking the CI build for otherwise healthy branches, we use a `KNOWN-ISSUE` expected-failure workflow:

1. **Log the Bug**: Document the failure in `tests/adversarial/issues.md` and assign it an ID (e.g., `ADV-001`).
2. **Tag the Test**: Add the `;; KNOWN-ISSUE[<scope>]: <ID>` directive to the top of the failing spec. 

**Scopes** are optional but highly recommended. They indicate *which phase* of the compiler pipeline the bug manifests in (e.g., `verify-autodiff`, `hoist`). 
```lisp
;; The bug only appears during on-metal AD checking
;; KNOWN-ISSUE[verify-autodiff]: ADV-001
```

**Runner Interception**:
- When the runner executes the test and it fails as expected, it intercepts the failure, reports `KNOWN-FAIL (ADV-001)` to the terminal, and **passes** the suite (keeping CI green).
- If the test is run in an environment where the bug's scope cannot run (e.g., `verify-autodiff` on a CI machine with no GPU), the test will pass its compile step, the runner will note that the scope was skipped, and it will gracefully succeed: `KNOWN-ISSUE ADV-001 hidden (scope verify-autodiff was skipped)`.
- If a developer fixes the bug and the test *unexpectedly passes* (and the target scope was actually run), the runner will shout `UNEXPECTED-PASS (ADV-001)` and **fail** the suite, forcing the developer to remove the directive and officially close the issue in `issues.md`!

## Writing Unit Tests in Spec Tree

### Template

```lisp
;; tests/spec/NNN-feature-name/feature-name.unit.lisp
(in-package :cl-user)

(defpackage :crisp.test.feature-name
  (:use :cl :parachute)
  ;; IMPORTANT: Use :import-from, NOT :use for crisp.compiler
  (:import-from :crisp.compiler
                #:function-you-need
                #:another-function))

(in-package :crisp.test.feature-name)

(define-test feature-name)

(define-test (feature-name specific-test)
  "Test description"
  (is = 2 (+ 1 1)))

;; Run tests - Parachute will error if any fail
(test 'feature-name)
```

### Package Gotchas ⚠️

#### **DO NOT** use `:crisp.compiler` directly

```lisp
;; ❌ WRONG - Symbol conflicts!
(defpackage :crisp.test.my-test
  (:use :cl :parachute :crisp.compiler))  ; WILL BREAK!
```

**Problem:** Both `:cl` and `:crisp.compiler` export conflicting symbols:
- `float`, `double`, `char`, `short` (type names)
- `let`, `return`, `truncate`, `floor`, `ceil`, `round` (shadowed forms)
- `when`, `unless`, `cond` (control flow)

#### **DO** use `:import-from` instead

```lisp
;; ✅ CORRECT - Import only what you need
(defpackage :crisp.test.my-test
  (:use :cl :parachute)
  (:import-from :crisp.compiler
                #:parse-function-declarations
                #:make-parameter-def))
```

#### **IF** you need many compiler symbols, shadow explicitly

```lisp
;; ✅ CORRECT - Explicit shadowing (like tests/all-tests.lisp)
(defpackage :crisp.test.my-test
  (:use :cl :crisp.compiler :parachute)
  (:shadowing-import-from :crisp.compiler
                          #:float #:double #:char #:short
                          #:let #:return
                          #:truncate #:floor #:ceil #:round)
  (:shadowing-import-from :common-lisp 
                          #:cond #:when #:unless))
```

### Common Patterns

#### Testing Compiler Internals
Use `crisp.compiler::` to access non-exported symbols:

```lisp
(crisp.compiler::parse-function-declarations '(a b)
                                             '((function (int int => int))))
```

#### Checking Results
Let Parachute handle failures - don't manually check:

```lisp
;; ✅ CORRECT - Parachute errors on failure
(test 'my-test-suite)

;; ❌ WRONG - Manual checking unnecessary
(let ((results (test 'my-test-suite)))
  (when (some-failed-p results)
    (error "Tests failed")))
```

#### Multiple Value Returns
Use `multiple-value-bind` for functions returning multiple values:

```lisp
(multiple-value-bind (env return-types optional-idx)
    (parse-function-declarations params declarations)
  (is = 4 (length env))
  (is = 2 optional-idx))
```

## Test Directives

Header comment directives for test expectations:

```lisp
;; These are implemented now:
;; TEST-EXPECT: PASS
;; FAIL-WITH[--single-pass]: "Unsupported form"
;; TEST-WITH[--metadata] : validate-metacrisp
;; TEST-WITH[--force-math-precision=fast] : validate-fast-math   <-- FP precision axis; see below
;; EXPECT-STDERR[--force-math-precision=fast]: "overrides..."    <-- assert a warning on stderr; see below
;; TEST-HOIST[L0]: validate-l0-compile-only
;; HOIST-DENORMAL: ftz                   <-- denormal mode for a TEST-HOIST run; see below
;; HOIST-PRECISION: fast                 <-- precision mode for a TEST-HOIST run; see below
;; HOIST-KERNEL: source                <-- the L0 launcher compiles the kernel at run time via the compile API
;; FFI-LINK: add.c                       <-- link a C/.bc library into the spec; see below
;; VERIFY-AUTODIFF: x=3.0 atol=1e-3      <-- on-metal AD check; see below
;; CHECK-FAIL: "message"   <-- for the negative tests in errors
;; SKIP-WITH[--flag]: "reason for skipping" <-- for tests that should be skipped

;; These are not implemented yet:
;; CHECK-WARN: "Type inferred"

(def-function foo () ...)
```

See `docs/plan/scramble.md` section "Better Spine Testing" for details.

## --differentiate pass
Most tests should pass the --differentiate pass, but some kernels don't have &out params and are not differentiable.

Do NOT use (declare forward-only) . Instead use 
;; SKIP-WITH[--differentiate]: "kernel has no &out param, not differentiable"




## Precision & Denormal Testing (Endeavor 126)

Endeavor 126 added FP math-precision controls to the compiler, with two matching
test hooks: precision runs via the existing `TEST-WITH[...]` machinery, and an
on-metal denormal directive `HOIST-DENORMAL`.

Two orthogonal axes:

- **precision** `ieee` | `fast` — per-instruction fast-math flags on FP ops.
  Sources (most-specific wins): `--force-math-precision` > `with-precision` >
  `declaim (precision …)` > `--math-precision`. Default `ieee`.
- **denormal** `preserve` | `ftz` — the `denormal-fp-math` function attribute
  (flush subnormals vs strict IEEE). Flag-only (`--denormal-handling`), kernel-level.
  Default `preserve`.

### Precision / denormal via `TEST-WITH`

Any of the flags can be exercised in a spec through `TEST-WITH[...]`: the spec is
compiled to LLVM IR with the flag(s) active and the IR handed to an IR-grep validator.

```lisp
;; TEST-WITH[--force-math-precision=fast] : validate-fast-math
;; TEST-WITH[--force-math-precision=ieee] : validate-ieee-precision
;; TEST-WITH[--math-precision=fast]        : validate-fast-math
;; TEST-WITH[--denormal-handling=ftz]      : validate-denormal-ftz
;; TEST-WITH[--denormal-handling=preserve] : validate-denormal-preserve
```

- Flags compose in one directive, so precedence is testable:
  `TEST-WITH[--force-math-precision=ieee --math-precision=fast]` → force `ieee` wins.
- Validators (in `tests/run-specs.lisp`) grep the IR: `validate-fast-math` requires
  per-instruction fast-math flags (`fmul fast` / `reassoc` / `fmuladd`);
  `validate-ieee-precision` requires plain FP with none of those;
  `validate-denormal-ftz` / `validate-denormal-preserve` check the
  `denormal-fp-math` attribute (`preserve-sign` for ftz, `ieee` for preserve).
- Runner dispatch: any flag matching `--force-math-precision=` / `--math-precision=`
  / `--denormal-handling=` routes to `run-spec-precision-pass`.

### Asserting a warning: `EXPECT-STDERR[...]`

Some flags emit a **warning** rather than changing the IR — e.g. `--force-math-precision`
(a hard lock that overrides all in-source precision intent) and `--math-precision=fast`
combined with `--denormal-handling=preserve` (`fast` implies flush, so `preserve` can't
be honored). A `TEST-WITH` validator only sees the IR, so it can't catch these.
`EXPECT-STDERR[flags]: "substring"` fills the gap: it compiles the spec with `flags`
active and PASSes iff the compile **succeeds** (exit 0, so the warning is non-fatal)
**and** `substring` appears on stderr.

```lisp
;; EXPECT-STDERR[--force-math-precision=fast]: "overrides all in-source precision choices"
;; EXPECT-STDERR[--math-precision=fast --denormal-handling=preserve]: "is not honored under"
```

- The warnings are written with a raw `format` to `*error-output*` (not log4cl), so
  `--log-level=off` does **not** suppress them.
- The run is independent of `--differentiate`; the target is fixed to `spv`.
- Implementation: `parse-expect-stderr` + `run-spec-expect-stderr-pass` in
  `tests/run-specs.lisp`, dispatched as step 2.5 of `run-spec-file` (right after the
  `TEST-WITH` runs).

**Note:** the fast+preserve warning is a *flag-level* check only — a `declaim`- or
`with-precision`-set `fast` combined with `preserve` does not (yet) trigger it.

### Bad-key errors (negative tests)

The two new source forms validate their precision key and error on anything but
`fast`/`ieee`. These are plain `CHECK-FAIL` negatives (no flags needed) under
`tests/spec/126-precision/errors/`:

```lisp
;; (with-precision (bogus) ...)  -> CHECK-FAIL: "with-precision: expected (fast) or (ieee)"
;; (declaim (precision bogus))   -> CHECK-FAIL: "unknown precision key"
```

The unknown-*value* errors for the CLI flags themselves (`--math-precision=bogus`
etc.) also exit non-zero, but the negative runner invokes a fixed arg list and can't
yet inject per-test flags, so they are not covered.

### On-metal denormal: `HOIST-DENORMAL:`

Denormal handling only *takes effect* on the GPU, so observing it requires a hoist
run compiled with the chosen mode. `HOIST-DENORMAL:` sets `--denormal-handling` for
that spec's `TEST-HOIST` runs:

```lisp
;; TEST-HOIST[L0]: validate-l0-host-run
;; HOIST-DENORMAL: preserve
;; HOIST-EXPECT: BUFFER res: 0.99
```

Values: `ftz` or `preserve` (absent = compiler default `preserve`). On SPIR-V the
choice is emitted as an `!spirv.ExecutionMode` (`DenormFlushToZero` / `DenormPreserve`);
on PTX it rides the `denormal-fp-math` attribute → `.ftz` instructions.

### On-metal precision: `HOIST-PRECISION:`

`HOIST-PRECISION: fast|ieee` (Endeavor 128) sets `--math-precision` for a spec's
`TEST-HOIST` runs — the analogue of `HOIST-DENORMAL` for the precision axis. Its main
use is exercising the **fast transcendental path** on real hardware: under `fast`, a
transcendental with a native variant (sin/cos/tan/exp/log/log2, and `powr` for pow)
is emitted as an OpenCL `native_*` builtin and run on the device.

```lisp
;; TEST-HOIST[L0]: validate-l0-host-run
;; HOIST-PRECISION: fast
;; HOIST-EXPECT: BUFFER res: 2.7    ; native_exp(1.0) ~ e
```

Implementation: `parse-hoist-precision` + `run-spec-with-hoist` appends
`--math-precision=…` when `*compile-math-precision*` is bound (from the directive).

**Hardware note:** the Intel BMG / Level-Zero compute stack does NOT flush f32
denormals even under `ftz` — both modes *preserve* on that metal (verified). The
compiler emits the correct SPIR-V regardless; the flush is only observable on NVIDIA,
so ftz-flush specs use `TEST-HOIST[CUDA]` (which SKIPs locally without `nvcc`).

Implementation pointers:
- Directive parser: `parse-hoist-denormal` in `tests/run-specs.lisp`.
- Flag forwarding: `run-spec-with-hoist` appends `--denormal-handling=…` when
  `*compile-denormal-handling*` is bound (from the directive).

## FFI Linking (`FFI-LINK`)

The `;; FFI-LINK: <source>` directive (endeavor 122) marks a spec that calls a
foreign function (`def-foreign-function`) and supplies the library to link. Because
`.bc` linking lives in the compiler **binary** (`main.lisp`), not the in-process
path, any spec with an `FFI-LINK` directive is run **exclusively** through the FFI
harness (`run-spec-ffi`): the default / TEST-WITH / metadata in-process passes are
bypassed. Each run builds (or resolves) a `.bc` and invokes `crisp-compile.exe`
with the `.bc` linked.

### Two source forms

- **Co-located C source** — `;; FFI-LINK: add.c` — a `.c` file beside the spec.
  The harness compiles it to a target-specific `.bc` with `clang`
  (`--target=nvptx64-nvidia-cuda` for ptx, `--target=spir64-unknown-unknown` for
  spv), once per requested target.
- **Pre-built `.bc`** — `;; FFI-LINK: $CUDA_HOME/nvvm/libdevice/libdevice.10.bc` —
  a path ending in `.bc` (or containing a `$VAR`). `$VAR` / `${VAR}` are expanded
  from the environment; the same `.bc` is linked for every target.

### Targets and which runs happen

- Device targets come from the spec's `TEST-WITH[--ir-target=ptx]` /
  `[--ir-target=spv]` directives (default `ptx` if none and no hoist directive).
- **Compile-checks:** for each target, the binary is invoked with the `.bc` and
  `--ir-target=...`; PASS requires exit 0 and the expected `.ptx`/`.spv` artifact.
- **On-metal hoist:** `TEST-HOIST[L0]` / `TEST-HOIST[CUDA]` runs link the `.bc`
  and execute on the device (e.g. `HOIST-EXPECT: BUFFER out-cell: 7`).

### Clean SKIPs (count as pass)

- `clang` not on `PATH` (can't build a co-located `.c`).
- A pre-built library that can't be resolved (e.g. `$CUDA_HOME` unset).
- `spv` compile-checks under `SKIP_SPIRV_TESTS`; L0 hoist under `SKIP_L0_HOIST`.

### `--differentiate` (endeavor 123, in progress)

> As of endeavor 122 the FFI harness is **forward-only**: the binary invocation
> does not forward the global `--differentiate` flag, and hoist is skipped under
> it. Endeavor 123 (FFI-AD) extends `run-spec-ffi-runs` to honor
> `*compile-differentiate*` — adding a `--differentiate` compile-check (and a
> VERIFY-AUTODIFF pass) with the `.bc` linked — so FFI specs that lack
> `SKIP-WITH[--differentiate]` are differentiated like any other spec.

### Implementation pointers

- Directive parser: `parse-ffi-link` in `tests/run-specs.lisp`.
- Per-target `.bc` build: `%ffi-build-bc`; env expansion: `%ffi-expand-env`;
  prebuilt resolution: `%ffi-resolve-prebuilt-bc`.
- Run loop: `run-spec-ffi` / `run-spec-ffi-runs`.

## On-Metal AD Verification (`VERIFY-AUTODIFF`)

The `;; VERIFY-AUTODIFF: …` directive (endeavor 103) runs a tagged spec's
backward kernel on a real GPU and checks that the analytical
gradient matches a central-difference numerical gradient computed by
running the forward kernel at `x ± h`. This catches arithmetic bugs that
IR-level and metadata-level checks miss.

### Choosing a runtime (endeavor 147)

Three on-metal runtimes are supported: **`:l0`** (Level Zero, SPIR-V —
the default on Intel), **`:cuda`** (CUDA Driver API, PTX), and
**`:opencl`** (legacy; regressed on BMG, see bug 031).

| Directive form | Meaning |
|---|---|
| `;; VERIFY-AUTODIFF: …`        | Auto-select among the **SPIR-V** runtimes: `:l0`, then `:opencl`. |
| `;; VERIFY-AUTODIFF[CUDA]: …`  | **Pin** to CUDA. SKIPs (as a pass) where no NVIDIA device is present. |
| `;; VERIFY-AUTODIFF[L0]: …`    | Pin to Level Zero. |
| `;; VERIFY-AUTODIFF[OPENCL]: …`| Pin to OpenCL. |

**A spec runs on CUDA only when it says so.** `:cuda` is deliberately
excluded from auto-selection (`*ad-auto-runtimes*`), so the bare directive
keeps exactly its historical meaning and no spec silently changes vendor.

**libdevice on CUDA** (endeavour 225): a kernel with a transcendental (`sin`, `cos`, `atan`, ...)
compiles to PTX only with libdevice linked.  When a `:cuda` verify compile fails with exactly the
"requires libdevice" error and `$CUDA_HOME/nvvm/libdevice/libdevice.10.bc` exists, the runner
compiles again with it linked and says so (`VERIFY-AUTODIFF: forward compile needs libdevice; linking
...`).  Every other compile is unchanged.  (An `FFI-LINK:` spec never reaches VERIFY-AUTODIFF -- it runs
through the FFI path only -- so that directive is not a way to supply it.)

That restriction was measured, not assumed. An earlier cut of endeavor 147
let auto-selection reach for whatever the machine had; on the H100 pod
`145/18-ring-staged-vjp-bmg` — an Intel spec, named `-bmg`, carrying a BMG
hardware profile and its MMA fragment shape — was picked up by the CUDA
runtime and died on a kernel-parameter mismatch. It was right to fail, and
it would have been far worse to pass.

So giving the existing corpus NVIDIA coverage is a deliberate per-spec
sweep rather than a free side effect: a vendor-specific kernel needs a
vendor-appropriate profile and shape, not merely a second runtime. Plain
arithmetic specs — where the same gradient must hold on any vendor — are
the ones worth twinning. An unrecognised backend name in the brackets is a
parse error, not a silent skip.

The PASS line names the runtime that actually ran, so a suite log always
says where a gradient was checked:

```
Running Spec: 01-square (Verify-Autodiff)... PASS [cuda] (x: analytical=6.0 numerical=5.9995646 diff=4.35e-4)
```

Under `:cuda` the spec is compiled with `--ir-target=ptx` and the module is
JIT-compiled by the driver (`cuModuleLoadDataEx`); under `:l0` / `:opencl`
it is `--ir-target=spv`. The spec's `HOIST-ARCH:` directive is forwarded as
`--ir-target-arch=`, which an `sm_90a` (TMA / wgmma) kernel requires.
Kernels whose implicit args include a `:kind :tensor-map` CUtensorMap
descriptor are supported: the runner encodes it with
`cuTensorMapEncodeTiled` over the described input's buffer, mirroring
`%cuda-emit-tensor-map-encode` in `src/hoist-cuda/main.lisp`.

### When it runs

Only under `--differentiate`. The directive is parsed but skipped during
the default pass, so the cost is opt-in.

```bash
# Tagged tests get a (Verify-Autodiff) extra check appended:
sbcl --script tests/run-specs.lisp --filter=044-autodiff-execution --differentiate
```

### Directive grammar

Body is whitespace-separated `key=value` tokens. Reserved keys:

| Key                       | Meaning                                                            |
| ------------------------- | ------------------------------------------------------------------ |
| `atol=<float>`            | **Required.** Absolute tolerance for FD vs analytical comparison.  |
| `h=<float>`               | Optional FD step size (default 1e-3).                              |
| `seed-grad=<float>`       | Optional output gradient seed (default 1.0).                       |
| `<name>=<float>`          | Scalar input value (kernel takes a `cell float`).                  |
| `<name>=<integer>`        | Scalar input value (kernel takes a plain `ulong`).                 |
| `<name>=[v0 v1 v2 ...]`   | 1D vector input (kernel takes a `vector float`).                   |
| `<name>=N@START:STEP`     | 1D vector of N elements, element i = START + STEP*i (endeavour 178). For vectors too long to write out, e.g. `A=300@0:0.01`. |
| `<name>=RxC@START:STEP`   | 2D matrix, row-major ramp: element (i,j) = START + STEP*(i*C + j) (endeavor 145). |
| `soa=<name,...>`          | Endeavour 223. Soa-vector inputs. Give each member as a dotted vector, in any order, all the same length: `sv.x=[..] sv.w=[..]`. `at.sv=I` perturbs every member at element I; `expect.sv.x=..` checks one member. The layouts come from the compiler's `:soa-layout` in the backward `.metacrisp`. Members may be float, double, half or bfloat16, which are finite-differenced, or 8/16/32-bit ints, which are not and are checked through `expect` only. A half or bfloat16 member is written in its 16-bit encoding, so choose values and an `h=` step that are exact at 16 bits (223/14, 223/15). |
| `output-elem=double`      | Endeavour 223. The `output-vec` vector holds doubles. Use it for a kernel with a double output. |
| `output-soa=NAME:LENGTH`  | Endeavour 223. The output is soa-vector NAME of LENGTH elements. f is the sum of the elements of its float members, and the seed is ones in exactly those members' gradients. An integer member (8-32 bit) is allowed but left out of f, so its gradient is seeded 0: it carries no gradient. A half or bfloat16 member (endeavour 225, BUG 202) is part of f, decoded from its 16-bit encoding, so choose an `h=` that keeps the outputs exact at 16 bits (225/02, 225/06). Double members are refused. |
| `aos=<name,...>` / `output-aos=NAME:LENGTH` | Endeavour 224. The same keys for a vector of structs (an interleaved array of S): members as dotted vectors `zs.real=[..] zs.imag=[..]`, `at.zs=I`, `expect.zs.real=..`. The member offsets and the struct size come from the compiler's `:aos-layout` in the backward `.metacrisp`, which is how the runner tells the two layouts apart (the keys are aliases). Float / double members, as for `soa=`. |
| `struct=<name,...>` with `<name>.<member>=<value>` | A def-struct passed BY VALUE. Give each member as `s.x=3.0`; the runner packs the struct and differentiates each float member. Since endeavour 225 (BUG 202) the member types and offsets come from the struct's def-struct in the backward `.metacrisp`, so a half or bfloat16 member is packed in its 16-bit encoding at its real offset; pick values and an `h=` exact at 16 bits (225/03). Int members are packed but not finite-differenced. |
| `at.<name>=<int>`         | Index in vector `<name>` to perturb / compare.                     |
| `expect.<name>=<float>`   | Optional explicit expected analytical gradient. Compared with same `atol`. |
| `fd=off`                  | Endeavour 205. Do not require finite differences to agree, for a rule that disagrees by design (a straight-through estimator). Needs at least one `expect.<name>`. |
| `precision=fast\|ieee`    | Optional (endeavor 128). Compile the fwd + bwd kernels under this precision.       |
| `denormal=ftz\|preserve`  | Optional (endeavor 128). Compile the fwd + bwd kernels under this denormal mode.   |

Examples:

```lisp
;; Scalar in/out
;; VERIFY-AUTODIFF: x=3.0 atol=1e-3 expect.x=6.0

;; Two scalar inputs
;; VERIFY-AUTODIFF: x=3.0 y=4.0 atol=1e-3 expect.x=4.0 expect.y=3.0

;; 1D vector input, compare gradient at element 2
;; VERIFY-AUTODIFF: A=[1.0 2.0 3.0 4.0] atol=1e-3 at.A=2 expect.A=6.0
```

Per-spec there is at most one `VERIFY-AUTODIFF:` line. Missing `atol`,
malformed tokens, or duplicate directives all produce clear parse errors.

`precision` / `denormal` (endeavor 128) let a spec verify autodiff across the FP
matrix — e.g. `precision=fast` compiles both kernels with `--math-precision=fast`, so
the backward exercises the approximate `native_*` (SPV) transcendentals. The derivative
rules are precision-independent, so AD stays *correct* under any mode; use a **looser
`atol`** under `fast` since both the finite-difference and analytical gradients go
through approximate transcendentals. **ftz caveat:** flush-to-zero can zero a denormal
intermediate in gradients like `1/x` (log) or `1/√(1−x²)` (asin near ±1) — pick test
inputs away from those boundaries.

### What gets verified

For each *perturbable* input (`<name>=<float>` scalars and vector inputs
that have an `at.<name>=<int>`):

1. The forward kernel is run at `x ± h` to produce a central-difference
   numerical gradient.
2. The backward kernel is run once with all primals + `seed-grad`, and the
   per-input analytical gradient is read back (full cell for scalar inputs,
   `at.<name>` element for vector inputs).
3. `|analytical − numerical| < atol` is required.
4. If `expect.<name>=<float>` is given, the analytical gradient is *also*
   compared against the explicit expected value with the same tolerance.

Plain `ulong` scalar inputs participate in the kernel call but are not
finite-differenced (integer indices have no meaningful gradient).

Output looks like:

```
Running Spec: 01-square (Verify-Autodiff)... PASS (x: analytical=6.0 numerical=5.9995646 diff=4.35e-4)
Running Spec: 02-product (Verify-Autodiff)... PASS (x: analytical=4.0 numerical=3.9997 diff=2.9e-4; y: analytical=3.0 numerical=3.0003 diff=2.6e-4)
```

### Requirements

- The runtime's shared library on the loader path: `ze_loader` for `:l0`,
  `libcuda` / `nvcuda.dll` for `:cuda`, an OpenCL ICD for `:opencl`. Each
  is loaded *tolerantly* — a missing one disables just that runtime rather
  than taking the whole runner down (endeavor 147; before that, one missing
  library turned every VERIFY-AUTODIFF check on the machine into a SKIP,
  which is how 58 checks were quietly skipping on the CUDA pod).
- If no runtime is usable the check reports a SKIP and counts as a pass, so
  non-GPU CI does not fail.
- The kernel must compile under `--differentiate` (otherwise the verify
  step fails at the compile sub-step before reaching the device).

### A note on scratch tiles and zeroed memory

No backend guarantees that local/shared memory arrives zeroed. Generated
backward kernels must therefore zero their own AD-minted `<tile>_ADJ`
scratch before accumulating into it — see BUG 041, which this directive
found on CUDA and which had been masked on Intel for as long as staged-tile
AD has existed.

### Global scratch is zeroed once, not between launches (endeavour 179)

`:global` implicit scratch (e.g. the partials and ticket counter of a
last-man-standing reduction) is zeroed **once**, before the first launch
after it is bound, and **never between re-launches**. This is deliberate.
VERIFY-AUTODIFF launches the forward kernel once per finite-difference
probe, which makes every VERIFY-AUTODIFF spec a **relaunch test**: a kernel
that leaves state behind in global scratch gives a different answer on the
second launch, and the check fails.

The history: BUG 084 re-zeroed before every launch, because
`grid-reduce-last-man!` never reset its ticket counter. That made the AD
specs pass while any real host program that launched the kernel twice got
a stale answer. The symptom to recognise is a correct analytical gradient
against a numerical one of exactly `0.0` (every perturbed re-launch
returned the first launch's output). Endeavour 179 makes the kernel reset
its own counter, and the harness no longer hides it.

Implementation: `%vad-zero-global-scratch` in
`tests/verify-autodiff-runner.lisp`.

### Output file cleanup

The verify pass compiles fresh `<basename>.spv` and `<basename>_grad.spv`
into the spec's directory, then deletes them on completion (success or
failure). `--keep-work` preserves them for inspection.

### Current scope

- Inputs: scalar `cell float`, plain `ulong`, and 1D contiguous-compact
  `vector float`.
- Output: a single `cell float`.
- Multi-dim tensors, records, structs, and multi-output kernels are not
  yet supported.

### Implementation pointers

- Directive parser: `tests/verify-autodiff-parse.lisp` (pure CL, no
  foreign deps; safe to load on hosts without a GPU runtime).
- On-metal runner: `tests/verify-autodiff-runner.lisp` (loaded lazily on
  first use; load failure cached and reported once). The finite-difference
  and comparison logic is runtime-agnostic; per-runtime helpers sit behind
  a layer of one-line dispatch shims keyed on `*ad-runtime*`.
- Runtime bindings: `tests/l0-bindings.lisp`, `tests/cuda-bindings.lisp`.
- Runtime selection: `ad-select-runtime` / `ad-runtime-available-p`.
- Spec-runner integration: see `run-verify-autodiff-pass` in
  `tests/run-specs.lisp`.
- Ad-hoc one-off run: `scripts/verify_autodiff.lisp`.

## Best Practices

1. **Co-locate unit tests** with their E2E specs when testing feature-specific compiler behavior
2. **Use infrastructure tests** for cross-cutting concerns (build, LLVM, utilities)
3. **Import selectively** - Don't `:use :crisp.compiler` unless you shadow conflicts
4. **Name clearly** - `feature-name.unit.lisp` makes purpose obvious
5. **Test one thing** - Each test case should validate a single behavior
6. **Document tests** - Add docstrings to `define-test` forms

## Examples

See:
- `tests/spec/001-def-function/signature-parsing.unit.lisp` - Feature-specific unit test
- `tests/all-tests.lisp` - Infrastructure unit tests with full shadowing
- `tests/run-specs.lisp` - Test runner implementation
