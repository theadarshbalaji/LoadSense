<div align="center">

<img src="assets/banner.svg" alt="LoadSense: FPGA-accelerated edge AI for peak demand shaving" width="100%"/>

<br/>

[![RTL simulation](https://github.com/theadarshbalaji/LoadSense/actions/workflows/simulate.yml/badge.svg)](https://github.com/theadarshbalaji/LoadSense/actions/workflows/simulate.yml)
![Verilog](https://img.shields.io/badge/RTL-Verilog-8a9a1a?style=flat-square)
![FPGA](https://img.shields.io/badge/FPGA-Kintex--7-b8c42a?style=flat-square)
![Python](https://img.shields.io/badge/ML-scikit--learn-ff3d81?style=flat-square&logo=python&logoColor=white)
![Hackathon](https://img.shields.io/badge/AMD%20%C3%97%20IEEE-FPGA%20Hackathon%202026-5f6b12?style=flat-square)

**[Demo video](#-demo) · [How it works](#-how-it-works) · [Results](#-results) · [Run it](#-run-it-yourself) · [Technical report](docs/LoadSense_Technical_Report.md)**

</div>

---

LoadSense is a smart-energy controller that runs **entirely in FPGA logic**. A tiny neural network looks at the last 16 power readings and predicts whether the *next* one will spike above the 85th-percentile demand level. If it will, a hardware controller acts on the relays straight away. Critical loads (medical equipment, fridge) stay on the grid, and non-critical loads (washer, EV charger) are **shed**, **rescheduled**, or **shifted to solar or battery**.

It needs no cloud or microcontroller: inference to relay decision takes **950 ns at 100 MHz** and uses **one DSP slice**.

<table>
<tr>
<td align="center"><b>950 ns</b><br/><sub>prediction latency<br/>(95 cycles @ 100 MHz)</sub></td>
<td align="center"><b>96.95%</b><br/><sub>test accuracy</sub></td>
<td align="center"><b>93%</b><br/><sub>recall on demand spikes</sub></td>
<td align="center"><b>285 LUT · 146 FF</b><br/><sub>1 DSP, under 1% of a Kintex-7</sub></td>
<td align="center"><b>0.093 W</b><br/><sub>total on-chip power</sub></td>
</tr>
</table>

## 🎬 Demo

<div align="center">
<a href="https://drive.google.com/file/d/1hY0Agr6uC9YSOEl3Wt-HpUqxWSTADT84/view?usp=sharing"><img src="assets/demo_thumbnail.jpg" alt="Watch the LoadSense demo video" width="80%"/></a>
</div>

## 🧠 How it works

<img src="assets/architecture.svg" alt="LoadSense architecture: power samples feed the MLP, whose peak flag drives the shaving controller" width="100%"/>

| Stage | What happens |
|---|---|
| **1. Train** ([`main.ipynb`](main.ipynb)) | 20,000 minutes of the [UCI household power dataset](https://archive.ics.uci.edu/ml/datasets/individual+household+electric+power+consumption) become 16-sample sliding windows labelled *"does the next minute break the 85th percentile?"*. Spike windows are oversampled to a balanced set of 26,780 sequences, and the model's weights are exported as Q4.12 integers. |
| **2. Infer** ([`mlp16_4_2_1.v`](Verilog/Design/mlp16_4_2_1.v)) | A 16 → 4 → 2 → 1 MLP (81 parameters) runs on an FSM that **time-multiplexes a single multiplier** across every multiply-accumulate. A [`tanhlut.v`](Verilog/Design/tanhlut.v) lookup table replaces the transcendental maths. |
| **3. Act** ([`shaving_logic.v`](Verilog/Design/shaving_logic.v)) | When `peak_detected` arrives, the controller keeps medical and fridge loads on the grid and applies the user's chosen strategy to the washer and EV charger. |

### The three strategies

| `user_strategy` | Behaviour during a peak | When the peak passes |
|---|---|---|
| `1`: **Shed** | Washer and EV switched off | Back on the grid at once |
| `2`: **Reschedule** | Washer and EV switched off | Stay off until `current_time ≥ reschedule_time` |
| `0` / `3`: **Shift** (default) | Washer and EV moved to `alt_power_en` (solar or battery) | Back on the grid at once |

<img src="assets/waveforms.svg" alt="Simulated relay outputs for the three strategies" width="100%"/>

<sub>Waveforms produced from this repo's own testbench with Icarus Verilog. The original Vivado timing-simulation captures are in <a href="docs/images">docs/images</a>.</sub>

## 📊 Results

**Model (software, held-out 20% test split)**

| Metric | Value |
|---|---|
| Accuracy | 96.95% |
| Spike precision / recall / F1 | 0.79 / **0.93** / 0.86 |
| Recall without class balancing | 0.85 |

**Hardware (Xilinx Kintex-7 `xc7k70tfbv676-1`, Vivado, 100 MHz)**

| Resource | Used |
|---|---|
| LUTs | 285 |
| Flip-flops | 146 |
| DSP48E1 | 1 |
| Latency | 95 cycles = 950 ns |
| Total on-chip power | 0.093 W (0.011 W dynamic) |

## 🚀 Run it yourself

**Simulate** (needs [Icarus Verilog](https://steveicarus.github.io/iverilog/)):

```bash
git clone https://github.com/theadarshbalaji/LoadSense.git
cd LoadSense
make sim        # runs the self-checking testbench for every strategy
make waves      # optional: open the VCD in GTKWave
```

The same testbench runs in GitHub Actions on every push (see the badge at the top).

**Synthesize:** create a Vivado project, add `Verilog/Design/*.v` with `loadsensetop` as the top module, constrain `clk` to 100 MHz (`create_clock -period 10.000`), and map `grid_power_en[3:0]` and `alt_power_en[3:0]` to the pins that drive your relays.

**Retrain:** put `household_power_consumption.txt` from the UCI dataset in `Data/`, run `main.ipynb`, and paste the printed Q4.12 weights into the `initial` block of `mlp16_4_2_1.v`.

## 📁 Repository layout

```
LoadSense/
├── Verilog/
│   ├── Design/
│   │   ├── loadsense_top.v        # top level: wires the MLP to the controller
│   │   ├── mlp16_4_2_1.v          # shared-MAC neural network FSM
│   │   ├── tanhlut.v              # tanh lookup table
│   │   └── shaving_logic.v        # peak-shaving relay controller
│   └── Simulation/
│       ├── tb_loadsense.v             # original phase-by-phase testbench
│       └── tb_loadsense_selfcheck.v   # automated pass/fail testbench (used by CI)
├── main.ipynb                     # data prep, training, Q4.12 weight export
├── docs/
│   ├── LoadSense_Technical_Report.md / .pdf
│   └── images/                    # Vivado block diagram + strategy waveforms
├── assets/                        # logo, banner, diagrams
├── Makefile
└── .github/workflows/simulate.yml
```

## 👥 Team

Built for the **AMD × IEEE FPGA Hackathon 2026** by **[Adarsh Balaji](https://www.linkedin.com/in/theadarshbalaji/)** (team lead) and **Mukund Ashrith Srimal**, BITS Pilani Hyderabad.
