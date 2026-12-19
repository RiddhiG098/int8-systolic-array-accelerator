# INT8 Systolic Array Accelerator for Quantized MNIST Inference

A matrix-multiply accelerator designed in Verilog and verified **bit-exact** against a Python golden model. It runs a quantized 784-64-10 neural network (handwritten digit recognition) using only integer arithmetic.

![Results](docs/results.png)

## Results

All three array sizes produce **identical output to the Python golden model on 100 MNIST test images, at every stage** (layer 1 sums, hidden values, layer 2 scores, predicted digits).

| Array | PEs | Clocks per image | Speedup vs 2x2 | Speedup per PE | Utilization |
|---|---|---|---|---|---|
| 2x2 | 4 | 12,778 | 1.00x | 100% | 99.4% |
| 4x4 | 16 | 3,222 | 3.97x | 99% | 98.6% |
| 8x8 | 64 | 852 | 14.98x | 94% | 93.1% |

- Float32 model accuracy: 96.48%. INT8 weights only: 96.47%. Full integer-only model: **96.46%** (10,000 test images, Python).
- Utilization drops at 8x8 because layer 2 (10 neurons) and the 100-image batch do not divide evenly by 8, so padded rows and columns do no useful work.

## How it works

```
image (784 INT8 pixels)
  -> layer 1: systolic array, 4x4 tiles, K = 784
  -> + bias -> requantize (ReLU, multiply by M0, shift right 24, clamp to 127)
  -> layer 2: same array, K = 64, output padded from 10 to a multiple of N
  -> + bias -> argmax -> predicted digit
```

- **Processing element (PE):** a multiply-accumulate unit that also passes its inputs to its right and lower neighbours one clock later.
- **Systolic array:** an N x N grid of PEs, output-stationary. Inputs are skewed (row i starts i clocks late, column j starts j clocks late) so matching numbers meet at the same clock. One tile takes K + 2(N-1) clocks.
- **Tiling:** a large matrix multiply is split into N x N output tiles. The long dimension streams through in time, so no partial sums need to be stored.
- **Requantization:** the INT32 layer 1 sums are brought back to INT8 using one integer multiply (M0 = 5911) and a right shift by 24, with rounding. No floating point anywhere.
- **Accumulator width:** worst case is 127 x 127 x 784 = 12,645,136, which needs 25 bits, so 32-bit accumulators are used.

## Repository layout

| Path | Contents |
|---|---|
| `python/train.py` | Trains the float32 MLP |
| `python/quantize.py` | INT8 weight quantization and accuracy check |
| `python/int_layer1.py` | Integer-only layer 1 |
| `python/requant.py` | Requantization with multiply and shift |
| `python/golden_model.py` | Full integer-only network (the reference) |
| `python/export_vectors.py` | Writes weights, inputs and expected outputs as hex files |
| `python/plot_results.py` | Produces `docs/results.png` and the results table |
| `vectors/` | Hex files: weights, 100 test images, expected values at every stage |
| `rtl/mac.v`, `rtl/pe.v` | MAC unit and processing element |
| `rtl/array2x2.v` | Hand-wired 2x2 array (for learning and checking by hand) |
| `rtl/systolic_array.v` | Parameterized N x N array built with `generate` loops |
| `rtl/requant.v`, `rtl/argmax10.v` | Requantization unit and argmax |
| `tb/` | Self-checking testbenches for every module, plus the full-network and size-sweep testbenches |

## How to run

The `vectors/` folder is included, so the hardware tests run without Python.

```
sudo apt install iverilog gtkwave

# full network in hardware vs Python, for N = 2, 4, 8
iverilog -P tb_sweep.N=4 -o sim_n4 rtl/pe.v rtl/systolic_array.v rtl/requant.v rtl/argmax10.v tb/tb_sweep.v
vvp sim_n4
```

Expected output ends with `PASS`. Change `N=4` to `N=2` or `N=8` for the other sizes.

To regenerate the Python side:

```
python3 -m venv venv && source venv/bin/activate
pip install torch torchvision numpy --index-url https://download.pytorch.org/whl/cpu
pip install matplotlib
python python/train.py
python python/golden_model.py
python python/export_vectors.py
```

## Limitations (honest scope)

- The testbench plays the role of the controller (tile sequencing, reset, skewed feeding). A hardware controller is not implemented yet.
- Verification covers 100 test images. The Python golden model is evaluated on all 10,000.
- Simulation (Icarus Verilog) plus generic synthesis (Yosys). No place-and-route, timing or power results yet.
- No on-chip memory model: weights and activations are read from hex files.

## Possible next steps

- Hardware controller (state machine) for tile sequencing
- Synthesis and place-and-route (Yosys, OpenLane) for area and timing
- Weight-stationary dataflow comparison, INT4 mixed precision


## Synthesis results (Yosys, generic gates)

Synthesized with Yosys (`synth -flatten`, generic gate library). Cells are generic gates and flip-flops, not silicon area. Reports are in `docs/yosys_*.txt`.

| Array | PEs | Cells | Cells per PE | Clocks per image | Cells x clocks per image (millions) |
|---|---|---|---|---|---|
| 2x2 | 4 | 2,705 | 676 | 12,778 | 34.6 |
| 4x4 | 16 | 10,951 | 684 | 3,222 | 35.3 |
| 8x8 | 64 | 44,041 | 688 | 852 | 37.5 |

- Size grows linearly with PEs (about 680 generic cells per PE).
- The 4x4 array has 704 flip-flops. This matches the estimate: 48 per PE x 16 PEs = 768, minus 64 unused edge registers that synthesis removes.
- Cells x clocks stays nearly constant, so speed scales almost in proportion to size.
