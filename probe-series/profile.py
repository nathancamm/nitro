import contextlib, importlib.util, io, sys, threading, time, collections
sys.path.insert(0, "scripts/engine"); spec = importlib.util.spec_from_file_location("c", "scripts/engine/series-zero-fuzz.py"); c = importlib.util.module_from_spec(spec); spec.loader.exec_module(c)
spent = collections.Counter(); calls = collections.Counter(); lock = threading.Lock()
def wrap(owner, name, label=None):
    real = getattr(owner, name)
    def call(*a, **k):
        start = time.perf_counter()
        try: return real(*a, **k)
        finally:
            key = (label or (lambda *a: name))(*a)
            with lock: spent[key] += time.perf_counter() - start; calls[key] += 1
    setattr(owner, name, call)
wrap(c, "check_platform", lambda args, p: "platform " + p); wrap(c, "stage_base"); wrap(c, "stage_extensions"); wrap(c, "apply_strict"); wrap(c, "apply_layer", lambda step, *a: "layer " + step.name); wrap(c, "tree_digests"); wrap(c.series_base, "extract"); wrap(c.series_base, "identity"); wrap(c.packer, "step3_blockers"); wrap(c.packer, "helium_checkout"); wrap(c, "failing_hunks"); wrap(c.series_base, "find_row"); wrap(c.series_base, "load_series"); wrap(c, "judge"); wrap(c, "changed_patches")
start = time.perf_counter(); sys.argv = ["x", "--platform", sys.argv[1], "--offsets", "warn"]
with contextlib.redirect_stdout(io.StringIO()):
    try: c.main()
    except SystemExit as end: code = end.code
print(f"row: --platform {sys.argv[2]}: exit {code}, {time.perf_counter() - start:.1f} s"); [print(f"row:   {v:6.2f} s  x{calls[k]:<4} {k}") for k, v in spent.most_common(16)]
