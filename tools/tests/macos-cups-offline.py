#!/usr/bin/env python3
"""Exercise the macOS CUPS filter and backend with a synthetic PDF and loopback printer."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def pdf() -> bytes:
    content = b"0.1 0.4 0.8 rg 40 400 180 250 re f\n"
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300.47244 779.52756] /Contents 4 0 R >>",
        b"<< /Length %d >>\nstream\n" % len(content) + content + b"endstream",
    ]
    result = bytearray(b"%PDF-1.4\n")
    offsets = []
    for i, obj in enumerate(objects, 1):
        offsets.append(len(result))
        result.extend(b"%d 0 obj\n" % i + obj + b"\nendobj\n")
    xref = len(result)
    result.extend(b"xref\n0 5\n0000000000 65535 f \n")
    for offset in offsets:
        result.extend(b"%010d 00000 n \n" % offset)
    result.extend(b"trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % xref)
    return bytes(result)


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def mask(job):
    job = bytearray(job)
    for tag, size in ((b"TI\x08\x00", 8), (b"JH\x0c\x00", 12)):
        pos = job.index(tag) + 4
        job[pos:pos + size] = bytes(size)
    return job


def main():
    if os.uname().sysname != "Darwin":
        raise SystemExit("This test requires macOS CUPS.")
    for name in ("rastertotmc3500", "tmc3500", "tmc3500-fakeprinter"):
        if not (ROOT / "target/release" / name).is_file():
            raise SystemExit(f"Build target/release/{name} first.")

    with tempfile.TemporaryDirectory(prefix="tmc3500-cups-test-") as directory:
        tmp = Path(directory)
        source = tmp / "badge.pdf"
        source.write_bytes(pdf())
        wrapper = tmp / "filter"
        wrapper.write_text(
            (ROOT / "packaging/macos/rastertotmc3500mac").read_text()
            .replace("/Library/Printers/TMC3500/bin/rastertotmc3500",
                     str(ROOT / "target/release/rastertotmc3500"))
            .replace("/Library/Printers/TMC3500/colour", str(ROOT / "packaging/colour"))
        )
        wrapper.chmod(0o700)
        ppd = tmp / "queue.ppd"
        generated = run("sh", str(ROOT / "packaging/macos/make-ppd.sh"),
                        capture_output=True, text=True).stdout
        ppd.write_text(generated.replace("rastertotmc3500mac", str(wrapper)))
        queue_job = tmp / "queue.prn"
        with queue_job.open("wb") as out:
            run("/usr/sbin/cupsfilter", "-e", "-p", str(ppd), "-m", "printer/foo",
                str(source), stdout=out, stderr=subprocess.PIPE)
        direct_job = tmp / "direct.prn"
        run("sh", str(ROOT / "tools/macos-render-badge.sh"), str(source), str(direct_job),
            stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        assert mask(queue_job.read_bytes()) == mask(direct_job.read_bytes())

        for scenario in ("normal", "drop"):
            state = tmp / ("state-" + scenario)
            state.mkdir()
            store = tmp / ("jobs-" + scenario)
            store.mkdir()
            args = [str(ROOT / "target/release/tmc3500-fakeprinter"),
                    "--job-port", "0", "--snmp-port", "0", "--store-dir", str(store)]
            if scenario == "drop":
                args.extend(["--drop-after", "4096"])
            fake = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                    stderr=subprocess.PIPE, text=True)
            try:
                match = re.search(r"job port (\d+), SNMP port (\d+)", fake.stderr.readline())
                if not match:
                    raise AssertionError("Fake printer failed to start")
                config = tmp / ("config-" + scenario)
                config.write_text(
                    '[snmp]\ntimeout_ms = 200\nretries = 0\n'
                    '[backend]\nio_timeout_ms = 300\nstatus_interval_ms = 100\n'
                    'stall_timeout_ms = 2000\ndrain_timeout_ms = 1000\n'
                    f'[alerts]\ndir = "{tmp}/no-alerts"\nstate_dir = "{state}"\n'
                )
                backend = tmp / ("backend-" + scenario)
                backend.write_text(
                    (ROOT / "packaging/macos/tmc3500mac").read_text()
                    .replace("/Library/Printers/TMC3500/tmc3500.toml", str(config))
                    .replace("/private/var/db/tmc3500-macos", str(state))
                    .replace("/Library/Printers/TMC3500/bin/tmc3500",
                             str(ROOT / "target/release/tmc3500"))
                )
                backend.chmod(0o700)
                env = os.environ.copy()
                env["DEVICE_URI"] = (f"tmc3500mac://127.0.0.1:{match[1]}/"
                                     f"?snmp-port={match[2]}")
                cmd = ["sh", str(backend), "42", "user", "badge", "1", "", str(queue_job)]
                valid_config = config.read_text()
                config.write_text("")
                rejected = subprocess.run(cmd, env=env, capture_output=True, timeout=15)
                assert rejected.returncode == 4, rejected.stderr.decode(errors="replace")
                assert not list(store.glob("job-*.prn"))
                config.unlink()
                rejected = subprocess.run(cmd, env=env, capture_output=True, timeout=15)
                assert rejected.returncode == 4, rejected.stderr.decode(errors="replace")
                config.write_text(valid_config)
                result = subprocess.run(cmd, env=env, capture_output=True, timeout=30)
                marker = state / "partial-job-42"
                if scenario == "normal":
                    jobs = list(store.glob("job-*.prn"))
                    assert result.returncode == 0, result.stderr.decode(errors="replace")
                    assert len(jobs) == 1 and jobs[0].read_bytes() == queue_job.read_bytes()
                    assert not marker.exists()
                else:
                    assert result.returncode == 3, result.stderr.decode(errors="replace")
                    assert marker.exists()
                    again = subprocess.run(cmd, env=env, capture_output=True, timeout=15)
                    assert again.returncode == 3 and b"already partially sent" in again.stderr
                    assert not list(store.glob("job-*.prn"))
            finally:
                fake.terminate()
                try:
                    fake.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    fake.kill()
                    fake.wait()
        print("CUPS PDF conversion, fake delivery and interrupted-job hold passed.")


if __name__ == "__main__":
    main()
