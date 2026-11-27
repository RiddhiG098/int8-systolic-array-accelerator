import torch
from torchvision import datasets, transforms

sd = torch.load("python/model_fp32.pt")

w1 = sd["fc1.weight"]
s1 = (w1.abs().max() / 127).item()
w1_q = torch.round(w1 / s1).clamp(-127, 127).to(torch.int32)
sx = 1 / 127
b1_q = torch.round(sd["fc1.bias"] / (s1 * sx)).to(torch.int32)

def layer1(images):
    x = images.float().div(255).view(-1, 784)
    x_q = torch.round(x / sx).to(torch.int32)
    return x_q @ w1_q.T + b1_q

tf = transforms.ToTensor()
train_ds = datasets.MNIST("data", train=True, download=True, transform=tf)
test_ds = datasets.MNIST("data", train=False, download=True, transform=tf)

acc_cal = layer1(train_ds.data[:10000]).clamp(min=0)
sh = acc_cal.max().item() * s1 * sx / 127

M = s1 * sx / sh
n = 24
M0 = round(M * 2**n)
print("M:", M)
print("M0:", M0, "n:", n)
print("relative error of M0/2^n:", abs(M0 / 2**n - M) / M)

def requant(acc):
    acc = acc.clamp(min=0).to(torch.int64)
    h = (acc * M0 + (1 << (n - 1))) >> n
    return h.clamp(0, 127)

acc_t = layer1(test_ds.data)
h_q = requant(acc_t)
print("h_q range:", h_q.min().item(), "to", h_q.max().item())

x = test_ds.data.float().div(255).view(-1, 784)
h_float = torch.relu(x @ w1.T + sd["fc1.bias"])
print("mean |h_float|:", h_float.mean().item())
print("mean |difference|:", (h_q.float() * sh - h_float).abs().mean().item())

h_exact = torch.round(acc_t.clamp(min=0).float() * M).clamp(0, 127)
print("entries where shift differs from exact multiply:", (h_q.float() != h_exact).sum().item())
