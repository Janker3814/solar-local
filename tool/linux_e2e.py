"""Verify that the Linux release reads EMMA, archives data and reconnects."""

import argparse
from contextlib import closing, contextmanager
from ipaddress import ip_address, ip_network
import json
import os
from pathlib import Path
import select
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
from time import monotonic, sleep


ROOT = Path(__file__).resolve().parents[1]
SERIAL = "SITE-TEST"


def local_address():
    interfaces = json.loads(
        subprocess.check_output(["ip", "-j", "-4", "addr", "show", "scope", "global"])
    )
    private_networks = [ip_network(network) for network in
                        ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]
    for interface in interfaces:
        for entry in interface["addr_info"]:
            address = ip_address(entry["local"])
            if any(address in network for network in private_networks):
                return str(address)
    raise SystemExit("The fixture requires a private IPv4 address on this computer.")


@contextmanager
def process(command, **kwargs):
    with subprocess.Popen(command, **kwargs) as child:
        try:
            yield child
        finally:
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


def wait_for_reading(app, database, after=0):
    deadline = monotonic() + 15
    while monotonic() < deadline:
        if app.poll() is not None:
            raise RuntimeError(f"Solaranlage exited with code {app.returncode}")
        if database.exists():
            with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
                # The file can appear before the app commits its initial schema.
                if db.execute("SELECT 1 FROM sqlite_master WHERE name = 'samples'").fetchone():
                    row = db.execute(
                        "SELECT observed_ms, reading FROM samples "
                        "WHERE serial = ? AND observed_ms > ? ORDER BY observed_ms DESC LIMIT 1",
                        (SERIAL, after),
                    ).fetchone()
                    if row:
                        return row[0], json.loads(row[1])
        sleep(0.1)
    raise TimeoutError("The Linux app did not archive a new EMMA reading.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dart", default="dart")
    parser.add_argument("--app", type=Path,
                        default=ROOT / "build/linux/x64/release/bundle/solaranlage")
    args = parser.parse_args()
    app = args.app.resolve()
    address = local_address()

    # A release can start without wiring the desktop database or network layer.
    # Require the expected values on disk and a fresh sample after restart.
    with TemporaryDirectory(prefix="solaranlage-e2e-") as directory:
        data = Path(directory) / "data"
        support = data / "de.rctmonitor.rct_monitor"
        support.mkdir(parents=True)
        database = support / "rct-monitor.sqlite"
        env = dict(os.environ, XDG_DATA_HOME=str(data),
                   XDG_CONFIG_HOME=f"{directory}/config",
                   XDG_CACHE_HOME=f"{directory}/cache")
        log_path = Path(directory) / "app.log"
        with process([args.dart, str(ROOT / "tool/emma_test_server.dart"), address],
                     stdout=subprocess.PIPE, text=True, cwd=ROOT) as server:
            if not select.select([server.stdout], [], [], 15)[0]:
                raise TimeoutError("The EMMA fixture did not start.")
            port = int(server.stdout.readline())
            profile = {"address": address, "serial": SERIAL, "manufacturer": "huawei",
                       "port": port, "unitId": 0, "huaweiMode": "emma"}
            (support / "shared_preferences.json").write_text(json.dumps({
                "flutter.inverterProfilesV2": json.dumps({"active": SERIAL, "profiles": [profile]}),
            }), encoding="utf-8")
            try:
                observed = 0
                with log_path.open("w", encoding="utf-8") as log:
                    for phase in ("first start", "restart"):
                        with process([str(app)], env=env, stdout=log,
                                     stderr=subprocess.STDOUT) as running:
                            observed, reading = wait_for_reading(running, database, observed)
                            details = reading["details"]
                            actual = (reading["solar"], reading["home"], reading["grid"],
                                      reading["charge"], details["emmaInverter2AcWatts"],
                                      details["emmaInverter3AcWatts"], details["wallboxWatts"])
                            if actual != (1200, 3400, 2000, 0.7, 600, 800, 11000):
                                raise AssertionError(f"Unexpected {phase} reading: {actual}")
                            print(f"Passed {phase}: archived EMMA, both inverters and wallbox")
            except Exception:
                print(log_path.read_text(encoding="utf-8"))
                raise


if __name__ == "__main__":
    main()
