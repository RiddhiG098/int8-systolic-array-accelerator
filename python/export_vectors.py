import os                                     # to create folders
import torch                                  # PyTorch: tensors and math
from torchvision import datasets, transforms  # to load MNIST

sd = torch.load("python/model_fp32.pt")       # trained decimal weights

# ---------- SETUP: identical to golden_model.py ----------
w1 = sd["fc1.weight"]                         # layer 1 weights (64 x 784)
s1 = (w1.abs().max() / 127).item()            # layer 1 weight scale
w1_q = torch.round(w1 / s1).clamp(-127, 127).to(torch.int64)   # INT8-range weights
sx = 1 / 127                                  # pixel scale
b1_q = torch.round(sd["fc1.bias"] / (s1 * sx)).to(torch.int64) # layer 1 bias, accumulator units

def layer1(images):                           # raw images in, layer 1 accumulators out
    x = images.float().div(255).view(-1, 784) # pixels to 0..1, flatten
    x_q = torch.round(x / sx).to(torch.int64) # pixels to whole numbers 0..127
    return x_q @ w1_q.T + b1_q                # integer matrix multiply + bias

tf = transforms.ToTensor()                    # image converter
train_ds = datasets.MNIST("data", train=True, download=True, transform=tf)   # training images
test_ds = datasets.MNIST("data", train=False, download=True, transform=tf)   # test images

acc_cal = layer1(train_ds.data[:10000]).clamp(min=0)  # calibration on training images
sh = acc_cal.max().item() * s1 * sx / 127     # layer 1 output scale
M = s1 * sx / sh                              # shrink factor
n = 24                                        # shift amount
M0 = round(M * 2**n)                          # whole-number multiplier

def requant(acc):                             # big sums in, 0..127 out
    acc = acc.clamp(min=0)                    # ReLU
    h = (acc * M0 + (1 << (n - 1))) >> n      # multiply, add half, shift right
    return h.clamp(0, 127)                    # cap at 127

w2 = sd["fc2.weight"]                         # layer 2 weights (10 x 64)
s2 = (w2.abs().max() / 127).item()            # layer 2 weight scale
w2_q = torch.round(w2 / s2).clamp(-127, 127).to(torch.int64)   # INT8-range weights
b2_q = torch.round(sd["fc2.bias"] / (s2 * sh)).to(torch.int64) # layer 2 bias, accumulator units

# ---------- PICK 100 TEST IMAGES AND COMPUTE EVERY STAGE ----------
N = 100                                       # how many test images to export
imgs = test_ds.data[:N]                       # first 100 test images (raw pixels 0..255)
x_q = torch.round(imgs.float().div(255).view(-1, 784) / sx).to(torch.int64)  # quantized pixels
acc1 = layer1(imgs)                           # layer 1 accumulators, shape (100, 64)
h_q = requant(acc1)                           # hidden values 0..127, shape (100, 64)
acc2 = h_q @ w2_q.T + b2_q                    # layer 2 accumulators, shape (100, 10)
pred = acc2.argmax(1)                         # predicted digit per image, shape (100,)

# ---------- WRITE HEX FILES ----------
os.makedirs("vectors", exist_ok=True)         # create the vectors folder if missing

def write_hex(tensor, name, bits):            # save a tensor as one hex number per line
    mask = (1 << bits) - 1                    # e.g. bits=8 -> 0xFF (keeps the low 8 bits)
    digits = bits // 4                        # hex digits needed: 2 for 8 bits, 8 for 32 bits
    with open("vectors/" + name, "w") as f:   # open the file for writing
        for v in tensor.flatten().tolist():   # go through every number, row by row
            f.write(format(v & mask, "0" + str(digits) + "x") + "\n")  # two's complement, hex, one per line

write_hex(w1_q, "w1.hex", 8)                  # layer 1 weights, 64*784 lines
write_hex(b1_q, "b1.hex", 32)                 # layer 1 bias, 64 lines
write_hex(w2_q, "w2.hex", 8)                  # layer 2 weights, 10*64 lines
write_hex(b2_q, "b2.hex", 32)                 # layer 2 bias, 10 lines
write_hex(x_q, "x_q.hex", 8)                  # test pixels, 100*784 lines
write_hex(acc1, "acc1.hex", 32)               # expected layer 1 sums, 100*64 lines
write_hex(h_q, "h_q.hex", 8)                  # expected hidden values, 100*64 lines
write_hex(acc2, "acc2.hex", 32)               # expected layer 2 sums, 100*10 lines
write_hex(pred, "pred.hex", 4)                # expected digits, 100 lines

with open("vectors/params.txt", "w") as f:    # save the requantization constants
    f.write(f"M0={M0}\nn={n}\n")              # the hardware needs these two numbers

# ---------- SANITY PRINTS ----------
print("M0:", M0, "n:", n)                     # requantization constants
print("exported", N, "images")                # confirm the count
print("correct among these:", (pred == test_ds.targets[:N]).sum().item(), "/", N)  # accuracy on the 100
print("first 10 predictions:", pred[:10].tolist())                # what the golden model says
print("first 10 true labels:", test_ds.targets[:10].tolist())     # the real answers
