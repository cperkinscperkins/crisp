"""Build everything the sort benchmark runs on a CUDA machine (endeavour 234), on THIS machine.

    python benchmarks/sort/build.py OUT_DIR

Nothing is compiled by Crisp on the GPU machine: it needs only PyTorch and nvcc.  OUT_DIR gets
  wg_kernels.json   the workgroup-sort kernels (wg_sort.crisp at TILE = 1024 / 2048 / 4096): PTX + launch ABI
  ladder/*.py       the device-wide radix ladder, as self-contained GPU MODE-style modules (PTX + a ctypes
                    CUDA-driver runtime; custom_kernel((x, out)) sorts float32 x into out):
                      bitonic.py   sort_bitonic_beauty.crisp      (rebuilt with today's compiler)
                      ballot.py    sort_radix.crisp (warp-ballot ranking, the folded v1k3)  (rebuilt)
                      onesweep.py  sort_onesweep.crisp (decoupled look-back; NVIDIA only)  (rebuilt)
                      diagab_lb.py the RANKED v1c and v1i arms, as submitted (2026-11; embedded PTX)
  sort_cub.cu       the CUB baselines (compiled on the GPU machine)
  run_pod.py        the runner
  specs/            endeavour 234's metal specs as CUDA host programs (+ PTX), with their HOIST-EXPECT lines
"""
import json, re, shutil, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
CONTEST = REPO / "contests" / "gpu-mode" / "07-sort-v2"
COMPILE = REPO / "bin" / "crisp-compile.exe"
ARCH = "sm_80"          # what the ranked submissions used; JIT-compiled for the GPU at load
sys.path.insert(0, str(CONTEST))
import package_sort as ps   # noqa: E402

SPECS = ["01-proto-radix-uint-metal", "02-bug171-punctuated-names", "03-bug168-templated-grid-function-metal",
         "10-sort-workgroup-uint-metal", "11-sort-workgroup-three-types-metal",
         "12-sort-workgroup-short-and-small-group-metal", "13-sort-workgroup-duplicates-big-group-metal",
         "20-sort-workgroup-bitonic-float-metal", "21-sort-workgroup-bitonic-struct-metal"]


def crisp(args, cwd):
    r = subprocess.run([str(COMPILE), *args], cwd=str(cwd), capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    if r.returncode != 0 or "compilation failed" in (r.stdout + r.stderr):
        raise RuntimeError(f"crisp-compile {args}:\n{r.stdout}\n{r.stderr}")


def build_wg(out: Path):
    work = out / "_wg"
    work.mkdir(parents=True, exist_ok=True)
    rows = []
    for tile in (1024, 2048, 4096):
        src = work / f"wg_sort_{tile}.crisp"
        shutil.copy(HERE / "wg_sort.crisp", src)
        crisp(["--ir-target=ptx", f"--ir-target-arch={ARCH}", "--hoist=cuda", f"-DTILE={tile}", src.name], work)
        ptx = src.with_suffix(".ptx").read_text(encoding="utf-8")
        for k in ("wg_radix", "wg_bitonic"):
            hoist = (work / f"{src.stem}_{k}_CUDA.cu").read_text(encoding="utf-8")
            rows.append({"tile": tile, "kernel": k, "ptx": ptx, "abi": ps.parse_abi(k, hoist)})
    (out / "wg_kernels.json").write_text(json.dumps(rows), encoding="utf-8")
    print(f"wg: {len(rows)} kernels")


def build_ladder(out: Path):
    lad = out / "ladder"
    lad.mkdir(parents=True, exist_ok=True)
    for f in ("sort_bitonic_beauty.crisp", "sort_radix.crisp", "sort_onesweep.crisp"):
        shutil.copy(CONTEST / f, lad / f)
    ps.HERE = lad                       # make_submission reads the .crisp and writes the .py beside it
    ps.make_submission("bitonic.py", "ladder: bitonic", "sort_bitonic_beauty.crisp", ps.BITONIC, ps.BITONIC_KERNELS)
    ps.make_submission("ballot.py", "ladder: radix, warp-ballot ranking", "sort_radix.crisp")
    ps.make_submission("onesweep.py", "ladder: radix, onesweep", "sort_onesweep.crisp", ps.ONESWEEP, ps.ONESWEEP_KERNELS)
    shutil.copy(CONTEST / "diagab_lb.py", lad / "diagab_lb.py")
    print("ladder:", sorted(p.name for p in lad.glob("*.py")))


def build_specs(out: Path):
    sd = out / "specs"
    sd.mkdir(parents=True, exist_ok=True)
    expect = {}
    for s in SPECS:
        src = REPO / "tests" / "spec" / "234-sort" / f"{s}.crisp"
        shutil.copy(src, sd / src.name)
        crisp(["--ir-target=ptx", f"--ir-target-arch={ARCH}", "--hoist=CUDA", src.name], sd)
        expect[s] = re.findall(r";; HOIST-EXPECT: (.*)", src.read_text(encoding="utf-8"))
    (sd / "expect.json").write_text(json.dumps(expect, indent=1), encoding="utf-8")
    print("specs:", len(list(sd.glob("*_CUDA.cu"))), "host programs")


def main():
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    build_wg(out)
    build_ladder(out)
    build_specs(out)
    shutil.copy(HERE / "cub" / "sort_cub.cu", out / "sort_cub.cu")
    shutil.copy(HERE / "run_pod.py", out / "run_pod.py")


if __name__ == "__main__":
    main()
