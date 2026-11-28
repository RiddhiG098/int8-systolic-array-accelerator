import torch                                  # PyTorch: tensors and math
from torchvision import datasets, transforms  # to load MNIST images

# ---------- 1. LOAD THE TRAINED WEIGHTS ----------
sd = torch.load("python/model_fp32.pt")       # dictionary of learned numbers

# ---------- 2. QUANTIZE LAYER 1 (same as int_layer1.py) ----------
w1 = sd["fc1.weight"]                         # layer 1 weights, shape (64, 784)
s1 = (w1.abs().max() / 127).item()            # weight scale: biggest |weight| maps to 127
w1_q = torch.round(w1 / s1).clamp(-127, 127).to(torch.int32)   # weights as whole numbers
sx = 1 / 127                                  # pixel scale: pixel 1.0 becomes 127
b1_q = torch.round(sd["fc1.bias"] / (s1 * sx)).to(torch.int32) # bias in the same units as the sums

# ---------- 3. LAYER 1 IN PURE INTEGERS ----------
def layer1(images):                           # reusable function: images in, accumulators out
    x = images.float().div(255).view(-1, 784) # pixels 0-255 -> 0.0-1.0, flatten to 784
    x_q = torch.round(x / sx).to(torch.int32) # pixels -> whole numbers 0..127
    return x_q @ w1_q.T + b1_q                # 784 multiply-adds per neuron = ACCUMULATOR values

# ---------- 4. LOAD THE IMAGES ----------
tf = transforms.ToTensor()                    # image converter
train_ds = datasets.MNIST("data", train=True, download=True, transform=tf)   # 60,000 training images
test_ds = datasets.MNIST("data", train=False, download=True, transform=tf)   # 10,000 test images

# ---------- 5. CALIBRATION: find the output scale sh ----------
acc_cal = layer1(train_ds.data[:10000]).clamp(min=0)  # layer 1 on 10,000 TRAINING images, ReLU applied
sh = acc_cal.max().item() * s1 * sx / 127     # biggest sum, converted to real units, mapped to 127

# ---------- 6. THE SHRINK FACTOR M AND ITS WHOLE-NUMBER FORM ----------
M = s1 * sx / sh                              # converts "units of s1*sx" into "units of sh" (~0.0002)
n = 24                                        # shift amount: we divide by 2^24
M0 = round(M * 2**n)                          # whole number such that M0 / 2^24 is about M
print("M:", M)                                # the decimal shrink factor
print("M0:", M0, "n:", n)                     # the whole-number version
print("relative error of M0/2^n:", abs(M0 / 2**n - M) / M)  # how much we lose by this trick

# ---------- 7. REQUANTIZE: multiply, round, shift, clamp ----------
def requant(acc):                             # INT32 accumulators in, INT8-range values out
    acc = acc.clamp(min=0).to(torch.int64)    # ReLU, then 64-bit so acc*M0 cannot overflow
    h = (acc * M0 + (1 << (n - 1))) >> n      # multiply by M0, add half (rounding), shift right by n
    return h.clamp(0, 127)                    # cap at 127 so it fits in INT8

# ---------- 8. RUN ON THE TEST SET ----------
acc_t = layer1(test_ds.data)                  # integer layer 1 on all test images
h_q = requant(acc_t)                          # shrink to INT8 range
print("h_q range:", h_q.min().item(), "to", h_q.max().item())  # expect 0 .. about 127

# ---------- 9. CHECK 1: compare with the decimal (float) layer 1 ----------
x = test_ds.data.float().div(255).view(-1, 784)               # decimal pixels
h_float = torch.relu(x @ w1.T + sd["fc1.bias"])               # layer 1 + ReLU in decimals (reference)
print("mean |h_float|:", h_float.mean().item())               # typical size of real values
print("mean |difference|:", (h_q.float() * sh - h_float).abs().mean().item())  # gap, in real units

# ---------- 10. CHECK 2: shift trick vs exact decimal multiply ----------
h_exact = torch.round(acc_t.clamp(min=0).float() * M).clamp(0, 127)  # ideal: multiply by decimal M
print("entries where shift differs from exact multiply:", (h_q.float() != h_exact).sum().item())
