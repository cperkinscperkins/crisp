"""Sort benchmark runner, on the CUDA machine (endeavour 234).  Built by build.py; needs PyTorch + nvcc.

    python run_pod.py [--log2n 24] [--iters 20] [--ladder-log2n 24,27] [--skip specs,wg,ladder,c9] [--only c9]

Phases (each result line goes to results.jsonl; a compact summary is printed at the end):
  specs   endeavour 234's metal specs as CUDA host programs: nvcc, run, check every HOIST-EXPECT line
  wg      many independent sorts of TILE keys: Crisp sort-workgroup! (radix, uint; bitonic, float) against CUB
          BlockRadixSort and DeviceSegmentedSort (sort_cub) and torch rows sort
  ladder  device-wide sorts of float32: bitonic, v1c, v1i (ranked), warp-ballot radix, onesweep (Crisp) against
          torch.sort and CUB DeviceRadixSort::SortKeys<float> (on the narrow data also with end_bit: C10)
  c9      crisp_gpu.torch.sort (the installed crisp-gpu wheel): correctness over dtypes, lengths and data, then
          its time against torch.sort.  Run it in its own process (--only c9): it compiles through the wheel.
Every Crisp output is checked (bit for bit against torch.sort) before its time is kept.
"""
import argparse, ctypes as C, json, re, statistics, subprocess, sys, types
from pathlib import Path
import torch

HERE = Path(__file__).resolve().parent
OUT = HERE / "results.jsonl"
_task = types.ModuleType("task")
_task.input_t = object
_task.output_t = object
sys.modules["task"] = _task
lib = None


def emit(row):
    with open(OUT, "a") as f:
        f.write(json.dumps(row) + "\n")
    print(json.dumps(row), flush=True)


def ck(r, what):
    if r != 0:
        s = C.c_char_p()
        lib.cuGetErrorString(r, C.byref(s))
        raise RuntimeError(f"{what}: CUDA error {r} {s.value}")


def timeit(f, iters, warm=3):
    for _ in range(warm):
        f()
    torch.cuda.synchronize()
    ms = []
    for _ in range(iters):
        a, b = torch.cuda.Event(enable_timing=True), torch.cuda.Event(enable_timing=True)
        a.record(); f(); b.record(); b.synchronize()
        ms.append(a.elapsed_time(b))
    return statistics.median(ms) * 1000.0      # us


def hbits(n, seed):
    i = torch.arange(n, device="cuda", dtype=torch.int64)
    return (i * 2654435761 + seed * 0x9E3779B9) & 0xFFFFFFFF


def uniform_f32(n):
    h = hbits(n, 2)
    return (torch.where(h >= 2 ** 31, h - 2 ** 32, h).to(torch.float64) / 2147483648.0).to(torch.float32)


# ----------------------------------------------------------------------------------------------- specs

def phase_specs():
    sd = HERE / "specs"
    expect = json.loads((sd / "expect.json").read_text())
    for cu in sorted(sd.glob("*_CUDA.cu")):
        spec = next(s for s in expect if cu.name.startswith(s + "_"))
        src = cu.read_text()
        src = re.sub(r'const char\* ptx_path = "[^"]*";', f'const char* ptx_path = "{sd / (spec + ".ptx")}";', src)
        cu.write_text(src)
        exe = cu.with_suffix("")
        r = subprocess.run(["nvcc", "-O2", "-o", str(exe), str(cu), "-lcuda"], capture_output=True, text=True)
        if r.returncode != 0:
            emit({"phase": "specs", "spec": spec, "ok": False, "why": "nvcc: " + r.stderr[-400:]})
            continue
        r = subprocess.run([str(exe)], capture_output=True, text=True, timeout=120)
        missing = [e for e in expect[spec] if e not in r.stdout]
        emit({"phase": "specs", "spec": spec, "ok": r.returncode == 0 and not missing, "rc": r.returncode,
              "missing": missing, "buffer": [l for l in r.stdout.splitlines() if l.startswith("BUFFER")][:4],
              "stderr": r.stderr[-300:] if r.returncode else ""})


# ----------------------------------------------------------------------------------------------- wg

class Kernel:
    def __init__(self, row):
        mod, f = C.c_void_p(), C.c_void_p()
        ck(lib.cuModuleLoadData(C.byref(mod), C.c_char_p(row["ptx"].encode())), "cuModuleLoadData")
        ck(lib.cuModuleGetFunction(C.byref(f), mod, row["kernel"].encode()), "cuModuleGetFunction")
        ck(lib.cuFuncSetAttribute(f, 8, row["abi"]["smem"]), "max dynamic smem")
        self.f, self.abi, self.keep = f, row["abi"], None

    def bind(self, tensors):
        vals = []
        for p in self.abi["params"]:
            if isinstance(p, int):
                vals.append(p)
            elif p[0] == "@scratch":
                raise NotImplementedError(f"global scratch {p}")
            else:
                ptr, n = tensors[p[0]]
                vals.append({"ptr": ptr, "byte_size": 4 * n, "off0": 0, "str0": 1, "ext0": n, "length": n}[p[1]])
        u = (C.c_uint64 * len(vals))(*vals)
        v = (C.c_void_p * len(vals))(*[C.addressof(u) + 8 * i for i in range(len(vals))])
        self.keep = (u, v)

    def launch(self, groups=1056):
        ck(lib.cuLaunchKernel(self.f, groups, 1, 1, self.abi["block"], 1, 1, self.abi["smem"], None,
                              self.keep[1], None), "cuLaunchKernel")


def phase_wg(log2n, iters):
    n = 1 << log2n
    rows = json.loads((HERE / "wg_kernels.json").read_text())
    hu = hbits(n, 1)
    xu = torch.where(hu >= 2 ** 31, hu - 2 ** 32, hu).to(torch.int32)        # the uint bit patterns
    xf = uniform_f32(n)
    for row in rows:
        tile, kern = row["tile"], row["kernel"]
        k = Kernel(row)
        src = xu if kern == "wg_radix" else xf
        dst = torch.empty_like(src)
        k.bind({"src": (src.data_ptr(), n), "dst": (dst.data_ptr(), n)})
        k.launch(); torch.cuda.synchronize()
        if kern == "wg_radix":
            got = (dst.to(torch.int64) & 0xFFFFFFFF).view(-1, tile)
            want = hu.view(-1, tile).sort(dim=1).values
        else:
            got, want = dst.view(-1, tile), xf.view(-1, tile).sort(dim=1).values
        ok = bool(torch.equal(got, want))
        us = timeit(k.launch, iters) if ok else None
        emit({"phase": "wg", "contender": "crisp", "name": kern, "tile": tile, "n": n, "us": us,
              "gkeys": n / us / 1000 if us else None, "smem": row["abi"]["smem"], "ok": ok})
    for tile in (1024, 2048, 4096):       # torch: rows sort (values AND indices)
        v = xf.view(-1, tile)
        emit({"phase": "wg", "contender": "torch", "name": "rows_sort_f32", "tile": tile, "n": n,
              "us": (us := timeit(lambda: torch.sort(v, dim=1), iters)), "gkeys": n / us / 1000, "ok": True})
    exe = HERE / "sort_cub"
    for ln in sorted({log2n} | set(LADDER_LOG2N)):
        r = subprocess.run([str(exe), str(ln), str(iters)], capture_output=True, text=True, timeout=600)
        for line in r.stdout.splitlines():
            d = json.loads(line)
            d["phase"] = "wg" if d["tile"] else "ladder"
            if d["tile"] and ln != log2n:
                continue
            emit(d)
        if r.returncode:
            emit({"phase": "wg", "contender": "cub", "ok": False, "why": r.stderr[-400:]})


# ----------------------------------------------------------------------------------------------- ladder

def load_module(path):
    ns = {"__name__": "arm_" + path.stem}
    exec(compile(path.read_text(), str(path), "exec"), ns)
    return ns


def phase_ladder(log2ns, iters):
    lad = HERE / "ladder"
    arms = {"bitonic": load_module(lad / "bitonic.py")["custom_kernel"]}
    for k, fn in load_module(lad / "diagab_lb.py")["_ARMS"].items():   # v1c, v1i, the rotate probe, as ranked
        arms[f"{k} (ranked)"] = fn
    arms["ballot"] = load_module(lad / "ballot.py")["custom_kernel"]
    arms["onesweep"] = load_module(lad / "onesweep.py")["custom_kernel"]
    for ln in log2ns:
        n = 1 << ln
        h = hbits(n, 3).to(torch.float64) / 2 ** 32
        datas = {"uniform": uniform_f32(n), "narrow": (6252.0 + h * 10003.0).to(torch.float32)}
        for dname, x in datas.items():
            want = torch.sort(x).values
            emit({"phase": "ladder", "contender": "torch", "name": "torch.sort", "data": dname, "n": n,
                  "us": (us := timeit(lambda: torch.sort(x), iters)), "gkeys": n / us / 1000, "ok": True})
            for name, fn in arms.items():
                if name == "bitonic" and ln > 24:
                    continue                      # O(n log^2 n): minutes at 2^27, nothing to learn
                out = torch.empty_like(x)
                try:
                    fn((x, out)); torch.cuda.synchronize()
                    ok = bool(torch.equal(out, want))
                    us = timeit(lambda: fn((x, out)), iters) if ok else None
                    emit({"phase": "ladder", "contender": "crisp", "name": name, "data": dname, "n": n, "us": us,
                          "gkeys": n / us / 1000 if us else None, "ok": ok})
                except Exception as e:            # one arm failing must not lose the rest
                    emit({"phase": "ladder", "contender": "crisp", "name": name, "data": dname, "n": n,
                          "ok": False, "why": repr(e)[:300]})


# ----------------------------------------------------------------------------------------------- c9

def c9_data(dt, n, how, g):
    """N keys of dtype DT: 'full' range, 'narrow' (fewer radix passes) or all 'equal'."""
    if how == "equal":
        return torch.full((n,), 7, dtype=torch.int32, device="cuda").to(dt) if dt != getattr(torch, "uint32", None) \
            else torch.full((n,), 7, dtype=torch.int32, device="cuda").view(dt)
    if dt == torch.float32:
        if how == "narrow":
            return 6252.0 + torch.randint(0, 10000, (n,), device="cuda", generator=g).to(torch.float32)
        return torch.randn(n, device="cuda", generator=g) * 1000.0
    lo, hi = (-2 ** 31, 2 ** 31) if how == "full" else (-500, 500)
    v = torch.randint(lo, hi, (n,), device="cuda", dtype=torch.int64, generator=g)
    if dt == torch.int32:
        return v.to(torch.int32)
    v = v + 2 ** 31 if how == "full" else v + 1500          # uint32: [0, 2^32) or [1000, 2000)
    return torch.where(v >= 2 ** 31, v - 2 ** 32, v).to(torch.int32).view(dt)


def c9_ref(x):
    """torch's sort of X, as something comparable with torch.equal (uint32 via int64)."""
    if x.dtype == getattr(torch, "uint32", None):
        return torch.sort(x.view(torch.int32).to(torch.int64) & 0xFFFFFFFF).values
    return torch.sort(x).values


def c9_cmp(y, x):
    if x.dtype == getattr(torch, "uint32", None):
        y = y.view(torch.int32).to(torch.int64) & 0xFFFFFFFF
    return bool(torch.equal(y, c9_ref(x)))


def phase_c9(iters):
    import crisp_gpu, crisp_gpu.torch as ct
    emit({"phase": "c9-env", "crisp_gpu": getattr(crisp_gpu, "__version__", "?"),
          "uint32": hasattr(torch, "uint32")})
    g = torch.Generator(device="cuda").manual_seed(234)
    dts = [torch.float32, torch.int32] + ([torch.uint32] if hasattr(torch, "uint32") else [])
    for dt in dts:
        for n in (0, 1, 5, 100, 4096, 4097, 12345, 1048613, 1 << 24):
            for how in ("full", "narrow", "equal"):
                try:
                    x = c9_data(dt, n, how, g)
                    ok = c9_cmp(ct.sort(x), x)
                    emit({"phase": "c9", "dtype": str(dt), "n": n, "data": how, "ok": ok})
                except Exception as e:
                    emit({"phase": "c9", "dtype": str(dt), "n": n, "data": how, "ok": False, "why": repr(e)[:300]})
    # views: a strided input, an input at a 4-byte offset (not 16-byte aligned: copied), out=
    try:
        base = torch.randn(200003, device="cuda", generator=g)
        emit({"phase": "c9", "case": "strided x[::2]", "ok": c9_cmp(ct.sort(base[::2]), base[::2].contiguous())})
        emit({"phase": "c9", "case": "offset x[1:]", "ok": c9_cmp(ct.sort(base[1:]), base[1:].contiguous())})
        out = torch.empty_like(base)
        r = ct.sort(base, out=out)
        emit({"phase": "c9", "case": "out=", "ok": r is out and c9_cmp(out, base)})
    except Exception as e:
        emit({"phase": "c9", "case": "views", "ok": False, "why": repr(e)[:300]})
    # time: crisp_gpu.torch.sort (all host work included: launch setup, the one sync) against torch.sort
    for ln in LADDER_LOG2N:
        n = 1 << ln
        h = hbits(n, 3).to(torch.float64) / 2 ** 32
        cases = {("float32", "uniform"): uniform_f32(n), ("float32", "narrow"): (6252.0 + h * 10003.0).to(torch.float32)}
        if ln == 24:
            cases[("int32", "full")] = c9_data(torch.int32, n, "full", g)
            if hasattr(torch, "uint32"):
                cases[("uint32", "full")] = c9_data(torch.uint32, n, "full", g)
        for (dname, data), x in cases.items():
            out = torch.empty_like(x)
            ok = c9_cmp(ct.sort(x, out=out), x)
            us = timeit(lambda: ct.sort(x, out=out), iters) if ok else None
            emit({"phase": "c9-time", "contender": "crisp_gpu.torch.sort", "dtype": dname, "data": data, "n": n,
                  "us": us, "gkeys": n / us / 1000 if us else None, "ok": ok})
            if x.dtype != getattr(torch, "uint32", None):
                us = timeit(lambda: torch.sort(x), iters)
                emit({"phase": "c9-time", "contender": "torch.sort", "dtype": dname, "data": data, "n": n,
                      "us": us, "gkeys": n / us / 1000, "ok": True})


LADDER_LOG2N = [24, 27]


def main():
    global lib, LADDER_LOG2N
    ap = argparse.ArgumentParser()
    ap.add_argument("--log2n", type=int, default=24)
    ap.add_argument("--iters", type=int, default=20)
    ap.add_argument("--ladder-log2n", default="24,27")
    ap.add_argument("--skip", default="")
    ap.add_argument("--only", default="", help="run only these phases (comma list)")
    a = ap.parse_args()
    LADDER_LOG2N = [int(x) for x in a.ladder_log2n.split(",")]
    skip = set(a.skip.split(","))
    if a.only:
        skip = {"specs", "wg", "ladder", "c9"} - set(a.only.split(","))
    torch.empty(1, device="cuda")
    lib = C.CDLL("libcuda.so.1")
    emit({"phase": "env", "gpu": torch.cuda.get_device_name(), "torch": torch.__version__,
          "cuda": torch.version.cuda})
    if "specs" not in skip:
        phase_specs()
    if "wg" not in skip:
        phase_wg(a.log2n, a.iters)
    if "ladder" not in skip:
        phase_ladder(LADDER_LOG2N, max(5, a.iters // 2))
    if "c9" not in skip:
        phase_c9(max(5, a.iters // 2))


if __name__ == "__main__":
    main()
