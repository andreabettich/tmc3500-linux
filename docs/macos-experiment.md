# macOS direct-printing experiment

This experimental command-line path builds natively on Apple Silicon. It does not install a system
driver or create a CUPS queue. Rendering is offline; the separate send command connects to the
specified printer. A user reported one successful real-printer print. For the experimental macOS
CUPS queue, see [macos-driver.md](macos-driver.md).

```sh
cargo build --release -p rastertotmc3500 -p tmc3500-backend
sh tools/macos-render-badge.sh /path/to/badge.pdf /path/to/new-output.prn
```

The output must not already exist. Both the temporary files and output contain the PDF's contents;
protect and delete them appropriately. The script uses the local macOS `cupsfilter` and the
repository's PPD and fitted colour table. It fixes the job to 106 x 275 mm, die-cut gap, matte,
Quality Mode 1 (720 x 360 dpi), bidirectional, no banding reduction, portrait and cut each page.
Use a PDF prepared for that media size; the script does not add fitting or scaling options.
It refuses to save the job if the colour table cannot be loaded.
`CUPS_FILTER_BIN` and `TMC3500_FILTER_BIN` can select other local executables for testing.

On the development Mac, `cgpdftoraster` emitted 8-bit RGB CUPS raster at 720 x 360 dpi, and the
native filter generated a complete job using `matte-q1-preferred.lut`. For the supplied example,
the job's entire pre-raster command sequence matched the Windows network capture after masking the
timestamp and host/job identification. The decoded pages both measured 2950 x 3898 device pixels,
but their rasters differed by 4,813,508 dots in the project's comparison tool. The sources and dither
may differ; this is not evidence of equivalent colour or physical output. Paper positioning, cutting
and barcode readability also remain unverified. The original PDF and capture are not distributed.

## Direct Ethernet send

Before sending, create a private, persistent state directory and a TOML configuration file. Set
`state_dir` to the absolute path of that directory:

```toml
[alerts]
state_dir = "/absolute/path/to/private/tmc3500-state"
dir = "/absolute/path/to/private/tmc3500-alerts"
```

The state directory must already exist and remain writable across invocations; the optional alerts
directory may be absent. Keep the state directory and configuration private and do not share the
state directory between unrelated queues or printers. Then, only when authorized to print:

```sh
sh tools/macos-send-job.sh 'tmc3500://192.0.2.50:9100' badge-001 \
  /path/to/config.toml /path/to/new-output.prn
```

Replace the example address with the printer's address. Choose a unique job ID of at most 32 ASCII
letters, digits, underscores or hyphens, and retain the same ID for that job. The backend reserves a
durable marker before any connection. An existing marker or an unwritable state directory holds the
job without sending; connection loss or a stall after sending also holds it. **Never change the ID to
retry a held job:** first inspect the actual printer output. Only after an operator confirms a
reprint is needed should they remove that job's `partial-job-<id>` marker and explicitly resubmit.
Running the command again after a successful job will print it again.

On macOS, the Linux `/proc/net/tcp*` send-queue check is unavailable. The backend waits for the peer
to close the connection; if it does not, the job is held rather than assumed delivered. The captured
Windows session also closed its sending side before the printer closed its side. A completed network
send is not proof of physical printing. SNMP may be unavailable; the backend logs that status is
degraded. A local fake printer received the generated badge job byte-for-byte, and a simulated
mid-job disconnect was held on restart without re-sending.

The user also reported a successful physical print through the installed CUPS queue. Other media
sizes, failure behavior, cuts, colour and barcode readability remain unverified. The monitor's
systemd packaging remains Linux-specific.
