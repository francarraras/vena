"""Fresh CLI process, warm filesystem. No user profile or open/launch actions."""
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import sys
import tempfile
from time import perf_counter_ns


paths = sys.argv[1:] or ['target/Vena.app/Contents/MacOS/Vena']
queries = [('txed', 'TextEdit'), ('12 km to mi', '7.456454306848 mi')]
repetitions = 21
with tempfile.TemporaryDirectory() as tmp:
    env = {**os.environ, 'VENA_HOME': str(Path(tmp).resolve())}
    for query, expected in queries:
        samples = {path: [] for path in paths}
        for i in range(repetitions + 1):
            for path in (paths if i % 2 else reversed(paths)):
                start = perf_counter_ns()
                raw = subprocess.check_output([path, 'search', query], env=env, timeout=10)
                elapsed = (perf_counter_ns() - start) / 1e6
                if json.loads(raw)[0]['title'] != expected:
                    raise SystemExit(f'{path}: wrong first result for {query}')
                if i:
                    samples[path].append(elapsed)
        for path, times in samples.items():
            print(f'{path}  search {query!r} (n={len(times)} including process startup): '
                  f'median {median(times):.2f} ms  p95 {sorted(times)[-2]:.2f} ms')
