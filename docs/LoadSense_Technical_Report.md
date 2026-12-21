# LoadSense: FPGA-Accelerated Edge AI for Real-Time Peak Demand Shaving and Smart Energy Management
# FPGA Hackathon 2026: Technical Report

**Team Member Names and Email IDs:** Adarsh Balaji (f20242429@hyderabad.bits-pilani.ac.in), Mukund Ashrith Srimal (f20240389@hyderabad.bits-pilani.ac.in)  
**Affiliation:** BITS Pilani, Hyderabad Campus  
**Application Domain:** Smart Energy System  

---

## 1. Abstract
**Problem statement:** Energy use in homes and commercial buildings keeps rising, and demand peaks strain the grid. They cause inefficiency and higher costs, and in the worst case blackouts. Managing them needs load forecasting and appliance scheduling that react in real time, which cloud systems with their network delays can't guarantee.

**Proposed FPGA-based solution:** LoadSense is a smart energy controller that runs entirely on an FPGA. A small multi-layer perceptron (MLP) looks at a sliding window of recent active-power readings and predicts whether a peak is about to happen. When it predicts one, a peak-shaving controller in hardware keeps critical appliances (medical devices, the fridge) on the grid and sheds, reschedules or moves lower-priority loads (washer, EV charger) to another power source.

**Key architectural features:** The network runs on a single multiplier that is shared across every multiply-accumulate (MAC), which keeps the design very small. Weights use Q4.12 fixed point, and tanh comes from a lookup table. Because inference happens in fixed hardware, every prediction takes the same time and the node runs on its own, with no outside connection.

**Major quantitative results:** On the UCI Household Power Consumption dataset the model reached about 97.0% accuracy and a recall of 0.93 on peaks. Sharing one multiplier keeps DSP and LUT use very low while still answering in well under a microsecond, which is fast enough for real-time switching.

---

## 2. Introduction
**Real-world problem description:** A smart grid stays stable only while demand stays within its capacity. When many homes run heavy appliances at the same time (EV chargers, HVAC), local load spikes. The usual answer, shedding load after the spike has started, is often too slow, and it cuts power outright, including to appliances that shouldn't lose it.

**Why edge AI, and why an FPGA:** Forecasting at the edge matters because the grid edge needs an instant response to avoid tripped breakers and local brownouts. Cloud AI adds network delay, needs a constant internet connection and sends household data off-site. Running inference on an AMD/Xilinx FPGA gives a fixed, sub-microsecond latency and much lower power per inference, and the FPGA's GPIOs can drive the switching relays directly.

**Related work and existing approaches:** Most existing solutions either use simple thresholds on a microcontroller or large cloud deep-learning models that depend on an IoT setup. Some use Edge TPUs or GPUs, which draw a lot of power and are far bigger than this kind of inference needs.

**Motivation and objectives:** The goal of LoadSense is a low-power, self-contained smart energy node that predicts spikes before they happen and switches loads smoothly according to a priority scheme the user chooses.

---

## 3. Novelty and Key Technical Contributions
- **Model approach:** Instead of predicting exact power values, LoadSense treats the problem as binary classification: will consumption cross the 85th-percentile threshold in the next time step? We oversampled the spike examples so the model focuses on catching them, which raised recall to 93%.
- **Custom hardware accelerator:** The Verilog inference engine is built around one multiplier that is reused for every MAC, so it needs very few DSP slices and still meets the real-time requirement.
- **Resource optimization techniques:**
  1. Weights and biases are quantized to signed 16-bit Q4.12 fixed point.
  2. The tanh activation is a small combinational lookup table indexed by the upper 8 bits of the accumulator, so no Taylor-series logic is needed.
  3. An FSM drives the MAC operations and reuses the same registers (`mult_a`, `mult_b`, `acc`) for every layer.
- **Peak-shaving control in hardware:** As soon as a peak is predicted, the controller applies one of three user-selected modes: turn off, reschedule (reconnect on a timer), or switch to alternate power (e.g. a solar or battery inverter). Critical loads such as medical monitors stay on in every mode.

---

## 4. Dataset Description
- **Dataset source:** UCI Machine Learning Repository, "Individual household electric power consumption Data Set".
  *(Link: https://archive.ics.uci.edu/ml/datasets/individual+household+electric+power+consumption)*
- **Alternative datasets considered:** We also looked at the REFIT Electrical Load Measurements dataset and UK-DALE (UK Domestic Appliance-Level Electricity). We didn't use them because they either lacked long, unbroken runs of minute-averaged global active power, which our sliding window needs, or had sampling gaps and noise that would have needed heavy cleaning. The UCI dataset had the cleanest and most consistent continuous readings for peak prediction.
- **Number of samples:** 20,000 consecutive minute-averaged samples of global active power. After windowing and class balancing, the training set grew to 26,780 samples.
- **Input format:** A 1-D array of 16 floating-point values (recent global active power in kW), normalized with a min-max scaler.
- **Train/test split:** 80% training (~15,986 original samples, oversampled to 26,780 balanced samples) / 20% testing (3,997 samples).

---

## 5. AI/ML Model Description
- **Model type:** Multi-layer perceptron (MLP) classifier.
- **Architecture diagram:**
  `[Input: 16] ---> [Hidden Layer 1: 4] ---> [Hidden Layer 2: 2] ---> [Output Layer: 1]`
- **Layers / neurons:** 3 fully connected weight layers. 16 input features, 4 neurons in hidden layer 1, 2 in hidden layer 2 and 1 output neuron (1 = peak coming, 0 = normal).
- **Activation functions:** tanh in the hidden layers. The output layer uses a sigmoid threshold, which the hardware approximates by checking the sign bit (`>= 0`).
- **Model parameter count:**
  - Layer 1: 16 × 4 weights + 4 biases = 68
  - Layer 2: 4 × 2 weights + 2 biases = 10
  - Layer 3: 2 × 1 weights + 1 bias = 3
  - **Total:** 81 trainable parameters.

---

## 6. Software Performance
- **Accuracy:** 96.95% on the test set.
- **Precision / Recall / F1-score:** For the peak class (class 1): precision 0.79, recall 0.93, F1 0.86. In other words, the model catches 93% of the load spikes in the test set.
- **CPU inference latency:** Training the balanced model in Python takes about 46.6 s. Inference on a CPU takes microseconds per sample but varies with operating-system jitter.
- **Comparison with software methods:** Threshold-based PID or moving-average controllers only react after a peak has started. This model predicts it, so loads can be scheduled ahead of time. Oversampling the spike class also raised recall from 0.85 (unbalanced training) to 0.93.

---

## 7. Peak Shaving Control Strategy and Hardware Demonstration
- **Execution in hardware:** The peak-shaving controller is written in Verilog and acts in the clock cycles right after a peak is predicted, so there is no added control delay.
- **Demonstration through enable lines:** The load switching is shown on two 4-bit output buses, `grid_power_en` and `alt_power_en`. Each bit drives a smart-plug relay for one appliance: medical equipment (high priority), fridge (high priority), washer (low priority) and EV charger (low priority).
- **Real-time response:** When the network raises `peak_detected`, the controller immediately drops `grid_power_en` for the low-priority loads (washer, EV) and keeps the medical equipment and fridge on the grid. Depending on the chosen strategy, it can also raise `alt_power_en` so the low-priority appliances keep running on local solar or battery power.

---

## 8. RTL Implementation
LoadSense is hand-written Verilog RTL, which gave us full control over the hardware and met the competition rule against IP-based designs. We didn't use high-level synthesis (HLS) or third-party IP cores, so every logic block and arithmetic operation is our own.

### 8.1 Custom Verilog Modules
The design has four modules:
- `loadsensetop.v` (top-level wrapper): connects everything. It splits the 256-bit input bus into sixteen 16-bit sensor channels and handles the handshake between the inference engine and the peak-shaving controller.
- `mlp16_4_2_1.v` (neural network inference engine): an FSM that runs the MLP. To save area it uses one shared MAC unit, so a single DSP multiplier handles all 81 parameters one after another.
- `tanhlut.v` (activation lookup table): a 16-bit lookup table that maps MAC results to tanh values, so tanh never has to be computed in logic.
- `shaving_logic.v` (peak-shaving controller): watches the model's `peak_detected` output and drives the relay signals that shed loads or switch them to alternate power.

### 8.2 Interface Design
The top level takes all its input data in parallel and produces control signals on a fixed schedule.

**System Inputs:**
- `clk` / `rst`: 100 MHz global clock and synchronous reset.
- `in_data [255:0]`: a wide parallel bus that carries all sixteen 16-bit sensor readings at once.
- `start`: the "begin inference" trigger. It tells the MLP to capture the current 256-bit input and run its 95-cycle calculation; when the result is ready the MLP pulses `nn_done`.
- `user_strategy [1:0]`: selects shedding, rescheduling or source shifting.
- `current_time [7:0]` / `reschedule_time [7:0]`: timer inputs for bringing non-critical loads back later.

**System Outputs:**
- `nn_done`: pulses when the 950 ns inference finishes.
- `peak_detected`: the model's prediction (1 = peak predicted, 0 = normal).
- `grid_power_en [3:0]` / `alt_power_en [3:0]`: control lines for the grid relays and the solar/battery relays.

### 8.3 Implementation Methodology (Vivado Flow)
We used the standard Xilinx Vivado flow to take the RTL to the FPGA:
- **RTL synthesis:** Thanks to the shared MAC, all of the network's arithmetic maps to a single DSP48E1 slice.
- **Timing constraints (XDC):** An XDC file sets the 100 MHz clock (`create_clock -period 10.000`), so place and route has to meet setup and hold on every internal register.
- **Placement and routing:** The design met timing. LUT and register use stayed under 1%, which leaves plenty of room to grow.
- **Bitstream generation:** The final netlist was turned into a `.bit` file for standalone deployment.

---

## 9. Functional Verification and Simulation

### 9.1 Testbench Methodology
<img src="images/block_diagram.jpeg" alt="System Level Verification Block Diagram" style="width: 1000px; max-width: 100%;">

The testbench checks the FSM and every user strategy by running through these steps in order:
- **Initialization:** The system is held in reset (`rst = 1`) to clear all registers. The test sets `user_strategy`, a starting `current_time` of 10 and a `reschedule_time` of 50, and zeroes all input data.
- **Phase 1 (normal load):** A light load is simulated by putting small values (500 and 200) on the first two sensor channels. `start` is pulsed, and `peak_detected` should stay low.
- **Phase 2 (peak load):** A surge is simulated by looping over all sixteen channels and setting each to a high value (5000). `start` is pulsed, and the MLP should raise `peak_detected` and switch the relays according to the strategy.
- **Phase 3 (return to normal):** The input bus is cleared and small loads are applied again. A third inference should see that the load has settled and drop `peak_detected`.
- **Phase 4 (timer check):** This tests strategy 2. `current_time` jumps from 10 to 60, past the `reschedule_time` of 50. Low-priority loads should stay off during the peak and come back on the grid only once that time has passed.

*For accurate timing in post-implementation simulation, the testbench waits 2 ns (`#2`) before applying input data.*

**Trigger mechanism:** In every phase, `start` begins an inference. After 95 cycles the system pulses `nn_done`, and `peak_detected` and the power-enable signals update.

### 9.2 Timing and Latency Analysis
The simulation shows the same timing on every run:
- **Processing time:** One pass through the input, hidden and output layers takes exactly 95 clock cycles.
- **Total latency:** At 100 MHz (10 ns period), the time from `start` to `peak_detected` is exactly 950 ns. A response under a microsecond is what keeps a sudden surge from destabilizing the local grid.

### 9.3 Comparative Analysis of Peak Shaving Strategies
We checked all three user strategies. In each one the priority appliances stay on the grid, and the non-priority appliances are handled according to `user_strategy`.

- **Strategy 1: Direct Load Shedding**
  - *Behavior:* The strictest mode. Non-priority loads are switched off completely, with no backup power, to take as much load off the grid as possible.
  - *Waveform observation:* With `user_strategy` = 1, `grid_power_en` goes from `f` to `3` when the peak is detected, and `alt_power_en` stays at `0` the whole time. The non-priority loads stay off until the model reports that the peak is over, and then grid power (`f`) comes back.

  <img src="images/strategy1.jpeg" alt="Strategy 1 Waveform" style="width: 1000px; max-width: 100%;">

- **Strategy 2: Rescheduling**
  - *Behavior:* A time-based mode. Loads are shed during the peak and stay off after it, until the current time passes a set reschedule time.
  - *Waveform observation:* With `user_strategy` = 2, `grid_power_en` drops to `3` when the peak is detected. Grid power for the non-priority loads stays off even after `peak_detected` returns to `0`. The logic waits until `current_time` (`3c` in hex) is past `reschedule_time` (`32` in hex) and `peak_detected` is `0`. Only then does it turn the grid relays back on, and `grid_power_en` returns to `f` at the end of the simulation.

  <img src="images/strategy2.jpeg" alt="Strategy 2 Waveform" style="width: 1000px; max-width: 100%;">

- **Strategy 3: Source Shifting (Alternate Power)** (default)
  - *Behavior:* When a peak is detected, non-priority loads move from the grid to an alternate source (e.g. a local battery or solar).
  - *Waveform observation:* With `user_strategy` set to 0, `grid_power_en` drops from `f` to `3` when `peak_detected` goes high (the non-priority loads leave the grid) and `alt_power_en` rises to `c` (alternate power on). When `peak_detected` falls back to `0`, all loads return to the grid and `grid_power_en` goes back to `f`.

  <img src="images/strategy3.jpeg" alt="Strategy 3 Waveform" style="width: 1000px; max-width: 100%;">

---

## 10. FPGA Implementation Results
We synthesized, placed and routed LoadSense to check that it works as real hardware. The results show that an accurate neural network can run within tight edge power and area limits when it is written as custom RTL instead of running as software.

**a. Experimental Setup**
- **Target FPGA:** Xilinx Kintex-7, part xc7k70tfbv676-1.
- **Implementation methodology:** A plain Vivado RTL flow, with no high-level synthesis (HLS) and no pre-packaged IP cores, so we controlled the design down to the gate level.
- **Clock configuration:** A 100 MHz system clock set in the XDC file drives both data input and the network's FSM.

**b. Resource Utilization**
Because the MLP shares one MAC unit, it is very small. The post-implementation report shows the core uses under 1% of the Kintex-7's logic:
- **Look-up tables (LUT):** 285
- **Flip-flops (FF):** 146
- **DSP slices:** 1
- **Block RAM (BRAM):** 0.50

**c. Performance Metrics**
Inference always takes the same time and uses very little power, which suits a device that monitors the grid around the clock.
- **Clock frequency:** 100 MHz.
- **Latency:** One inference takes exactly 95 clock cycles, a fixed 950 ns.
- **Power estimate:** Vectorless power analysis after implementation gives 0.093 W total on-chip power. Most of that is device static power (0.081 W); the design's own dynamic power is 0.011 W.

**d. Comparative Performance Analysis**
To put the hardware design in context, we compared it on paper with running the same model in software:
- **Hardware vs. software:** The same MLP in Python on a typical CPU usually takes 1–5 ms per prediction, because of operating-system overhead, instruction fetch and memory access. The FPGA does the same arithmetic in 950 ns, roughly 1000× faster.
- **Data representation:** Much of that speed-up comes from quantization. CPUs normally use 32- or 64-bit floating point, which is expensive to compute. This design uses Q4.12 fixed point, so there is no floating-point overhead, and it is still accurate enough for the load-shedding decision.

**e. Scalability Discussion**
The 16-4-2-1 MLP can grow without much extra hardware. Since one shared MAC unit is driven by a central FSM, a bigger network (more hidden layers or more sensor inputs) doesn't need many more logic gates. Growing the model only needs:
- a larger ROM for the trained weights and biases, and
- new FSM bounds so it runs for more clock cycles.

So larger models can run on the same Kintex-7 with almost no extra DSP use, at the cost of a little more latency (more clock cycles).

---

## 11. Conclusion
- **Summary of contribution:** LoadSense is an edge AI power-management system built entirely on an FPGA. It pairs a predictive model with fixed-timing hardware logic, so loads are scheduled before a peak instead of being shed after it starts.
- **Performance:** With balanced training data, the MLP reached 93% recall on power peaks. We chose to favour catching peaks over overall accuracy.
- **Resource efficiency:** A single shared MAC unit, Q4.12 fixed point and a lookup-table tanh keep the logic and DSP footprint small enough to fit inside low-cost smart meters or breaker panels.
- **Future improvements:**
  1. **Federated learning between the edge and a server:** Adding a processor alongside the FPGA logic (for example, a Zynq SoC) would let the network's weights be updated over time instead of staying fixed. Several LoadSense units could each send small, anonymized learning updates to a neighbourhood server. The server would average them without seeing anyone's raw power data and send an improved model back to every house, so the devices keep adapting as grid behaviour changes.
  2. **Fully parallel MAC architecture:** For even faster inference, a future version could replace the single shared multiplier with several DSP multipliers working in parallel. That would cost more power and area, but it would unroll the calculation and cut the latency from 95 clock cycles to just a few.
