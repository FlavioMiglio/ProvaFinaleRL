# Digital Logic Design Final Project (Prova Finale di Reti Logiche)

VHDL implementation of a hardware differential filter component developed for the **Prova Finale di Reti Logiche** course at Politecnico di Milano (A.Y. 2024–2025).

The module (`project_reti_logiche`) interfaces with an external 64 KiB byte-addressable RAM, reads configuration parameters and a sequence of signed 8-bit input values, applies either a **3rd-order** or **5th-order** differential filter, and writes the normalized, saturated 8-bit results back to memory.

---

## Component Interface

| Signal | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `i_clk` | `in` | 1 bit | System clock |
| `i_rst` | `in` | 1 bit | Asynchronous active-high reset |
| `i_start` | `in` | 1 bit | Starts computation when high; must remain high until `o_done` is asserted |
| `i_add` | `in` | 16 bits | Base memory address of the input configuration and data |
| `o_done` | `out` | 1 bit | Asserted when computation completes; stays high until `i_start` goes low |
| `o_mem_addr` | `out` | 16 bits | Memory address for read/write operations |
| `i_mem_data` | `in` | 8 bits | Data byte read from memory |
| `o_mem_data` | `out` | 8 bits | Data byte to write to memory |
| `o_mem_en` | `out` | 1 bit | Memory enable signal |
| `o_mem_we` | `out` | 1 bit | Memory write enable signal (`1` = write, `0` = read) |

---

## Memory Layout

Starting at base address `i_add`, memory is organized as follows:

| Offset from `i_add` | Field | Description |
| :--- | :--- | :--- |
| `0` | `K1` | MSB of sequence length `K` (unsigned 16-bit) |
| `1` | `K2` | LSB of sequence length `K` |
| `2` | `S` | Filter order selector (LSB: `0` = 3rd order, `1` = 5th order) |
| `3` – `9` | `C1` – `C7` | 3rd-order filter coefficients (`C1` and `C7` unused) |
| `10` – `16` | `C8` – `C14` | 5th-order filter coefficients |
| `17` – `16 + K` | `W1` – `WK` | Signed 8-bit input sequence |
| `17 + K` – `16 + 2K` | `R1` – `RK` | Signed 8-bit filtered output sequence (written by the component) |

With a 16-bit address space (65,536 bytes), up to $K = \lfloor (65536 - 17) / 2 \rfloor = 32{,}759$ values can be processed in a single run.

---

## Filter Specification

For each output element $i \in [0, K-1]$, the component computes:

$$
R[i] = \frac{1}{n} \sum_{j = -I}^{+I} C_j \cdot W[i + j]
$$

where:
- **3rd-order filter (`S(0) = '0'`)**: $I = 2$, $n = 12$, using coefficients `C2`–`C6`.
- **5th-order filter (`S(0) = '1'`)**: $I = 3$, $n = 60$, using coefficients `C8`–`C14`.
- Out-of-bounds samples ($i + j < 0$ or $i + j \ge K$) are treated as `0`.

### Normalization & Saturation

- **18-bit signed accumulator**: Intermediate sums can reach up to $(-128) \times (-128) \times 7 = 114{,}688$, so accumulation is performed on an 18-bit signed signal (`sum_result`, range $[-131{,}072,\; 131{,}071]$).
- **Shift-based division approximation**:
  - Order 3 ($1/12$): $\frac{1}{16} + \frac{1}{64} + \frac{1}{256} + \frac{1}{1024}$ (arithmetic right shifts by 4, 6, 8, 10; `+4` correction for negative sums to compensate for floor truncation).
  - Order 5 ($1/60$): $\frac{1}{64} + \frac{1}{1024}$ (arithmetic right shifts by 6, 10; `+2` correction for negative sums).
- **8-bit saturation**: The normalized result is clamped to the signed 8-bit range `[-128, 127]` before being written to memory.

---

## Architecture

The design is implemented behaviorally as a **9-state Finite State Machine (FSM)** in a single process with asynchronous reset (`i_rst`) and synchronous transitions on the rising edge of `i_clk`:

| State | Name | Description |
| :--- | :--- | :--- |
| `RST` | Reset | Clears internal registers and outputs; waits for `i_start = '1'`, then transitions to `PR`. |
| `PR` | Parameter Read | Drives `o_mem_addr` and `o_mem_en` to read `K1`, `K2`, `S`, and the relevant filter coefficients. |
| `PRW` | Parameter Read Wait | Waits one clock cycle for memory read latency. |
| `PS` | Parameter Save | Latches `i_mem_data` into `K`, `S`, or `coeff` (skipping unused coefficients based on `S`). Once all parameters are loaded, computes `results_start` and moves to `VR`. |
| `VR` | Value Read | Requests the input sample at `values_start + i + j` from memory. |
| `VRW` | Value Read Wait | Waits one clock cycle for memory read latency. |
| `CALC` | Accumulate & Normalize | Multiplies valid in-range samples by their coefficient and accumulates into `sum_result`. When the window completes (`j = 4`), normalizes, saturates, and initiates the memory write to `results_start + i`. |
| `VWW` | Value Write Wait | Waits for the memory write to complete; loops back to `VR` for the next element or advances to `DONE`. |
| `DONE` | Done | Asserts `o_done = '1'` and holds until `i_start` returns to `'0'`, then returns to `RST`. |

---

## Synthesis Results

Synthesized in **Xilinx Vivado** with sequential FSM encoding and zero inferred latches:

| Resource / Metric | Value |
| :--- | :--- |
| Slice LUTs | 376 (0.28%) |
| &nbsp;&nbsp;LUT as Logic | 368 |
| &nbsp;&nbsp;LUT as Distributed RAM | 8 |
| Slice Registers (Flip-Flops) | 129 (0.05%) |
| Latches | 0 |
| Worst Negative Slack (WNS) | ~10 ns (at 20 ns clock period) |

---

## Simulation & Testing

The component passes both **behavioral** and **post-synthesis functional** simulations across all testbenches, including edge cases such as maximum memory utilization ($K = 32{,}759$), extreme intermediate accumulation values, mid-computation asynchronous resets, and consecutive runs without reset.

### Included Testbenches

- **`tb2425.vhd`**: Official course example testbench verifying protocol compliance and 3rd-order filtering on $K = 24$ input values.
- **`mark2.vhd`**: Extended stress testbench testing both 3rd- and 5th-order filters on large datasets, saturation/truncation, non-zero unused coefficients (`C1`/`C7`) in 3rd-order mode, asynchronous reset mid-computation, and back-to-back runs without reset.

### Running with GHDL

```bash
# Analyze design and testbench
ghdl -a project_reti_logiche.vhd tb2425.vhd

# Elaborate and run
ghdl -e tb2425
ghdl -r tb2425
```
## Repository Structure

```text
.
├── project_reti_logiche.vhd  # Main VHDL design (entity + behavioral FSM architecture)
├── tb2425.vhd                # Course example testbench
├── mark2.vhd                 # Multi-scenario stress testbench
├── report.pdf                # Final project report (Italian)
└── relazione.tex             # LaTeX source for the project report
```

---

## Author

**Flavio Migliorati** — Politecnico di Milano, A.Y. 2024–2025
