# SystemVerilog FIFO with a self-checking testbench

An 8-entry, 8-bit synchronous FIFO, and a testbench that checks it automatically with random traffic.

[![tests](https://github.com/AyazH11106/sv-fifo/actions/workflows/test.yml/badge.svg)](https://github.com/AyazH11106/sv-fifo/actions/workflows/test.yml)

## Files
- `fifo.sv`: the FIFO. It uses a valid/ready handshake on both sides and a synchronous reset.
- `tb.sv`: the testbench.
- `regress.py`: builds the testbench and runs it with many random seeds.

## How the testbench checks the FIFO
- **Scoreboard:** a SystemVerilog queue holds the correct contents. Every word read from the FIFO is compared with it, and nothing may be left over at the end.
- **Flag checks:** on every clock edge, `in_ready` must be high exactly when the queue has room, and `out_valid` exactly when it isn't empty.
- **Assertions:** the count never goes above 8, and the output holds steady while the reader isn't ready.
- **Coverage counters:** each run must reach full, empty, and a read and write in the same cycle, or it fails.
- **Random traffic:** 2,000 cycles per seed. Writes outpace reads for the first 1,500 so the FIFO fills, then reads outpace writes so it empties. Between the two phases the FIFO is reset once, while it still holds words.

## Running it
You need Verilator 5 or newer, a C++ compiler, make and Python 3. On Windows, use the MSYS2 UCRT64 terminal.

```bash
python3 regress.py                 # 50 seeds
python3 regress.py --bug all       # plant each bug and check that it is caught
python3 regress.py --bug overflow  # just one bug
```

A failed seed prints the command that replays it. Adding `+trace` saves a waveform to `wave.vcd`.

## Results
All 50 seeds pass, and each of the five planted bugs is caught on all 50 seeds. The full output is in [docs/results.txt](docs/results.txt), and GitHub reruns both tests on every push.

**Working FIFO, seed 1.** `A1`, `B2` and `C3` go in, and the same three come out in order. Random traffic then starts, and `count` climbs to 8. At that point `in_ready` drops, so no more words are accepted.

![Waveform of the working FIFO: three words in and out, then count climbs to 8 and in_ready drops](docs/waveform.png)

**Overflow bug, seed 1.** The same traffic, but `in_ready` stays high when `count` is 8. On the next clock edge the flag check sees that the FIFO says it has room when it is full, and stops the run.

![Waveform of the overflow bug: count reaches 8 but in_ready stays high](docs/overflow.png)

## Planted bugs
To test the testbench, `regress.py` breaks a copy of `fifo.sv` in five ways. Each bug ran with 50 seeds, and the table shows which check stopped each run first. Only that first check is listed, so checks that would have fired later get no credit.

| Bug | What changes | Caught by |
| --- | --- | --- |
| Overflow | `in_ready` stays high when the FIFO is full | `in_ready` flag check (50 of 50) |
| Lost data | The read pointer moves when `out_ready` is low | Stable-output assertion (50 of 50) |
| Wrong count | A read and a write in the same cycle counts as only a write | `in_ready` flag check (42 of 50), `out_valid` flag check (8 of 50) |
| Early full | `in_ready` drops with one slot still free | `in_ready` flag check (50 of 50) |
| No reset | Reset does nothing | `in_ready` flag check (30 of 50), `out_valid` flag check (20 of 50) |

The first version of the testbench missed the last two bugs. That is why the flag checks and the mid-traffic reset were added.

## Not tested
- Resets longer than one cycle, or several resets in one run
- Other widths and depths
