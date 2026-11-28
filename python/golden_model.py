import torch                                  # PyTorch: tensors and math
from torchvision import datasets, transforms  # to load MNIST

sd = torch.load("python/model_fp32.pt")       # trained decimal weights

# ---------- LAYER 1 SETUP (same as requant.py) ----------
w1 = sd["fc1.weight"]                         # layer 1 weights (64 x 784)
s1 = (w1.abs().max() / 127).item()            # layer 1 weight scale
w1_q = torch.round(w1 / s1).clamp(-127, 127).to(torch.int64)   # INT8-range weights
sx = 1 / 127                                  # pixel scale
b1_q = torch.round(sd["fc1.bias"] / (s1 * sx)).to(torch.int64) # bias in accumulator units

def layer1(images):                           # images in, layer 1 accumulators out
    x = images.float().div(255).view(-1, 784) # pixels to 0..1, flatten
    x_q = torch.round(x / sx).to(torch.int64) # pixels to whole numbers 0..127
    return x_q @ w1_q.T + b1_q                # integer matrix multiply + bias

tf = transforms.ToTensor()                    # image converter
train_ds = datasets.MNIST("data", train=True, download=True, transform=tf)   # training images
test_ds = datasets.MNIST("data", train=False, download=True, transform=tf)   # test images

# ---------- REQUANTIZATION SETUP (same as requant.py) ----------
acc_cal = layer1(train_ds.data[:10000]).clamp(min=0)  # calibration on training images
sh = acc_cal.max().item() * s1 * sx / 127     # output scale of layer 1
M = s1 * sx / sh                              # shrink factor
n = 24                                        # shift amount
M0 = round(M * 2**n)                          # whole-number multiplier

def requant(acc):                             # INT32-sized sums in, 0..127 out
    acc = acc.clamp(min=0)                    # ReLU
    h = (acc * M0 + (1 << (n - 1))) >> n      # multiply, add half, shift right
    return h.clamp(0, 127)                    # cap at 127

# ---------- LAYER 2 SETUP (new) ----------
w2 = sd["fc2.weight"]                         # layer 2 weights (10 x 64)
s2 = (w2.abs().max() / 127).item()            # layer 2 weight scale
w2_q = torch.round(w2 / s2).clamp(-127, 127).to(torch.int64)   # INT8-range weights
b2_q = torch.round(sd["fc2.bias"] / (s2 * sh)).to(torch.int64) # bias in layer 2 accumulator units

# ---------- THE FULL INTEGER NETWORK ----------
acc1 = layer1(test_ds.data)                   # layer 1 accumulators
h_q = requant(acc1)                           # INT8-range hidden values
acc2 = h_q @ w2_q.T + b2_q                    # layer 2 accumulators: 10 scores per image
pred = acc2.argmax(1)                         # predicted digit = position of biggest score

# ---------- RESULTS ----------
acc = (pred == test_ds.targets).float().mean().item() * 100   # percent correct
print(f"integer-only accuracy: {acc:.2f}%")
print("layer 2 max |acc2|:", acc2.abs().max().item())
print("layer 2 worst case:", 127 * 127 * 64)

# ---------- COMPARE WITH THE DECIMAL MODEL ----------
x = test_ds.data.float().div(255).view(-1, 784)               # decimal pixels
h_f = torch.relu(x @ w1.T + sd["fc1.bias"])                   # decimal layer 1
pred_f = (h_f @ w2.T + sd["fc2.bias"]).argmax(1)              # decimal predictions
print("predictions that differ from the decimal model:", (pred != pred_f).sum().item())
