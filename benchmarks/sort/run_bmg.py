"""Workgroup-sort benchmark on the Intel Arc B580 (BMG) through the Level Zero fixture (endeavour 234).

    python benchmarks/sort/run_bmg.py [--log2n 24] [--iters 20] [--groups 160,320,640,1280] [--out DIR]

The kernels of wg_sort.crisp (TILE = 1024 / 2048 / 4096): many independent sorts of TILE keys, radix (uint)
and bitonic (float).  The fixture is the scan benchmark's (benchmarks/scan/fixture/seg_fixture_l0.cpp,
built on this Windows host, as the scan report's BMG numbers were): it reads the input from a file, times
the kernel (median of --iters), and reads the output back; every output is checked BYTE FOR BYTE against
the tiles sorted on the host.  No vendor contender on this machine (oneDPL needs the Linux container).
"""
import argparse, array, json, statistics, struct, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(REPO / "scripts"))
from crisp_bench import metacrisp as mc          # noqa: E402
from crisp_bench import reduction as red         # noqa: E402


def hbits(i, seed):
    return ((i * 2654435761) + seed * 0x9E3779B9) & 0xFFFFFFFF


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--log2n", type=int, default=24)
    ap.add_argument("--iters", type=int, default=20)
    ap.add_argument("--groups", default="160,320,640,1280")
    ap.add_argument("--out", default=str(REPO / "put_temp_files_here" / "234" / "bmg-bench"))
    ap.add_argument("--src", default=str(HERE / "wg_sort.crisp"), help="the kernels' source (an A/B variant)")
    ap.add_argument("--kernels", default="wg_radix,wg_bitonic")
    ap.add_argument("--tiles", default="1024,2048,4096")
    a = ap.parse_args()
    n = 1 << a.log2n
    work = Path(a.out)
    work.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    u = array.array("I", (hbits(i, 1) for i in range(n)))
    f = array.array("f", ((hbits(i, 2) - (1 << 32) if hbits(i, 2) >= 1 << 31 else hbits(i, 2)) / 2147483648.0
                          for i in range(n)))
    (work / "keys_u32.bin").write_bytes(u.tobytes())
    (work / "keys_f32.bin").write_bytes(f.tobytes())
    print(f"data: {n} keys in {time.time() - t0:.1f} s", flush=True)
    red.FIXTURE_SRC["intel"] = REPO / "benchmarks" / "scan" / "fixture" / "seg_fixture_l0.cpp"
    exe = red.build_fixture(work, "intel")
    compiler = red.crisp_compiler_path()
    rows = []
    kernels = a.kernels.split(",")
    for tile in (int(t) for t in a.tiles.split(",")):
        ref = {}
        for kname, src_arr, code in (("wg_radix", u, "I"), ("wg_bitonic", f, "f")):
            if kname not in kernels:
                continue
            tiles = [sorted(src_arr[i:i + tile]) for i in range(0, n, tile)]
            ref[kname] = array.array(code, [x for t in tiles for x in t]).tobytes()
        src = work / f"wg_sort_{tile}.crisp"
        src.write_text(Path(a.src).read_text(encoding="utf-8"), encoding="utf-8")
        module, _meta, _ = red.compile_kernel(src, work, compiler, ["--hardware-profile=bmg", f"-DTILE={tile}"],
                                              "ieee", "preserve", ir_target="spv")
        for kname in kernels:
            meta = next(module.parent.glob(f"*_{kname}.metacrisp"))
            rec = [r for r in mc.read_metacrisp(meta) if r.name.lower() == kname][0]
            data = work / ("keys_u32.bin" if kname == "wg_radix" else "keys_f32.bin")
            best = None
            for g in (int(x) for x in a.groups.split(",")):
                orig = mc._output_count
                mc._output_count = lambda r, prm: n        # the output is the whole sorted vector (a
                try:                                       # reduction's plan sizes it at 1 by default)
                    plan = mc.build_plan(rec, n, g)
                finally:
                    mc._output_count = orig
                pf = work / f"{kname}_{tile}_{g}.plan"
                mc.write_plan(plan, module, pf, warmup=3, iters=a.iters)
                byname = {b.bid: b for b in plan["buffers"]}
                lines = pf.read_text(encoding="utf-8").splitlines()
                for i, ln in enumerate(lines):
                    if ln.startswith("buffer "):
                        b = byname[int(ln.split()[1])]
                        if b.name.upper() == "SRC":
                            lines[i] = ln.replace("init=gen", f"init=file path={data}")
                        elif b.name.upper() == "DST":
                            lines[i] = ln.replace("readback=1", "readback=bin")
                pf.write_text("\n".join(lines) + "\n", encoding="utf-8")
                rf = work / f"{kname}_{tile}_{g}.res"
                r = subprocess.run([str(exe), str(pf), str(rf)], capture_output=True, text=True, timeout=1800)
                if r.returncode != 0:
                    print(f"  {kname} {tile} g={g}: FIXTURE rc={r.returncode} {(r.stderr or '')[-300:]}", flush=True)
                    continue
                us, ok = None, None
                for ln in rf.read_text().splitlines():
                    t = ln.split()
                    if t and t[0] == "time_us":
                        us = statistics.median(float(x) for x in t[1:])
                    elif t and t[0] == "outbin":
                        got = Path(t[4]).read_bytes()
                        ok = (ok is not False) and got == ref[kname]
                        Path(t[4]).unlink()
                row = {"platform": "bmg", "contender": "crisp", "name": kname, "tile": tile, "n": n, "groups": g,
                       "us": us, "gkeys": n / us / 1000 if us else None, "ok": ok}
                rows.append(row)
                print(json.dumps(row), flush=True)
                if ok and (best is None or us < best["us"]):
                    best = row
    (work / "results.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rows))


if __name__ == "__main__":
    main()
