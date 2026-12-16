#!/usr/bin/env python3
"""Generate the DB Service sample data from the KDB-X datagen module.

The files in samples/data/ are committed to this repository, so you do not need
KDB-X or datagen to use the DB Service. Run this script only to regenerate them.

Requirements:
  - KDB-X, with the q executable on PATH or in ~/.kx/bin (or pass --q):
    https://code.kx.com/kdb-x/get_started/kdb-x-install.html
  - The datagen module, 2.2.0 or later, where q can find it, for example in
    ~/.kx/mod/kx/datagen: https://github.com/KxSystems/datagen/blob/main/docs/install.md
  - The pyarrow Python package, which writes the Parquet file

Usage:
    python3 samples/datagen/gen_sample_data.py [--out samples/data] [--q /path/to/q]

Files written:
    quote.csv.gz   quote for 2026.03.02, as gzipped delimited text
    quote.parquet  quote for 2026.03.03, as Parquet
    quote          quote for 2026.03.04, as a q-binary table
    trade.csv      100 trades in the kdb+ tick layout (date column plus timespan time column)
    master.csv     reference data, one row for each symbol
"""

from __future__ import annotations

import argparse
import gzip
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

try:
    import pyarrow as pa
    import pyarrow.compute as pc
    import pyarrow.csv as pacsv
    import pyarrow.parquet as pq
except ModuleNotFoundError:
    sys.exit("The pyarrow package is required to write the Parquet file. Install it with: python3 -m pip install pyarrow")

HERE = Path(__file__).resolve().parent
Q_SCRIPT = HERE / "gen_sample_data.q"

QUOTE_TYPES = {
    "sym": pa.string(),
    "time": pa.string(),
    "bid": pa.float64(),
    "ask": pa.float64(),
    "bsize": pa.int64(),
    "asize": pa.int64(),
    "mode": pa.string(),
    "ex": pa.string(),
}

# datagen loads the KDB-X OS module (kx.os) for its streaming function, which this script
# never calls. Older KDB-X releases do not include that module, so datagen fails to load.
# When that happens, the script runs q again with this stand-in on the module path.
OS_MODULE_MISSING = "notfound: kx.os"
OS_STAND_IN = """\
/ Stand-in for the KDB-X OS module, for KDB-X releases that do not include it.
sleep: {[t] '"kx.os is not available in this KDB-X release"};
export: ([sleep])
"""


def find_q(explicit: str | None) -> str:
    """Return the q executable: --q, then PATH, then the default KDB-X location."""
    if explicit:
        return explicit
    on_path = shutil.which("q")
    if on_path:
        return on_path
    default = Path.home() / ".kx" / "bin" / "q"
    if default.exists():
        return str(default)
    sys.exit("Could not find the KDB-X q executable. Add it to PATH or pass --q /path/to/q.")


def start_q(q: str, tmp: Path, out: Path, env: dict[str, str] | None = None) -> subprocess.CompletedProcess:
    try:
        return subprocess.run(
            [q, str(Q_SCRIPT), str(tmp), str(out), "-q"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            check=False,
            env=env,
        )
    except OSError as exc:
        sys.exit(f"Could not run {q}: {exc}")


def env_with_os_stand_in(q: str, tmp: Path) -> dict[str, str]:
    """Return an environment whose module path ends with a stand-in for kx.os."""
    stand_in = tmp / "qpath"
    (stand_in / "kx" / "os").mkdir(parents=True, exist_ok=True)
    (stand_in / "kx" / "os" / "init.q").write_text(OS_STAND_IN, encoding="utf-8")

    roots = [root for root in os.environ.get("QPATH", "").split(os.pathsep) if root]
    if not roots:
        # QPATH is not set, so list the default KDB-X module folders explicitly.
        candidates = [Path.home() / ".kx" / "mod", Path(q).resolve().parent.parent / "mod"]
        roots = list(dict.fromkeys(str(path) for path in candidates if path.is_dir()))
    return dict(os.environ, QPATH=os.pathsep.join([*roots, str(stand_in)]))


def run_q(q: str, tmp: Path, out: Path) -> None:
    """Run the q script, which generates the data and writes the q-native files."""
    result = start_q(q, tmp, out)
    if OS_MODULE_MISSING in result.stdout + result.stderr:
        print("This KDB-X release has no kx.os module. Running q again with a stand-in for it.")
        result = start_q(q, tmp, out, env_with_os_stand_in(q, tmp))

    expected = [out / "quote.csv", tmp / "quote_day2.csv", out / "quote", out / "trade.csv", out / "master.csv"]
    missing = [path.name for path in expected if not path.exists()]
    if result.returncode != 0 or missing:
        (out / "quote.csv").unlink(missing_ok=True)  # do not leave the intermediate file behind
        details = f"exit code {result.returncode}"
        if missing:
            details += f"; not written: {', '.join(missing)}"
        output = (result.stdout + result.stderr).strip() or "q printed no output."
        hint = ""
        if OS_MODULE_MISSING in output:
            hint = "\nThe stand-in for kx.os did not load. Update KDB-X to a release that includes the kx.os module."
        elif "kx.datagen" in output:
            hint = "\nInstall the datagen module under ~/.kx/mod/kx/, or add its parent folder to QPATH."
        sys.exit(f"q did not write the sample files ({details}).\n{output}{hint}")


def write_parquet(csv_path: Path, parquet_path: Path) -> None:
    """Convert the delimited text that q wrote to Parquet."""
    table = pacsv.read_csv(csv_path, convert_options=pacsv.ConvertOptions(column_types=QUOTE_TYPES))
    # q writes 2026-03-03D09:30:00.000000000. Arrow reads the ISO 8601 form, which has a T.
    time = pc.replace_substring(table["time"], "D", "T").cast(pa.timestamp("ns"))
    table = table.set_column(table.schema.get_field_index("time"), "time", time)
    pq.write_table(table, parquet_path, compression="gzip")


def write_gzip(csv_path: Path, gz_path: Path) -> None:
    """Gzip the delimited text. mtime=0 keeps the file identical between runs."""
    with open(csv_path, "rb") as src, open(gz_path, "wb") as dst:
        with gzip.GzipFile(filename="", fileobj=dst, mode="wb", mtime=0) as gz:
            shutil.copyfileobj(src, gz)
    csv_path.unlink()


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate the DB Service sample data from the KDB-X datagen module.")
    parser.add_argument(
        "--out",
        default=str(HERE.parent / "data"),
        help="Output directory (default: samples/data).",
    )
    parser.add_argument(
        "--q",
        default=None,
        help="Path to the KDB-X q executable (default: q on PATH, then ~/.kx/bin/q).",
    )
    args = parser.parse_args()

    q = find_q(args.q)
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name).resolve()
        run_q(q, tmp, out)
        write_parquet(tmp / "quote_day2.csv", out / "quote.parquet")
    write_gzip(out / "quote.csv", out / "quote.csv.gz")

    for name in ("quote.csv.gz", "quote.parquet", "quote", "trade.csv", "master.csv"):
        print(f"Wrote {out / name} ({(out / name).stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
