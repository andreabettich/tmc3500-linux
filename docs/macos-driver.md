# macOS CUPS queue

This experimental Apple Silicon driver exposes `Epson TM-C3500` to macOS applications, with
the CUPS queue identifier `Epson-TM-C3500` for `lp`.
The user reported a successful physical print through the installed queue, as well as an earlier
successful print using the direct-send script. Other media sizes, colour, cutting, alignment,
barcode scan quality and real-printer fault recovery remain unverified.

The queue defaults to 106 x 275 mm gap labels, matte, Quality Mode 1 (720 x 360 dpi), bidirectional,
banding reduction off and cut after each page. Prepare the PDF at that media size. The queue is
private to this Mac and is not set as the default printer.

## Install

These commands modify system CUPS files and create a queue. Run them only when ready to authorize
installation. You need the Rust toolchain from `rust-toolchain.toml`, administrator access, and the
printer's IPv4 address. For a prebuilt archive, the release binaries are included, so Rust and the
`cargo build` step are not required. These commands do not send a test print.

```sh
cargo build --release -p rastertotmc3500 -p tmc3500-backend -p tmc3500ctl
sudo sh packaging/macos/install.sh 192.0.2.50
lpstat -p Epson-TM-C3500 -l
```

Replace `192.0.2.50` with the printer's address. The installer refuses to overwrite an existing
queue or driver files. It installs its filter and root-run backend in `/usr/libexec/cups/`, its
binaries, tables and configuration in `/Library/Printers/TMC3500/`, and persistent restart markers
in `/private/var/db/tmc3500-macos/`. The backend is root-run so CUPS can write protected restart
markers; do not make these files or directories writable by untrusted users.
The backend requires the installed configuration to retain its exact `state_dir` setting; otherwise
it stops the queue instead of falling back to another marker location.

An existing `TM-C3500-Badge` installation is not renamed or upgraded by these scripts. The installer
refuses to overwrite it, and the uninstaller refuses to remove the driver while that queue exists.

The installer depends on these macOS CUPS paths being writable by an administrator. A future macOS
update may change CUPS, its sandbox rules, or legacy PPD support. If installation fails, do not
disable system protections; inspect the error and the CUPS log. If files were installed before a
failure, the uninstall command below removes only this driver's known files.

## Print from an app

Select `Epson TM-C3500` as the destination through your application's printing API and submit the
prepared PDF without displaying its print panel. The exact API depends on the app's framework. An
application can also execute `/usr/bin/lp` as a process with these separate arguments:

```sh
lp -d Epson-TM-C3500 -- /absolute/path/to/badge.pdf
```

This submits one copy without a dialog. An exit code of zero and the returned job ID mean **queued**,
not physically printed. Monitor it with `lpstat -W not-completed -o Epson-TM-C3500`. Avoid creating
another job in response to a timeout or ambiguous result: it could duplicate a printed badge.

## Held or interrupted jobs

The backend creates and synchronizes a persistent marker before connecting. It holds a job instead
of resending after an interruption, a stall, or an unexpected restart; it also refuses to send if
it cannot create the marker. On macOS, if the printer does not close its connection after receiving
data, the job is held rather than assumed complete. Network completion is not proof of printing.
SNMP may be unavailable, in which case status is degraded and reported in the log.

Inspect the printer and its output before taking action. If the badge printed, cancel the held job:

```sh
cancel Epson-TM-C3500-JOBNUMBER
```

If a reprint is explicitly required after checking output, use the driver's release command; it
removes the marker only for the selected job and resumes that CUPS job. Its held-job detection has
not yet been verified against an installed macOS queue. This **will reprint** the job if it succeeds:

```sh
sudo /Library/Printers/TMC3500/bin/tmc3500ctl \
  --config /Library/Printers/TMC3500/tmc3500.toml \
  release-held-jobs --queue Epson-TM-C3500 --job JOBNUMBER
```

Do not delete a marker or resubmit under a new ID merely because the app timed out. Markers for
cancelled jobs are retained for safety. Never remove the state directory while a job is unresolved.

## Uninstall

Resolve or cancel all queued and held jobs first. Then:

```sh
sudo sh packaging/macos/uninstall.sh
```

The script rejects new jobs and refuses to delete a queue that still has jobs or no longer points to
this backend. If it refuses because jobs remain, it leaves the queue rejecting new submissions;
after resolving them, rerun it or use `sudo cupsaccept Epson-TM-C3500` to restore acceptance.
The uninstall removes only this driver's files and queue, and deliberately leaves
`/private/var/db/tmc3500-macos/` and its markers for manual review.

## Verification without printing

`sh tools/tests/macos-ppd.sh` checks queue defaults and PPD syntax; `sh
tools/tests/macos-filter-wrapper.sh` checks that filter failures cannot leak a partial job. For an
end-to-end offline check, build `tmc3500-fakeprinter` in release mode and run `python3
tools/tests/macos-cups-offline.py`. It generates a synthetic PDF, uses native `cupsfilter` and a
local fake printer, and exercises interruption and restart. These checks do not validate physical
print quality or real-printer fault recovery.
