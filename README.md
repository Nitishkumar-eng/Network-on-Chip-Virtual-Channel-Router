# ![Network-on-Chip router with virtual channels · 122,632 packets delivered](docs/overview.svg)

[![Mesh verification and physical design](https://github.com/Nitishkumar-eng/Network-on-Chip-Virtual-Channel-Router/actions/workflows/noc.yml/badge.svg?branch=main)](https://github.com/Nitishkumar-eng/Network-on-Chip-Virtual-Channel-Router/actions/workflows/noc.yml) [![MIT](https://img.shields.io/badge/license-MIT-087f70)](LICENSE)

**[When does adaptive routing increase latency?](#traffic-measurements)**  
[Router](#router-architecture) · [Run locally](#reproduce) · [Engineering portfolio](https://github.com/Nitishkumar-eng)

A synthesizable SystemVerilog wormhole router connects 4 or 16 endpoints in a square mesh. It supports one or two virtual channels (VCs) per port, credit flow control and two minimal routing policies. The same RTL drives traffic simulation, UVM verification and single-router physical design.

At 0.15 offered packets per source per cycle on the 4×4 uniform XY trace, adding a second four-slot VC raised delivered throughput by **9.6%**. It also nearly doubled mapped cell area. Adaptive routing helped some hotspot cases and increased latency under heavy uniform traffic.

[RTL](rtl/mesh.sv) · [64 measured cases](reports/results.csv) · [Area and timing](reports/ppa.csv) · [Passing workflow and artifacts](https://github.com/Nitishkumar-eng/Network-on-Chip-Virtual-Channel-Router/actions/runs/49244211015)

## Router architecture

```mermaid
flowchart TD
    A[North / South / East / West / Local] --> B[Per-input VC FIFOs]
    B --> C[Head routing or saved body route]
    D[Downstream credit counters] --> C
    C --> E[Round-robin VC selection per input]
    F[Output VC ownership] --> E
    E --> G[Round-robin grants per output]
    G --> H[5 × 5 crossbar]
    G -->|Reserve on head, release on tail| F
    G -->|Dequeue and return credit| B
    H --> I[Neighbor links]
    H --> J[Local sink]
    I -->|Returned credits| D
```

The [router](rtl/router.sv) transfers at most one 32-bit flit per physical input and output each cycle. A winning head reserves a specific output VC. Body flits follow its recorded route even if the input queue temporarily empties. The tail releases the reservation. Another VC can use the physical link while the first packet waits.

Each inter-router output VC starts with DEPTH credits. Sending consumes one, and a downstream dequeue returns one. A reserved VC or exhausted credit count prevents a new head from using that VC. Input arbiters select among eligible VCs before output arbitration. This two-stage choice can leave a usable output idle if the selected VC loses contention.

### Endpoint contract

| Signal or parameter | Meaning |
|---|---|
| SIDE, VCS, DEPTH | 2 or 4 tiles per side, 1 or 2 VCs, 2–8 flits per input VC. Defaults are 2, 2, 4. |
| Tile index | y × SIDE + x, increasing east and south. Tile i uses bits 32i through 32i+31 of each packed data bus. |
| reset, adaptive | Synchronous active-high reset clears all routers. Set adaptive low for XY or high for west-first. Change policy only after draining. |
| inject, ready, inject_vc | Transfer on inject and ready together. Hold data and VC stable while stalled. Use VC 0 in single-channel mode. |
| accept, eject, eject_vc | Assert accept independently of eject. Eject indicates a completed transfer on the reported VC. |
| Flit format | Bit 31 head, bit 30 tail, both set for a single flit. Head bits 29–28 carry destination Y and 27–26 carry X. Tests use bits 25–6 for tag and 5–0 for sequence. |

Use valid coordinates, keep a packet on one VC end to end and finish each packet before starting another on the same input VC. The design trusts well-formed sources.

### Routing and deadlock safety

**XY** completes the X dimension before Y. **West-first** completes all required westward movement first. If east and a vertical hop both reduce Manhattan distance, the router chooses vertical only when it has more available credits. Reserved channels score zero. Ties go east.

A dependency cycle containing westward movement would require turning into west, which the policy forbids. Without west, a cycle cannot contain east in a non-wrapping mesh. A vertical-only cycle would require a U-turn. Fixed VC assignment prevents cross-VC dependencies. XY also forbids switching from Y back to X.

The [graph audit](analysis/audit.py) enumerates every legal nonlocal path in the Python model and topologically sorts directed link dependencies. All four graphs were acyclic, including 492 legal 4×4 west-first paths over 48 directed links. The argument assumes eventual sink service and sources that supply tails. It covers routing dependencies, with no formal RTL starvation bound or endpoint protocol guarantee.

## Traffic measurements

![Throughput and p95 packet latency at four offered loads for uniform and hotspot traffic](reports/traffic.svg)

Selected 4×4 results at **0.15 packets/source/cycle**, four slots per VC. Latency is in cycles and throughput in flits/node/cycle.

| Traffic | Mode | VCs | Mean | p95 | Throughput | Blocked | Buffer use |
|---|---|---:|---:|---:|---:|---:|---:|
| Uniform | XY | 1 | 21.66 | 49 | 0.48916 | 74.94% | 44.19% |
| Uniform | XY | 2 | 24.64 | 58 | 0.53604 | 83.90% | 27.82% |
| Uniform | West-first | 2 | 27.04 | 65 | 0.53237 | 85.65% | 30.79% |
| Hotspot | XY | 2 | 73.87 | 266 | 0.14287 | 97.96% | 25.57% |
| Hotspot | West-first | 2 | 75.42 | 273 | 0.14526 | 98.13% | 26.78% |

Two VCs reduced uniform XY source stalls from 49.60% to 38.02%. More packets entered the mesh, so mean time inside rose while mean delay from scheduled injection fell from 205.08 to 121.94 cycles. The lower buffer percentage uses twice as many available slots.

The hotspot concentrates traffic on tile 0. Multiple paths cannot increase its local ejection bandwidth. At the highest offered rate (0.225), west-first brought hotspot p95 down from 303 to 283 cycles, while uniform p95 rose from 61 to 71. Results reflect a single paired seed per configuration.

### Measurement protocol

- [Workload generator](bench/reference.py) uses Bernoulli arrivals for 1,600 cycles, seed 2027, 2–6 flits per packet and alternating VC assignment. Uniform traffic excludes self. Hotspot redirects half the draws from nonzero sources to tile 0. Sinks periodically stall. Routing modes replay identical offers.
- [Benchmark runner](bench/run.py) crosses two sizes, two VC counts, two distributions, four rates and two policies. Throughput and occupancy use cycles 320–1599. Packet latency runs from accepted head to delivered tail, including drain. Offered latency starts at the scheduled time. Overloaded finite traces can accumulate large source queues.
- Blocked measures router-cycles with at least one nonempty VC blocked by ownership, credits or sink readiness. Arbitration-only losses are excluded. Buffer use averages occupied slots across all provisioned FIFOs including boundary ports. Source stalls measure blocked injection per node-cycle.

## Verification and ordering

The [Verilator bench](tb/traffic.sv) logs injections, hops, deliveries and occupancy. An independent [Python packet oracle](bench/reference.py) checks payloads, legal turns, path consistency, VC delivery, reservation continuity, sequence, conservation and complete drain. RTL assertions check queue and credit bounds.

**122,632 packets / 488,536 flits** across the 64 replays drained with zero observed loss, duplication or within-packet ordering failures. A failed check stops the run before a passing CSV row is written.

**For ordered traffic, use XY and pin each flow to one VC.** XY recorded zero same-flow overtakes. West-first recorded 112 completions with a tag below the highest previously delivered tag for the same source, destination and VC. Different VCs can also overtake one another. Applications requiring adaptive delivery in order need endpoint resequencing.

- [Directed audit](reports/audit.txt) checks 384 XY packets of lengths 1–8 on a 4×4 mesh. The oracle also rejects separate injected loss, duplication and order errors.
- [UVM test](tb/uvm.sv) exercises a 2×2 adaptive mesh under backpressure with 160 packets and 720 flits. The [normal run](reports/uvm.txt) had zero UVM errors or fatals. A negative control corrupts the observed VC and requires exactly one scoreboard error.

## Single-router synthesis and placement

Yosys 0.52 and ABC map flip-flop buffers and logic to Nangate45 typical cells. OpenSTA uses a [10 ns clock](physical/constraints.sdc), 0.1 ns uncertainty, 0.5 ns I/O delays and 5 fF output loads. Period estimates subtract setup slack from the target. These are pre-placement comparisons across six builds.

| Slots per VC | 1 VC area (µm²) | 2 VC area (µm²) | 1 VC period (ns) | 2 VC period (ns) |
|---:|---:|---:|---:|---:|
| 2 | 9,947 | 19,124 | [2.669](reports/v1d2.rpt) | [3.130](reports/v2d2.rpt) |
| 4 | 12,740 | 24,917 | [2.713](reports/v1d4.rpt) | [3.179](reports/v2d4.rpt) |
| 8 | 18,462 | 36,496 | [2.697](reports/v1d8.rpt) | [3.176](reports/v2d8.rpt) |

At four slots per VC, two channels cost 95.6% more cell area. Holding storage at eight slots per input, two four-slot channels cost 35.0% more than one eight-slot channel.

[OpenROAD placement](reports/placement.rpt) for the two-VC, depth-four router reported **25,021 µm² cell area**, **35% utilization** and **+6.895 ns setup slack** after repair and detailed placement. Timing uses placement-estimated parasitics and an ideal clock. Full mesh layout, clock tree synthesis, routing and signoff extraction remain outside these measurements.

## Reproduce

Use Linux with Python 3.12, GNU Make, g++, Bash and Git. Run from the repository root with Python assertions enabled.

```bash
python3 -m pip install verilator==5.48.0
make test
python3 analysis/audit.py
python3 analysis/plot.py

git clone https://github.com/accellera-official/uvm-core.git
git -C uvm-core checkout 78c06547a2a0a29b3dc9dcafae62b75b2ff61544
make uvm
```

The test target rebuilds four mesh variants and compares all results with the committed CSV. Use make bench to reuse builds. The chart reads the committed results.

For physical design, install Debian trixie packages yosys=0.52-2, opensta, curl and ca-certificates alongside Python and Make. Run `make synth` for the sweep or `make place` for synthesis plus placement with Docker. The [workflow](.github/workflows/noc.yml) gives the container commands, compares both CSVs and uploads logs, timing reports and the placed DEF.

[MIT license](LICENSE) for original project code. External tools, cell libraries and UVM retain their respective licenses.
