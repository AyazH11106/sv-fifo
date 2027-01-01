# SystemVerilog FIFO with a self-checking testbench

An 8-entry, 8-bit synchronous FIFO, and a testbench that checks it automatically with random traffic.

## Files
- `fifo.sv`: the FIFO. It uses a valid/ready handshake on both sides and a synchronous reset.
- `tb.sv`: the testbench.
- `regress.py`: builds the testbench and runs it with many random seeds.

## How the testbench checks the FIFO
- **Scoreboard:** a SystemVerilog queue holds the correct contents. Every word read from the FIFO is compared with it, and nothing may be left over at the end.
- **Assertions:** the count never goes above 8, and the output holds steady while the reader isn't ready.
- **Coverage counters:** each run must reach full, empty, and a read and write in the same cycle, or it fails.
- **Random traffic:** 2,000 cycles per seed. Writes outpace reads for the first 1,500 so the FIFO fills, then reads outpace writes so it empties.

## Running it
You need Verilator 5 or newer, a C++ compiler, make and Python 3. On Windows, use the MSYS2 UCRT64 terminal.

```bash
python3 regress.py                 # 50 seeds
python3 regress.py --bug all       # plant each bug and check that it is caught
python3 regress.py --bug overflow  # just one bug
```

A failed seed prints the command that replays it. Adding `+trace` saves a waveform to `wave.vcd`.

## Planted bugs
To test the testbench, `regress.py` breaks a copy of `fifo.sv` in three ways. Each bug ran with 50 seeds, and the table shows which check stopped each run first.

| Bug | What changes | Caught by |
| --- | --- | --- |
| Overflow | `in_ready` stays high when the FIFO is full | Count assertion (50 of 50) |
| Lost data | The read pointer moves when `out_ready` is low | Stable-output assertion (50 of 50) |
| Wrong count | A read and a write in the same cycle counts as only a write | Stable-output assertion (24 of 50), scoreboard (26 of 50) |

## Not tested
- Reset in the middle of traffic
- Other widths and depths
