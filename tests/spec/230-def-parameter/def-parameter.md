This next endeavor is to support def-parameter.

This is a little different than Common Lisp def-parameter, which revolves around *features* , IIRC.



Right now def-parameter is described in ideal_001.md at lines 2400 to 2440 (pasted below).  It's also discussed in lines 9830 to 9884 (also pasted below).  The -D flag is documeted at 12676 (ibid).


It's mostly straightforward. I think we decided that parameters would NOT participate in type inference, per se. Meaning there is no extra step for them. They are just inserted and then the chips fall.  But maybe I'm thinking too much like C++ #ifdef.    For example, should expressions be accepted?  

```
-DIABOLOICAL="(+ x 3)"
...
(def-parameter IABOLICAL 9u)
...
(let ((x (calc-something))
      (y (* IABOLICAL 6))))
```

??

I _think_ that #+ and #- are working already in Crisp. Not sure. Regardless, they are NOT under any sort of test and probably should be.  If they are not working, then we can support them in this endeavor if not too difficult. But if they present a big challenge, we'll offload to another endeavor.




Lines 2400 to 2440:

### def-parameter 📝

`def-parameter` is used to define the type and possible default value for parameters that might 
come in from the compiler when it is invoked.   
`(def-parameter <parameter-name> &optional <default-value> <type>)`

Like in C++, the `-D` flag is used to specify a parameter and is followed by the parameter name, equal sign and a value without spaces.
e.g. `-DMAX_INDEX=40` 

Paramter names should follow the C standard identifying rules. (ie use underscores, not dashes). 
But remember that Crisp names are not case-sensitive. 

Use of the `-D` flag for a name that does NOT have matching `def-parameter` defined results in a compilation error.


```
;; in the .crisp file
(def-parameter MAX_INDEX 100 ulong) ;; 100 is default value, used when not provided by the compiler invocation.

(def-parameter START_LOC 41.1)
(declaim (type START_LOC float))



# the compiler invocation
crisp.exe -DMAX_INDEX=35  my_kernels.crisp
```

<!-- NOTE: should def-parameter support type inference?   Why not?
    
    NOTE: what about + on both sides?  Plus sign can be interpreted differently by shells, so best to avoid it 
          appearing on any command line.  We could auto add it?  (def-parameter +X+ ..)  / crisp -DX=4
          Meh, seems brittle and weird. 

    NOTE: be sure these can be used in macros.

    NOTE: probably should record the values in the .metacrisp file
-->


Lines 9830 to 9884:


## Conditional Compilation ✅

Crisp uses the `#+` and `#-` reader macros to do conditional compilation. Unlike Common Lisp, 
these are not keyed off of `*features*` (which is not supported) but intead the parameters,
which can be set via `def-parameter` or the `-D` compiler flag.

The #+ reader macro inspects the parameter that follows it. If that parameter's value is not nil, 
the subsequent S-expression is read and included in the compilation. 
If the parameter's value is nil, the reader skips the next S-expression entirely.
C/C++ programmers can consider it like `#if` that doesn't require an `#endif`

`#-` is the reverse of `#+`

Example.
```
(def-parameter full_ride T)
(def-parameter sleigh_ride nil)
(def-parameter over_ride 0)

#+full_ride
(def-type A ...)

#+sleigh_ride
(def-type B ...)

#+over_ride
(def-type C ...)
```
In the above example, `A` would be defined because `full_ride` was `T`.
But `B` would NOT be defined, because `sleigh_ride` was `nil`
And `C` would also NOT be defined, because  `0` puns as false.

And, the following compilation line would reverse those completely:
```
crisp.exe -Dfull_ride=nil -Dsleigh_ride=T -Dover_ride=1  ... etc
```


#### another example

```
;; -- calculate --
(def-function calculate (x)
  (declare #(float => float))
  (let (#+(target-has :fp64)
        (precision   (get-high-precision-v))

        #-(target-has :fp64)
        (precision   (get-low-precision-v)))
      ...))

```
See below for `target-has`.




Lines 12676

### Compiliation Flags ✅

#### `-D` 📝

Used to define parameter values ( see `def-parameter`)
Example: `crisp.exe -DSTART_INDEX=20` 




---------------------------------------------------------------------------------------------------------

# Decision log

## Where things stood (surveyed 2026-12-28)

- `def-parameter`: not implemented anywhere in src/.
- `-D`: not parsed.  The CLI silently ignores unknown flags, so `-DMAX_INDEX=35` is accepted and does
  nothing; the compile API (and so Python) rejects it as an unknown flag.
- `#+` / `#-`: work only by accident.  Crisp source is read with SBCL's standard reader, so they test
  SBCL's own `*features*`: `(a #+sbcl b #+full_ride c #-full_ride d #+win32 e)` reads as `(A B D E)`.
  `#+win32` is true on Windows and false on the Linux wheel; every `#+user_name` is silently false.  No
  .crisp file in the repo uses them, so replacing them breaks nothing.
- `target-has`: referenced by the conditional-compilation example ("See below for `target-has`") but
  never specified, and `#+(target-has :fp64)` is a reader error today ("unknown operator in feature
  expression").  Moved to future-directions.md; not part of 230.

## Decisions (agreed with Chris, 2026-12-28)

1. **No expressions.**  A `-D` value is a literal (a number or `true` / `false`), read with `*read-eval*`
   off.  `-DIABOLICAL="(+ x 3)"` is an error: it is the classic C-macro hazard (what `x` means depends on
   where it lands).  Write the expression in the source and parameterise its literals.  Loosening later
   is possible; tightening would break users.
2. **One form, default required, its literal is the type:** `(def-parameter <name> <default>)`.
   - `100ul` is a ulong, `41.1` a float, `0.0d` a double, `7` an int, `true` a bool, and so on through the
     suffix table (`u l ul s us c uc f d h`).  Every scalar type has a literal; struct types (`complex`)
     and the quantized / block-scaled storage types (fp4, fp8, q4, ...) are not parameter types.
   - The old `&optional <default> <type>` signature, and the `(declaim (type START_LOC float))` example,
     are gone: there is no second way to state the type that could disagree with the default.
   - A `def-parameter` with no default (a "required" parameter that must come from `-D`) is a future
     direction; a sentinel default covers most uses, and a keyword can add it later without breaking
     anything.
3. **`-D` reads its value into the parameter's type.**  The suffix is optional on the command line
   (`-DMAX_INDEX=35` for a `100ul` parameter).  It must fit: `-1` for a ulong is out of range, `35.5` for
   any integer type is an error, an integer for a float is fine.  A suffix, if given, must match the
   parameter's type.  This is reading a literal into a known type, not one of the implicit conversions
   Crisp forbids.
4. **Booleans are `true` / `false`** (endeavour 219's literals), in the source and on the command line
   (case-insensitive, like all Crisp symbols).  `T` / `NIL` are NOT accepted as synonyms: one spelling.
   The design doc's examples used `T` / `nil`; they are rewritten.
5. **What `#+` treats as false:** `false` and numeric zero of any type (`0`, `0u`, `0.0`, ...).  Anything
   else is true.  The test may be a name or `(not e)` / `(and e ...)` / `(or e ...)`, as in CL.  **An
   unknown name is an error** (in CL a typo is silently false).
6. **Rebinding a parameter is an error.**  `(let ((max_index 3)) ...)`, a function parameter, a dotimes
   variable or a `set!` of a parameter name gets "MAX_INDEX is a def-parameter".  Without it, substitution
   would produce `(let ((35 3)) ...)`, and Crisp symbols are case-insensitive, so the clash is easy to hit.
7. **Names follow C identifier rules** (letters, digits, underscore; not starting with a digit; no dashes),
   as the doc already says.  So `+X+` is not a parameter name, which settles the old "+ on both sides"
   note.
8. **A spec-runner directive passes `-D`.**  The runner already has `TEST-WITH[flags]`,
   `COMPILE-WITH[flags]`, `CHECK-FAIL-FLAGS:` and `HOIST-FLAGS:`; they will carry `-D` (HOIST-FLAGS today
   insists every flag starts with `--`).  One spec can then cover the default (its plain compile) and an
   override (a flagged compile + the hoist on metal).
9. **Python gets a `defines=` keyword** (`crisp_gpu.compile(src, defines={"MAX_INDEX": 35})`) as well as
   `flags=("-DMAX_INDEX=35",)`, which works with nothing extra.

### Smaller calls made while writing these down (Chris to review)

- **The same name twice on the command line is an error**, as is defining the same name twice with
  `def-parameter`.
- **`def-parameter` is top-level only**, and must come before its first use (read order, as in C).  A
  parameter is visible in later forms and later files of the same compile.
- **Values are recorded in the .metacrisp** (name, type, value, and whether it came from `-D`), so a hoist
  launcher and an API caller see what the kernel was built with.
- **"Conditional Compilation" drops from ✅ to 📝** in the design doc until 230 lands: the ✅ described a
  feature that did not exist.  The status percentage dips accordingly.

## How it will be built (sketch)

1. **Substitution right after reading.**  Each top-level form is read, then parameter symbols in it are
   replaced by their values, C-preprocessor style, so parameters work in expressions, in size positions
   (`global-size`, `local-size`, `make-scratch-vector`, `dotimes` counts) and in `defmacro`, with no type
   inference step.  The replacement is done IN PLACE (setf car), because the endeavour 193 die report keys
   source lines on each list's identity.
2. **`def-parameter` acts as soon as it is read.**  A file is read whole before anything compiles
   (`%read-crisp-forms`), so the read loop is the only place a `#+` can see an earlier `def-parameter`.
   The `--single-pass` path reads form by form and gets the same treatment.
3. **A Crisp-only readtable for `#+` / `#-`**, bound only where .crisp source is read (the two read loops
   in main.lisp, the prelude reader, the API), so the compiler's own `#+sbcl` code is untouched.
4. **`-D` reaches every entry point:** the CLI, the compile API (and so Python), the spec runner, and the
   .metacrisp.

## Specs (TDD; ci-stop stays at 228-scan until 230 is done)

Positive, each checked on metal (L0 locally, CUDA on a rental) and, being float and linear, under
`--differentiate` with nothing skipped.  The hoist harness gives every vector 4 elements, filled 0 1 2 3.

| spec | proves |
|---|---|
| 01-default-value-metal | the defaults, in an expression |
| 02-d-override-metal | the same kernel with `-DSCALE=5 -DOFFSET=0.5`: the override reaches the hoisted kernel; an unsuffixed int read as float |
| 03-literal-types-metal | int, ulong, double, half and bool parameters, each typed by its literal |
| 04-size-positions-metal | a parameter as `global-size`, `local-size`, a `make-scratch-vector` size and a `dotimes` count |
| 05-in-a-macro-metal | a parameter in a defmacro's expansion and in its compile-time logic |
| 06-feature-top-level-metal | `#+` / `#-` choosing between two top-level definitions |
| 07-feature-in-a-form-metal | `#+` / `#-` inside a `let` binding list |
| 08-feature-and-or-not-metal | `(and ..)` / `(or ..)` / `(not ..)`, and zero as false |
| 09-feature-d-override-metal | `-D` flipping a `#+`, so the flag reaches the reader |
| 10-metacrisp-records-parameters | the .metacrisp records name, type, value and source |

errors/:

| spec | message (draft) |
|---|---|
| 01-d-undeclared-name | `-DNOPE=3`: no def-parameter named NOPE |
| 02-d-type-mismatch | `-DCOUNT=35.5` for an int parameter |
| 03-d-expression | `-DSCALE=(+ x 3)`: a -D value must be a literal |
| 04-duplicate-def-parameter | SCALE defined twice |
| 05-feature-unknown-name | `#+full_rid`: no def-parameter named FULL_RID |
| 06-rebinding-a-parameter | `(let ((scale 2.0)) ...)` |
| 07-dashed-name | `(def-parameter max-index 4)` |
| 08-use-before-definition | `#+late` before `(def-parameter late true)` |
| 09-no-default | `(def-parameter SCALE)` |
| 10-non-literal-default | `(def-parameter SCALE (+ 1 2))` |

Each error spec gets a positive control (the kernel the message tells you to write compiles).

## The specs, drafted (2026-12-28)

Ten positive specs and ten error specs are in place (tables above), plus
10-metacrisp-records-parameters.unit.lisp in place of a .crisp spec 10.  They fail today, as TDD specs
should; ci-stop stays at 228-scan.

**Positive control, before any implementation.**  Each positive spec was expanded by hand into the Crisp
it should mean: parameters substituted, -D applied, #+ / #- resolved
(put_temp_files_here/230/expand.py).  The expansions:
- compile for SPIR-V (bmg) and PTX, 18/18;
- pass the runner on the local BMG, 9/9, every HOIST-EXPECT buffer matching (run from a temporary
  tests/spec/000-zz230probe, since deleted);
- pass under --differentiate, 9/9; 01's VERIFY-AUTODIFF gives analytical 3.0 against numerical 3.0003.

So a failure later is the feature, not the kernel or its expected numbers.  CUDA was not run (no local
nvcc); the H100 check comes with the implementation.

**Things the specs commit to, for review:**
- **The compile API reports parameters** (10.unit.lisp): a module-level `:parameters` list of
  `(:name :type :value :source)`, read from the .metacrisp like the kernel facts.  Python's `defines=`
  and any hoist launcher can use it.
- **Bool parameters' values are T / NIL in that record** (true / false in Crisp source).
- **Suffixed literals in a macro's own logic.**  A defmacro body is Common Lisp, and there `3u` is not a
  number (the CL reader makes it a symbol).  Spec 05 uses an unsuffixed int for the macro's logic.
  Whether substitution should hand a macro the plain number for a suffixed parameter is open; decide
  during implementation.
- **errors/03 spells its expression `-DSCALE=(+1.0)`**, because the runner splits flags on spaces.
- **Runner work:** HOIST-FLAGS must accept `-D` (today it rejects anything not starting `--`).  Whether
  TEST-WITH / CHECK-FAIL-FLAGS forward `-D` untouched is still to be checked.

## Two more specs (2026-12-28, agreed with Chris)

- **"Use an unsuffixed default in a macro's own logic" is a documented rule** (design doc, def-parameter;
  writing-crisp.md when 230 lands).
- **11-macro-and-kernel-agree-metal**: one parameter (TAPS) in the macro's logic, in its expansion and
  directly in the kernel, under -DTAPS=3.  Each place that kept the default gives a distinct wrong answer
  (listed in the spec).  Positive control: the hand expansion gives 309 318 315 312 on the BMG and
  passes --differentiate.
- **errors/11-suffixed-parameter-in-macro-logic**: `(def-parameter UNROLL 3u)` used in `(> UNROLL 2)`.
  Today: "The variable CRISP-LANGUAGE::|3U| is unbound".  Wanted: the parameter named and the fix,
  "a macro's own logic needs an unsuffixed default".  Implementation idea: catch the unbound-variable
  error from a macro expansion and check whether the unbound symbol is a parameter's suffixed value.

## Implementation (2026-12-28, overlays)

**Where it lives** (overlays/crisp-compiler-overlay.lisp; fold targets in the `;; src/...` comments):
- **The reader (src/reader.lisp, new block).**
  - The `(` reader (`%230-paren-reader`, wrapping endeavour 193's) registers a top-level def-parameter
    and drops it.
  - In every list it returns, parameter symbols are replaced IN PLACE by their value token, and a
    binding / set! of a parameter's name is refused.
  - `#+` / `#-` (`%230-sharp-plus` / `-minus`) test parameters.
  - All of it acts only while `*package*` is `crisp-language` and nothing is `*read-suppress*`ed.
    Every .crisp read site (the compiler's two, the spec runner's five, the API's) binds that
    package, so ONE set of hooks covers them all.  Any other Lisp read, the compiler's own `#+sbcl`
    included, goes to SBCL's readers.
- **The macro hook.**  `*macroexpand-hook*` (`%230-macroexpand-hook`) does two things:
  - a parameter NAME evaluated by a macro's own Lisp code (the unquoted `,GAIN`) gets its value token
    through `use-value`;
  - a suffixed token met there (`|3U|`) is reported as errors/11 wants.
- **Resets.**  `initialize-compiler`, `%read-crisp-forms` and `%compile-files-single-pass` reset the
  table.  crisp-compile reads its files once per target, so a second read must not see a duplicate.
- **The -D check.**  `compile-module` (multi-pass) and the end of both single-pass loops (CLI and spec
  runner) refuse a -D naming no def-parameter.
- **The record.**  `generate-metadata-for-file` writes `(:parameters (:name :type :value :source) ...)`
  (a bool as :true / :false).  `%api-compile-in-dir` binds the -D flags and returns `:parameters`
  read back from the .metacrisp (a bool as T / NIL).
- **-D in.**
  - CLI: `main` sets `*230-defines*`.
  - API: `%api-parse-flags` collects -D under :defines.
  - Python: `defines=` on `compile`, `compile_file` and `torch.compile` (python/crisp_gpu, patched
    directly).
  - Spec runner (overlays/spec-runner-overlay.lisp):
    - `run-single-spec-pass` binds a pass's TEST-WITH -D;
    - `run-spec-file` binds an errors/ spec's CHECK-FAIL-FLAGS -D, because run-specs compiles errors/
      in-process and without flags;
    - `parse-hoist-flags` accepts -D;
    - `compile-crisp-file-to-ir-string`'s single-pass loop checks -D names.

**Decided while implementing (Chris to review):**
- **An unquoted parameter in a backquote works:** `` `(* ,e ,GAIN) `` gets GAIN's literal (spec 12).
  The comma reader hides ,GAIN from substitution, so without this it was "The variable GAIN is
  unbound": the spelling a Lisp programmer reaches for first.
- **A bool parameter in a macro's own logic is refused, with a pointer to #+ / #-.**  TRUE / FALSE are
  not Lisp values.
- **bfloat16 (`1.0bf`) is accepted as a parameter type,** since it has a literal suffix.

**Bugs met on the way:**
- `crisp.compiler` shadows FLOAT, so `(float x 1.0)` became `cl:float`.
- The first `run-single-spec-pass` wrapper bound -D to NIL on flagless passes, hiding an errors/
  spec's CHECK-FAIL-FLAGS -D.
- `*macroexpand-hook*` holds the function OBJECT, so redefining the hook needed a re-registration.

**Verified:**
- 230: 22/22 in the default run, under `--differentiate` and under `--single-pass`.  The BMG metal
  buffers are all as specified; 01's VERIFY-AUTODIFF gives analytical 3.0 against numerical 3.0003.
- Negative suite 585/585, the 11 new errors/ included (binary path).
- Unit: run-ci 398/0; the spec unit tests pass, 10-metacrisp-records-parameters included.
- **Inert elsewhere:**
  - an IR corpus of every non-error spec (2753 jobs, 228's corpus script) is byte-identical to the
    final 228 corpus, once the corpus directory's own name is normalised in the .metacrisp paths;
  - the 20 extra jobs are 230's.
- The writing-crisp.md §20 examples compile for SPIR-V and PTX as written.
- Not run here: Python end to end (the package needs a built wheel's `_capi`; its -D strings go
  through the compile API that spec 10 checks).

## H100 (2026-12-28)

Pod wymvtjep1ojc82, H100 80GB HBM3, about 3 minutes (about $0.20), confirmed terminated, none left on the
account.
- **CUDA metal:** all 11 positive specs' buffers are as specified, the same as the BMG.
- **The 3 failures were the runner, not the feature.**  run-on-pod runs `--use-binary`, and every
  binary compile path in tests/run-specs.lisp (run-spec-binary / -spirv- / -ptx- / -llvmir-binary)
  builds its own argument list, so the CHECK-FAIL-FLAGS -D never reached the binary.  errors/01-03
  compiled with no -D and passed instead of failing.
- **Fixed in overlays/spec-runner-overlay.lisp:** all four now prepend the bound
  `crisp.compiler::*230-defines*`.  Locally `--use-binary` is 22/22.  No re-rental: the fix is host-side
  argument passing, and the metal results stand.

The design doc's def-parameter, Conditional Compilation and -D sections are now ✅ (status 84.4%).

## Fold (2026-12-28/29)

Both overlays are folded into src/ by script (put_temp_files_here/230-fold/: diffcheck.py, fold.py,
empty_overlays.py) and are EMPTY again.
- **src/reader.lisp:** one 230 block after endeavour 193's: the specials, the helpers, the `(`, #+ and #-
  readers, the macroexpand hook, then the four installs (one setf of the hook).  src/reader.lisp loads
  late (after codegen), and every hook is gated on reading .crisp source, so the compiler's own files
  read as before.
- **Replaced in place:** initialize-compiler, compile-module, generate-metadata-for-file,
  %read-crisp-forms, %compile-files-single-pass, main, %api-parse-flags, %api-compile-in-dir.  New:
  %230-api-parameters (src/api.lisp).  Each whole-function overlay copy was diffed against src first:
  only the 230 lines differed.
- **tests/run-specs.lisp:** parse-hoist-flags, compile-crisp-file-to-ir-string and the four
  run-spec-*binary replaced; %230-check-fail-defines added; both capture wrappers merged (run-spec-file's
  let* binds *230-defines* first; run-single-spec-pass's body sits in the -D let).
- **src/specials.lisp** regenerated (+11 proclamations); reference.md, call_graph.md and the globals
  matrices regenerated; defmacro-utils.md gained a "Compile-time parameters in a macro body" section.

### A latent bug the fold exposed: clrhash of a weak table

The first post-fold 230 run failed errors/06 with "Corrupt NEXT-chain in #<GENERAL-HASH-TABLE :TEST EQ
:WEAKNESS :KEY>" and then hung on errors/07 (80 minutes, no output).  The CI run of the overlay version
(logs_141779310490, the "hung" Code Coverage step) shows the same: the corruption on 01-default-value-metal,
then silence from 02:40 until the job was cancelled at 08:09.  So it predates the fold; GC timing decides
whether a run sees it.
- **Cause:** `*230-substituted*` was weak (:weakness :key) and cleared with clrhash at every compile unit.
- **Proof** (put_temp_files_here/230-fold/stress.lisp, the 22 specs read 300 times with forced GCs):
  - weak + clrhash: 18 of 300 corrupt;
  - weak, but a fresh table per reset: 0;
  - plain table + clrhash: 0.
  The other five weak tables in src are never clrhash'd.
- **Fix:** a plain EQ table.  It is cleared per compile unit anyway, so the weakness bought nothing.

### Verified on the folded, fixed build

- Build rc 0, the same 2 pre-existing style warnings.
- Stress: 0 corrupt in 300.
- IR corpus: 2775 jobs byte-identical to the last overlay build.  The first post-fold compare had one
  llvm "Access is denied" temp-file flake, identical when re-run alone; the re-run after the fix had none.
- Unit 398/0, negative 585/585.
- 230: 22/22 in the default run, under --differentiate, --single-pass and --use-binary.
  193-logging-output 29/29 (the other HOIST-FLAGS user), 001-def-function 19/19.
- Not re-run: metal (the fold changes no emitted code, as the corpus shows) and the hoist corpus (src/hoist
  is untouched).

**Suggestion, not done:** a `timeout-minutes:` on ci.yml's coverage step, so a hang costs minutes rather
than the 6-hour job limit.
